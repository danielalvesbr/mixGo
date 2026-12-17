import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mixgo/models/usuario.dart';
import 'package:mixgo/repositories/user_repository.dart';
import 'package:mixgo/services/auth_service.dart';

import 'test_support/memory_auth_session_store.dart';

class _ControlledUserRepository extends UserRepository {
  _ControlledUserRepository(this.users);

  final Map<int, Usuario> users;
  Completer<Usuario>? updateCompleter;
  Completer<void>? deleteCompleter;
  Completer<Usuario?>? loginCompleter;
  Completer<int>? createCompleter;

  @override
  Future<int> createUser({
    required String name,
    required String email,
    required String password,
  }) => createCompleter?.future ?? Future<int>.value(users.values.first.id!);

  @override
  Future<Usuario?> getUserById(int id) async => users[id];

  @override
  Future<Usuario?> authenticateUser({
    required String email,
    required String password,
  }) {
    final pendingLogin = loginCompleter;
    if (pendingLogin != null) {
      loginCompleter = null;
      return pendingLogin.future;
    }
    for (final user in users.values) {
      if (user.email == email) return Future<Usuario?>.value(user);
    }
    return Future<Usuario?>.value(null);
  }

  @override
  Future<Usuario> updateAccount({
    required int id,
    required String currentPassword,
    String? name,
    String? email,
  }) => updateCompleter!.future;

  @override
  Future<void> deleteUserWithPassword({
    required int id,
    required String currentPassword,
  }) => deleteCompleter!.future;
}

void main() {
  final firstUser = Usuario(id: 1, nome: 'First', email: 'first@example.com');
  final secondUser = Usuario(
    id: 2,
    nome: 'Second',
    email: 'second@example.com',
  );
  late _ControlledUserRepository users;
  late AuthService auth;
  late MemoryAuthSessionStore sessionStore;

  setUp(() {
    users = _ControlledUserRepository({1: firstUser, 2: secondUser});
    sessionStore = MemoryAuthSessionStore();
    auth = AuthService(users: users, sessionStore: sessionStore);
  });

  test(
    'an update completing after logout does not restore the session',
    () async {
      users.updateCompleter = Completer<Usuario>();
      await auth.login(email: firstUser.email, password: 'password');

      final update = auth.updateAccount(
        currentPassword: 'password',
        name: 'Updated First',
      );
      await auth.logout();
      users.updateCompleter!.complete(
        Usuario(id: 1, nome: 'Updated First', email: 'first@example.com'),
      );

      await update;
      expect(auth.currentUser, isNull);
    },
  );

  test('an old update cannot replace a user who logged in afterward', () async {
    users.updateCompleter = Completer<Usuario>();
    await auth.login(email: firstUser.email, password: 'password');

    final update = auth.updateAccount(
      currentPassword: 'password',
      name: 'Updated First',
    );
    await auth.logout();
    await auth.login(email: secondUser.email, password: 'password');
    users.updateCompleter!.complete(
      Usuario(id: 1, nome: 'Updated First', email: 'first@example.com'),
    );

    await update;
    expect(auth.currentUser, secondUser);
  });

  test(
    'a completed delete after logout cannot clear a later session',
    () async {
      users.deleteCompleter = Completer<void>();
      await auth.login(email: firstUser.email, password: 'password');

      final deletion = auth.deleteAccount(currentPassword: 'password');
      await auth.logout();
      await auth.login(email: secondUser.email, password: 'password');
      users.deleteCompleter!.complete();

      await deletion;
      expect(auth.currentUser, secondUser);
    },
  );

  test('an update in the same session refreshes the current user', () async {
    users.updateCompleter = Completer<Usuario>();
    await auth.login(email: firstUser.email, password: 'password');

    final update = auth.updateAccount(
      currentPassword: 'password',
      name: 'Updated First',
    );
    final updatedUser = Usuario(
      id: 1,
      nome: 'Updated First',
      email: 'first@example.com',
    );
    users.updateCompleter!.complete(updatedUser);

    await update;
    expect(auth.currentUser, updatedUser);
  });

  test(
    'a login completing after logout cannot restore its old session',
    () async {
      final pendingLogin = Completer<Usuario?>();
      users.loginCompleter = pendingLogin;

      final login = auth.login(email: firstUser.email, password: 'password');
      await auth.logout();
      pendingLogin.complete(firstUser);
      await login;

      expect(auth.currentUser, isNull);
      expect(sessionStore.userId, isNull);
    },
  );

  test('a pending registration cannot replace a later login session', () async {
    users.createCompleter = Completer<int>();
    final registration = auth.register(
      name: 'First',
      email: firstUser.email,
      password: 'password',
    );
    await auth.login(email: secondUser.email, password: 'password');
    users.createCompleter!.complete(firstUser.id!);

    await registration;
    expect(auth.currentUser, secondUser);
  });
}
