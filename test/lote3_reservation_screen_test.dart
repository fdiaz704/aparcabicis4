// test/lote3_reservation_screen_test.dart
//
// Regresiones del lote 3 en la pantalla de la reserva: reserva vencida a la
// espera del servidor, confirmación al finalizar el uso, salida de la pantalla
// sin navegar desde el build y mapa de cabecera que no se reconstruye.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/config/cities/demo.dart';
import 'package:aparcabicis4/config/city_config.dart';
import 'package:aparcabicis4/l10n/app_localizations.dart';
import 'package:aparcabicis4/models/access_result.dart';
import 'package:aparcabicis4/models/reservation.dart';
import 'package:aparcabicis4/providers/parkings_provider.dart';
import 'package:aparcabicis4/providers/reservations_provider.dart';
import 'package:aparcabicis4/repositories/access_repository.dart';
import 'package:aparcabicis4/repositories/fake/fake_access_repository.dart';
import 'package:aparcabicis4/repositories/fake/fake_backend.dart';
import 'package:aparcabicis4/repositories/fake/fake_parkings_repository.dart';
import 'package:aparcabicis4/repositories/fake/fake_reservations_repository.dart';
import 'package:aparcabicis4/repositories/repository_exception.dart';
import 'package:aparcabicis4/repositories/reservations_repository.dart';
import 'package:aparcabicis4/screens/main/active_reservation_screen.dart';
import 'package:aparcabicis4/services/navigation_service.dart';
import 'package:aparcabicis4/services/server_clock.dart';
import 'package:aparcabicis4/services/storage_service.dart';
import 'package:aparcabicis4/utils/constants.dart';
import 'package:aparcabicis4/widgets/parkings_load_error.dart';

const Size _phone = Size(400, 900);

/// Cuenta las órdenes de apertura que llegan al servidor.
class _CountingAccess implements AccessRepository {
  _CountingAccess(this._inner);

  final AccessRepository _inner;
  int opens = 0;

  @override
  Future<AccessResult> openDoor(String reservationId) {
    opens++;
    return _inner.openDoor(reservationId);
  }
}

/// Reservas del backend simulado, con la consulta de la reserva en curso
/// cortable para simular que el móvil se queda sin red.
class _CuttableReservations implements ReservationsRepository {
  _CuttableReservations(this._inner);

  final ReservationsRepository _inner;
  bool offline = false;

  @override
  Future<Reservation?> getCurrentReservation() {
    if (offline) {
      throw const RepositoryException(
        RepositoryErrorCodes.networkError,
        'sin red',
      );
    }
    return _inner.getCurrentReservation();
  }

  @override
  Future<Reservation> createReservation(String parkingId) =>
      _inner.createReservation(parkingId);

  @override
  Future<Reservation> cancelReservation(String reservationId) =>
      _inner.cancelReservation(reservationId);

  @override
  Future<Reservation> checkout(String reservationId) =>
      _inner.checkout(reservationId);

  @override
  Future<List<Reservation>> getHistory() => _inner.getHistory();
}

void main() {
  late FakeBackend backend;
  late ReservationsProvider reservations;
  late ParkingsProvider parkings;
  late _CountingAccess access;
  late _CuttableReservations repository;
  late ServerClock clock;

  /// Mensajes enviados al mapa nativo, por nombre de método.
  late List<String> mapCalls;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await StorageService.initialize();
    mapCalls = [];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .allMessagesHandler = (channel, handler, message) async {
      const codec = StandardMethodCodec();
      if (channel == SystemChannels.platform_views.name) {
        final call = codec.decodeMethodCall(message);
        return codec.encodeSuccessEnvelope(call.method == 'create' ? 1 : null);
      }
      if (channel.startsWith('plugins.flutter.io/google_maps')) {
        mapCalls.add(codec.decodeMethodCall(message).method);
        return codec.encodeSuccessEnvelope(null);
      }
      return handler?.call(message);
    };
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger.allMessagesHandler = null);

    backend = FakeBackend(
      seedParkings: demoCity.seedParkings,
      latency: Duration.zero,
    );
    clock = ServerClock();
    access = _CountingAccess(FakeAccessRepository(backend));
    repository = _CuttableReservations(FakeReservationsRepository(backend));
    reservations = ReservationsProvider(
      reservationsRepository: repository,
      accessRepository: access,
      clock: clock,
    );
    parkings = ParkingsProvider(
      parkingsRepository: FakeParkingsRepository(backend),
    );
  });

  Future<AppLocalizations> pumpScreen(
    WidgetTester tester, {
    bool inUse = false,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = _phone;
    addTearDown(tester.view.reset);

    await tester.runAsync(() async {
      await parkings.refresh();
      await reservations.createReservation(demoCity.seedParkings.first);
      if (inUse) await reservations.openDoor();
    });
    access.opens = 0;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<CityConfig>.value(value: demoCity),
          ChangeNotifierProvider.value(value: reservations),
          ChangeNotifierProvider.value(value: parkings),
        ],
        child: MaterialApp(
          navigatorKey: NavigationService.navigatorKey,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          initialRoute: AppRoutes.activeReservation,
          routes: {
            AppRoutes.activeReservation: (_) => const ActiveReservationScreen(),
            AppRoutes.main: (_) => const Scaffold(body: Text('LISTA')),
          },
        ),
      ),
    );
    await tester.pump();

    return AppLocalizations.of(
      tester.element(find.byType(ActiveReservationScreen)),
    );
  }

  /// Deja correr E/S real del backend simulado y repinta.
  Future<void> letRun(WidgetTester tester, [int ms = 50]) async {
    await tester.runAsync(
      () => Future<void>.delayed(Duration(milliseconds: ms)),
    );
    await tester.pump();
  }

  bool isEnabled(WidgetTester tester, String label) {
    final button = tester.widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text(label),
        matching: find.bySubtype<ButtonStyleButton>(),
      ),
    );
    return button.onPressed != null;
  }

  group('cuenta atrás a cero (A-15)', () {
    testWidgets(
        'en vez del contador parado se dice «Reserva vencida, comprobando» '
        'y no se puede abrir ni cancelar', (tester) async {
      // No se deja contestar al servidor: se mira el estado intermedio.
      repository.offline = true;
      final l10n = await pumpScreen(tester);
      expect(find.text(l10n.activeReservationTimeLeft), findsOneWidget);
      expect(isEnabled(tester, l10n.activeOpenDoor), isTrue);

      // La cuenta llega a cero (el servidor va 31 minutos por delante).
      clock.offsetForTesting = const Duration(minutes: 31);
      expect(reservations.awaitingExpiryVerdict, isTrue);
      // El contador de la app avisa una sola vez de que ha llegado a cero.
      var notified = 0;
      reservations.addListener(() => notified++);
      await letRun(tester, 3200);

      expect(find.text(l10n.activeReservationOverTitle), findsOneWidget);
      expect(find.text(l10n.activeReservationTimeLeft), findsNothing);
      expect(isEnabled(tester, l10n.activeOpenDoor), isFalse);
      expect(isEnabled(tester, l10n.activeCancelReservation), isFalse);
      // Un aviso al llegar a cero y otro al saber que no hay red: no uno por
      // segundo.
      expect(notified, 2);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('sin red lo dice, y al volver la red sigue lo que diga el '
        'servidor', (tester) async {
      repository.offline = true;
      final l10n = await pumpScreen(tester);
      clock.offsetForTesting = const Duration(minutes: 31);
      await letRun(tester, 1300);

      expect(reservations.expiryCheckOffline, isTrue);
      expect(find.text(l10n.activeReservationOverOffline), findsOneWidget);
      expect(find.text(l10n.activeReservationOverChecking), findsNothing);

      // Vuelve la red y el servidor dice que la reserva sigue vigente: el
      // reloj de la app estaba mal, manda el servidor.
      clock.offsetForTesting = Duration.zero;
      repository.offline = false;
      await letRun(tester, ReservationsProvider.expiryPollInterval.inMilliseconds + 1300);

      expect(reservations.awaitingExpiryVerdict, isFalse);
      expect(find.text(l10n.activeReservationTimeLeft), findsOneWidget);
      expect(isEnabled(tester, l10n.activeOpenDoor), isTrue);

      await tester.pumpWidget(const SizedBox());
    });
  });

  group('finalizar uso (A-18)', () {
    testWidgets('«Finalizar uso» pide confirmación antes de abrir la puerta',
        (tester) async {
      final l10n = await pumpScreen(tester, inUse: true);

      await tester.tap(find.text(l10n.activeFinishUsage));
      await tester.pumpAndSettle();

      expect(find.text(l10n.activeFinishConfirmTitle), findsOneWidget);
      expect(access.opens, 0, reason: 'la puerta no se abre sin confirmar');

      await tester.tap(find.text(l10n.activeFinishKeepUsing));
      await tester.pumpAndSettle();
      await letRun(tester);

      expect(access.opens, 0);
      expect(reservations.activeReservation?.status, ReservationStatus.active);
      expect(find.text(l10n.activeFinalInstructions), findsNothing);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
        'tras abrir, el modal solo se cierra por sus botones y «Seguir '
        'usando» no termina el uso', (tester) async {
      final l10n = await pumpScreen(tester, inUse: true);

      await tester.tap(find.text(l10n.activeFinishUsage));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, l10n.activeOpenDoor).last);
      await tester.pumpAndSettle();
      await letRun(tester);

      expect(access.opens, 1);
      expect(find.text(l10n.activeFinalInstructions), findsOneWidget);

      // Tocar fuera del cuadro ya no da el uso por terminado.
      await tester.tapAt(const Offset(10, 10));
      await letRun(tester);
      expect(find.text(l10n.activeFinalInstructions), findsOneWidget);
      expect(reservations.activeReservation?.status, ReservationStatus.active);

      await tester.tap(find.text(l10n.activeFinishKeepUsing));
      await letRun(tester);

      expect(find.text(l10n.activeFinalInstructions), findsNothing);
      expect(reservations.activeReservation?.status, ReservationStatus.active);
      expect(find.text('LISTA'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      // El contador del uso se arrancó dentro del test: se para.
      reservations.dispose();
    });

    testWidgets('«He retirado mi vehículo» termina el uso y vuelve a la lista',
        (tester) async {
      final l10n = await pumpScreen(tester, inUse: true);

      await tester.tap(find.text(l10n.activeFinishUsage));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, l10n.activeOpenDoor).last);
      await tester.pumpAndSettle();
      await letRun(tester);
      await tester.tap(find.text(l10n.activeFinishVehicleRemoved));
      await letRun(tester);
      await tester.pumpAndSettle();

      expect(reservations.hasActiveReservation, isFalse);
      expect(find.text('LISTA'), findsOneWidget);
    });
  });

  group('pantalla (P-05, P-06, A-21)', () {
    testWidgets(
        'si la reserva termina por otro canal se va a la lista sin esperar a '
        'que la pantalla se repinte', (tester) async {
      await pumpScreen(tester);

      // El servidor la cancela y la app se entera al sincronizar.
      await tester.runAsync(() async {
        await backend.cancelReservation(reservations.activeReservation!.id);
        await reservations.syncCurrent();
      });
      // La navegación se pidió al saberlo: el primer fotograma ya es la
      // lista. Navegando desde el build hacía falta uno más.
      await tester.pump();

      // (Fuera de escena en su primer fotograma, mientras se preparan las
      // transiciones; ya está en el árbol.)
      expect(find.text('LISTA', skipOffstage: false), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('LISTA'), findsOneWidget);
      expect(find.byType(ActiveReservationScreen), findsNothing);
    });

    testWidgets('el mapa de cabecera no se reenvía al repintar la cuenta atrás',
        (tester) async {
      await pumpScreen(tester);
      await tester.pump();
      mapCalls.clear();

      // Diez repintados como los del contador, sin que cambie ningún dato.
      for (var i = 0; i < 10; i++) {
        // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
        reservations.notifyListeners();
        await tester.pump();
      }

      expect(mapCalls, isEmpty);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('el aviso y la barra usan la ventana de la reserva, no 30 fijos',
        (tester) async {
      final l10n = await pumpScreen(tester);
      final reservation = reservations.activeReservation!;
      final window =
          reservation.expiresAt.difference(reservation.createdAt).inMinutes;

      expect(find.text(l10n.activeInstructionsReserved(window)), findsOneWidget);
      final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, closeTo(1.0, 0.01));

      await tester.pumpWidget(const SizedBox());
    });
  });

  group('lista de aparcamientos (A-12)', () {
    testWidgets('el aviso de carga fallida reintenta la carga', (tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [ChangeNotifierProvider.value(value: parkings)],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: ParkingsLoadError()),
          ),
        ),
      );
      final l10n =
          AppLocalizations.of(tester.element(find.byType(ParkingsLoadError)));
      expect(find.text(l10n.parkingsLoadErrorTitle), findsOneWidget);
      expect(parkings.parkings, isEmpty);

      await tester.tap(find.text(l10n.parkingsLoadErrorRetry));
      await tester.pump(const Duration(milliseconds: 10));
      await letRun(tester);
      await tester.pump(const Duration(milliseconds: 10));

      expect(parkings.parkings, isNotEmpty);
    });
  });
}
