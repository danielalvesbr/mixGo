import 'dart:io';

import 'package:bcrypt/bcrypt.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:mixgo/models/usuario.dart';
import 'package:mixgo/repositories/user_repository.dart';
import 'package:mixgo/screens/login_screen.dart';
import 'package:mixgo/screens/settings_full_screen.dart';
import 'package:mixgo/services/app_settings.dart';
import 'package:mixgo/services/auth_service.dart';
import 'package:mixgo/sql_helper.dart';
import 'package:mixgo/theme/mixgo_theme.dart';

import 'test_support/memory_auth_session_store.dart';

class _FastBcryptHasher implements PasswordHasher {
  @override
  Future<String> hash(String password) async =>
      BCrypt.hashpw(password, BCrypt.gensalt(logRounds: 4));

  @override
  Future<bool> verify(String password, String hash) async =>
      BCrypt.checkpw(password, hash);
}

class _MemoryAuthService extends AuthService {
  _MemoryAuthService(this._user)
    : super(sessionStore: MemoryAuthSessionStore());

  Usuario? _user;
  String currentPassword = 'current password';
  bool deleteCalled = false;

  @override
  Usuario? get currentUser => _user;

  @override
  Future<void> logout() async {
    _user = null;
  }

  @override
  Future<Usuario> updateAccount({
    required String currentPassword,
    String? name,
    String? email,
  }) async {
    if (currentPassword != this.currentPassword) {
      throw const InvalidUserPasswordException();
    }
    final oldUser = _user!;
    _user = Usuario(
      id: oldUser.id,
      nome: name?.trim() ?? oldUser.nome,
      email: email == null
          ? oldUser.email
          : UserRepository.normalizeEmail(email),
    );
    return _user!;
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (currentPassword != this.currentPassword) {
      throw const InvalidUserPasswordException();
    }
    this.currentPassword = newPassword;
  }

  @override
  Future<void> deleteAccount({required String currentPassword}) async {
    if (currentPassword != this.currentPassword) {
      throw const InvalidUserPasswordException();
    }
    deleteCalled = true;
    _user = null;
  }
}

void main() {
  late Directory testDirectory;
  late UserRepository users;
  late AuthService auth;
  late _MemoryAuthService screenAuth;
  late int accountId;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    testDirectory = await Directory.systemTemp.createTemp('mixgo-settings-');
    await SQLHelper.configureForTesting(
      factory: databaseFactoryFfi,
      path: path.join(testDirectory.path, 'test.db'),
    );
    users = UserRepository(passwordHasher: _FastBcryptHasher());
    auth = AuthService(users: users, sessionStore: MemoryAuthSessionStore());
    accountId = await auth.register(
      name: 'DJ',
      email: 'dj@example.com',
      password: 'current password',
    );
  });

  tearDown(() async {
    await auth.logout();
    await SQLHelper.resetForTesting();
    await testDirectory.delete(recursive: true);
  });

  Future<void> mountSettings(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final service = screenAuth = _MemoryAuthService(
      Usuario(id: accountId, nome: 'DJ', email: 'dj@example.com'),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: mixGoTheme(Brightness.light),
        home: AppSettingsScope(
          settings: AppSettings.defaults(),
          child: SettingsFullScreen(authService: service),
        ),
        routes: {
          LoginScreen.routeName: (_) =>
              const Scaffold(body: Text('Login screen')),
        },
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpAccountAction(
    WidgetTester tester,
    bool Function() isComplete,
  ) async {
    for (var attempt = 0; attempt < 30 && !isComplete(); attempt++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('logout can be cancelled without clearing the session', (
    tester,
  ) async {
    await mountSettings(tester);

    await tester.tap(find.text('Sair da conta').first);
    await tester.pumpAndSettle();
    expect(
      find.text('Você será desconectado da sua conta. Deseja continuar?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(screenAuth.currentUser?.id, accountId);
    expect(find.text('Configurações'), findsOneWidget);
  });

  testWidgets('confirmed logout clears session and removes back navigation', (
    tester,
  ) async {
    await mountSettings(tester);

    await tester.tap(find.text('Sair da conta').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sair'));
    await tester.pumpAndSettle();

    expect(screenAuth.currentUser, isNull);
    expect(find.text('Login screen'), findsOneWidget);
    expect(
      Navigator.of(tester.element(find.text('Login screen'))).canPop(),
      isFalse,
    );
  });

  testWidgets('account deletion requires acknowledgement and password', (
    tester,
  ) async {
    await mountSettings(tester);

    await tester.tap(find.text('Excluir minha conta'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final deleteButton = find.widgetWithText(
      FilledButton,
      'Excluir permanentemente',
    );
    expect(tester.widget<FilledButton>(deleteButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'current password');
    await tester.pump();
    expect(tester.widget<FilledButton>(deleteButton).onPressed, isNull);
    await tester.tap(
      find.text(
        'Estou ciente de que esta ação é irreversível e que não poderei '
        'recuperar minha conta.',
      ),
    );
    await tester.pump();
    expect(tester.widget<FilledButton>(deleteButton).onPressed, isNotNull);

    await tester.tap(find.text('Cancelar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(screenAuth.currentUser?.id, accountId);
  });

  testWidgets('permanent deletion clears session and navigates to login', (
    tester,
  ) async {
    await mountSettings(tester);

    await tester.tap(find.text('Excluir minha conta'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(
      find.text(
        'Estou ciente de que esta ação é irreversível e que não poderei '
        'recuperar minha conta.',
      ),
    );
    await tester.enterText(find.byType(TextField), 'current password');
    await tester.pump();
    await tester.tap(find.text('Excluir permanentemente'));
    await pumpAccountAction(tester, () => screenAuth.currentUser == null);

    expect(screenAuth.currentUser, isNull);
    expect(screenAuth.deleteCalled, isTrue);
    expect(find.text('Login screen'), findsOneWidget);
  });

  testWidgets('editing account updates session after password confirmation', (
    tester,
  ) async {
    await mountSettings(tester);

    await tester.tap(find.text('Editar dados da conta'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'New Name');
    await tester.enterText(fields.at(1), ' NEW@example.com ');
    await tester.enterText(fields.at(2), 'current password');
    await tester.tap(find.text('Salvar alterações'));
    await pumpAccountAction(
      tester,
      () => screenAuth.currentUser?.email == 'new@example.com',
    );

    expect(screenAuth.currentUser?.nome, 'New Name');
    expect(screenAuth.currentUser?.email, 'new@example.com');
    expect(find.text('New Name'), findsOneWidget);
  });

  testWidgets('password dialog rejects a mismatched confirmation', (
    tester,
  ) async {
    await mountSettings(tester);

    await tester.tap(find.text('Alterar senha'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'current password');
    await tester.enterText(fields.at(1), 'new password');
    await tester.enterText(fields.at(2), 'different password');
    await tester.tap(find.text('Salvar nova senha'));
    await tester.pump();

    expect(
      find.text('A confirmação não corresponde à nova senha.'),
      findsOneWidget,
    );
    expect(screenAuth.currentUser?.id, accountId);
    expect(screenAuth.currentPassword, 'current password');
  });

  testWidgets('password dialog changes password without ending the session', (
    tester,
  ) async {
    await mountSettings(tester);

    await tester.tap(find.text('Alterar senha'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'current password');
    await tester.enterText(fields.at(1), 'new password');
    await tester.enterText(fields.at(2), 'new password');
    await tester.tap(find.text('Salvar nova senha'));
    await pumpAccountAction(
      tester,
      () => find.text('Salvar nova senha').evaluate().isEmpty,
    );

    expect(screenAuth.currentUser?.id, accountId);
    expect(screenAuth.currentPassword, 'new password');
  });

  testWidgets('account edit rejects an incorrect current password', (
    tester,
  ) async {
    await mountSettings(tester);

    await tester.tap(find.text('Editar dados da conta'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Changed Name');
    await tester.enterText(fields.at(2), 'incorrect password');
    await tester.tap(find.text('Salvar alterações'));
    await pumpAccountAction(
      tester,
      () => find.text('A senha atual está incorreta.').evaluate().isNotEmpty,
    );

    expect(find.text('A senha atual está incorreta.'), findsOneWidget);
    expect(screenAuth.currentUser?.nome, 'DJ');
    expect(screenAuth.currentUser?.email, 'dj@example.com');
  });
}
