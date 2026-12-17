import 'package:flutter/material.dart';

import '../theme/mixgo_theme.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});
  static const routeName = '/about';

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        foregroundColor: palette.text,
        //title: const Text('Sobre Nós'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            //Logo MixGo
            const MixGoLogo(),
            const SizedBox(height: 40),

            //Descrição
            Text(
              'O MixGo é uma mesa de DJ digital desenvolvida para levar a experiência da mixagem para uma plataforma moderna e intuitiva. O projeto reúne controladoras, biblioteca de músicas e recursos de assistência em uma única interface, permitindo explorar o universo dos DJs de forma simples e interativa. O MixGo busca unir tecnologia, música e usabilidade em uma experiência digital completa.',
              textAlign: TextAlign.justify,
              style: TextStyle(
                color: palette.secondaryText,
                fontSize: 16,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 40),

            //Divisor
            Divider(color: palette.border),
            const SizedBox(height: 24),

            //Integrantes
            Text(
              'Integrantes',
              style: TextStyle(
                color: palette.text,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Coluna da esquerda
                Expanded(
                  child: Column(
                    children: [
                      _IntegranteCard(nome: 'Daniel Alves'),
                      const SizedBox(height: 8),
                      _IntegranteCard(nome: 'Gabriel Pereira'),
                      const SizedBox(height: 8),
                      _IntegranteCard(nome: 'Guilherme Henrique'),
                    ],
                  ),
                ),
                const SizedBox(width: 12), // Espaço entre as colunas
                // Coluna da direita
                Expanded(
                  child: Column(
                    children: [
                      _IntegranteCard(nome: 'Gustavo Sales'),
                      const SizedBox(height: 8),
                      _IntegranteCard(nome: 'Joshua Victor'),
                      const SizedBox(height: 8),
                      _IntegranteCard(nome: 'Larissa Varella'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

//Widget da Logo MixGo
class MixGoLogo extends StatelessWidget {
  const MixGoLogo({super.key});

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
              fontSize: 70,
              fontWeight: FontWeight.w900,
              height: 0.82,
              letterSpacing: -10,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'MixGo',
          style: TextStyle(
            color: palette.text,
            fontSize: 34,
            fontWeight: FontWeight.w800,
            height: 0.8,
            letterSpacing: -1.5,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'THE NEXT GENERATION OF DJING',
          style: TextStyle(
            color: palette.mutedText,
            fontSize: 10,
            letterSpacing: 1.5,
          ),
        ),
      ],
    );
  }
}

class _IntegranteCard extends StatelessWidget {
  const _IntegranteCard({
    required this.nome,
  });

  final String nome;
  String? get cargo => null;
  String? get link => null;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Nome
          Text(
            nome,
            style: TextStyle(
              color: palette.text,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),

          // Cargo (se existir)
          if (cargo != null) ...[
            const SizedBox(height: 4),
            Text(
              cargo!,
              style: TextStyle(color: palette.mutedText, fontSize: 11),
            ),
          ],

          // Link (se existir)
          if (link != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.link, color: palette.cyan, size: 12),
                const SizedBox(width: 4),
                Text(
                  link!,
                  style: TextStyle(color: palette.cyan, fontSize: 10),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
