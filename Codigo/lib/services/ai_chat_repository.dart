import '../models/ai_chat_message.dart';
import 'ai_chat_service.dart';

class AiChatRepository {
  AiChatRepository(this._provider);

  final AiChatProvider _provider;

  Future<String> ask({
    required String message,
    required List<AiChatMessage> history,
    String? libraryJson,
  }) {
    return _provider.generateResponse(
      message: message,
      history: history,
      libraryJson: libraryJson,
    );
  }
}
