import 'package:flutter/material.dart';
import 'login_screen.dart';

import '../services/app_settings.dart';
import '../theme/mixgo_theme.dart';
import '../widgets/mixgo_bottom_nav.dart';
import '../widgets/monetization_widgets.dart';
import '../widgets/text_size_preference.dart';
import 'controller_beta_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  static const routeName = '/settings';

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _bluetoothDiscovery = true;
  bool _highFidelity = true;
  bool _copilotSync = false;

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
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Column(
          children: [
            _SettingsHeader(onBack: () => Navigator.pop(context)),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SettingsSectionLabel(
                      label: 'APARÊNCIA',
                      color: palette.green,
                    ),
                    _ThemePreference(
                      value: settings.themePreference,
                      onChanged: (value) => _saveSetting(
                        () => settings.setThemePreference(value),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextSizePreference(
                      value: settings.textSizePreference,
                      onChanged: (value) => _saveSetting(
                        () => settings.setTextSizePreference(value),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SettingsSectionLabel(
                      label: 'MIDI & HARDWARE',
                      color: palette.green,
                    ),
                    const _SettingsOption(
                      title: 'Controladora MIDI',
                      value: 'Demo (sem hardware)',
                    ),
                    const _SettingsOption(
                      title: 'Mapeamento de Botões',
                      value: 'Padrão MixGo',
                    ),
                    _SettingsSwitch(
                      title: 'Auto-detectar via Bluetooth',
                      value: _bluetoothDiscovery,
                      onChanged: (value) =>
                          setState(() => _bluetoothDiscovery = value),
                    ),
                    const SizedBox(height: 12),
                    _SettingsSectionLabel(
                      label: 'ÁUDIO & LATÊNCIA',
                      color: palette.cyan,
                    ),
                    const _SettingsOption(
                      title: 'Latência de Áudio',
                      value: 'Preview local',
                    ),
                    const _SettingsOption(
                      title: 'Formato de Saída',
                      value: 'Mock stereo',
                    ),
                    _SettingsSwitch(
                      title: 'Exibir forma de onda',
                      value: settings.showWaveform,
                      onChanged: (value) =>
                          _saveSetting(() => settings.setShowWaveform(value)),
                    ),
                    _SettingsSwitch(
                      title: 'Modo Alta Fidelidade',
                      value: _highFidelity,
                      onChanged: (value) =>
                          setState(() => _highFidelity = value),
                    ),
                    const SizedBox(height: 12),
                    _SettingsSectionLabel(
                      label: 'AI & DJ COPILOT PREFERÊNCIAS',
                      color: palette.purple,
                    ),
                    const _SettingsOption(
                      title: 'Agressividade da IA',
                      value: 'Preview local',
                    ),
                    _SettingsSwitch(
                      title: 'Auto-Sync BPM (Demo)',
                      value: _copilotSync,
                      onChanged: (value) =>
                          setState(() => _copilotSync = value),
                    ),
                    const SizedBox(height: 12),
                    _SettingsSectionLabel(
                      label: 'CONTA & DADOS',
                      color: palette.mutedText,
                    ),
                    const _SettingsOption(
                      title: 'Status da Sessão',
                      value: 'Visitante (Demo)',
                    ),
                    _SettingsOption(
                      title: 'Perfil',
                      value: 'Entrar',
                      onTap: (){
                        Navigator.pushNamed(context, LoginScreen.routeName,);
                      },
                    ),
                    _SettingsOption(
                      title: 'Sobre Nós',
                      value: 'Informações do projeto',
                      onTap: () {
                        Navigator.pushNamed(context, '/about');
                      },
                    ),
                    const AdBanner(),
                  ],
                ),
              ),
            ),
            MixGoBottomNav(
              selected: MixGoNavItem.controller,
              onController: () => Navigator.pushReplacementNamed(
                context,
                ControllerBetaScreen.routeName,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsHeader extends StatelessWidget {
  const _SettingsHeader({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            IconButton(
              onPressed: onBack,
              icon: const Icon(Icons.chevron_left_rounded, size: 18),
              color: palette.text,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 27, height: 27),
              style: IconButton.styleFrom(
                backgroundColor: palette.surfaceAlt,
                shape: const CircleBorder(),
              ),
              tooltip: 'Voltar',
            ),
            const SizedBox(width: 7),
            const Text(
              'Configurações',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsSectionLabel extends StatelessWidget {
  const _SettingsSectionLabel({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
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
}

class _SettingsOption extends StatelessWidget {
  const _SettingsOption({required this.title, required this.value, this.onTap});

  final String title;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        height: 32,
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
                title,
                style: TextStyle(
                  color: palette.text,
                  fontSize: 7,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              value,
              style: TextStyle(color: palette.mutedText, fontSize: 6),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              color: palette.mutedText,
              size: 13,
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsSwitch extends StatelessWidget {
  const _SettingsSwitch({
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Container(
      height: 32,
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
              title,
              style: TextStyle(
                color: palette.text,
                fontSize: 7,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: palette.accentForeground,
            activeTrackColor: palette.green.withValues(alpha: 0.35),
            inactiveThumbColor: palette.mutedText,
            inactiveTrackColor: palette.control,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ),
    );
  }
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
