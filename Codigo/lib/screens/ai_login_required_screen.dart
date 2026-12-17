import 'package:flutter/material.dart';

import '../theme/mixgo_theme.dart';
import '../widgets/mixgo_bottom_nav.dart';
import 'controller_beta_screen.dart';
import 'library_screen.dart';
import 'login_screen.dart';

class AiLoginRequiredScreen extends StatelessWidget {
  const AiLoginRequiredScreen({super.key});

  static const routeName = '/ai-login-required';

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 34, 18, 16),
                child: Column(
                  children: [
                    const _AssistantLock(),
                    const SizedBox(height: 16),
                    Text(
                      '🔒 Assistente MixGo',
                      style: TextStyle(
                        color: palette.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Para utilizar o Assistente de IA, você precisa estar\nconectado à sua conta.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: palette.secondaryText,
                        fontSize: 7,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const _CopilotFeatureCard(),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 32,
                      child: ElevatedButton(
                        onPressed: () =>
                            Navigator.pushNamed(context, LoginScreen.routeName),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: palette.purple,
                          foregroundColor: Colors.white,
                          elevation: 8,
                          shadowColor: palette.purple.withValues(alpha: 0.65),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(7),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        child: const Text('ENTRAR'),
                      ),
                    ),
                    const SizedBox(height: 7),
                    SizedBox(
                      width: double.infinity,
                      height: 32,
                      child: OutlinedButton(
                        onPressed: () =>
                            Navigator.pushNamed(context, LoginScreen.routeName),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.green,
                          side: BorderSide(color: palette.border),
                          backgroundColor: palette.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(7),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text('Criar conta'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(
                        foregroundColor: palette.mutedText,
                        textStyle: const TextStyle(fontSize: 7),
                        minimumSize: const Size(60, 24),
                        padding: EdgeInsets.zero,
                      ),
                      child: const Text('Voltar'),
                    ),
                  ],
                ),
              ),
            ),
            MixGoBottomNav(
              selected: MixGoNavItem.assistant,
              selectedColor: palette.purple,
              onController: () => Navigator.pushReplacementNamed(
                context,
                ControllerBetaScreen.routeName,
              ),
              onLibrary: () => Navigator.pushReplacementNamed(
                context,
                LibraryScreen.routeName,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AssistantLock extends StatelessWidget {
  const _AssistantLock();

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Container(
      width: 53,
      height: 53,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: palette.surfaceAlt,
        border: Border.all(color: palette.purple, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: palette.purple.withValues(alpha: 0.45),
            blurRadius: 16,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Icon(Icons.lock_outline_rounded, color: palette.purple, size: 24),
    );
  }
}

class _CopilotFeatureCard extends StatelessWidget {
  const _CopilotFeatureCard();

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'RECURSOS DO COPILOT AI',
            style: TextStyle(
              color: palette.mutedText,
              fontSize: 5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
          SizedBox(height: 9),
          _FeatureRow(
            icon: Icons.bolt_rounded,
            iconColor: palette.green,
            title: 'Transições Harmônicas Inteligentes',
            description: 'Análise de BPM e tonalidade em tempo real\npara mixagens perfeitas.',
          ),
          SizedBox(height: 10),
          _FeatureRow(
            icon: Icons.auto_awesome_rounded,
            iconColor: palette.purple,
            title: 'Curadoria da Pista Dinâmica',
            description: 'Sugestões baseadas no clima atual do seu\nset.',
          ),
        ],
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: iconColor, size: 15),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: palette.text,
                  fontSize: 7,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: TextStyle(
                  color: palette.secondaryText,
                  fontSize: 6,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
