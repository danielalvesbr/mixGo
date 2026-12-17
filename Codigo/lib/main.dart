import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'services/app_settings.dart';
import 'screens/ai_login_required_screen.dart';
import 'screens/assistant_screen.dart';
import 'screens/controller_beta_screen.dart';
import 'screens/controller_full_screen.dart';
import 'screens/library_screen.dart';
import 'screens/library_full_screen.dart';
import 'screens/login_screen.dart';
import 'screens/signup_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/settings_full_screen.dart';
import 'screens/subscription_plans_screen.dart';
import 'screens/about_screen.dart';
import 'repositories/song_repository.dart';
import 'services/auth_service.dart';
import 'services/controller_session.dart';
import 'services/subscription_service.dart';
import 'sql_helper.dart';
import 'theme/mixgo_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SQLHelper.initialize();
  await AuthService.shared.restoreSession();
  final settings = await AppSettings.load();

  // Solicita a orientação horizontal sem bloquear a inicialização do app (evita travar na Web/Chrome)
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]).catchError((_) {
    // Caso a plataforma (como navegadores Web) recuse a alteração de orientação sem gesto do usuário
  });

  runApp(MyApp(settings: settings));
}

class MyApp extends StatefulWidget {
  const MyApp({
    this.settings,
    this.authService,
    this.controllerSession,
    this.subscriptionService,
    super.key,
  });

  static final _defaultSettings = AppSettings.defaults();
  final AppSettings? settings;
  final AuthService? authService;
  final ControllerSession? controllerSession;
  final SubscriptionService? subscriptionService;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  ControllerSession? _controllerSession;
  late final SubscriptionService _subscriptionService;

  AuthService get _authService => widget.authService ?? AuthService.shared;

  @override
  void initState() {
    super.initState();
    _controllerSession = widget.controllerSession;
    _subscriptionService =
        widget.subscriptionService ?? SubscriptionService();
    _syncSubscriptionAccount(_authService.currentUser?.id);
  }

  void _syncSubscriptionAccount(int? userId) {
    unawaited(
      _subscriptionService.bindUser(userId).catchError((
        Object error,
        StackTrace stackTrace,
      ) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'subscription state loading',
          ),
        );
      }),
    );
  }

  ControllerSession get _session => _controllerSession ??= ControllerSession(
    songRepository: SongRepository(),
  );

  @override
  void dispose() {
    _controllerSession?.dispose();
    _subscriptionService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = widget.settings ?? MyApp._defaultSettings;
    final auth = widget.authService ?? AuthService.shared;
    return AnimatedBuilder(
      animation: appSettings,
      builder: (context, _) => MaterialApp(
        title: 'MixGo',
        debugShowCheckedModeBanner: false,
        theme: mixGoTheme(Brightness.light),
        darkTheme: mixGoTheme(Brightness.dark),
        themeMode: appSettings.themeMode,
        builder: (context, child) {
          final mediaQuery = MediaQuery.of(context);
          return SubscriptionScope(
            service: _subscriptionService,
            child: AppSettingsScope(
              settings: appSettings,
              child: MediaQuery(
                key: const ValueKey('mixgo-text-scaling'),
                data: mediaQuery.copyWith(
                  textScaler: _MixGoTextScaler(
                    systemTextScaler: mediaQuery.textScaler,
                    preferenceScale: appSettings.textSizeScale,
                  ),
                ),
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          );
        },
        navigatorObservers: [controllerRouteObserver],
        initialRoute: SplashScreen.routeName,
        onGenerateRoute: (routeSettings) {
          final routeBuilders = <String, WidgetBuilder>{
            SplashScreen.routeName: (_) => const SplashScreen(),
            ControllerBetaScreen.routeName: (_) =>
                ControllerBetaScreen(session: _session),
            ControllerFullScreen.routeName: (_) =>
                ControllerFullScreen(session: _session),
            AssistantScreen.routeName: (_) => const AssistantScreen(),
            LibraryFullScreen.routeName: (_) => const LibraryFullScreen(),
            AiLoginRequiredScreen.routeName: (_) =>
                const AiLoginRequiredScreen(),
            LibraryScreen.routeName: (_) => const LibraryScreen(),
            LoginScreen.routeName: (_) => const LoginScreen(),
            SignupScreen.routeName: (_) => const SignupScreen(),
            SettingsScreen.routeName: (_) => const SettingsScreen(),
            SettingsFullScreen.routeName: (_) => const SettingsFullScreen(),
            AboutScreen.routeName: (_) => const AboutScreen(),
            SubscriptionPlansScreen.routeName: (_) =>
                const SubscriptionPlansScreen(),
          };
          final builder = routeBuilders[routeSettings.name];
          if (builder == null) return null;

          _syncSubscriptionAccount(auth.currentUser?.id);
          const authenticatedRoutes = {
            ControllerFullScreen.routeName,
            AssistantScreen.routeName,
            LibraryFullScreen.routeName,
            SettingsFullScreen.routeName,
            SubscriptionPlansScreen.routeName,
          };
          if (authenticatedRoutes.contains(routeSettings.name) &&
              auth.currentUser == null) {
            return MaterialPageRoute<void>(
              settings: const RouteSettings(name: LoginScreen.routeName),
              builder: (_) => const LoginScreen(),
            );
          }

          return MaterialPageRoute<void>(
            settings: routeSettings,
            builder: builder,
          );
        },
      ),
    );
  }
}

class _MixGoTextScaler extends TextScaler {
  const _MixGoTextScaler({
    required this.systemTextScaler,
    required this.preferenceScale,
  });

  final TextScaler systemTextScaler;
  final double preferenceScale;

  @override
  double scale(double fontSize) =>
      systemTextScaler.scale(fontSize) * preferenceScale;

  @override
  double get textScaleFactor => scale(1);

  @override
  bool operator ==(Object other) =>
      other is _MixGoTextScaler &&
      other.systemTextScaler == systemTextScaler &&
      other.preferenceScale == preferenceScale;

  @override
  int get hashCode => Object.hash(systemTextScaler, preferenceScale);
}
