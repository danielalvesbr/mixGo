import 'package:flutter/material.dart';

import '../services/subscription_service.dart';
import '../theme/mixgo_theme.dart';

class AdBanner extends StatelessWidget {
  const AdBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final service = SubscriptionScope.maybeOf(context);
    if (service == null) return const SizedBox.shrink();

    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        if (!service.shouldShowAds) return const SizedBox.shrink();

        final palette = MixGoPalette.of(context);
        return Container(
          key: const ValueKey('mixgo-ad-banner'),
          width: double.infinity,
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.campaign_outlined, size: 12, color: palette.mutedText),
                  const SizedBox(width: 5),
                  Text(
                    'PUBLICIDADE',
                    style: TextStyle(
                      color: palette.mutedText,
                      fontSize: 7,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'DEMONSTRAÇÃO',
                    style: TextStyle(
                      color: palette.faintText,
                      fontSize: 6,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: palette.green.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      Icons.graphic_eq_rounded,
                      color: palette.green,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Seu próximo set começa aqui',
                          style: TextStyle(
                            color: palette.text,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Explore ideias para montar seu setup de áudio.',
                          style: TextStyle(
                            color: palette.secondaryText,
                            fontSize: 8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Campanha demonstrativa'),
                        content: const Text(
                          'Este espaço ilustra uma campanha de música e '
                          'equipamentos. Nenhum anunciante ou rede de anúncios '
                          'está conectado.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Fechar'),
                          ),
                        ],
                      ),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: palette.green,
                      textStyle: const TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w800,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 30),
                    ),
                    child: const Text('Conhecer'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class SubscriptionOverviewCard extends StatelessWidget {
  const SubscriptionOverviewCard({required this.service, super.key});

  final SubscriptionService service;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: service,
    builder: (context, _) {
      final palette = MixGoPalette.of(context);
      final premium = service.isPremium;
      final color = premium ? palette.green : palette.cyan;
      return Container(
        key: const ValueKey('subscription-overview'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: premium ? color : palette.border),
        ),
        child: Row(
          children: [
            Icon(
              premium
                  ? Icons.workspace_premium_rounded
                  : Icons.music_note_rounded,
              color: color,
              size: 21,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    service.isLoading
                        ? 'Carregando plano...'
                        : service.loadError != null
                        ? 'Não foi possível carregar o plano'
                        : 'MIXGO ${premium ? 'PREMIUM' : 'FREE'}',
                    style: TextStyle(
                      color: premium ? color : palette.text,
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    service.isLoading
                        ? 'Verificando sua assinatura demonstrativa'
                        : service.loadError != null
                        ? 'Tente carregar novamente.'
                        : premium
                        ? 'Sem publicidade neste dispositivo.'
                        : 'Controladora Full, biblioteca e IA atual. '
                              'Anúncios apenas em áreas secundárias.',
                    style: TextStyle(
                      color: palette.secondaryText,
                      fontSize: 7,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (service.loadError != null)
              TextButton(
                onPressed: service.isLoading ? null : service.retryLoad,
                child: const Text('Tentar'),
              )
            else
              FilledButton.tonal(
                key: const ValueKey('open-subscription-plans'),
                onPressed: service.isLoading
                    ? null
                    : () => Navigator.pushNamed(
                        context,
                        subscriptionPlansRouteName,
                      ),
                style: FilledButton.styleFrom(
                  foregroundColor: color,
                  textStyle: const TextStyle(
                    fontSize: 7,
                    fontWeight: FontWeight.w800,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                ),
                child: Text(premium ? 'Ver planos' : 'Conhecer Premium'),
              ),
          ],
        ),
      );
    },
  );
}
