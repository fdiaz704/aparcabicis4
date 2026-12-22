// test/providers/reservation_expiry_poll_test.dart
import 'dart:async';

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

  /// Si no es null, la respuesta a la consulta se retiene hasta completarlo:
  /// simula una respuesta que llega tarde.
  Completer<void>? holdAnswer;

  @override
  Future<Reservation?> getCurrentReservation() async {
    currentCalls++;
    if (offline) throw Exception('sin red');
    final answer = stillAlive ?? await _inner.getCurrentReservation();
    await holdAnswer?.future;
    return answer;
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
  late FakeBackend backend;

  /// Para probar el seguimiento del servidor sin esperar los 15 s reales.
  const fastSync = Duration(seconds: 1);

  ReservationsProvider providerSyncingEvery(Duration interval) {
    final fast = ReservationsProvider(
      reservationsRepository: repository,
      accessRepository: FakeAccessRepository(backend),
      pendingSyncInterval: interval,
    );
    addTearDown(fast.dispose);
    return fast;
  }

  final parking = demoCity.seedParkings.first;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await StorageService.initialize();

    serverClock = DateTime.now;
    backend = FakeBackend(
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

  group('con la cuenta atrás todavía corriendo', () {
    test(
        'CASO REPORTADO: el servidor caduca la reserva antes de que la cuenta '
        'atrás de la app llegue a cero, y la app se entera sola', () async {
      final fast = providerSyncingEvery(fastSync);
      final expired = <Reservation>[];
      fast.onReservationExpired = (reservation) async {
        expired.add(reservation);
        return false;
      };
      expect(await fast.createReservation(parking), isNull);
      final reservation = fast.activeReservation!;
      expect(fast.reservationTimeLeft, greaterThan(25 * 60));

      // El servidor da la reserva por vencida; a la app le quedan 29 minutos.
      serverClock = () => DateTime.now().add(kPastWindow);
      await Future<void>.delayed(const Duration(milliseconds: 2500));

      expect(expired.map((r) => r.id), [reservation.id]);
      expect(fast.hasActiveReservation, isFalse);
      expect(fast.reservationHistory.first.status, ReservationStatus.expired);
    });

    test(
        'si otro canal cancela la reserva, desaparece sin avisar de caducidad',
        () async {
      final fast = providerSyncingEvery(fastSync);
      var notified = 0;
      fast.onReservationExpired = (_) async {
        notified++;
        return true;
      };
      expect(await fast.createReservation(parking), isNull);
      final reservation = fast.activeReservation!;

      // Cancelada por fuera de la app (web, soporte…).
      await FakeReservationsRepository(backend)
          .cancelReservation(reservation.id);
      await Future<void>.delayed(const Duration(milliseconds: 2500));

      expect(notified, 0);
      expect(fast.hasActiveReservation, isFalse);
      expect(
        fast.reservationHistory.first.status,
        ReservationStatus.cancelled,
      );
    });

    test('si el servidor cambia la hora de caducidad, la cuenta atrás la sigue',
        () async {
      final fast = providerSyncingEvery(fastSync);
      expect(await fast.createReservation(parking), isNull);
      final shortened = fast.activeReservation!.copyWith(
        expiresAt: DateTime.now().add(const Duration(minutes: 3)),
      );
      repository.stillAlive = shortened;

      await Future<void>.delayed(const Duration(milliseconds: 2500));

      expect(fast.activeReservation!.expiresAt, shortened.expiresAt);
      expect(fast.reservationTimeLeft, lessThanOrEqualTo(3 * 60));
    });

    test('recién reservada no se pregunta al servidor en cada tic', () async {
      expect(await provider.createReservation(parking), isNull);
      repository.currentCalls = 0;

      await Future<void>.delayed(const Duration(milliseconds: 3600));

      expect(
        ReservationsProvider.defaultPendingSyncInterval,
        greaterThan(const Duration(milliseconds: 3600)),
      );
      expect(repository.currentCalls, 0);
    });

    test(
        'una respuesta del servidor que llega después de cancelar no '
        'resucita la reserva ni avisa de caducidad', () async {
      final fast = providerSyncingEvery(fastSync);
      var notified = 0;
      fast.onReservationExpired = (_) async {
        notified++;
        return false;
      };
      expect(await fast.createReservation(parking), isNull);
      repository.currentCalls = 0;

      // La consulta sale con la reserva viva y su respuesta se queda en el aire.
      repository.holdAnswer = Completer<void>();
      while (repository.currentCalls == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(await fast.cancelReservation(), isTrue);
      repository.holdAnswer!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(fast.hasActiveReservation, isFalse);
      expect(notified, 0);
    });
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
