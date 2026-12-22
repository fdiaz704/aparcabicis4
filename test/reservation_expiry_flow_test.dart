// test/reservation_expiry_flow_test.dart
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/config/cities/demo.dart';
import 'package:aparcabicis4/main.dart';
import 'package:aparcabicis4/models/user.dart';
import 'package:aparcabicis4/providers/auth_provider.dart';
import 'package:aparcabicis4/providers/reservations_provider.dart';
import 'package:aparcabicis4/repositories/fake/fake_backend.dart';
import 'package:aparcabicis4/screens/login/login_screen.dart';
import 'package:aparcabicis4/screens/main/active_reservation_screen.dart';
import 'package:aparcabicis4/screens/main/main_screen.dart';
import 'package:aparcabicis4/services/storage_service.dart';
import 'package:aparcabicis4/utils/constants.dart';

import 'support/version_check_doubles.dart';

/// Ventana de llegada ya vencida: la reserva se crea con el reloj del servidor
/// atrasado esto, así que al volver a la hora real lleva un minuto caducada.
const Duration kPastWindow = Duration(minutes: 31);

/// El reloj de la pantalla va a 1 tic por segundo: hay que dejarle dar uno.
const Duration kOneTick = Duration(milliseconds: 1500);

void main() {
  late DateTime Function() serverClock;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      AppConstants.prefKeyRememberMe: 'true',
      AppConstants.prefKeyEmail: 'a@b.com',
    });
    FlutterSecureStorage.setMockInitialValues({
      'session_token': 'token',
      'refresh_token': 'refresh',
    });
    await StorageService.initialize();
    serverClock = DateTime.now;

    // Los mapas son vistas nativas de Google Maps: en tests no hay plataforma
    // que las cree ni que responda a su canal, así que se simulan.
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
  });

  /// Arranca la app con sesión guardada, reserva una plaza y deja la reserva
  /// ya vencida en el servidor. Devuelve el provider de reservas.
  Future<ReservationsProvider> givenAnExpiredReservation(
    WidgetTester tester, {
    required Duration? expirySanction,
  }) async {
    final backend = FakeBackend(
      seedParkings: demoCity.seedParkings,
      latency: Duration.zero,
      expirySanction: expirySanction,
      clock: () => serverClock(),
    )..currentUser = const User(email: 'a@b.com');

    await tester.pumpWidget(AparcabicisApp(
      cityConfig: demoCity,
      backend: backend,
      versionCheckService: upToDateVersionCheck(backend),
    ));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byType(MainScreen), findsOneWidget);

    final reservations =
        tester.element(find.byType(MainScreen)).read<ReservationsProvider>();

    serverClock = () => DateTime.now().subtract(kPastWindow);
    await tester.runAsync(
      () => reservations.createReservation(demoCity.seedParkings.first),
    );
    serverClock = DateTime.now;
    await tester.pumpAndSettle();
    expect(find.byType(ActiveReservationScreen), findsOneWidget);

    return reservations;
  }

  testWidgets(
      'al caducar la reserva con sanción, la app cierra la sesión y vuelve al '
      'login diciendo hasta cuándo queda inactiva la cuenta', (tester) async {
    final reservations = await givenAnExpiredReservation(
      tester,
      expirySanction: const Duration(hours: 48),
    );

    await tester.runAsync(() => Future<void>.delayed(kOneTick));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(MainScreen), findsNothing);
    expect(find.text('Reserva caducada'), findsOneWidget);
    expect(find.textContaining('Tu cuenta queda inactiva hasta el '), findsOneWidget);

    final auth = tester.element(find.byType(LoginScreen)).read<AuthProvider>();
    expect(auth.isLoggedIn, isFalse);
    expect(reservations.hasActiveReservation, isFalse);

    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(find.text('Reserva caducada'), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets(
      'CASO REPORTADO (parpadeo): al cancelar la reserva se pasa a la lista de '
      'un fotograma al siguiente, sin pantalla en blanco ni animación',
      (tester) async {
    final backend = FakeBackend(
      seedParkings: demoCity.seedParkings,
      latency: Duration.zero,
    )..currentUser = const User(email: 'a@b.com');
    await tester.pumpWidget(AparcabicisApp(
      cityConfig: demoCity,
      backend: backend,
      versionCheckService: upToDateVersionCheck(backend),
    ));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    final reservations =
        tester.element(find.byType(MainScreen)).read<ReservationsProvider>();
    await tester.runAsync(
      () => reservations.createReservation(demoCity.seedParkings.first),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ActiveReservationScreen), findsOneWidget);

    final cancel = find.text('Cancelar reserva');
    await tester.ensureVisible(cancel);
    await tester.tap(cancel);

    // Se avanza fotograma a fotograma SIN dejar pasar tiempo: una transición
    // animada no podría terminar, y una pantalla intermedia se vería aquí.
    var sawList = false;
    for (var frame = 0; frame < 20 && !sawList; frame++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(Duration.zero);

      sawList = find.byType(MainScreen).evaluate().isNotEmpty;
      if (!sawList) {
        expect(
          find.text('Cancelar reserva'),
          findsOneWidget,
          reason: 'hasta que entra la lista se sigue viendo la reserva '
              '(fotograma $frame)',
        );
      }
    }

    expect(sawList, isTrue);
    expect(
      find.byType(ActiveReservationScreen),
      findsNothing,
      reason: 'sin animación no queda una pantalla saliendo detrás de la otra',
    );
    expect(find.text('Reserva cancelada'), findsOneWidget);

    // Para que los temporizadores del aviso no queden vivos al acabar.
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets(
      'CASO REPORTADO: al caducar la reserva SIEMPRE se vuelve al login, '
      'también si el servidor no sanciona; el aviso no habla de sanción',
      (tester) async {
    final reservations = await givenAnExpiredReservation(
      tester,
      expirySanction: null,
    );

    await tester.runAsync(() => Future<void>.delayed(kOneTick));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(MainScreen), findsNothing);
    expect(find.text('Reserva caducada'), findsOneWidget);
    expect(
      find.text('Tu reserva ha caducado porque no se abrió la puerta a tiempo.'),
      findsOneWidget,
    );
    expect(find.textContaining('inactiva'), findsNothing);

    final auth = tester.element(find.byType(LoginScreen)).read<AuthProvider>();
    expect(auth.isLoggedIn, isFalse);
    expect(reservations.hasActiveReservation, isFalse);
  });

  testWidgets(
      'al caducar se pasa al login de un fotograma al siguiente: la lista de '
      'estaciones no llega a verse y no hay animación', (tester) async {
    await givenAnExpiredReservation(
      tester,
      expirySanction: const Duration(hours: 48),
    );

    var sawLogin = false;
    for (var frame = 0; frame < 150 && !sawLogin; frame++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(Duration.zero);

      expect(find.byType(MainScreen), findsNothing,
          reason: 'la lista no debe verse al caducar (fotograma $frame)');
      sawLogin = find.byType(LoginScreen).evaluate().isNotEmpty;
    }

    expect(sawLogin, isTrue);
    expect(find.byType(ActiveReservationScreen), findsNothing,
        reason: 'sin animación no queda la reserva saliendo detrás del login');

    await tester.pumpAndSettle();
    expect(find.text('Reserva caducada'), findsOneWidget);
  });
}
