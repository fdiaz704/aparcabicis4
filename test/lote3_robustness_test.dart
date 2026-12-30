// test/lote3_robustness_test.dart
//
// Regresiones del lote 3 que no necesitan pantalla: respuestas del servidor
// imperfectas, horas del historial, reloj del servidor y mensajes de cuenta.
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/models/app_params.dart';
import 'package:aparcabicis4/models/bootstrap_data.dart';
import 'package:aparcabicis4/models/parking.dart';
import 'package:aparcabicis4/models/reservation.dart';
import 'package:aparcabicis4/providers/auth_provider.dart';
import 'package:aparcabicis4/providers/parkings_provider.dart';
import 'package:aparcabicis4/providers/reservations_provider.dart';
import 'package:aparcabicis4/repositories/api/api_parkings_repository.dart';
import 'package:aparcabicis4/repositories/api/api_reservations_repository.dart';
import 'package:aparcabicis4/repositories/fake/fake_access_repository.dart';
import 'package:aparcabicis4/repositories/fake/fake_auth_repository.dart';
import 'package:aparcabicis4/repositories/fake/fake_backend.dart';
import 'package:aparcabicis4/repositories/fake/fake_reservations_repository.dart';
import 'package:aparcabicis4/repositories/repository_exception.dart';
import 'package:aparcabicis4/services/api_client.dart';
import 'package:aparcabicis4/services/local_notifications_service.dart';
import 'package:aparcabicis4/services/server_clock.dart';
import 'package:aparcabicis4/services/storage_service.dart';
import 'package:aparcabicis4/utils/helpers.dart';

import 'support/api_doubles.dart';

Map<String, dynamic> _parkingJson({
  Object? id = '5245',
  Object? available = 3,
  Object? total = 10,
  Object? lat = 39.5764,
  Object? lng = 2.654,
}) =>
    {
      'id': id,
      'name': 'Plaça d\'Espanya',
      'address': 'Plaça d\'Espanya, 1',
      'availableSpots': available,
      'totalSpots': total,
      'lat': lat,
      'lng': lng,
    };

Map<String, dynamic> _reservationJson({
  String id = 'r1',
  String status = 'completed',
  String? checkinAt = '2026-07-10T10:20:00+00:00',
  String? checkoutAt = '2026-07-10T11:20:00+00:00',
}) =>
    {
      'id': id,
      'parkingId': '5245',
      'parkingName': 'Plaça d\'Espanya',
      'status': status,
      'createdAt': '2026-07-10T10:00:00+00:00',
      'expiresAt': '2026-07-10T10:30:00+00:00',
      'checkinAt': checkinAt,
      'maxUntil': null,
      'checkoutAt': checkoutAt,
    };

Matcher _throwsCode(String code) => throwsA(
      isA<RepositoryException>().having((e) => e.code, 'code', code),
    );

class _RecordingScheduler implements NotificationScheduler {
  final Map<int, DateTime> scheduled = {};

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermissions() async => true;

  @override
  Future<void> scheduleAt({
    required int id,
    required DateTime when,
    required String title,
    required String body,
  }) async {
    scheduled[id] = when;
  }

  @override
  Future<void> cancelPending() async => scheduled.clear();
}

final _texts = NotificationTexts(
  reservationWarningTitle: 'a',
  reservationWarningBody: (m) => 'b$m',
  reservationExpiredTitle: 'c',
  reservationExpiredBody: 'd',
  useWarningTitle: 'e',
  useWarningBody: (m) => 'f$m',
  overstayTitle: 'g',
  overstayBody: 'h',
);

void main() {
  late InMemoryTokenStore tokens;

  setUp(() {
    tokens = InMemoryTokenStore(accessToken: 'acc-0', refreshToken: 'ref-0');
    ServerClock.instance.reset();
  });
  tearDown(ServerClock.instance.reset);

  group('respuestas imperfectas del servidor (A-12)', () {
    test('un aparcamiento acepta números como texto o con decimales', () {
      final parking = Parking.fromJson(_parkingJson(
        id: 5245,
        available: '3',
        total: 10.0,
        lat: '39.5764',
        lng: 2,
      ));

      expect(parking.id, '5245');
      expect(parking.availableSpots, 3);
      expect(parking.totalSpots, 10);
      expect(parking.lat, 39.5764);
      expect(parking.lng, 2.0);
    });

    test('sin dato de plazas libres se enseña como completo, no se descarta',
        () {
      final parking = Parking.fromJson(_parkingJson(available: null));
      expect(parking.availableSpots, 0);
    });

    test('un aparcamiento sin coordenadas no se puede pintar: FormatException',
        () {
      expect(
        () => Parking.fromJson(_parkingJson(lat: null)),
        throwsFormatException,
      );
    });

    test('la lista descarta el aparcamiento malo y conserva los demás',
        () async {
      final adapter = StubAdapter(
        (_) => StubResponse(200, [
          _parkingJson(id: '1'),
          _parkingJson(id: '2', lat: null),
          'no soy un objeto',
          _parkingJson(id: '3', available: null),
        ]),
      );
      final repository = ApiParkingsRepository(
        stubbedClient(adapter, tokens),
        citySlug: 'palma',
      );

      final parkings = await repository.getParkings();

      expect([for (final p in parkings) p.id], ['1', '3']);
    });

    test('si no se entiende ningún aparcamiento es un fallo, no una ciudad '
        'vacía', () async {
      final adapter = StubAdapter(
        (_) => StubResponse(200, [_parkingJson(lat: null)]),
      );
      final repository = ApiParkingsRepository(
        stubbedClient(adapter, tokens),
        citySlug: 'palma',
      );

      await expectLater(
        repository.getParkings(),
        _throwsCode(RepositoryErrorCodes.internalError),
      );
    });

    test('una ciudad sin aparcamientos sigue siendo una lista vacía', () async {
      final adapter = StubAdapter((_) => const StubResponse(200, <Object>[]));
      final repository = ApiParkingsRepository(
        stubbedClient(adapter, tokens),
        citySlug: 'palma',
      );

      expect(await repository.getParkings(), isEmpty);
    });

    test('un estado de reserva que esta versión no conoce: FormatException, '
        'no ArgumentError', () {
      expect(
        () => Reservation.fromJson(_reservationJson(status: 'overstayed')),
        throwsFormatException,
      );
    });

    test('el historial descarta el uso que no entiende y conserva el resto',
        () async {
      final adapter = StubAdapter(
        (_) => StubResponse(200, {
          'items': [
            _reservationJson(id: 'a'),
            _reservationJson(id: 'b', status: 'overstayed'),
            _reservationJson(id: 'c', status: 'cancelled', checkinAt: null,
                checkoutAt: null),
          ],
          'total': 3,
        }),
      );
      final repository =
          ApiReservationsRepository(stubbedClient(adapter, tokens));

      final history = await repository.getHistory();

      expect([for (final r in history) r.id], ['a', 'c']);
    });

    test('una reserva en curso ilegible es no saber, no «no hay reserva»',
        () async {
      final adapter = StubAdapter(
        (_) => StubResponse(200, _reservationJson(status: 'overstayed')),
      );
      final repository =
          ApiReservationsRepository(stubbedClient(adapter, tokens));

      await expectLater(
        repository.getCurrentReservation(),
        _throwsCode(RepositoryErrorCodes.internalError),
      );
    });

    test('los parámetros que faltan o llegan mal toman el valor acordado', () {
      final params = AppParams.fromJson({
        'reservationWindowMin': '45',
        'maxUseMin': null,
        'reservationWarningsMin': [10, '5', 'x'],
        'overstayIntervalMin': -3,
      });

      expect(params.reservationWindowMin, 45);
      expect(params.maxUseMin, AppParams.defaults.maxUseMin);
      expect(params.reservationWarningsMin, [10, 5]);
      expect(params.useWarningsMin, AppParams.defaults.useWarningsMin);
      expect(
        params.overstayIntervalMin,
        AppParams.defaults.overstayIntervalMin,
      );
    });

    test('una reserva en curso ilegible no rompe el arranque', () {
      final bootstrap = BootstrapData.fromJson({
        'user': {'email': 'a@b.com'},
        'params': null,
        'stats': <String, dynamic>{},
        'currentReservation': _reservationJson(status: 'overstayed'),
        'account': null,
      });

      expect(bootstrap.currentReservation, isNull);
      expect(bootstrap.params.reservationWindowMin, 30);
    });

    test('si la carga falla, ParkingsProvider lo dice y conserva lo que tenía',
        () async {
      var fail = false;
      final adapter = StubAdapter((request) {
        if (request.path.endsWith('/me/favorites')) {
          return const StubResponse(200, <Object>[]);
        }
        if (fail) throw DioException(requestOptions: RequestOptions());
        return StubResponse(200, [_parkingJson()]);
      });
      final provider = ParkingsProvider(
        parkingsRepository: ApiParkingsRepository(
          stubbedClient(adapter, tokens),
          citySlug: 'palma',
        ),
      );

      await provider.refresh();
      expect(provider.loadFailed, isFalse);
      expect(provider.parkings, hasLength(1));

      fail = true;
      await provider.refresh();
      expect(provider.loadFailed, isTrue);
      expect(provider.parkings, hasLength(1));

      fail = false;
      await provider.refresh();
      expect(provider.loadFailed, isFalse);
    });
  });

  group('historial (A-10)', () {
    test('la duración es la del uso (check-in a checkout), no incluye la '
        'espera', () {
      final used = Reservation.fromJson(_reservationJson());

      expect(used.usageDuration, const Duration(minutes: 60));
      expect(used.durationMinutes, 60);
    });

    test('una reserva cancelada o caducada no tiene duración de uso', () {
      final cancelled = Reservation.fromJson(
        _reservationJson(status: 'cancelled', checkinAt: null, checkoutAt: null),
      );

      expect(cancelled.usageDuration, isNull);
      expect(cancelled.durationMinutes, 0);
    });

    test('las horas se enseñan en la hora del móvil, no en UTC', () async {
      await initializeDateFormatting('es');
      final utc = DateTime.utc(2026, 7, 11, 10);
      final local = utc.toLocal();
      String two(int n) => n.toString().padLeft(2, '0');

      // Con el móvil en Madrid (TZ=Europe/Madrid) son las 12:00, no las 10:00.
      expect(
        AppHelpers.formatDateTime(utc, locale: 'es'),
        '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}',
      );
    });
  });

  group('reloj del servidor (A-16)', () {
    final sent = DateTime(2026, 7, 10, 12);

    test('con el móvil 4 minutos atrasado se adopta el desfase', () {
      final clock = ServerClock()
        ..observe(
          serverDate: sent.add(const Duration(minutes: 4)),
          sentAt: sent,
          receivedAt: sent.add(const Duration(milliseconds: 200)),
        );

      expect(clock.offset.inSeconds, inInclusiveRange(239, 241));
      expect(
        clock.toDeviceTime(sent.add(const Duration(minutes: 30))),
        sent.add(const Duration(minutes: 30)).subtract(clock.offset),
      );
    });

    test('una diferencia de un par de segundos no se corrige', () {
      final clock = ServerClock()
        ..observe(
          serverDate: sent.add(const Duration(seconds: 2)),
          sentAt: sent,
          receivedAt: sent.add(const Duration(milliseconds: 200)),
        );

      expect(clock.offset, Duration.zero);
    });

    test('una respuesta que ha tardado demasiado no sirve para medir', () {
      final clock = ServerClock()
        ..observe(
          serverDate: sent.add(const Duration(minutes: 4)),
          sentAt: sent,
          receivedAt: sent.add(const Duration(seconds: 9)),
        );

      expect(clock.offset, Duration.zero);
    });

    test('si el usuario pone el móvil en hora, el desfase vuelve a cero', () {
      final clock = ServerClock()..offsetForTesting = const Duration(minutes: 4);

      clock.observe(
        serverDate: sent,
        sentAt: sent,
        receivedAt: sent.add(const Duration(milliseconds: 200)),
      );

      expect(clock.offset, Duration.zero);
    });

    test('ApiClient pone el reloj en hora con la cabecera Date', () async {
      final clock = ServerClock();
      final ahead = DateTime.now().toUtc().add(const Duration(minutes: 10));
      final adapter = StubAdapter(
        (_) => StubResponse(
          200,
          const <Object>[],
          {'date': _httpDate(ahead)},
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final client = ApiClient(
        baseUrl: kTestBaseUrl,
        tokens: tokens,
        dio: dio,
        clock: clock,
      );

      await client.get('/parkings');

      expect(clock.offset.inSeconds, inInclusiveRange(595, 605));
    });

    test('una cabecera Date ilegible no cambia nada ni rompe la petición',
        () async {
      final clock = ServerClock();
      final adapter = StubAdapter(
        (_) => const StubResponse(200, <Object>[], {'date': 'ayer por la tarde'}),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final client = ApiClient(
        baseUrl: kTestBaseUrl,
        tokens: tokens,
        dio: dio,
        clock: clock,
      );

      expect(await client.get('/parkings'), isEmpty);
      expect(clock.offset, Duration.zero);
    });

    test('la cuenta atrás usa la hora del servidor: con el móvil 10 minutos '
        'atrasado quedan 30, no 40', () async {
      final clock = ServerClock()..offsetForTesting = const Duration(minutes: 10);
      // El servidor va 10 minutos por delante del móvil.
      // La reserva en curso se anota en el almacenamiento del móvil.
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      await StorageService.initialize();
      const parking = Parking(
        id: '1',
        name: 'n',
        address: 'a',
        availableSpots: 1,
        totalSpots: 1,
        lat: 0,
        lng: 0,
      );
      final backend = FakeBackend(
        seedParkings: const [parking],
        latency: Duration.zero,
        clock: () => DateTime.now().add(const Duration(minutes: 10)),
      );
      final provider = ReservationsProvider(
        reservationsRepository: FakeReservationsRepository(backend),
        accessRepository: FakeAccessRepository(backend),
        clock: clock,
      );
      addTearDown(provider.dispose);

      final error = await provider.createReservation(parking);

      expect(error, isNull, reason: 'createReservation');
      expect(provider.reservationTimeLeft, inInclusiveRange(1795, 1800));
      expect(provider.awaitingExpiryVerdict, isFalse);
    });

    test('los avisos se programan a la hora del móvil que corresponde al '
        'instante del servidor', () async {
      final clock = ServerClock()..offsetForTesting = const Duration(minutes: 4);
      final scheduler = _RecordingScheduler();
      final service =
          LocalNotificationsService(scheduler: scheduler, clock: clock);
      // Instantes del servidor.
      final expiresAt = clock.now().add(const Duration(minutes: 30));
      final reservation = Reservation(
        id: 'r',
        parkingId: 'p',
        parkingName: 'n',
        status: ReservationStatus.pending,
        createdAt: clock.now(),
        expiresAt: expiresAt,
      );

      await service.syncFor(reservation, AppParams.defaults, _texts);

      // El de «ha vencido» salta cuando el móvil marque 4 minutos menos que
      // el servidor, es decir dentro de 30 minutos reales.
      final atExpiry = scheduler.scheduled.values
          .reduce((a, b) => a.isAfter(b) ? a : b);
      expect(atExpiry, expiresAt.subtract(const Duration(minutes: 4)));
      expect(
        atExpiry.difference(DateTime.now()).inSeconds,
        inInclusiveRange(1795, 1800),
      );
    });
  });

  group('mensajes de cuenta (A-21)', () {
    test('AuthProvider devuelve códigos, no textos en castellano', () async {
      final backend = FakeBackend(seedParkings: const [], latency: Duration.zero);
      final auth = AuthProvider(authRepository: FakeAuthRepository(backend));

      final created = await auth.createUser(
        email: 'a@b.com',
        password: 'Contrasena1!',
        confirmPassword: 'Contrasena1!',
      );
      final wrongConfirmation = await auth.deleteUser(
        email: 'a@b.com',
        password: 'Contrasena1!',
        confirmPassword: 'Contrasena1!',
        confirmationText: 'borrar',
      );

      expect(created, {'success': true});
      expect(wrongConfirmation, {
        'success': false,
        'code': RepositoryErrorCodes.validationError,
      });
    });

    test('los tiempos de la ayuda se escriben en forma corta', () {
      expect(AppHelpers.formatMinutesCompact(45), '45 min');
      expect(AppHelpers.formatMinutesCompact(840), '14 h');
      expect(AppHelpers.formatMinutesCompact(90), '1 h 30 min');
    });
  });
}

/// Fecha en el formato de la cabecera HTTP `Date` (RFC 1123, GMT).
String _httpDate(DateTime utc) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  String two(int n) => n.toString().padLeft(2, '0');
  return '${days[utc.weekday - 1]}, ${two(utc.day)} ${months[utc.month - 1]} '
      '${utc.year} ${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)} GMT';
}
