import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'dart:io';

// Config (flavors y entorno)
import 'config/app_environment.dart';
import 'config/app_flavor.dart';
import 'config/city_config.dart';
import 'config/debug_params.dart';
import 'config/release_guard.dart';

// Localización (i18n es/ca)
import 'l10n/app_localizations.dart';

// Services
import 'services/biometric_service.dart';
import 'services/diagnostics_log.dart';
import 'services/local_notifications_service.dart';
import 'services/storage_service.dart';
import 'services/navigation_service.dart';
import 'services/pending_reservation_store.dart';
import 'services/reservation_expiry_coordinator.dart';
import 'services/sign_out_cleaner.dart';
import 'services/version_check_service.dart';

// Providers
import 'providers/auth_provider.dart';
import 'providers/parkings_provider.dart';
import 'providers/preferences_provider.dart';
import 'providers/reservations_provider.dart';
import 'providers/session_provider.dart';

// Repositorios: fake con ENV=dev, API real con ENV=staging|prod
import 'repositories/app_repositories.dart';
import 'repositories/fake/fake_backend.dart';

// Widgets
import 'widgets/app_lock_gate.dart';
import 'widgets/build_config_error_app.dart';
import 'widgets/notifications_sync.dart';

// Utils
import 'utils/constants.dart';
import 'utils/adaptive_theme.dart';
import 'utils/platform_performance.dart';

// Screens
import 'screens/splash_screen.dart';
import 'screens/login/login_screen.dart';
import 'screens/login/create_user_screen.dart';
import 'screens/login/delete_user_screen.dart';
import 'screens/login/change_password_screen.dart';
import 'screens/login/send_password_screen.dart';
import 'screens/main/main_screen.dart';
import 'screens/main/active_reservation_screen.dart';
import 'screens/main/help_screen.dart';
import 'screens/main/history_screen.dart';
import 'screens/main/profile_screen.dart';
import 'screens/main/settings_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize storage service
  await StorageService.initialize();
  
  // Initialize platform-specific performance optimizations
  PlatformPerformance.initialize();
  DiagLog.startFrameCounter();
  DiagLog.startProbes();
  
  // Apply initial system overlay
  AdaptiveTheme.applySystemOverlay();

  // Ciudad (--dart-define=CITY=) y entorno (--dart-define=ENV=) de la
  // compilación. Una combinación que no debe llegar a un usuario no arranca:
  // enseña el motivo en vez de una pantalla en blanco.
  final CityConfig cityConfig;
  final AppRepositories? repositories;
  try {
    cityConfig = resolveCityConfig();
    final environment = resolveEnvironment();
    final problems = releaseConfigProblems(
      city: cityConfig,
      environment: environment,
      apiBaseUrl: environment == AppEnvironment.dev
          ? cityConfig.apiBaseUrl
          : resolveApiBaseUrl(cityConfig, environment),
      releaseMode: kReleaseMode,
      isIOS: Platform.isIOS,
      flavor: appFlavor,
    );
    if (problems.isNotEmpty) throw StateError(problems.join('\n\n'));
    repositories = resolveRepositories(cityConfig, environment);
  } on StateError catch (e) {
    debugPrint('${BuildConfigErrorApp.title}: ${e.message}');
    runApp(BuildConfigErrorApp(message: e.message));
    return;
  }

  runApp(
    AparcabicisApp(
      cityConfig: cityConfig,
      repositories: repositories,
    ),
  );
}

/// Fuente de datos según el entorno (`--dart-define=ENV=`): los fakes en `dev`
/// y la API real en `staging` y `prod`. Devuelve null para los fakes, que
/// [AparcabicisApp] monta por defecto.
AppRepositories? resolveRepositories(
  CityConfig city,
  AppEnvironment environment,
) {
  if (environment == AppEnvironment.dev) return null;

  return AppRepositories.api(
    baseUrl: resolveApiBaseUrl(city, environment),
    citySlug: city.cityId,
  );
}

class AparcabicisApp extends StatelessWidget {
  const AparcabicisApp._({
    required this.cityConfig,
    required this.repositories,
    this.biometricAuthenticator,
    this.versionCheckService,
    super.key,
  });

  /// Construye la app para la ciudad del flavor (o la indicada, en tests).
  ///
  /// Sin [repositories], la app trabaja contra el backend simulado: el
  /// [backend] indicado (tests) o uno nuevo con la semilla de la ciudad.
  factory AparcabicisApp({
    Key? key,
    CityConfig? cityConfig,
    FakeBackend? backend,
    AppRepositories? repositories,
    BiometricAuthenticator? biometricAuthenticator,
    VersionCheckService? versionCheckService,
  }) {
    final city = cityConfig ?? resolveCityConfig();
    return AparcabicisApp._(
      key: key,
      cityConfig: city,
      repositories: repositories ??
          AppRepositories.fake(
            backend ??
                FakeBackend(
                  seedParkings: city.seedParkings,
                  // Con --dart-define=FAST_TIMES=true (solo en debug) el
                  // backend simulado sirve tiempos cortos, para ver saltar
                  // los avisos.
                  params: resolveFakeParams(),
                ),
          ),
      biometricAuthenticator: biometricAuthenticator,
      versionCheckService: versionCheckService,
    );
  }

  /// Configuración de la ciudad activa (flavor).
  final CityConfig cityConfig;

  /// Repositorios de la fuente de datos activa (fakes o API).
  final AppRepositories repositories;

  /// Biometría. En producción se resuelve sola (local_auth); en tests se
  /// inyecta una falsa, porque el emulador no tiene huella registrada.
  final BiometricAuthenticator? biometricAuthenticator;

  /// Comprobación de versión. En producción lee la versión instalada con
  /// package_info_plus; en tests se inyecta, porque no hay canal de plataforma
  /// que responda.
  final VersionCheckService? versionCheckService;

  /// Avisos locales de reserva y uso (RF-3.3, RF-4.4).
  static final LocalNotificationsService notifications =
      LocalNotificationsService();

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<CityConfig>.value(value: cityConfig),
        ChangeNotifierProvider(
          create: (_) {
            final auth = AuthProvider(
              authRepository: repositories.auth,
              biometricAuthenticator: biometricAuthenticator,
            );
            // Si el servidor da la sesión por terminada (refresh token
            // revocado o caducado), la app vuelve al login.
            repositories.apiClient?.onSessionExpired = () {
              if (auth.handleSessionExpired()) {
                NavigationService.pushNamedAndClearStack(AppRoutes.login);
              }
            };
            return auth;
          },
        ),
        ChangeNotifierProvider(
          create: (_) => ParkingsProvider(
            parkingsRepository: repositories.parkings,
          ),
        ),
        // Antes que las reservas: su aviso de caducidad lo consulta.
        ChangeNotifierProvider(
          create: (_) => SessionProvider(
            configRepository: repositories.config,
          ),
        ),
        ChangeNotifierProvider(
          create: (context) {
            final reservations = ReservationsProvider(
              reservationsRepository: repositories.reservations,
              accessRepository: repositories.access,
              pendingStore: const StoragePendingReservationStore(),
            );
            // Reserva caducada sin abrir: si el servidor ha suspendido la
            // cuenta, se cierra la sesión y se vuelve al login con el motivo.
            reservations.onReservationExpired = (_) => ReservationExpiryCoordinator(
                  auth: context.read<AuthProvider>(),
                  session: context.read<SessionProvider>(),
                ).onReservationExpired();
            return reservations;
          },
        ),
        // Al cerrarse la sesión, por el camino que sea, se vacía lo que era
        // del usuario. No es perezoso: tiene que estar escuchando desde el
        // arranque.
        Provider<SignOutCleaner>(
          lazy: false,
          create: (context) {
            final reservations = context.read<ReservationsProvider>();
            final session = context.read<SessionProvider>();
            final parkings = context.read<ParkingsProvider>();
            return SignOutCleaner(
              auth: context.read<AuthProvider>(),
              onSignedOut: [
                reservations.clear,
                session.clear,
                parkings.clearUserData,
              ],
            );
          },
          dispose: (_, cleaner) => cleaner.dispose(),
        ),
        // Ajustes: idioma, tema y avisos (RF-6). Cambian la app en caliente.
        ChangeNotifierProvider(
          create: (_) => PreferencesProvider(
            preferencesRepository: repositories.preferences,
          ),
        ),
        // Comprobación de versión en el arranque (RF-A.2): POST /check_version.
        Provider<VersionCheckService>(
          create: (_) =>
              versionCheckService ??
              VersionCheckService(configRepository: repositories.config),
        ),
      ],
      // El idioma y el tema se leen aquí arriba: cambiarlos en Ajustes
      // reconstruye la app entera, sin reiniciar.
      child: Consumer<PreferencesProvider>(
        builder: (context, preferences, _) => Platform.isIOS
            ? _buildCupertinoApp(preferences)
            : _buildMaterialApp(preferences),
      ),
    );
  }

  Widget _buildCupertinoApp(PreferencesProvider preferences) {
    return CupertinoApp(
      locale: preferences.locale,
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      navigatorKey: NavigationService.navigatorKey,
      navigatorObservers: [DiagNavigatorObserver()],

      // Bloqueo biométrico: exige huella al volver del segundo plano (RF-1.6).
      builder: (context, child) => AppLockGate(
        child: NotificationsSync(
          notifications: notifications,
          child: child ?? const SizedBox.shrink(),
        ),
      ),

      // Localization
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: cityConfig.supportedLocales,

      // Cupertino Theme
      theme: AdaptiveTheme.getCupertinoTheme(
        brightness: AdaptiveTheme.cupertinoBrightnessFor(preferences.themeMode),
      ),

      // Routes
      initialRoute: '/',
      onGenerateRoute: instantRoute,
      routes: {
        '/': (context) => const SplashScreen(),
        AppRoutes.history: (context) => const HistoryScreen(),
        AppRoutes.profile: (context) => const ProfileScreen(),
        AppRoutes.settings: (context) => const SettingsScreen(),
        AppRoutes.help: (context) => const HelpScreen(),
        AppRoutes.createUser: (context) => const CreateUserScreen(),
        AppRoutes.changePassword: (context) => const ChangePasswordScreen(),
        AppRoutes.deleteUser: (context) => const DeleteUserScreen(),
        AppRoutes.sendPassword: (context) => const SendPasswordScreen(),
      },
    );
  }

  Widget _buildMaterialApp(PreferencesProvider preferences) {
    return MaterialApp(
      locale: preferences.locale,
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      navigatorKey: NavigationService.navigatorKey,
      navigatorObservers: [DiagNavigatorObserver()],

      // Bloqueo biométrico: exige huella al volver del segundo plano (RF-1.6).
      builder: (context, child) => AppLockGate(
        child: NotificationsSync(
          notifications: notifications,
          child: child ?? const SizedBox.shrink(),
        ),
      ),

      // Localization
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: cityConfig.supportedLocales,

      // Material Theme
      theme: AdaptiveTheme.getMaterialTheme(),
      darkTheme: AdaptiveTheme.getMaterialTheme(isDark: true),
      themeMode: preferences.themeMode,

      // Routes
      initialRoute: '/',
      onGenerateRoute: instantRoute,
      routes: {
        '/': (context) => const SplashScreen(),
        AppRoutes.history: (context) => const HistoryScreen(),
        AppRoutes.profile: (context) => const ProfileScreen(),
        AppRoutes.settings: (context) => const SettingsScreen(),
        AppRoutes.help: (context) => const HelpScreen(),
        AppRoutes.createUser: (context) => const CreateUserScreen(),
        AppRoutes.changePassword: (context) => const ChangePasswordScreen(),
        AppRoutes.deleteUser: (context) => const DeleteUserScreen(),
        AppRoutes.sendPassword: (context) => const SendPasswordScreen(),
      },
    );
  }
}

/// Rutas de las tres pantallas entre las que la app salta vaciando la pila:
/// login, lista y reserva.
///
/// Entran sin animación. Lista y reserva llevan un mapa nativo de Google, y
/// animar la entrada de una pantalla mientras sale otra con mapa (o dos mapas
/// a la vez) se ve en Android como parpadeo. Las demás pantallas siguen en
/// `routes`, con la transición de la plataforma.
Route<dynamic>? instantRoute(RouteSettings settings) {
  final Widget screen;
  switch (settings.name) {
    case AppRoutes.login:
      screen = const LoginScreen();
    case AppRoutes.main:
      screen = const MainScreen();
    case AppRoutes.activeReservation:
      screen = const ActiveReservationScreen();
    default:
      return null;
  }

  return PageRouteBuilder<void>(
    settings: settings,
    pageBuilder: (_, _, _) => screen,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
  );
}
