import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'package:mixgo/main.dart';
import 'package:mixgo/services/app_settings.dart';
import 'package:mixgo/services/subscription_service.dart';

import 'test_support/authenticated_test_auth_service.dart';
import 'test_support/memory_subscription_store.dart';
import 'test_support/sqlite_test_database.dart';

SubscriptionService _testSubscriptionService() =>
    SubscriptionService(store: MemorySubscriptionStore());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final database = SqliteTestDatabase();

  setUpAll(SqliteTestDatabase.initialize);

  setUp(() async {
    await database.setUp();
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  tearDown(() async {
    SharedPreferencesAsyncPlatform.instance = null;
    await database.tearDown();
  });

  test('text size defaults to small when missing or invalid', () async {
    final defaults = await AppSettings.load();
    expect(defaults.textSizePreference, 'small');
    expect(defaults.textSizeScale, 1.0);

    final preferences = SharedPreferencesAsync();
    await preferences.setString('textSize', 'unknown');

    final invalid = await AppSettings.load();
    expect(invalid.textSizePreference, 'small');
    expect(invalid.textSizeScale, 1.0);
  });

  test('text size options map to the expected factors and persist', () async {
    final settings = await AppSettings.load();
    await settings.setTextSizePreference('medium');
    const expected = <String, double>{
      'small': 1.0,
      'medium': 1.3,
      'large': 1.6,
    };

    for (final entry in expected.entries) {
      await settings.setTextSizePreference(entry.key);
      expect(settings.textSizePreference, entry.key);
      expect(settings.textSizeScale, entry.value);
      expect(await SharedPreferencesAsync().getString('textSize'), entry.key);
      final restored = await AppSettings.load();
      expect(restored.textSizePreference, entry.key);
    }

    await expectLater(
      settings.setTextSizePreference('invalid'),
      throwsArgumentError,
    );
  });

  test('legacy text size preferences migrate without losing intent', () async {
    final preferences = SharedPreferencesAsync();
    final cases = <String, String>{
      'standard': 'small',
      'large': 'medium',
      'small': 'small',
    };

    for (final entry in cases.entries) {
      await preferences.remove('textSizeVersion');
      await preferences.setString('textSize', entry.key);
      final settings = await AppSettings.load();
      expect(settings.textSizePreference, entry.value);
      expect(await preferences.getString('textSize'), entry.value);
      expect(await preferences.getInt('textSizeVersion'), 2);
    }
  });

  test('text size changes notify listeners immediately', () async {
    final settings = await AppSettings.load();
    var notifications = 0;
    settings.addListener(() => notifications++);

    final save = settings.setTextSizePreference('medium');
    expect(settings.textSizePreference, 'medium');
    expect(settings.textSizeScale, 1.3);
    expect(notifications, 1);
    await save;
  });

  testWidgets('root scaler combines system scaling and text preference', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final settings = await AppSettings.load();
    await tester.pumpWidget(MyApp(settings: settings));

    TextScaler appTextScaler() => tester
        .widget<MediaQuery>(find.byKey(const ValueKey('mixgo-text-scaling')))
        .data
        .textScaler;

    expect(appTextScaler().scale(10), 15);

    await settings.setTextSizePreference('large');
    await tester.pump();
    expect(appTextScaler().scale(10), 24);

    await settings.setTextSizePreference('medium');
    await tester.pump();
    expect(appTextScaler().scale(10), 19.5);
  });

  testWidgets('text size selector updates shared settings in the Beta flow', (
    tester,
  ) async {
    final settings = await AppSettings.load();
    await tester.pumpWidget(MyApp(settings: settings));

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed('/settings');
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNWidgets(3));
    ChoiceChip chipFor(String label) => tester.widget<ChoiceChip>(
      find.ancestor(of: find.text(label), matching: find.byType(ChoiceChip)),
    );
    expect(chipFor('Pequeno').selected, isTrue);
    await tester.tap(find.text('Grande'));
    await tester.pumpAndSettle();

    expect(settings.textSizePreference, 'large');
    expect(settings.textSizeScale, 1.6);
    expect(chipFor('Grande').selected, isTrue);
  });

  testWidgets('text size selector updates shared settings in the Full flow', (
    tester,
  ) async {
    final settings = await AppSettings.load();
    final authService = await createAuthenticatedTestAuthService();
    await tester.pumpWidget(
      MyApp(
        settings: settings,
        authService: authService,
        subscriptionService: _testSubscriptionService(),
      ),
    );

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed('/settings-full');
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNWidgets(3));
    ChoiceChip chipFor(String label) => tester.widget<ChoiceChip>(
      find.ancestor(of: find.text(label), matching: find.byType(ChoiceChip)),
    );
    expect(chipFor('Pequeno').selected, isTrue);
    await tester.tap(find.text('Médio'));
    await tester.pumpAndSettle();

    expect(settings.textSizePreference, 'medium');
    expect(settings.textSizeScale, 1.3);
    expect(chipFor('Médio').selected, isTrue);
  });

  testWidgets('large text lays out in primary screens with system scaling', (
    tester,
  ) async {
    final renderingErrors = <FlutterErrorDetails>[];
    final previousErrorHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      renderingErrors.add(details);
      previousErrorHandler?.call(details);
    };
    addTearDown(() => FlutterError.onError = previousErrorHandler);

    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final settings = await AppSettings.load();
    await settings.setTextSizePreference('large');
    final authService = await createAuthenticatedTestAuthService();
    await tester.pumpWidget(
      MyApp(
        settings: settings,
        authService: authService,
        subscriptionService: _testSubscriptionService(),
      ),
    );

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    const routes = <String>[
      '/settings',
      '/settings-full',
      '/plans',
      '/controller-beta',
      '/controller-full',
      '/library',
      '/library-full',
      '/assistant',
      '/ai-login-required',
      '/login',
      '/signup',
      '/about',
    ];

    for (final route in routes) {
      navigator.pushNamed(route);
      await tester.pump(const Duration(milliseconds: 400));
      FlutterError.onError = previousErrorHandler;
      final frameworkException = tester.takeException();
      expect(
        renderingErrors,
        isEmpty,
        reason:
            'Layout error on $route: ${renderingErrors.map((details) => details.toString()).join('\n')}',
      );
      expect(frameworkException, isNull, reason: 'Framework error on $route');
      navigator.pop();
      await tester.pumpAndSettle();
      renderingErrors.clear();
      FlutterError.onError = (details) {
        renderingErrors.add(details);
        previousErrorHandler?.call(details);
      };
    }
  });
}
