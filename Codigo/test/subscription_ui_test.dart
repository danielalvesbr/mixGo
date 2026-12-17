import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mixgo/screens/settings_full_screen.dart';
import 'package:mixgo/screens/subscription_plans_screen.dart';
import 'package:mixgo/services/app_settings.dart';
import 'package:mixgo/services/subscription_service.dart';
import 'package:mixgo/theme/mixgo_theme.dart';
import 'package:mixgo/widgets/monetization_widgets.dart';

import 'test_support/memory_subscription_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('plan screen confirms the no-payment Premium simulation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = SubscriptionService(store: MemorySubscriptionStore());
    await service.bindUser(41);
    addTearDown(service.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: mixGoTheme(Brightness.light),
        home: SubscriptionScope(
          service: service,
          child: const SubscriptionPlansScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Escolha sua experiência'), findsOneWidget);
    expect(find.text('MIXGO FREE'), findsOneWidget);
    expect(find.text('MIXGO PREMIUM'), findsOneWidget);
    expect(find.text('R\$ 14,90'), findsOneWidget);
    expect(find.textContaining('valor ilustrativo'), findsOneWidget);
    expect(find.text('IA avançada (proposta futura)'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('plan-card-mixgo free'))).width,
      lessThan(400),
    );

    await tester.ensureVisible(find.text('Assinar Premium'));
    await tester.tap(find.text('Assinar Premium'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Esta é uma simulação acadêmica.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Confirmar simulação'));
    await tester.pumpAndSettle();

    expect(service.currentPlan, SubscriptionPlan.premium);
    expect(find.text('Premium ativo'), findsOneWidget);
    expect(find.text('PREMIUM ATIVO'), findsOneWidget);
  });

  testWidgets(
    'ad banner is hidden after Premium and never overlays a controller',
    (tester) async {
      final service = SubscriptionService(store: MemorySubscriptionStore());
      await service.bindUser(52);
      addTearDown(service.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: mixGoTheme(Brightness.light),
          home: SubscriptionScope(
            service: service,
            child: const Scaffold(body: AdBanner()),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('mixgo-ad-banner')), findsOneWidget);

      await service.activatePremiumDemo();
      await tester.pump();
      expect(find.byKey(const ValueKey('mixgo-ad-banner')), findsNothing);
    },
  );

  testWidgets('plan screen presents side-by-side cards on wide layouts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = SubscriptionService(store: MemorySubscriptionStore());
    await service.bindUser(62);
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: mixGoTheme(Brightness.light),
        home: SubscriptionScope(
          service: service,
          child: const SubscriptionPlansScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byKey(const ValueKey('plan-card-mixgo free'))).width,
      greaterThan(400),
    );
    expect(find.text('MIXGO PREMIUM'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Full settings show the current plan and plans entry point', (
    tester,
  ) async {
    final settings = AppSettings.defaults();
    final service = SubscriptionService(store: MemorySubscriptionStore());
    await service.bindUser(73);
    addTearDown(settings.dispose);
    addTearDown(service.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: mixGoTheme(Brightness.light),
        routes: {
          subscriptionPlansRouteName: (_) =>
              const Scaffold(body: Text('Planos da conta')),
        },
        home: SubscriptionScope(
          service: service,
          child: AppSettingsScope(
            settings: settings,
            child: const SettingsFullScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('PLANO E ASSINATURA'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('PLANO E ASSINATURA'), findsOneWidget);
    expect(find.text('MIXGO FREE'), findsOneWidget);
    expect(find.text('Conhecer Premium'), findsOneWidget);

    await service.activatePremiumDemo();
    await tester.pump();
    expect(find.text('MIXGO PREMIUM'), findsOneWidget);
    expect(find.text('Sem publicidade neste dispositivo.'), findsOneWidget);

    await tester.ensureVisible(find.text('Ver planos'));
    await tester.tap(find.text('Ver planos'));
    await tester.pumpAndSettle();
    expect(find.text('Planos da conta'), findsOneWidget);
  });
}
