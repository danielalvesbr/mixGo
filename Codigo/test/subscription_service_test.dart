import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'package:mixgo/services/subscription_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  tearDown(() {
    SharedPreferencesAsyncPlatform.instance = null;
  });

  test('demo Premium persists per authenticated user only', () async {
    final service = SubscriptionService();
    await service.bindUser(101);
    expect(service.currentPlan, SubscriptionPlan.free);
    expect(service.shouldShowAds, isTrue);

    await service.activatePremiumDemo();
    expect(service.currentPlan, SubscriptionPlan.premium);
    expect(service.shouldShowAds, isFalse);
    service.dispose();

    final restored = SubscriptionService();
    await restored.bindUser(101);
    expect(restored.currentPlan, SubscriptionPlan.premium);
    expect(restored.shouldShowAds, isFalse);

    await restored.bindUser(202);
    expect(restored.currentPlan, SubscriptionPlan.free);
    expect(restored.shouldShowAds, isTrue);

    await restored.bindUser(null);
    expect(restored.currentPlan, SubscriptionPlan.free);
    expect(restored.shouldShowAds, isFalse);
    restored.dispose();
  });

  test('Premium activation requires an authenticated user', () async {
    final service = SubscriptionService();

    await expectLater(
      service.activatePremiumDemo(),
      throwsA(isA<StateError>()),
    );
    service.dispose();
  });
}
