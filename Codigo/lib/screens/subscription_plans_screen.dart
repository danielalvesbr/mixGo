import 'package:flutter/material.dart';

import '../services/subscription_service.dart';
import '../theme/mixgo_theme.dart';

class SubscriptionPlansScreen extends StatefulWidget {
  const SubscriptionPlansScreen({super.key});

  static const routeName = subscriptionPlansRouteName;

  @override
  State<SubscriptionPlansScreen> createState() =>
      _SubscriptionPlansScreenState();
}

class _SubscriptionPlansScreenState extends State<SubscriptionPlansScreen> {
  bool _isConfirming = false;

  Future<void> _subscribe(SubscriptionService service) async {
    if (service.userId == null || service.isPremium || _isConfirming) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.workspace_premium_outlined),
        title: const Text('Ativar Premium demonstrativo?'),
        content: const Text(
          'Esta é uma simulação acadêmica. Nenhum pagamento será cobrado. '
          'O estado Premium ficará salvo localmente nesta conta e removerá '
          'os banners demonstrativos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Agora não'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar simulação'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isConfirming = true);
    try {
      await service.activatePremiumDemo();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Premium demonstrativo ativado. Os anúncios foram removidos.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível ativar o Premium: $error')),
      );
    } finally {
      if (mounted) setState(() => _isConfirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = SubscriptionScope.of(context);
    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final palette = MixGoPalette.of(context);
        final isPremium = service.isPremium;
        return Scaffold(
          backgroundColor: palette.background,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 820;
                final cards = <Widget>[
                  _PlanCard(
                    name: 'MIXGO FREE',
                    description: 'Tudo que você precisa para começar a mixar.',
                    icon: Icons.headphones_rounded,
                    color: palette.cyan,
                    features: const [
                      _PlanFeature(
                        'Acesso à controladora Full',
                        Icons.tune_rounded,
                      ),
                      _PlanFeature(
                        'Biblioteca musical',
                        Icons.library_music_outlined,
                      ),
                      _PlanFeature(
                        'Recomendações básicas',
                        Icons.equalizer_rounded,
                      ),
                      _PlanFeature(
                        'Assistente IA: recursos atuais, sem novo limite',
                        Icons.auto_awesome_outlined,
                      ),
                      _PlanFeature(
                        'Publicidade em áreas secundárias',
                        Icons.campaign_outlined,
                      ),
                    ],
                    price: 'Grátis',
                    priceDetail: 'Comece sem custo',
                    buttonLabel: isPremium ? 'Plano Free' : 'Plano atual',
                    buttonEnabled: false,
                    isCurrent: !isPremium,
                  ),
                  _PlanCard(
                    name: 'MIXGO PREMIUM',
                    description: 'Uma experiência completa, sem interrupções.',
                    icon: Icons.workspace_premium_rounded,
                    color: palette.green,
                    badge: 'MELHOR EXPERIÊNCIA',
                    features: const [
                      _PlanFeature(
                        'Todas as funcionalidades da versão Full',
                        Icons.done_all_rounded,
                      ),
                      _PlanFeature(
                        'Experiência sem anúncios',
                        Icons.block_rounded,
                      ),
                      _PlanFeature(
                        'IA avançada (proposta futura)',
                        Icons.auto_awesome_rounded,
                        isProposal: true,
                      ),
                      _PlanFeature(
                        'Recomendações personalizadas (proposta futura)',
                        Icons.recommend_rounded,
                        isProposal: true,
                      ),
                      _PlanFeature(
                        'Recursos exclusivos (proposta futura)',
                        Icons.stars_rounded,
                        isProposal: true,
                      ),
                    ],
                    price: 'R\$ 14,90',
                    priceDetail: 'por mês · valor ilustrativo',
                    buttonLabel: isPremium
                        ? 'Premium ativo'
                        : _isConfirming
                        ? 'Ativando...'
                        : 'Assinar Premium',
                    buttonEnabled:
                        !isPremium &&
                        !_isConfirming &&
                        !service.isLoading &&
                        service.loadError == null &&
                        service.userId != null,
                    isCurrent: isPremium,
                    onPressed: () => _subscribe(service),
                    isFeatured: true,
                  ),
                ];

                return Column(
                  children: [
                    _PlansHeader(
                      isPremium: isPremium,
                      onBack: () => Navigator.maybePop(context),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1050),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Escolha sua experiência',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: palette.text,
                                    fontSize: compact ? 24 : 30,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Comece gratuitamente e evolua para uma '
                                  'experiência sem anúncios.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: palette.secondaryText,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 24),
                                if (compact)
                                  Column(
                                    children: [
                                      cards[0],
                                      const SizedBox(height: 14),
                                      cards[1],
                                    ],
                                  )
                                else
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(child: cards[0]),
                                      const SizedBox(width: 16),
                                      Expanded(child: cards[1]),
                                    ],
                                  ),
                                if (service.isLoading) ...[
                                  const SizedBox(height: 16),
                                  const Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                ] else if (service.loadError != null) ...[
                                  const SizedBox(height: 16),
                                  _PlanLoadError(onRetry: service.retryLoad),
                                ],
                                const SizedBox(height: 16),
                                Text(
                                  'O preço e a contratação são ilustrativos; '
                                  'esta demonstração não realiza cobranças. '
                                  'Os benefícios avançados de IA e '
                                  'recomendações são propostas futuras. '
                                  'Nesta versão, o Premium demonstrativo '
                                  'remove os banners de publicidade.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: palette.mutedText,
                                    fontSize: 10,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _PlansHeader extends StatelessWidget {
  const _PlansHeader({required this.isPremium, required this.onBack});

  final bool isPremium;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return SizedBox(
      height: 52,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Row(
          children: [
            IconButton(
              onPressed: onBack,
              tooltip: 'Voltar',
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            const SizedBox(width: 6),
            Text(
              'MIXGO',
              style: TextStyle(
                color: palette.text,
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.4,
              ),
            ),
            const Spacer(),
            if (isPremium)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: palette.green.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'PREMIUM ATIVO',
                  style: TextStyle(
                    color: palette.green,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.name,
    required this.description,
    required this.icon,
    required this.color,
    required this.features,
    required this.price,
    required this.priceDetail,
    required this.buttonLabel,
    required this.buttonEnabled,
    required this.isCurrent,
    this.badge,
    this.onPressed,
    this.isFeatured = false,
  });

  final String name;
  final String description;
  final IconData icon;
  final Color color;
  final List<_PlanFeature> features;
  final String price;
  final String priceDetail;
  final String buttonLabel;
  final bool buttonEnabled;
  final bool isCurrent;
  final String? badge;
  final VoidCallback? onPressed;
  final bool isFeatured;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Container(
      key: ValueKey('plan-card-${name.toLowerCase()}'),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isFeatured ? color.withValues(alpha: 0.75) : palette.border,
          width: isFeatured ? 1.5 : 1,
        ),
        boxShadow: isFeatured
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.09),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 23),
              ),
              const Spacer(),
              if (badge != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    badge!,
                    style: TextStyle(
                      color: color,
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            name,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            description,
            style: TextStyle(
              color: palette.secondaryText,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                price,
                style: TextStyle(
                  color: palette.text,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                priceDetail,
                style: TextStyle(color: palette.mutedText, fontSize: 9),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Divider(color: palette.border, height: 1),
          const SizedBox(height: 16),
          for (var index = 0; index < features.length; index++) ...[
            _FeatureRow(feature: features[index], color: color),
            if (index != features.length - 1) const SizedBox(height: 12),
          ],
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: isFeatured
                ? FilledButton(
                    onPressed: buttonEnabled ? onPressed : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: color,
                      foregroundColor: palette.accentForeground,
                      disabledBackgroundColor: color.withValues(alpha: 0.25),
                      disabledForegroundColor: palette.text,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    child: Text(buttonLabel),
                  )
                : OutlinedButton(
                    onPressed: buttonEnabled ? onPressed : null,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: color,
                      side: BorderSide(color: color.withValues(alpha: 0.55)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: Text(buttonLabel),
                  ),
          ),
          if (isCurrent) ...[
            const SizedBox(height: 8),
            Center(
              child: Text(
                'SEU PLANO ATUAL',
                style: TextStyle(
                  color: palette.mutedText,
                  fontSize: 8,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlanFeature {
  const _PlanFeature(this.label, this.icon, {this.isProposal = false});

  final String label;
  final IconData icon;
  final bool isProposal;
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({required this.feature, required this.color});

  final _PlanFeature feature;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          feature.isProposal ? Icons.schedule_rounded : feature.icon,
          size: 15,
          color: feature.isProposal ? palette.mutedText : color,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            feature.label,
            style: TextStyle(
              color: feature.isProposal ? palette.mutedText : palette.text,
              fontSize: 10,
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }
}

class _PlanLoadError extends StatelessWidget {
  const _PlanLoadError({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Center(
      child: Column(
        children: [
          Text(
            'Não foi possível carregar o plano salvo.',
            style: TextStyle(color: palette.secondaryText, fontSize: 11),
          ),
          TextButton(onPressed: onRetry, child: const Text('Tentar novamente')),
        ],
      ),
    );
  }
}
