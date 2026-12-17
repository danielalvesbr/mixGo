import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum SubscriptionPlan { free, premium }

const subscriptionPlansRouteName = '/plans';

abstract interface class SubscriptionStore {
  Future<SubscriptionPlan?> readPlan(int userId);

  Future<void> writePlan(int userId, SubscriptionPlan plan);
}

class SharedPreferencesSubscriptionStore implements SubscriptionStore {
  SharedPreferencesSubscriptionStore({SharedPreferencesAsync? preferences})
    : _preferencesOverride = preferences;

  static const _planKeyPrefix = 'mixgo_subscription_plan_user_';

  final SharedPreferencesAsync? _preferencesOverride;
  late final SharedPreferencesAsync _preferences =
      _preferencesOverride ?? SharedPreferencesAsync();

  @override
  Future<SubscriptionPlan?> readPlan(int userId) async {
    final value = await _preferences.getString(_keyFor(userId));
    return switch (value) {
      'premium' => SubscriptionPlan.premium,
      'free' => SubscriptionPlan.free,
      _ => null,
    };
  }

  @override
  Future<void> writePlan(int userId, SubscriptionPlan plan) =>
      _preferences.setString(_keyFor(userId), plan.name);

  String _keyFor(int userId) => '$_planKeyPrefix$userId';
}

class SubscriptionService extends ChangeNotifier {
  SubscriptionService({SubscriptionStore? store})
    : _store = store ?? SharedPreferencesSubscriptionStore();

  final SubscriptionStore _store;

  int? _userId;
  SubscriptionPlan _plan = SubscriptionPlan.free;
  bool _isLoading = false;
  Object? _loadError;
  int _generation = 0;
  Future<void>? _loadFuture;
  bool _disposed = false;

  int? get userId => _userId;
  SubscriptionPlan get currentPlan => _plan;
  bool get isPremium => _plan == SubscriptionPlan.premium;
  bool get isLoading => _isLoading;
  Object? get loadError => _loadError;

  bool get shouldShowAds =>
      _userId != null && !_isLoading && _loadError == null && !isPremium;

  Future<void> bindUser(int? userId) {
    if (_disposed) {
      throw StateError('O serviço de assinatura foi encerrado.');
    }
    if (userId == _userId && _loadError == null) {
      return _loadFuture ?? Future<void>.value();
    }

    final generation = ++_generation;
    _userId = userId;
    _plan = SubscriptionPlan.free;
    _loadError = null;
    _isLoading = userId != null;
    notifyListeners();

    if (userId == null) {
      _loadFuture = null;
      return Future<void>.value();
    }

    final load = _loadPlan(userId, generation);
    _loadFuture = load;
    return load;
  }

  Future<void> activatePremiumDemo() async {
    final userId = _userId;
    if (userId == null) {
      throw StateError('Entre na sua conta para ativar o Premium demonstrativo.');
    }
    if (_isLoading) await _loadFuture;
    if (_loadError != null) {
      throw StateError('Não foi possível carregar o plano atual.');
    }

    final generation = _generation;
    await _store.writePlan(userId, SubscriptionPlan.premium);
    if (_userId != userId || _generation != generation) {
      throw StateError('A conta mudou durante a confirmação do plano.');
    }
    _plan = SubscriptionPlan.premium;
    notifyListeners();
  }

  Future<void> retryLoad() {
    final userId = _userId;
    if (userId == null) return Future<void>.value();
    return bindUser(userId);
  }

  Future<void> _loadPlan(int userId, int generation) async {
    try {
      final plan = await _store.readPlan(userId);
      if (_generation != generation || _userId != userId) return;
      _plan = plan ?? SubscriptionPlan.free;
      _isLoading = false;
      _loadError = null;
      notifyListeners();
    } catch (error) {
      if (_generation == generation && _userId == userId) {
        _isLoading = false;
        _loadError = error;
        notifyListeners();
      }
      rethrow;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}

class SubscriptionScope extends InheritedNotifier<SubscriptionService> {
  const SubscriptionScope({
    required SubscriptionService service,
    required super.child,
    super.key,
  }) : super(notifier: service);

  static SubscriptionService? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<SubscriptionScope>()
      ?.notifier;

  static SubscriptionService of(BuildContext context) {
    final service = maybeOf(context);
    assert(service != null, 'SubscriptionScope is missing from the widget tree');
    return service!;
  }
}
