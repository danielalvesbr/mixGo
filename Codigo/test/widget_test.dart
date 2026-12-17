// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mixgo/main.dart';
import 'package:mixgo/repositories/song_repository.dart';
import 'package:mixgo/screens/library_screen.dart';
import 'package:mixgo/theme/mixgo_theme.dart';
import 'package:mixgo/services/subscription_service.dart';

import 'test_support/authenticated_test_auth_service.dart';
import 'test_support/sqlite_test_database.dart';
import 'test_support/memory_subscription_store.dart';

SubscriptionService _testSubscriptionService() =>
    SubscriptionService(store: MemorySubscriptionStore());

void main() {
  final database = SqliteTestDatabase();
  setUpAll(SqliteTestDatabase.initialize);
  setUp(database.setUp);
  tearDown(database.tearDown);

  testWidgets('Splash opens the beta controller', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('ENTRAR NO DECK'), findsOneWidget);

    await tester.tap(find.text('ENTRAR NO DECK'));
    await tester.pumpAndSettle();

    expect(find.text('DECK A'), findsOneWidget);
    expect(find.byKey(const ValueKey('mixgo-ad-banner')), findsNothing);
  });

  testWidgets('Splash opens login', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.text('Fazer Login / Criar Conta'));
    await tester.pumpAndSettle();

    expect(find.text('Desbloqueie todo o potencial'), findsOneWidget);
  });

  testWidgets('Library renders the catalog', (WidgetTester tester) async {
    final repository = SongRepository(loadImportedSongs: () async => []);
    await tester.pumpWidget(
      MaterialApp(
        theme: mixGoTheme(Brightness.light),
        home: LibraryScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LibraryScreen), findsOneWidget);
    expect(find.text('Minha Coleção'), findsOneWidget);
    expect(find.text('Acid Rain'), findsOneWidget);
  });

  testWidgets('Controller opens AI login required and then login', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.text('ENTRAR NO DECK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Assistente'));
    await tester.pumpAndSettle();

    expect(find.text('🔒 Assistente MixGo'), findsOneWidget);

    await tester.tap(find.text('ENTRAR'));
    await tester.pumpAndSettle();

    expect(find.text('Desbloqueie todo o potencial'), findsOneWidget);
  });

  testWidgets('Login opens signup', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.text('Fazer Login / Criar Conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CRIAR CONTA GRÁTIS'));
    await tester.pumpAndSettle();

    expect(find.text('Crie seu Deck Virtual'), findsOneWidget);
  });

  testWidgets('Signup returns to login', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.text('Fazer Login / Criar Conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CRIAR CONTA GRÁTIS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('FAZER LOGIN'));
    await tester.pumpAndSettle();

    expect(find.text('Desbloqueie todo o potencial'), findsOneWidget);
  });

  testWidgets('Controller opens settings', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.text('ENTRAR NO DECK'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Configurações'), findsOneWidget);
    expect(find.text('Controladora MIDI'), findsOneWidget);
  });

  testWidgets('Login demo opens beta controller', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.text('Fazer Login / Criar Conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar no Modo Demo'));
    await tester.pumpAndSettle();

    expect(find.text('DECK A'), findsOneWidget);
  });

  testWidgets('Controller Full opens and controls respond', (
    WidgetTester tester,
  ) async {
    final authService = await createAuthenticatedTestAuthService();
    await tester.pumpWidget(
      MyApp(
        authService: authService,
        subscriptionService: _testSubscriptionService(),
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed('/controller-full');
    await tester.pumpAndSettle();

    expect(find.text('DECK A  •  CARREGAR'), findsOneWidget);
    expect(find.byKey(const ValueKey('mixgo-ad-banner')), findsNothing);
    expect(find.text('MOCK RECOMMENDATION'), findsOneWidget);
    expect(find.text('HOT CUE'), findsNWidgets(2));

    await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.pause_rounded), findsNothing);
    expect(
      find.text('Não foi possível reproduzir ou controlar esta faixa.'),
      findsOneWidget,
    );

    await tester.tap(find.text('HOT CUE').first);
    await tester.drag(find.byType(CustomPaint).first, const Offset(0, 20));
    await tester.pump();
  });

  testWidgets('protected routes redirect unauthenticated users to login', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));

    for (final route in const [
      '/controller-full',
      '/assistant',
      '/library-full',
      '/settings-full',
      '/plans',
    ]) {
      navigator.pushNamed(route);
      await tester.pumpAndSettle();
      expect(find.text('Desbloqueie todo o potencial'), findsOneWidget);
      navigator.pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Assistant sends message and reports Gemini HTTP errors', (
    WidgetTester tester,
  ) async {
    final authService = await createAuthenticatedTestAuthService();
    await tester.pumpWidget(
      MyApp(
        authService: authService,
        subscriptionService: _testSubscriptionService(),
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed('/assistant');
    await tester.pumpAndSettle();

    expect(find.text('SUGESTÕES DE COPILOT'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField),
      'Tocar algo mais energético',
    );
    await tester.tap(find.byTooltip('Enviar mensagem'));
    await tester.pumpAndSettle();

    expect(find.text('Tocar algo mais energético'), findsOneWidget);
    expect(find.textContaining('Configure GEMINI_API_KEY'), findsOneWidget);
  });

  testWidgets('Full controller opens Assistant', (WidgetTester tester) async {
    final authService = await createAuthenticatedTestAuthService();
    await tester.pumpWidget(
      MyApp(
        authService: authService,
        subscriptionService: _testSubscriptionService(),
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed('/controller-full');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Assistente'));
    await tester.pumpAndSettle();

    expect(find.text('SUGESTÕES DE COPILOT'), findsOneWidget);
  });

  testWidgets('Assistant returns to full controller', (
    WidgetTester tester,
  ) async {
    final authService = await createAuthenticatedTestAuthService();
    await tester.pumpWidget(
      MyApp(
        authService: authService,
        subscriptionService: _testSubscriptionService(),
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed('/assistant');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Controlador'));
    await tester.pumpAndSettle();

    expect(find.text('DECK A  •  CARREGAR'), findsOneWidget);
  });

  testWidgets('Settings returns to beta controller', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed('/settings');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Controlador'));
    await tester.pumpAndSettle();

    expect(find.text('DECK A'), findsOneWidget);
  });

  testWidgets('Login requires credentials before entering the controller', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('Fazer Login / Criar Conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ENTRAR'));
    await tester.pumpAndSettle();

    expect(find.text('Preencha e-mail e senha.'), findsOneWidget);
  });

  testWidgets('Signup requires all fields before creating an account', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('Fazer Login / Criar Conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CRIAR CONTA GRÁTIS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CRIAR CONTA E TOCAR'));
    await tester.pumpAndSettle();

    expect(find.text('Por favor, preencha todos os campos.'), findsOneWidget);
  });

  testWidgets('Full library and settings render', (WidgetTester tester) async {
    final authService = await createAuthenticatedTestAuthService();
    final repository = SongRepository(loadImportedSongs: () async => []);
    await tester.pumpWidget(
      MaterialApp(
        theme: mixGoTheme(Brightness.light),
        home: LibraryScreen(repository: repository, isFull: true),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(LibraryScreen), findsOneWidget);
    expect(find.text('Minha Coleção'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.pumpWidget(
      MyApp(
        authService: authService,
        subscriptionService: _testSubscriptionService(),
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed('/settings-full');
    await tester.pumpAndSettle();

    expect(find.text('Configurações'), findsOneWidget);
    expect(find.text('MINHA CONTA'), findsOneWidget);
    expect(find.text('Nenhuma conta conectada'), findsOneWidget);
  });

  testWidgets('Beta recommendation banner opens login', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('ENTRAR NO DECK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Libere Recomendações ilimitadas'));
    await tester.pumpAndSettle();

    expect(find.text('Desbloqueie todo o potencial'), findsOneWidget);
  });

  testWidgets('Library search and Assistant navigation work', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('ENTRAR NO DECK'));
    await tester.pumpAndSettle();
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed(LibraryScreen.routeName);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.byType(TextField), 'midnight');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'midnight',
    );
    await tester.tap(find.text('Assistente'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('🔒 Assistente MixGo'), findsOneWidget);
  });
}
