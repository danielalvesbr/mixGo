import 'package:flutter/material.dart';

import '../models/ai_chat_message.dart';
import '../repositories/song_repository.dart';
import '../services/ai_chat_configuration.dart';
import '../services/ai_chat_repository.dart';
import '../services/ai_chat_service.dart';
import '../services/music_library_context.dart';
import '../widgets/mixgo_bottom_nav.dart';
import 'controller_full_screen.dart';
import 'library_full_screen.dart';
import '../theme/mixgo_theme.dart';

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key, this.provider, this.songRepository});

  static const routeName = '/assistant';

  final AiChatProvider? provider;
  final SongRepository? songRepository;

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  static const _maxHistoryMessages = 12;

  late AiChatProvider _provider;
  late AiChatRepository _repository;
  late SongRepository _songRepository;
  final _retiredOwnedProviders = <AiChatProvider>[];
  final _recommendationMemory = MusicRecommendationMemory();
  bool _ownsProvider = false;
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final _messages = <_AssistantMessage>[];
  bool _isLoading = false;
  String? _errorMessage;
  String? _failedMessage;

  @override
  void initState() {
    super.initState();
    _provider = _createProvider();
    _songRepository = widget.songRepository ?? SongRepository();
  }

  @override
  void didUpdateWidget(covariant AssistantScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.provider != widget.provider) {
      final previousProvider = _provider;
      final previousProviderIsOwned = _ownsProvider;
      _provider = _createProvider();
      if (previousProviderIsOwned) {
        if (_isLoading) {
          _retiredOwnedProviders.add(previousProvider);
        } else {
          previousProvider.dispose();
        }
      }
    }
    if (oldWidget.songRepository != widget.songRepository) {
      _songRepository = widget.songRepository ?? SongRepository();
    }
  }

  AiChatProvider _createProvider() {
    _ownsProvider = widget.provider == null;
    final provider =
        widget.provider ?? const AiChatConfiguration().createProvider();
    _repository = AiChatRepository(provider);
    return provider;
  }

  void _disposeRetiredProviders() {
    for (final provider in _retiredOwnedProviders) {
      provider.dispose();
    }
    _retiredOwnedProviders.clear();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    if (_ownsProvider) _provider.dispose();
    _disposeRetiredProviders();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage([String? suggestion]) async {
    final text = (suggestion ?? _messageController.text).trim();
    if (text.isEmpty || _isLoading) return;

    _recommendationMemory.advanceConversationTurn();
    final intent = classifyMusicRequest(
      text,
      hasPreviousRecommendation:
          _recommendationMemory.hasPreviousRecommendation,
    );
    final repository = _repository;
    final songRepository = _songRepository;
    final historyStart = _messages.length > _maxHistoryMessages
        ? _messages.length - _maxHistoryMessages
        : 0;
    final userMessage = _AssistantMessage(text: text, isUser: true);
    final history = _messages
        .skip(historyStart)
        .map(
          (message) => AiChatMessage(
            role: message.isUser ? 'user' : 'assistant',
            content: message.text,
          ),
        )
        .toList();

    setState(() {
      _messages.add(userMessage);
      _errorMessage = null;
      _failedMessage = null;
      _isLoading = true;
      _messageController.clear();
    });
    _scrollToBottom();

    try {
      MusicLibrarySelection? libraryContext;
      if (intent.kind != MusicRequestKind.ordinary) {
        try {
          final songs = await songRepository.getAllSongs();
          final isNewRecommendation =
              intent.kind == MusicRequestKind.newRecommendation;
          libraryContext = selectMusicLibraryContext(
            songs: songs,
            request: text,
            requiredTrackIds: intent.kind == MusicRequestKind.referencePrevious
                ? _recommendationMemory.referenceIdsFor(intent)
                : const [],
            recentlyMentionedTrackIds: isNewRecommendation
                ? const []
                : _recommendationMemory.recentlyMentionedTrackIds,
            excludedTrackIds: intent.kind == MusicRequestKind.moreOptions
                ? _recommendationMemory.excludedTrackIds
                : const [],
          );
        } catch (error) {
          debugPrint(
            '[AI] Falha ao consultar biblioteca '
            '(${error.runtimeType}): $error',
          );
          throw const AiChatException(
            'Não foi possível consultar a biblioteca. Tente novamente.',
          );
        }
      }
      final response = await repository.ask(
        message: text,
        history: history,
        libraryJson: libraryContext?.json,
      );

      if (!mounted) return;

      if (libraryContext != null) {
        _recommendationMemory.recordResponse(
          intent: intent,
          availableSongs: libraryContext.songs,
          response: response,
        );
      }
      setState(() {
        _messages.add(_AssistantMessage(text: response, isUser: false));
        _isLoading = false;
      });
    } on AiChatException catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = error.message;
        _failedMessage = text;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      debugPrint('[AI] Falha inesperada (${error.runtimeType}): $error');
      setState(() {
        _errorMessage =
            'Falha inesperada ao comunicar com a IA. Tente novamente.';
        _failedMessage = text;
        _isLoading = false;
      });
    } finally {
      _disposeRetiredProviders();
    }

    _scrollToBottom();
  }

  Future<void> _retryLastMessage() async {
    final message = _failedMessage;
    if (message == null || _isLoading) return;

    setState(() {
      _failedMessage = null;
      _errorMessage = null;
      if (_messages.isNotEmpty &&
          _messages.last.isUser &&
          _messages.last.text == message) {
        _messages.removeLast();
      }
    });
    await _sendMessage(message);
  }

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    final isKeyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const _AssistantHeader(),
            // Banner compacto fixo no topo
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: _DeckStatus(),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: ListView(
                controller: _scrollController,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                children: [
                  for (final message in _messages) ...[
                    _MessageBubble(message: message),
                    const SizedBox(height: 8),
                  ],
                  if (_isLoading) ...[
                    const _TypingIndicator(),
                    const SizedBox(height: 8),
                  ],
                  if (_errorMessage != null) ...[
                    _ErrorBanner(
                      message: _errorMessage!,
                      onRetry: _failedMessage == null
                          ? null
                          : _retryLastMessage,
                    ),
                    const SizedBox(height: 8),
                  ],
                  const _SuggestionLabel(),
                  const SizedBox(height: 6),
                  _Suggestions(onSuggestionSelected: _sendMessage),
                ],
              ),
            ),
            _MessageComposer(
              controller: _messageController,
              onSend: _sendMessage,
              isLoading: _isLoading,
            ),
          ],
        ),
      ),
      bottomNavigationBar: isKeyboardOpen
          ? null
          : MixGoBottomNav(
              selected: MixGoNavItem.assistant,
              selectedColor: palette.purple,
              onController: () => Navigator.pushReplacementNamed(
                context,
                ControllerFullScreen.routeName,
              ),
              onLibrary: () => Navigator.pushReplacementNamed(
                context,
                LibraryFullScreen.routeName,
              ),
            ),
    );
  }
}

class _AssistantMessage {
  const _AssistantMessage({required this.text, required this.isUser});

  final String text;
  final bool isUser;
}

class _AssistantHeader extends StatelessWidget {
  const _AssistantHeader();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Mix ',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  TextSpan(
                    text: 'Go',
                    style: TextStyle(
                      color: Color(0xFF00FF68),
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xFF00FF68),
                borderRadius: BorderRadius.circular(3),
              ),
              child: const Text(
                'AI',
                style: TextStyle(
                  color: Colors.black,
                  fontSize: 8,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const Spacer(),
            const Icon(
              Icons.more_vert_rounded,
              color: Color(0xFF9FA6B1),
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

class _DeckStatus extends StatelessWidget {
  const _DeckStatus();

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        children: [
          Icon(
            Icons.chat_bubble_outline_rounded,
            color: Color(0xFF00FF68),
            size: 11,
          ),
          SizedBox(width: 6),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'PREVIEW LOCAL DO DECK A: ',
                    style: TextStyle(
                      color: Color(0xFF777F8A),
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                  TextSpan(
                    text: 'Acid Rain — 124 BPM (Mock)',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final _AssistantMessage message;

  @override
  Widget build(BuildContext context) {
    final bubbleColor = message.isUser
        ? const Color(0xFFB52AE8)
        : const Color(0xFF121821);
    final borderColor = message.isUser
        ? const Color(0xFFD34AFF)
        : const Color(0xFF29313C);
    return Align(
      alignment: message.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 290),
        child: Column(
          crossAxisAlignment: message.isUser
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: borderColor),
              ),
              child: Text(
                message.text,
                style: TextStyle(
                  color: message.isUser
                      ? Colors.white
                      : const Color(0xFFD4D8DE),
                  fontSize: 10,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              message.isUser ? 'DJ YOU' : 'COPILOT AI',
              style: const TextStyle(
                color: Color(0xFF5E6672),
                fontSize: 8,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF121821),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: const Color(0xFF29313C)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _TypingDot(),
            const SizedBox(width: 4),
            const _TypingDot(),
            const SizedBox(width: 4),
            const _TypingDot(),
          ],
        ),
      ),
    );
  }
}

class _TypingDot extends StatefulWidget {
  const _TypingDot();

  @override
  State<_TypingDot> createState() => _TypingDotState();
}

class _TypingDotState extends State<_TypingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _animation = Tween<double>(begin: 0.35, end: 1).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Opacity(
          opacity: _animation.value,
          child: const SizedBox(
            width: 5,
            height: 5,
            child: ColoredBox(color: Color(0xFF00FF68)),
          ),
        );
      },
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF2A1117),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF7A2638)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Color(0xFFFF99AA), fontSize: 9),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: const Text('Tentar novamente'),
            ),
        ],
      ),
    );
  }
}

class _SuggestionLabel extends StatelessWidget {
  const _SuggestionLabel();

  @override
  Widget build(BuildContext context) {
    return Text(
      'SUGESTÕES DE COPILOT',
      style: TextStyle(
        color: Color(0xFF5E6672),
        fontSize: 8,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.5,
      ),
    );
  }
}

class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.onSuggestionSelected});

  final ValueChanged<String> onSuggestionSelected;

  @override
  Widget build(BuildContext context) {
    const suggestions = [
      'Aumentar energia 🔥',
      'Transição harmônica',
      'Algo brasileiro',
    ];
    final palette = MixGoPalette.of(context);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final suggestion in suggestions)
          GestureDetector(
            onTap: () => onSuggestionSelected(suggestion),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: palette.surfaceAlt,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: palette.green.withValues(alpha: 0.6)),
              ),
              child: Text(
                suggestion,
                style: TextStyle(
                  color: palette.green,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MessageComposer extends StatelessWidget {
  const _MessageComposer({
    required this.controller,
    required this.onSend,
    required this.isLoading,
  });

  final TextEditingController controller;
  final VoidCallback onSend;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: palette.navigation,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 3,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              enabled: !isLoading,
              style: TextStyle(color: palette.text, fontSize: 11),
              cursorColor: palette.purple,
              decoration: InputDecoration(
                hintText: 'Diga o que você quer tocar em seguida...',
                hintStyle: TextStyle(color: palette.mutedText, fontSize: 10),
                filled: true,
                fillColor: palette.surface,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: palette.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: palette.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: palette.purple),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: isLoading ? 'A IA está respondendo' : 'Enviar mensagem',
            child: Material(
              color: isLoading
                  ? const Color(0xFF4A505B)
                  : const Color(0xFFC323FF),
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                onTap: isLoading ? null : onSend,
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.all(7),
                  child: Icon(
                    Icons.send_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
