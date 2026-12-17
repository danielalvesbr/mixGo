import 'dart:io';

import 'package:bcrypt/bcrypt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:mixgo/repositories/user_repository.dart';
import 'package:mixgo/services/auth_service.dart';
import 'package:mixgo/sql_helper.dart';

import 'test_support/memory_auth_session_store.dart';

class _FastBcryptHasher implements PasswordHasher {
  @override
  Future<String> hash(String password) async =>
      BCrypt.hashpw(password, BCrypt.gensalt(logRounds: 4));

  @override
  Future<bool> verify(String password, String hash) async =>
      BCrypt.checkpw(password, hash);
}

void main() {
  late Directory testDirectory;
  late UserRepository users;
  late AuthService auth;
  late MemoryAuthSessionStore sessionStore;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    testDirectory = await Directory.systemTemp.createTemp('mixgo-account-');
    await SQLHelper.configureForTesting(
      factory: databaseFactoryFfi,
      path: path.join(testDirectory.path, 'test.db'),
    );
    users = UserRepository(passwordHasher: _FastBcryptHasher());
    sessionStore = MemoryAuthSessionStore();
    auth = AuthService(users: users, sessionStore: sessionStore);
  });

  tearDown(() async {
    await auth.logout();
    await SQLHelper.resetForTesting();
    await testDirectory.delete(recursive: true);
  });

  Future<int> registerAndLogin({
    String name = 'DJ',
    String email = 'dj@example.com',
    String password = 'current password',
  }) async {
    final id = await auth.register(
      name: name,
      email: email,
      password: password,
    );
    expect(auth.currentUser?.id, id);
    return id;
  }

  test(
    'logout clears the in-memory session without deleting the user',
    () async {
      final id = await registerAndLogin();

      await auth.logout();

      expect(auth.currentUser, isNull);
      expect(await users.getUserById(id), isNotNull);
    },
  );

  test(
    'database failure during deletion preserves both accounts and session',
    () async {
      final id = await registerAndLogin();
      final otherId = await users.createUser(
        name: 'Other',
        email: 'other@example.com',
        password: 'other password',
      );
      final database = await SQLHelper.database;
      await database.execute('''
        CREATE TRIGGER reject_user_delete
        BEFORE DELETE ON ${SQLHelper.usersTable}
        BEGIN
          SELECT RAISE(ABORT, 'delete rejected');
        END
      ''');

      await expectLater(
        auth.deleteAccount(currentPassword: 'current password'),
        throwsA(isA<DatabaseException>()),
      );

      expect(auth.currentUser?.id, id);
      expect(await users.getUserById(id), isNotNull);
      expect(await users.getUserById(otherId), isNotNull);
    },
  );

  test('profile update changes the name and refreshes the session', () async {
    final id = await registerAndLogin();

    final updated = await auth.updateAccount(
      currentPassword: 'current password',
      name: 'New Name',
    );

    expect(updated.id, id);
    expect(updated.nome, 'New Name');
    expect(auth.currentUser?.nome, 'New Name');
    expect(auth.currentUser?.email, 'dj@example.com');
  });

  test('profile update normalizes email and refreshes the session', () async {
    await registerAndLogin();

    final updated = await auth.updateAccount(
      currentPassword: 'current password',
      email: ' New@Example.com ',
    );

    expect(updated.email, 'new@example.com');
    expect(auth.currentUser?.email, 'new@example.com');
  });

  test('profile update can change name and email together', () async {
    await registerAndLogin();

    final updated = await auth.updateAccount(
      currentPassword: 'current password',
      name: 'New Name',
      email: 'new@example.com',
    );

    expect(updated.nome, 'New Name');
    expect(updated.email, 'new@example.com');
    expect(auth.currentUser, updated);
  });

  test('profile update persists after reopening the database', () async {
    final id = await registerAndLogin();

    await auth.updateAccount(
      currentPassword: 'current password',
      name: 'Persisted DJ',
      email: ' Persisted@Example.com ',
    );
    await SQLHelper.close();

    final reopenedUsers = UserRepository(passwordHasher: _FastBcryptHasher());
    final persistedUser = await reopenedUsers.getUserById(id);
    expect(persistedUser?.nome, 'Persisted DJ');
    expect(persistedUser?.email, 'persisted@example.com');
    expect(
      await reopenedUsers.authenticate(
        email: 'persisted@example.com',
        password: 'current password',
      ),
      isTrue,
    );
  });

  test('restores a persisted user ID without storing credentials', () async {
    final id = await registerAndLogin();
    expect(sessionStore.userId, id);

    final reopenedAuth = AuthService(users: users, sessionStore: sessionStore);
    await reopenedAuth.restoreSession();

    expect(reopenedAuth.currentUser?.id, id);
    expect(sessionStore.userId, id);
  });

  test(
    'failed login clears an existing in-memory and persisted session',
    () async {
      await registerAndLogin();

      final user = await auth.login(
        email: 'dj@example.com',
        password: 'wrong password',
      );

      expect(user, isNull);
      expect(auth.currentUser, isNull);
      expect(sessionStore.userId, isNull);
    },
  );

  test('restore clears a session whose account no longer exists', () async {
    sessionStore.userId = 987654;
    await auth.restoreSession();

    expect(auth.currentUser, isNull);
    expect(sessionStore.userId, isNull);
  });

  test('profile update rejects an incorrect current password', () async {
    await registerAndLogin();

    await expectLater(
      auth.updateAccount(currentPassword: 'incorrect', name: 'New Name'),
      throwsA(isA<InvalidUserPasswordException>()),
    );
    expect(auth.currentUser?.nome, 'DJ');
  });

  test(
    'profile update rejects a duplicate email without changing data',
    () async {
      await registerAndLogin();
      await users.createUser(
        name: 'Other',
        email: 'other@example.com',
        password: 'other password',
      );

      await expectLater(
        auth.updateAccount(
          currentPassword: 'current password',
          name: 'Changed',
          email: 'OTHER@example.com',
        ),
        throwsA(isA<DuplicateUserEmailException>()),
      );
      expect(auth.currentUser?.nome, 'DJ');
      expect(auth.currentUser?.email, 'dj@example.com');
    },
  );

  test('profile update rejects a blank name', () async {
    await registerAndLogin();

    await expectLater(
      auth.updateAccount(currentPassword: 'current password', name: '  '),
      throwsA(isA<UserValidationException>()),
    );
    expect(auth.currentUser?.nome, 'DJ');
  });

  test('profile update rejects an invalid email', () async {
    await registerAndLogin();

    await expectLater(
      auth.updateAccount(
        currentPassword: 'current password',
        email: 'not-an-email',
      ),
      throwsA(isA<UserValidationException>()),
    );
    expect(auth.currentUser?.email, 'dj@example.com');
  });

  test('password change requires the correct current password', () async {
    await registerAndLogin();

    await expectLater(
      auth.changePassword(
        currentPassword: 'incorrect',
        newPassword: 'new password',
      ),
      throwsA(isA<InvalidUserPasswordException>()),
    );
    expect(
      await users.authenticate(
        email: 'dj@example.com',
        password: 'current password',
      ),
      isTrue,
    );
  });

  test(
    'password change rejects the current password as the new password',
    () async {
      await registerAndLogin();

      await expectLater(
        auth.changePassword(
          currentPassword: 'current password',
          newPassword: 'current password',
        ),
        throwsA(isA<UserValidationException>()),
      );
    },
  );

  test(
    'password change replaces the hash and accepts the new password',
    () async {
      final id = await registerAndLogin();
      final database = await SQLHelper.database;
      final oldHash = (await database.query(
        SQLHelper.usersTable,
        columns: ['senha'],
        where: 'id = ?',
        whereArgs: [id],
      )).single['senha'];

      await auth.changePassword(
        currentPassword: 'current password',
        newPassword: 'new password',
      );

      final newHash = (await database.query(
        SQLHelper.usersTable,
        columns: ['senha'],
        where: 'id = ?',
        whereArgs: [id],
      )).single['senha'];
      expect(newHash, isNot(oldHash));
      expect(
        await users.authenticate(
          email: 'dj@example.com',
          password: 'current password',
        ),
        isFalse,
      );
      expect(
        await users.authenticate(
          email: 'dj@example.com',
          password: 'new password',
        ),
        isTrue,
      );
      final loggedInUser = await auth.login(
        email: 'dj@example.com',
        password: 'new password',
      );
      expect(loggedInUser?.id, id);
      expect(auth.currentUser?.id, id);
    },
  );

  test('account deletion verifies password and clears session', () async {
    final id = await registerAndLogin();

    await auth.deleteAccount(currentPassword: 'current password');

    expect(auth.currentUser, isNull);
    expect(sessionStore.userId, isNull);
    expect(await users.getUserById(id), isNull);
  });

  test('account deletion cannot delete another user in the database', () async {
    final authenticatedId = await registerAndLogin();
    final otherId = await users.createUser(
      name: 'Other',
      email: 'other@example.com',
      password: 'other password',
    );

    await auth.deleteAccount(currentPassword: 'current password');

    expect(await users.getUserById(authenticatedId), isNull);
    expect(await users.getUserById(otherId), isNotNull);

    await SQLHelper.close();
    final reopenedUsers = UserRepository(passwordHasher: _FastBcryptHasher());
    expect(await reopenedUsers.getUserById(authenticatedId), isNull);
    expect(
      (await reopenedUsers.getUserById(otherId))?.email,
      'other@example.com',
    );
    expect(await reopenedUsers.listUsers(), hasLength(1));
  });

  test(
    'account deletion with an incorrect password preserves session and data',
    () async {
      final id = await registerAndLogin();

      await expectLater(
        auth.deleteAccount(currentPassword: 'incorrect'),
        throwsA(isA<InvalidUserPasswordException>()),
      );
      expect(auth.currentUser?.id, id);
      expect(await users.getUserById(id), isNotNull);
    },
  );

  test('account changes require an authenticated in-memory user', () async {
    await expectLater(
      auth.updateAccount(currentPassword: 'secret', name: 'New Name'),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      auth.deleteAccount(currentPassword: 'secret'),
      throwsA(isA<StateError>()),
    );
  });
}
