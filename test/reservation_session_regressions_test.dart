// test/reservation_session_regressions_test.dart
// Caminos en los que una reserva caducada o un uso activo acababan donde no
// debían, y limpieza de los datos del usuario al cerrar sesión. Cada test
// reproduce un defecto encontrado en la auditoría de diciembre de 2026.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/config/cities/demo.dart';
import 'package:aparcabicis4/main.dart';
import 'package:aparcabicis4/models/login_notice.dart';
import 'package:aparcabicis4/models/reservation.dart';
import 'package:aparcabicis4/models/user.dart';
import 'package:aparcabicis4/providers/auth_provider.dart';
import 'package:aparcabicis4/providers/parkings_provider.dart';
import 'package:aparcabicis4/providers/reservations_provider.dart';
import 'package:aparcabicis4/providers/session_provider.dart';
import 'package:aparcabicis4/repositories/fake/fake_access_repository.dart';
import 'package:aparcabicis4/repositories/fake/fake_backend.dart';
import 'package:aparcabicis4/repositories/fake/fake_reservations_repository.dart';
import 'package:aparcabicis4/repositories/repository_exception.dart';
import 'package:aparcabicis4/repositories/reservations_repository.dart';
import 'package:aparcabicis4/screens/login/login_screen.dart';
import 'package:aparcabicis4/screens/main/active_reservation_screen.dart';
import 'package:aparcabicis4/screens/main/main_screen.dart';
import 'package:aparcabicis4/services/navigation_service.dart';
import 'package:aparcabicis4/services/pending_reservation_store.dart';
import 'package:aparcabicis4/services/storage_service.dart';
import 'package:aparcabicis4/utils/constants.dart';

import 'support/version_check_doubles.dart';

const Duration kPastWindow = Duration(minutes: 31);
const Duration kResync = Duration(milliseconds: 100);

/// Repositorio de reservas que puede quedarse sin red y cuenta las llamadas.
class _FlakyReservations implements ReservationsRepository {
  _FlakyReservations(this._inner);
  final ReservationsRepository _inner;
  bool offline = false;
  bool historyFails = false;
  int cancelCalls = 0;
  int createCalls = 0;

  @override
  Future<Reservation?> getCurrentReservation() async {
    if (offline) throw Exception('sin red');
    return _inner.getCurrentReservation();
  }

  @override
  Future<Reservation> createReservation(String parkingId) async {
    createCalls++;
    // Cede el turno: deja que un segundo toque llegue con la primera en vuelo.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return _inner.createReservation(parkingId);
  }

  @override
  Future<Reservation> cancelReservation(String reservationId) {
    cancelCalls++;
    return _inner.cancelReservation(reservationId);
  }

  @override
  Future<Reservation> checkout(String reservationId) =>
      _inner.checkout(reservationId);

  @override
  Future<List<Reservation>> getHistory() async {
    if (offline || historyFails) throw Exception('sin red');
    return _inner.getHistory();
  }
}

void main() {
  late DateTime Function() serverClock;

  void mockPlatform() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .allMessagesHandler = (channel, handler, message) async {
      const codec = StandardMethodCodec();
      if (channel == SystemChannels.platform_views.name) {
        final call = codec.decodeMethodCall(message);
        return codec.encodeSuccessEnvelope(call.method == 'create' ? 1 : null);
      }
      if (channel.startsWith('plugins.flutter.io/google_maps')) {
        return codec.encodeSuccessEnvelope(null);
      }
      return handler?.call(message);
    };
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger.allMessagesHandler = null);
  }

  /// Sesión guardada con «Recuérdame». [prefs] añade preferencias previas.
  Future<void> givenASavedSession([Map<String, Object> prefs = const {}]) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      AppConstants.prefKeyRememberMe: 'true',
      AppConstants.prefKeyEmail: 'a@b.com',
      ...prefs,
    });
    FlutterSecureStorage.setMockInitialValues({
      'session_token': 'token',
      'refresh_token': 'refresh',
    });
    await StorageService.initialize();
  }

  setUp(() async {
    await givenASavedSession();
    serverClock = DateTime.now;
    mockPlatform();
  });

  FakeBackend newBackend({Duration? sanction, Duration latency = Duration.zero}) =>
      FakeBackend(
        seedParkings: demoCity.seedParkings,
        latency: latency,
        expirySanction: sanction,
        clock: () => serverClock(),
      )..currentUser = const User(email: 'a@b.com');

  Future<void> pumpApp(WidgetTester tester, FakeBackend backend) async {
    await tester.pumpWidget(AparcabicisApp(
      cityConfig: demoCity,
      backend: backend,
      versionCheckService: upToDateVersionCheck(backend),
    ));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  /// Deja correr el trabajo asíncrono real y repinta, a pasos cortos.
  Future<void> letRun(WidgetTester tester, {int steps = 10}) async {
    for (var i = 0; i < steps; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  // ---------------------------------------------------------- caducidad ----

  testWidgets(
      'caducada en el servidor y el usuario pulsa «Cancelar reserva» antes '
      'del sondeo: acaba en el login con el aviso, no en la lista',
      (tester) async {
    final backend = newBackend(sanction: const Duration(hours: 48));
    await pumpApp(tester, backend);
    expect(find.byType(MainScreen), findsOneWidget);
    final reservations =
        tester.element(find.byType(MainScreen)).read<ReservationsProvider>();
    final auth =
        tester.element(find.byType(MainScreen)).read<AuthProvider>();

    await tester.runAsync(
      () => reservations.createReservation(demoCity.seedParkings.first),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(ActiveReservationScreen), findsOneWidget);

    // El servidor la da por caducada mientras en la app la cuenta atrás sigue
    // corriendo (un operador la acorta, o el sondeo aún no ha pasado). Con la
    // cuenta a cero el botón ya no se puede pulsar.
    serverClock = () => DateTime.now().add(kPastWindow);

    final cancel = find.text('Cancelar reserva');
    await tester.ensureVisible(cancel);
    await tester.tap(cancel);
    await letRun(tester);
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(MainScreen), findsNothing);
    expect(find.text('Reserva caducada'), findsOneWidget);
    expect(auth.isLoggedIn, isFalse);
    expect(reservations.hasActiveReservation, isFalse);
    expect(backend.accountSuspendedUntil, isNotNull);
  });

  testWidgets(
      'la reserva caduca con la app cerrada: al reabrir se va al login con '
      'el aviso y la sesión cerrada', (tester) async {
    final backend = newBackend(sanction: const Duration(hours: 48));
    // Reserva hecha en una ejecución anterior; ya vencida al reabrir.
    serverClock = () => DateTime.now().subtract(kPastWindow);
    late Reservation previous;
    await tester.runAsync(() async {
      previous =
          await backend.createReservation(demoCity.seedParkings.first.id);
    });
    serverClock = DateTime.now;
    // La app la había visto y anotado antes de cerrarse.
    await givenASavedSession({
      AppConstants.prefKeyPendingReservationId: previous.id,
    });

    await pumpApp(tester, backend);
    await letRun(tester);
    await tester.pumpAndSettle();

    final auth = NavigationService.context!.read<AuthProvider>();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(MainScreen), findsNothing);
    expect(find.text('Reserva caducada'), findsOneWidget);
    expect(auth.isLoggedIn, isFalse);
    // Avisado una vez: la anotación no se queda para repetirlo.
    expect(
      StorageService.getString(AppConstants.prefKeyPendingReservationId),
      isNull,
    );
  });

  testWidgets(
      'una reserva anotada que el usuario canceló por otro canal no se toma '
      'por caducada: se entra a la lista sin aviso', (tester) async {
    final backend = newBackend(sanction: const Duration(hours: 48));
    late Reservation previous;
    await tester.runAsync(() async {
      previous =
          await backend.createReservation(demoCity.seedParkings.first.id);
      await backend.cancelReservation(previous.id);
    });
    await givenASavedSession({
      AppConstants.prefKeyPendingReservationId: previous.id,
    });

    await pumpApp(tester, backend);
    await letRun(tester);
    await tester.pumpAndSettle();

    expect(find.byType(MainScreen), findsOneWidget);
    expect(find.text('Reserva caducada'), findsNothing);
    expect(
      StorageService.getString(AppConstants.prefKeyPendingReservationId),
      isNull,
    );
  });

  // ------------------------------------------ consulta fallida y reintento ----

  test(
      'arranque sin cobertura con un uso en curso: no se da por hecho que no '
      'hay reserva y, al volver la red, se recupera sola', () async {
    final backend = newBackend();
    final repo = _FlakyReservations(FakeReservationsRepository(backend));
    final created =
        await backend.createReservation(demoCity.seedParkings.first.id);
    await backend.openDoor(created.id); // uso en curso

    final provider = ReservationsProvider(
      reservationsRepository: repo,
      accessRepository: FakeAccessRepository(backend),
      resyncInterval: kResync,
    );
    addTearDown(provider.dispose);

    repo.offline = true; // p. ej. dentro del aparcamiento, sin cobertura
    await provider.initialize();
    expect(provider.hasActiveReservation, isFalse);
    expect(provider.currentSyncFailed, isTrue);

    repo.offline = false; // vuelve la cobertura
    await Future<void>.delayed(kResync * 3);

    expect(provider.currentSyncFailed, isFalse);
    expect(provider.activeReservation?.status, ReservationStatus.active);
  });

  test(
      'si reservar devuelve RESERVATION_CONFLICT, la app se trae la reserva '
      'que el servidor ya tenía', () async {
    final backend = newBackend();
    final repo = _FlakyReservations(FakeReservationsRepository(backend));
    await backend.createReservation(demoCity.seedParkings.first.id);

    final provider = ReservationsProvider(
      reservationsRepository: repo,
      accessRepository: FakeAccessRepository(backend),
      // Sin reintento automático: lo que se prueba es el conflicto.
      resyncInterval: const Duration(hours: 1),
    );
    addTearDown(provider.dispose);
    repo.offline = true;
    await provider.initialize();
    repo.offline = false;
    expect(provider.hasActiveReservation, isFalse);

    final code = await provider.createReservation(demoCity.seedParkings.last);

    expect(code, 'RESERVATION_CONFLICT');
    expect(provider.hasActiveReservation, isTrue);
    expect(provider.activeReservation!.parkingId, demoCity.seedParkings.first.id);
  });

  test(
      'si la consulta de la reserva falla, se adopta la que trae el bootstrap; '
      'si la consulta fue bien, el bootstrap no la pisa', () async {
    final backend = newBackend();
    final repo = _FlakyReservations(FakeReservationsRepository(backend));
    final fromBootstrap =
        await backend.createReservation(demoCity.seedParkings.first.id);

    final provider = ReservationsProvider(
      reservationsRepository: repo,
      accessRepository: FakeAccessRepository(backend),
      resyncInterval: const Duration(hours: 1),
    );
    addTearDown(provider.dispose);

    repo.offline = true;
    await provider.initialize();
    provider.seedFromBootstrap(fromBootstrap);
    expect(provider.activeReservation?.id, fromBootstrap.id);

    // Consulta correcta y sin reserva: un bootstrap viejo no la resucita.
    repo.offline = false;
    await backend.cancelReservation(fromBootstrap.id);
    await provider.syncCurrent();
    expect(provider.hasActiveReservation, isFalse);
    provider.seedFromBootstrap(fromBootstrap);
    expect(provider.hasActiveReservation, isFalse);
  });

  test(
      'sin sesión (UNAUTHENTICATED) la consulta fallida no se reintenta', () async {
    final backend = newBackend();
    final repo = _SignedOutReservations();
    final provider = ReservationsProvider(
      reservationsRepository: repo,
      accessRepository: FakeAccessRepository(backend),
      resyncInterval: kResync,
    );
    addTearDown(provider.dispose);

    expect(await provider.syncCurrent(), isFalse);
    final callsAfterFirst = repo.calls;
    await Future<void>.delayed(kResync * 3);

    expect(repo.calls, callsAfterFirst);
  });

  // ------------------------------------------------- anotación pendiente ----

  test(
      'la reserva sin abrir queda anotada al crearla y se borra al abrirla o '
      'cancelarla', () async {
    final backend = newBackend();
    final store = MemoryPendingReservationStore();
    final provider = ReservationsProvider(
      reservationsRepository: FakeReservationsRepository(backend),
      accessRepository: FakeAccessRepository(backend),
      pendingStore: store,
    );
    addTearDown(provider.dispose);

    expect(await provider.createReservation(demoCity.seedParkings.first), isNull);
    expect(store.read(), provider.activeReservation!.id);

    expect((await provider.openDoor()).isOpened, isTrue);
    expect(store.read(), isNull);

    expect(await provider.finishUsage(), isTrue);
    expect(await provider.createReservation(demoCity.seedParkings.first), isNull);
    expect(store.read(), isNotNull);
    expect(await provider.cancelReservation(), isTrue);
    expect(store.read(), isNull);
  });

  // ------------------------------------------------------ cierre de sesión ----

  testWidgets(
      'cerrar sesión con una reserva en pantalla vacía reserva, historial y '
      'perfil, y para su reloj', (tester) async {
    final backend = newBackend();
    await pumpApp(tester, backend);
    final context = tester.element(find.byType(MainScreen));
    final reservations = context.read<ReservationsProvider>();
    final session = context.read<SessionProvider>();
    final parkings = context.read<ParkingsProvider>();
    final auth = context.read<AuthProvider>();

    await tester.runAsync(() async {
      await parkings.toggleFavorite(demoCity.seedParkings.first.id);
      await reservations.createReservation(demoCity.seedParkings.first);
    });
    await tester.pump();
    await tester.pump();
    expect(find.byType(ActiveReservationScreen), findsOneWidget);
    expect(session.bootstrap, isNotNull);
    expect(parkings.favoriteParkings, isNotEmpty);

    // Cualquier camino de cierre pasa por AuthProvider: aquí, el que usa el
    // bloqueo biométrico («Usar contraseña»).
    await tester.runAsync(() => auth.logout(offerBiometricRelogin: false));
    NavigationService.pushNamedAndClearStack(AppRoutes.login);
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(MainScreen), findsNothing);
    expect(reservations.hasActiveReservation, isFalse);
    expect(reservations.reservationHistory, isEmpty);
    expect(reservations.signedOut, isTrue);
    expect(session.bootstrap, isNull);
    expect(parkings.favoriteParkings, isEmpty);

    // El reloj de la reserva ya no corre: nadie notifica pasado un segundo.
    var notifications = 0;
    void count() => notifications++;
    reservations.addListener(count);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1200)),
    );
    reservations.removeListener(count);
    expect(notifications, 0);
  });

  testWidgets(
      'pedir el login con un aviso estando ya en el login lo sustituye y el '
      'aviso se ve', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await StorageService.initialize();
    final backend = FakeBackend(
      seedParkings: demoCity.seedParkings,
      latency: Duration.zero,
    );
    await pumpApp(tester, backend);
    expect(find.byType(LoginScreen), findsOneWidget);
    final first = tester.state(find.byType(LoginScreen));

    // Sin argumentos y ya en el login: no se apila otra copia.
    NavigationService.pushNamedAndClearStack(AppRoutes.login);
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(LoginScreen)), same(first));

    NavigationService.pushNamedAndClearStack(
      AppRoutes.login,
      arguments: const LoginNotice.reservationExpired(),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Reserva caducada'), findsOneWidget);
  });

  // ------------------------------------------------------- doble toque ----

  testWidgets(
      'doble toque en «Cancelar reserva»: una sola cancelación y ningún '
      'aviso de error', (tester) async {
    final backend = newBackend(latency: const Duration(milliseconds: 60));
    await pumpApp(tester, backend);
    await letRun(tester, steps: 20);
    expect(find.byType(MainScreen), findsOneWidget);
    final reservations =
        tester.element(find.byType(MainScreen)).read<ReservationsProvider>();
    await tester.runAsync(
      () => reservations.createReservation(demoCity.seedParkings.first),
    );
    await letRun(tester, steps: 5);
    expect(find.byType(ActiveReservationScreen), findsOneWidget);

    final cancel = find.text('Cancelar reserva');
    await tester.ensureVisible(cancel);
    await tester.tap(cancel);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.tap(cancel, warnIfMissed: false);

    final seen = <String>{};
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 25));
      for (final element in find.byType(SnackBar).evaluate()) {
        final content = (element.widget as SnackBar).content;
        if (content is Text) seen.add(content.data ?? '');
      }
    }

    expect(seen, {'Reserva cancelada'});
    expect(backend.history.map((r) => r.status), [ReservationStatus.cancelled]);
    expect(find.byType(MainScreen), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  test('dos «Reservar» seguidos lanzan una sola petición', () async {
    final backend = newBackend();
    final repo = _FlakyReservations(FakeReservationsRepository(backend));
    final provider = ReservationsProvider(
      reservationsRepository: repo,
      accessRepository: FakeAccessRepository(backend),
    );
    addTearDown(provider.dispose);

    final first = provider.createReservation(demoCity.seedParkings.first);
    expect(provider.isCreatingReservation, isTrue);
    final second = provider.createReservation(demoCity.seedParkings.first);

    expect(await first, isNull);
    await second;
    expect(repo.createCalls, 1);
    expect(provider.isCreatingReservation, isFalse);
    expect(provider.hasActiveReservation, isTrue);
  });
}

/// Repositorio sin sesión: toda consulta responde UNAUTHENTICATED.
class _SignedOutReservations implements ReservationsRepository {
  int calls = 0;

  static const _error = RepositoryException(
    RepositoryErrorCodes.unauthenticated,
    'No hay sesión iniciada.',
  );

  @override
  Future<Reservation?> getCurrentReservation() async {
    calls++;
    throw _error;
  }

  @override
  Future<Reservation> createReservation(String parkingId) async => throw _error;

  @override
  Future<Reservation> cancelReservation(String reservationId) async =>
      throw _error;

  @override
  Future<Reservation> checkout(String reservationId) async => throw _error;

  @override
  Future<List<Reservation>> getHistory() async => throw _error;
}
