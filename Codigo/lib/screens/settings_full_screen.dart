import 'package:flutter/material.dart';

import '../models/usuario.dart';
import '../repositories/user_repository.dart';
import '../services/app_settings.dart';
import '../services/auth_service.dart';
import '../services/subscription_service.dart';
import '../theme/mixgo_theme.dart';
import '../widgets/mixgo_bottom_nav.dart';
import '../widgets/monetization_widgets.dart';
import '../widgets/text_size_preference.dart';
import 'login_screen.dart';
import 'assistant_screen.dart';
import 'controller_full_screen.dart';
import 'about_screen.dart';

class SettingsFullScreen extends StatefulWidget {
  const SettingsFullScreen({this.authService, super.key});

  static const routeName = '/settings-full';

  final AuthService? authService;

  @override
  State<SettingsFullScreen> createState() => _SettingsFullScreenState();
}

class _SettingsFullScreenState extends State<SettingsFullScreen> {
  bool _highFidelity = true;
  bool _copilotSync = false;
  bool _accountOperationRunning = false;

  AuthService get _authService => widget.authService ?? AuthService.shared;

  Future<void> _logout() async {
    if (_accountOperationRunning) return;
    setState(() => _accountOperationRunning = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Sair da conta'),
          content: const Text(
            'Você será desconectado da sua conta. Deseja continuar?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Sair'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      try {
        await _authService.logout();
      } catch (error) {
        if (!mounted) return;
        _showMessage('Não foi possível concluir o logout: $error');
        return;
      }
      if (!mounted) return;
      final navigator = Navigator.of(context);
      navigator.pushNamedAndRemoveUntil(
        LoginScreen.routeName,
        (route) => false,
      );
    } finally {
      if (mounted) setState(() => _accountOperationRunning = false);
    }
  }

  Future<void> _editAccount() async {
    if (_accountOperationRunning) return;
    final user = _authService.currentUser;
    if (user == null) return;
    setState(() => _accountOperationRunning = true);
    try {
      final updatedUser = await showDialog<Usuario>(
        context: context,
        builder: (_) =>
            _EditAccountDialog(authService: _authService, user: user),
      );
      if (updatedUser != null && mounted) {
        setState(() {});
        _showMessage('Dados da conta atualizados.');
      }
    } finally {
      if (mounted) setState(() => _accountOperationRunning = false);
    }
  }

  Future<void> _changePassword() async {
    if (_accountOperationRunning || _authService.currentUser == null) return;
    setState(() => _accountOperationRunning = true);
    try {
      final changed = await showDialog<bool>(
        context: context,
        builder: (_) => _ChangePasswordDialog(authService: _authService),
      );
      if (changed == true && mounted) {
        _showMessage('Senha atualizada com sucesso.');
      }
    } finally {
      if (mounted) setState(() => _accountOperationRunning = false);
    }
  }

  Future<void> _deleteAccount() async {
    if (_accountOperationRunning || _authService.currentUser == null) return;
    setState(() => _accountOperationRunning = true);
    try {
      final deleted = await showDialog<bool>(
        context: context,
        builder: (_) => _DeleteAccountDialog(authService: _authService),
      );
      if (deleted == true && mounted) {
        Navigator.of(context)
            .pushNamedAndRemoveUntil(LoginScreen.routeName, (route) => false);
        _showMessage('Sua conta foi excluída permanentemente.');
      }
    } finally {
      if (mounted) setState(() => _accountOperationRunning = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _saveSetting(Future<void> Function() save) async {
    try {
      await save();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Falha ao salvar configuração: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsScope.of(context);
    final palette = MixGoPalette.of(context);
    final subscriptionService = SubscriptionScope.maybeOf(context);
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 48,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.chevron_left_rounded, size: 18),
                      color: palette.text,
                      tooltip: 'Voltar',
                    ),
                    const Text(
                      'Configurações',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                children: [
                  _SectionLabel('APARÊNCIA', palette.green),
                  _ThemePreference(
                    value: settings.themePreference,
                    onChanged: (value) =>
                        _saveSetting(() => settings.setThemePreference(value)),
                  ),
                  const SizedBox(height: 8),
                  TextSizePreference(
                    value: settings.textSizePreference,
                    onChanged: (value) => _saveSetting(
                      () => settings.setTextSizePreference(value),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _SectionLabel('ÁUDIO & LATÊNCIA', palette.cyan),
                  const _Option('Latência de Áudio', 'Preview local'),
                  _SwitchOption(
                    'Exibir forma de onda',
                    settings.showWaveform,
                    (value) =>
                        _saveSetting(() => settings.setShowWaveform(value)),
                  ),
                  _SwitchOption(
                    'Modo Alta Fidelidade',
                    _highFidelity,
                    (value) => setState(() => _highFidelity = value),
                  ),
                  const SizedBox(height: 12),
                  _SectionLabel('AI & DJ COPILOT PREFERÊNCIAS', palette.purple),
                  const _Option('Agressividade da IA', 'Preview local'),
                  _SwitchOption(
                    'Auto-Sync BPM (Demo)',
                    _copilotSync,
                    (value) => setState(() => _copilotSync = value),
                  ),
                  _SwitchOption(
                    'Recomendações musicais',
                    settings.showRecommendations,
                    (value) => _saveSetting(
                      () => settings.setShowRecommendations(value),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _SectionLabel('MINHA CONTA', palette.mutedText),
                  _AccountOverview(
                    user: _authService.currentUser,
                    enabled: !_accountOperationRunning,
                    onLogin: () =>
                        Navigator.pushNamed(context, LoginScreen.routeName),
                    onEdit: _editAccount,
                  ),
                  if (subscriptionService != null) ...[
                  const SizedBox(height: 12),
                  _SectionLabel('PLANO E ASSINATURA', palette.green),
                  SubscriptionOverviewCard(service: subscriptionService),
                  ],
                  if (_authService.currentUser != null) ...[
                    const SizedBox(height: 10),
                    _SectionLabel('SEGURANÇA', palette.cyan),
                    _AccountAction(
                      title: 'Alterar senha',
                      subtitle: 'Confirme sua senha atual',
                      icon: Icons.lock_outline_rounded,
                      enabled: !_accountOperationRunning,
                      onTap: _changePassword,
                    ),
                    const SizedBox(height: 8),
                    _SectionLabel('SESSÃO E CONTA', palette.purple),
                    _AccountAction(
                      title: 'Sair da conta',
                      subtitle: 'Desconectar deste dispositivo',
                      icon: Icons.logout_rounded,
                      enabled: !_accountOperationRunning,
                      onTap: _logout,
                    ),
                    _AccountAction(
                      title: 'Excluir minha conta',
                      subtitle: 'Remover permanentemente seus dados',
                      icon: Icons.delete_outline_rounded,
                      destructive: true,
                      enabled: !_accountOperationRunning,
                      onTap: _deleteAccount,
                    ),
                  ],
                  const SizedBox(height: 8),
                  _Option(
                    'Sobre Nós',
                    'Informações do projeto',
                    onTap: () {
                      Navigator.pushNamed(context, AboutScreen.routeName);
                    },
                  ),
                  const AdBanner(),
                ],
              ),
            ),
            MixGoBottomNav(
              selected: MixGoNavItem.controller,
              onController: () => Navigator.pushReplacementNamed(
                context,
                ControllerFullScreen.routeName,
              ),
              onLibrary: () =>
                  Navigator.pushReplacementNamed(context, '/library-full'),
              onAssistant: () => Navigator.pushReplacementNamed(
                context,
                AssistantScreen.routeName,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 3, bottom: 5),
    child: Text(
      label,
      style: TextStyle(
        color: color,
        fontSize: 5,
        fontWeight: FontWeight.w900,
        letterSpacing: 0.7,
      ),
    ),
  );
}

class _Option extends StatelessWidget {
  const _Option(this.title, this.value, {this.onTap});

  final String title;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(6),
    child: Container(
      height: 32,
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: MixGoPalette.of(context).surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: MixGoPalette.of(context).border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: MixGoPalette.of(context).text,
                fontSize: 7,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: MixGoPalette.of(context).mutedText,
              fontSize: 6,
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            Icons.chevron_right_rounded,
            color: MixGoPalette.of(context).mutedText,
            size: 13,
          ),
        ],
      ),
    ),
  );
}

class _SwitchOption extends StatelessWidget {
  const _SwitchOption(this.title, this.value, this.onChanged);

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    height: 32,
    margin: const EdgeInsets.only(bottom: 4),
    padding: const EdgeInsets.symmetric(horizontal: 9),
    decoration: BoxDecoration(
      color: MixGoPalette.of(context).surface,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: MixGoPalette.of(context).border),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: MixGoPalette.of(context).text,
              fontSize: 7,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: MixGoPalette.of(context).accentForeground,
          activeTrackColor: MixGoPalette.of(context).green
              .withValues(alpha: 0.35),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ],
    ),
  );
}

class _ThemePreference extends StatelessWidget {
  const _ThemePreference({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Container(
      height: 36,
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Tema',
              style: TextStyle(
                color: palette.text,
                fontSize: 7,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              dropdownColor: palette.surface,
              style: TextStyle(color: palette.text, fontSize: 7),
              items: const [
                DropdownMenuItem(value: 'system', child: Text('Sistema')),
                DropdownMenuItem(value: 'light', child: Text('Claro')),
                DropdownMenuItem(value: 'dark', child: Text('Escuro')),
              ],
              onChanged: (value) {
                if (value != null) onChanged(value);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountOverview extends StatelessWidget {
  const _AccountOverview({
    required this.user,
    required this.enabled,
    required this.onLogin,
    required this.onEdit,
  });

  final Usuario? user;
  final bool enabled;
  final VoidCallback onLogin;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            user?.nome ?? 'Nenhuma conta conectada',
            style: TextStyle(
              color: palette.text,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            user?.email ?? 'Entre para gerenciar seus dados de conta.',
            style: TextStyle(color: palette.mutedText, fontSize: 7),
          ),
          const SizedBox(height: 7),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(
              onPressed: enabled ? (user == null ? onLogin : onEdit) : null,
              child: Text(user == null ? 'Entrar' : 'Editar dados da conta'),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountAction extends StatelessWidget {
  const _AccountAction({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.enabled,
    required this.onTap,
    this.destructive = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool enabled;
  final bool destructive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    final foreground = destructive
        ? Theme.of(context).colorScheme.error
        : palette.text;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(7),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              Icon(icon, size: 15, color: foreground),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 7,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(color: palette.mutedText, fontSize: 6),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 14, color: foreground),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditAccountDialog extends StatefulWidget {
  const _EditAccountDialog({required this.authService, required this.user});

  final AuthService authService;
  final Usuario user;

  @override
  State<_EditAccountDialog> createState() => _EditAccountDialogState();
}

class _EditAccountDialogState extends State<_EditAccountDialog> {
  late final _nameController = TextEditingController(text: widget.user.nome);
  late final _emailController = TextEditingController(text: widget.user.email);
  final _currentPasswordController = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _currentPasswordController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await widget.authService.updateAccount(
        name: _nameController.text,
        email: _emailController.text,
        currentPassword: _currentPasswordController.text,
      );
      if (mounted) Navigator.pop(context, updated);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _accountErrorMessage(
          error,
          fallback: 'Não foi possível atualizar os dados da conta.',
        );
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Editar dados da conta'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome'),
          ),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          TextField(
            controller: _currentPasswordController,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Senha atual'),
          ),
          if (_error != null) _DialogError(_error!),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: _busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Salvar alterações'),
      ),
    ],
  );
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog({required this.authService});

  final AuthService authService;

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmationController = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_currentPasswordController.text.isEmpty ||
        _newPasswordController.text.isEmpty ||
        _confirmationController.text.isEmpty) {
      setState(() => _error = 'Preencha todos os campos.');
      return;
    }
    if (_newPasswordController.text != _confirmationController.text) {
      setState(() => _error = 'A confirmação não corresponde à nova senha.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.authService.changePassword(
        currentPassword: _currentPasswordController.text,
        newPassword: _newPasswordController.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _accountErrorMessage(
          error,
          fallback: 'Não foi possível atualizar a senha.',
        );
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Alterar senha'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _currentPasswordController,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Senha atual'),
          ),
          TextField(
            controller: _newPasswordController,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Nova senha'),
          ),
          TextField(
            controller: _confirmationController,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Confirmar nova senha',
            ),
          ),
          if (_error != null) _DialogError(_error!),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: _busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Salvar nova senha'),
      ),
    ],
  );
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.authService});

  final AuthService authService;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _passwordController = TextEditingController();
  bool _acknowledged = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_busy || !_acknowledged || _passwordController.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.authService.deleteAccount(
        currentPassword: _passwordController.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _accountErrorMessage(
          error,
          fallback: 'Não foi possível excluir a conta.',
        );
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Excluir minha conta'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'A exclusão é permanente. Os dados da sua conta serão removidos '
            'do banco e não poderão ser recuperados.',
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _acknowledged,
            onChanged: _busy
                ? null
                : (value) => setState(() => _acknowledged = value ?? false),
            title: const Text(
              'Estou ciente de que esta ação é irreversível e que não poderei '
              'recuperar minha conta.',
            ),
            controlAffinity: ListTileControlAffinity.leading,
          ),
          TextField(
            controller: _passwordController,
            obscureText: true,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Senha atual'),
          ),
          if (_error != null) _DialogError(_error!),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context, false),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _busy || !_acknowledged || _passwordController.text.isEmpty
            ? null
            : _delete,
        child: _busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Excluir permanentemente'),
      ),
    ],
  );
}

class _DialogError extends StatelessWidget {
  const _DialogError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );
}

String _accountErrorMessage(Object error, {required String fallback}) {
  if (error is InvalidUserPasswordException) {
    return 'A senha atual está incorreta.';
  }
  if (error is DuplicateUserEmailException) {
    return 'Este email já está em uso por outra conta.';
  }
  if (error is UserValidationException) return error.message;
  if (error is UserNotFoundException || error is StateError) {
    return 'A sessão expirou. Entre novamente para continuar.';
  }
  return fallback;
}
