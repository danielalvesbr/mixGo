import 'package:flutter/material.dart';

import '../theme/mixgo_theme.dart';
import 'controller_beta_screen.dart';
import 'login_screen.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  static const routeName = '/';

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final gap = constraints.maxHeight < 420 ? 8.0 : 22.0;
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 402),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(height: gap),
                          const _MixGoLogo(),
                          SizedBox(height: gap),
                          Text(
                            'AI DJ PILOT',
                            style: TextStyle(
                              color: palette.secondaryText,
                              fontSize: 8,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 2.2,
                            ),
                          ),
                          SizedBox(height: gap),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 13,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: palette.border),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  '“A IA recomenda”',
                                  style: TextStyle(
                                    color: palette.text,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  '“O DJ controla.”',
                                  style: TextStyle(
                                    color: palette.green,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: gap),
                          SizedBox(
                            width: double.infinity,
                            height: 34,
                            child: ElevatedButton(
                              onPressed: () => Navigator.pushNamed(
                                context,
                                ControllerBetaScreen.routeName,
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: palette.green,
                                foregroundColor: palette.accentForeground,
                                elevation: 7,
                                shadowColor: palette.green.withValues(
                                  alpha: 0.65,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              child: const Text('ENTRAR NO DECK'),
                            ),
                          ),
                          const SizedBox(height: 7),
                          SizedBox(
                            width: double.infinity,
                            height: 34,
                            child: ElevatedButton(
                              onPressed: () => Navigator.pushNamed(
                                context,
                                LoginScreen.routeName,
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: palette.surface,
                                foregroundColor: palette.text,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  side: BorderSide(color: palette.border),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              child: const Text('Fazer Login / Criar Conta'),
                            ),
                          ),
                          SizedBox(height: gap),
                          Text(
                            'Modo Demo não requer cadastro. Controles locais disponíveis.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: palette.faintText,
                              fontSize: 6,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            width: 100,
                            height: 3,
                            decoration: BoxDecoration(
                              color: palette.text,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _MixGoLogo extends StatelessWidget {
  const _MixGoLogo();

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            colors: [Color(0xFF00C9FF), Color(0xFF9D36FF), Color(0xFFFF2ABF)],
          ).createShader(bounds),
          child: const Text(
            'M G',
            style: TextStyle(
              color: Colors.white,
              fontSize: 47,
              fontWeight: FontWeight.w900,
              height: 0.82,
              letterSpacing: -7,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'MixGo',
          style: TextStyle(
            color: palette.text,
            fontSize: 24,
            fontWeight: FontWeight.w800,
            height: 0.8,
            letterSpacing: -1.2,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          'THE NEXT GENERATION OF DJING',
          style: TextStyle(
            color: palette.mutedText,
            fontSize: 4,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }
}
