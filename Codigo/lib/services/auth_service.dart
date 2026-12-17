import 'package:shared_preferences/shared_preferences.dart';

import '../models/usuario.dart';
import '../repositories/user_repository.dart';

abstract interface class AuthSessionStore {
  Future<int?> readUserId();

  Future<void> writeUserId(int userId);

  Future<void> clear();
}

class SharedPreferencesAuthSessionStore implements AuthSessionStore {
  SharedPreferencesAuthSessionStore({SharedPreferencesAsync? preferences})
    : _preferencesOverride = preferences;

  static const _userIdKey = 'auth_user_id';

  final SharedPreferencesAsync? _preferencesOverride;
  late final SharedPreferencesAsync _preferences =
      _preferencesOverride ?? SharedPreferencesAsync();

  @override
  Future<int?> readUserId() => _preferences.getInt(_userIdKey);

  @override
  Future<void> writeUserId(int userId) =>
      _preferences.setInt(_userIdKey, userId);

  @override
  Future<void> clear() => _preferences.remove(_userIdKey);
}

class AuthService {
  AuthService({UserRepository? users, AuthSessionStore? sessionStore})
    : _users = users ?? UserRepository(),
      _sessionStore = sessionStore ?? SharedPreferencesAuthSessionStore();

  static final AuthService shared = AuthService();

  final UserRepository _users;
  final AuthSessionStore _sessionStore;
  Usuario? _currentUser;
  int _sessionGeneration = 0;
  Future<void> _sessionPersistence = Future<void>.value();

  Usuario? get currentUser => _currentUser;

  Future<void> restoreSession() async {
    final generation = ++_sessionGeneration;
    final userId = await _sessionStore.readUserId();
    if (_sessionGeneration != generation) return;
    if (userId == null) {
      _currentUser = null;
      return;
    }

    final user = userId > 0 ? await _users.getUserById(userId) : null;
    if (_sessionGeneration != generation) return;
    if (user == null) {
      await _queueSessionPersistence(generation, null);
      if (_sessionGeneration == generation) _currentUser = null;
      return;
    }
    _currentUser = user;
  }

  Future<int> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final generation = ++_sessionGeneration;
    final id = await _users.createUser(
      name: name,
      email: email,
      password: password,
    );
    final user = await _users.getUserById(id);
    if (user == null) throw const UserNotFoundException();
    await _saveSessionForGeneration(generation, user);
    return id;
  }

  Future<Usuario?> login({
    required String email,
    required String password,
  }) async {
    final generation = ++_sessionGeneration;
    final user = await _users.authenticateUser(
      email: email,
      password: password,
    );
    await _saveSessionForGeneration(generation, user);
    return user;
  }

  Future<void> logout() async {
    final generation = ++_sessionGeneration;
    await _queueSessionPersistence(generation, null);
    if (_sessionGeneration == generation) _currentUser = null;
  }

  Future<Usuario> updateAccount({
    required String currentPassword,
    String? name,
    String? email,
  }) async {
    final user = _requireCurrentUser();
    final generation = _sessionGeneration;
    final updatedUser = await _users.updateAccount(
      id: user.id!,
      currentPassword: currentPassword,
      name: name,
      email: email,
    );
    if (_isCurrentSession(generation, user.id!)) {
      _currentUser = updatedUser;
    }
    return updatedUser;
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _requireCurrentUser();
    await _users.changePassword(
      id: user.id!,
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
  }

  Future<void> deleteAccount({required String currentPassword}) async {
    final user = _requireCurrentUser();
    await _users.deleteUserWithPassword(
      id: user.id!,
      currentPassword: currentPassword,
    );
    if (_currentUser?.id == user.id) {
      try {
        await logout();
      } catch (_) {
        _currentUser = null;
        rethrow;
      }
    }
  }

  Future<void> _saveSessionForGeneration(int generation, Usuario? user) async {
    await _queueSessionPersistence(generation, user?.id);
    if (_sessionGeneration == generation) _currentUser = user;
  }

  Future<void> _queueSessionPersistence(int generation, int? userId) {
    final operation = _sessionPersistence.then((_) async {
      if (_sessionGeneration != generation) return;
      if (userId == null) {
        await _sessionStore.clear();
      } else {
        await _sessionStore.writeUserId(userId);
      }
    });
    _sessionPersistence = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  bool _isCurrentSession(int generation, int userId) =>
      _sessionGeneration == generation && _currentUser?.id == userId;

  Usuario _requireCurrentUser() {
    final user = _currentUser;
    if (user?.id == null) {
      throw StateError('Não há uma conta autenticada nesta sessão.');
    }
    return user!;
  }
}
