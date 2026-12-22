// test/providers/reservation_expiry_poll_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/config/cities/demo.dart';
import 'package:aparcabicis4/models/bootstrap_data.dart';
import 'package:aparcabicis4/models/reservation.dart';
import 'package:aparcabicis4/providers/reservations_provider.dart';
import 'package:aparcabicis4/repositories/fake/fake_access_repository.dart';
import 'package:aparcabicis4/repositories/fake/fake_backend.dart';
import 'package:aparcabicis4/repositories/fake/fake_reservations_repository.dart';
import 'package:aparcabicis4/repositories/reservations_repository.dart';
import 'package:aparcabicis4/services/storage_service.dart';

/// Cuenta las veces que se pregunta por la reserva en curso y permite simular
/// un servidor que aún no la ha caducado, o que no responde.
class _CountingReservations implements ReservationsRepository {
  _CountingReservations(this._inner);

  final ReservationsRepository _inner;

  int currentCalls = 0;

  /// Si no es null, el servidor sigue devolviendo esta reserva como vigente.
  Reservation? stillAlive;

  bool offline = false;

  @override
  Future<Reservation?> getCurrentReservation() async {
    currentCalls++;
    if (offline) throw Exception('sin red');
    return stillAlive ?? await _inner.getCurrentReservation();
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

/// La reserva se crea con el reloj del servidor atrasado esto: al volver a la
/// hora real lleva un minuto vencida.
const Duration kPastWindow = Duration(minutes: 31);

void main() {
  late DateTime Function() serverClock;
  late _CountingReservations repository;
  late ReservationsProvider provider;

  final parking = demoCity.seedParkings.first;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await StorageService.initialize();

    serverClock = DateTime.now;
    final backend = FakeBackend(
      seedParkings: demoCity.seedParkings,
      latency: Duration.zero,
      clock: () => serverClock(),
    );
    repository = _CountingReservations(FakeReservationsRepository(backend));
    provider = ReservationsProvider(
      reservationsRepository: repository,
      accessRepository: FakeAccessRepository(backend),
    );
    addTearDown(provider.dispose);
  });

  Future<Reservation> reserveAlreadyExpired() async {
    serverClock = () => DateTime.now().subtract(kPastWindow);
    expect(await provider.createReservation(parking), isNull);
    serverClock = DateTime.now;
    repository.currentCalls = 0;
    return provider.activeReservation!;
  }

  test('avisa una sola vez cuando el servidor confirma la caducidad', () async {
    final expired = <Reservation>[];
    provider.onReservationExpired = (reservation) async {
      expired.add(reservation);
      // Mientras quien escucha decide, la reserva sigue en pantalla.
      expect(provider.hasActiveReservation, isTrue);
      return false;
    };
    final reservation = await reserveAlreadyExpired();

    await Future<void>.delayed(const Duration(milliseconds: 2500));

    expect(expired.map((r) => r.id), [reservation.id]);
    expect(provider.hasActiveReservation, isFalse);
    expect(provider.reservationHistory.first.status, ReservationStatus.expired);
  });

  test(
      'mientras el servidor no la caduca, se le pregunta cada pocos segundos y '
      'no en cada tic', () async {
    var notified = 0;
    provider.onReservationExpired = (_) async {
      notified++;
      return false;
    };
    repository.stillAlive = await reserveAlreadyExpired();

    // Más de tres tics del reloj, menos que el intervalo de sondeo.
    await Future<void>.delayed(const Duration(milliseconds: 3600));

    expect(
      ReservationsProvider.expiryPollInterval,
      greaterThan(const Duration(milliseconds: 3600)),
    );
    expect(repository.currentCalls, 1);
    expect(notified, 0);
    expect(provider.hasActiveReservation, isTrue);
  });

  test('sin red no se da la reserva por caducada', () async {
    var notified = 0;
    provider.onReservationExpired = (_) async {
      notified++;
      return false;
    };
    await reserveAlreadyExpired();
    repository.offline = true;

    await Future<void>.delayed(const Duration(milliseconds: 1500));

    expect(repository.currentCalls, 1);
    expect(notified, 0);
    expect(provider.hasActiveReservation, isTrue);
  });

  test('si quien escucha cierra la sesión, no se pide el historial', () async {
    provider.onReservationExpired = (_) async => true;
    await reserveAlreadyExpired();

    await Future<void>.delayed(const Duration(milliseconds: 1500));

    expect(provider.hasActiveReservation, isFalse);
    expect(provider.reservationHistory, isEmpty);
  });

  group('estado de la cuenta en el arranque de sesión', () {
    test('suspendida con fecha de fin', () {
      final account = AccountState.fromJson({
        'status': 'suspended',
        'suspendedUntil': '2026-07-12T10:31:00+00:00',
      });

      expect(account.isSuspended, isTrue);
      expect(account.suspendedUntil, DateTime.utc(2026, 7, 12, 10, 31));
    });

    test('suspendida sin fecha de fin', () {
      final account =
          AccountState.fromJson({'status': 'suspended', 'suspendedUntil': null});

      expect(account.isSuspended, isTrue);
      expect(account.suspendedUntil, isNull);
    });

    test('un servidor que aún no la manda equivale a cuenta activa', () {
      expect(AccountState.fromJson(null).isSuspended, isFalse);
      expect(AccountState.fromJson({'status': 'active'}).isSuspended, isFalse);
    });
  });
}
