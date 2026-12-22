import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/access_result.dart';
import '../models/parking.dart';
import '../models/reservation.dart';
import '../repositories/access_repository.dart';
import '../repositories/repository_exception.dart';
import '../repositories/reservations_repository.dart';
import '../services/diagnostics_log.dart';

/// Estado visible de la reserva en curso, para la UI.
enum ReservationState { reserved, inUse }

/// Reserva en curso e historial.
///
/// El **backend es la fuente de verdad**: los estados y los tiempos
/// (`expiresAt`, `maxUntil`) vienen de la reserva servida por el repositorio.
/// El temporizador local es solo una cuenta atrás visual sincronizada con
/// esas marcas; no decide nada.
class ReservationsProvider with ChangeNotifier {
  ReservationsProvider({
    required ReservationsRepository reservationsRepository,
    required AccessRepository accessRepository,
    this.pendingSyncInterval = defaultPendingSyncInterval,
  })  : _reservationsRepository = reservationsRepository,
        _accessRepository = accessRepository;

  final ReservationsRepository _reservationsRepository;
  final AccessRepository _accessRepository;

  /// Cada cuánto se pregunta al servidor por una reserva cuya cuenta atrás ya
  /// llegó a cero, hasta que confirma que ha caducado.
  static const Duration expiryPollInterval = Duration(seconds: 5);

  /// Cada cuánto se contrasta con el servidor una reserva sin abrir mientras
  /// su cuenta atrás sigue corriendo: puede caducarla, cancelarla o cambiarle
  /// la hora sin que la app haya hecho nada.
  static const Duration defaultPendingSyncInterval = Duration(seconds: 15);

  final Duration pendingSyncInterval;

  /// Se llama cuando el servidor ha caducado la reserva sin abrir, antes de
  /// retirarla de la pantalla. Devuelve true si ya ha llevado al usuario a
  /// otra pantalla (al login).
  Future<bool> Function(Reservation expired)? onReservationExpired;

  Reservation? _current;
  List<Reservation> _history = [];
  Timer? _ticker;
  DateTime? _lastExpiryPoll;
  DateTime? _lastPendingSync;
  bool _askingServer = false;

  Reservation? get activeReservation => _current;
  bool get hasActiveReservation => _current != null;
  List<Reservation> get reservationHistory => _history;

  /// Estado para la UI: `pending` ⇒ reservada, `active` ⇒ en uso.
  ReservationState get reservationState =>
      _current?.status == ReservationStatus.active
          ? ReservationState.inUse
          : ReservationState.reserved;

  /// Segundos que faltan para que venza la ventana de llegada (RF-3.1).
  int get reservationTimeLeft {
    final current = _current;
    if (current == null) return 0;
    final left = current.expiresAt.difference(DateTime.now()).inSeconds;
    return left > 0 ? left : 0;
  }

  /// Segundos transcurridos de uso desde el check-in.
  int get usageTime {
    final checkinAt = _current?.checkinAt;
    if (checkinAt == null) return 0;
    final elapsed = DateTime.now().difference(checkinAt).inSeconds;
    return elapsed > 0 ? elapsed : 0;
  }

  /// Duración máxima de uso concedida por el servidor, en segundos.
  int get maxUsageSeconds {
    final current = _current;
    final checkinAt = current?.checkinAt;
    final maxUntil = current?.maxUntil;
    if (checkinAt == null || maxUntil == null) return 0;
    return maxUntil.difference(checkinAt).inSeconds;
  }

  /// Carga la reserva en curso y el historial desde el repositorio.
  Future<void> initialize() async {
    await syncCurrent();
    await refreshHistory();
  }

  /// Resincroniza la reserva en curso con el servidor (fuente de verdad).
  Future<void> syncCurrent() async {
    try {
      _current = await _reservationsRepository.getCurrentReservation();
      DiagLog.log('reservas: sincroniza -> ${_current?.status.name ?? 'ninguna'}');
      _restartTicker();
      notifyListeners();
    } catch (e) {
      debugPrint('Sync current reservation error: $e');
    }
  }

  Future<void> refreshHistory() async {
    await _loadHistory();
    notifyListeners();
  }

  /// Trae el historial sin avisar a la UI. Si falla se queda el que había.
  Future<void> _loadHistory() async {
    try {
      _history = await _reservationsRepository.getHistory();
    } catch (e) {
      debugPrint('Refresh history error: $e');
    }
  }

  /// Crea una reserva (`pending`). Devuelve el código de error del contrato si
  /// falla (p. ej. `RESERVATION_CONFLICT`, `PARKING_FULL`), o null si va bien.
  Future<String?> createReservation(Parking parking) async {
    try {
      _current = await _reservationsRepository.createReservation(parking.id);
      DiagLog.log('reservas: creada');
      _restartTicker();
      notifyListeners();
      return null;
    } on RepositoryException catch (e) {
      debugPrint('Create reservation error: $e');
      return e.code;
    } catch (e) {
      debugPrint('Create reservation error: $e');
      return 'UNKNOWN';
    }
  }

  /// Cancela la reserva antes del check-in (RF-3.5).
  Future<bool> cancelReservation() async {
    final current = _current;
    if (current == null) return false;

    _lastErrorCode = null;
    try {
      await _reservationsRepository.cancelReservation(current.id);
      _current = null;
      _stopTicker();
      await refreshHistory();
      notifyListeners();
      return true;
    } on RepositoryException catch (e) {
      debugPrint('Cancel reservation error: $e');
      _lastErrorCode = e.code;
      // Si el servidor dice que ya no está pendiente (venció, o la abrió otro
      // canal), lo que se ve en pantalla es viejo: se resincroniza.
      if (e.code == RepositoryErrorCodes.reservationInvalidState ||
          e.code == RepositoryErrorCodes.notFound) {
        await syncCurrent();
      }
      return false;
    } catch (e) {
      debugPrint('Cancel reservation error: $e');
      _lastErrorCode = 'UNKNOWN';
      return false;
    }
  }

  /// Abre la puerta (RF-4.2). El primer open exitoso sobre una reserva
  /// `pending` provoca el check-in en el servidor, así que resincronizamos.
  Future<AccessResult> openDoor() async {
    final current = _current;
    if (current == null) {
      return const AccessResult(status: AccessStatus.failed);
    }

    try {
      final result = await _accessRepository.openDoor(current.id);
      if (result.isOpened) {
        await syncCurrent();
      }
      return result;
    } on RepositoryException catch (e) {
      debugPrint('Open door error: $e');
      return const AccessResult(status: AccessStatus.failed);
    } catch (e) {
      debugPrint('Open door error: $e');
      return const AccessResult(status: AccessStatus.failed);
    }
  }

  /// Código de error del contrato de la última operación fallida de
  /// [cancelReservation] o [finishUsage] (p. ej. `DOOR_OPEN`), o null si fue
  /// bien. La pantalla lo usa para dar el motivo y no un error genérico.
  String? get lastErrorCode => _lastErrorCode;
  String? _lastErrorCode;

  /// Finaliza el uso tras confirmar la retirada del vehículo (RF-4.5).
  Future<bool> finishUsage() async {
    final current = _current;
    if (current == null) return false;

    _lastErrorCode = null;
    try {
      await _reservationsRepository.checkout(current.id);
      _current = null;
      _stopTicker();
      await refreshHistory();
      notifyListeners();
      return true;
    } on RepositoryException catch (e) {
      debugPrint('Finish usage error: $e');
      _lastErrorCode = e.code;
      return false;
    } catch (e) {
      debugPrint('Finish usage error: $e');
      _lastErrorCode = 'UNKNOWN';
      return false;
    }
  }

  // --- Temporizador visual ---------------------------------------------

  void _restartTicker() {
    _stopTicker();
    _lastExpiryPoll = null;
    // Lo que hay en pantalla acaba de llegar del servidor.
    _lastPendingSync = DateTime.now();
    if (_current == null) return;

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_current?.status == ReservationStatus.pending) {
        // La reserva la gobierna el servidor (RF-3.4): la cuenta atrás es solo
        // lo que se ve. Con la cuenta a cero se le pregunta enseguida y a
        // menudo; antes, cada [pendingSyncInterval].
        final countdownOver = reservationTimeLeft <= 0;
        unawaited(_followServer(countdownOver: countdownOver));
        if (countdownOver) return;
      }
      notifyListeners();
    });
  }

  /// Contrasta con el servidor la reserva sin abrir que hay en pantalla.
  ///
  /// Si el servidor ya no la tiene, avisa a [onReservationExpired] y la retira;
  /// si la tiene distinta (otra hora de caducidad, o abierta por otro canal),
  /// manda la del servidor.
  Future<void> _followServer({required bool countdownOver}) async {
    final expired = _current;
    if (expired == null || _askingServer) return;

    final now = DateTime.now();
    final last = countdownOver ? _lastExpiryPoll : _lastPendingSync;
    final interval = countdownOver ? expiryPollInterval : pendingSyncInterval;
    if (last != null && now.difference(last) < interval) return;

    _lastPendingSync = now;
    if (countdownOver) _lastExpiryPoll = now;
    _askingServer = true;
    try {
      final fresh = await _reservationsRepository.getCurrentReservation();

      // Mientras se esperaba la respuesta el usuario canceló o abrió la
      // puerta: esa operación ya dejó el estado bueno y esta foto es vieja.
      if (!identical(_current, expired)) return;
      DiagLog.log('reservas: el servidor dice ${fresh?.status.name ?? 'ninguna'} (cuenta a cero: $countdownOver)');

      if (fresh != null) {
        _current = fresh;
        notifyListeners();
        return;
      }

      _stopTicker();

      // El servidor ya no la tiene. El historial dice cómo acabó: si no fue
      // por caducidad (la canceló o la usó otro canal) no hay nada que avisar.
      await _loadHistory();
      final ended = _history.where((r) => r.id == expired.id).firstOrNull;
      final hasExpired = ended == null
          ? countdownOver
          : ended.status == ReservationStatus.expired;
      DiagLog.log('reservas: terminada en el servidor, caducada=$hasExpired');
      if (!hasExpired) {
        _current = null;
        notifyListeners();
        return;
      }

      // Antes de retirarla: quien escucha se lleva al usuario al login, y la
      // pantalla de reserva no debe adelantarse y mandarlo a la lista.
      var sessionClosed = false;
      try {
        sessionClosed = await onReservationExpired?.call(expired) ?? false;
      } catch (e) {
        debugPrint('Reservation expired handler error: $e');
      }

      if (sessionClosed) {
        // Ya no hay sesión con la que pedir el historial.
        clear();
        return;
      }

      _current = null;
      _lastExpiryPoll = null;
      notifyListeners();
    } catch (e) {
      // Sin red no se sabe nada: se reintenta en la siguiente vuelta.
      debugPrint('Follow server error: $e');
    } finally {
      _askingServer = false;
    }
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  /// Olvida la reserva y el historial del usuario que cierra sesión.
  void clear() {
    DiagLog.log('reservas: se vacia (cierre de sesion)');
    _stopTicker();
    _current = null;
    _history = [];
    _lastExpiryPoll = null;
    notifyListeners();
  }

  // --- Formato ----------------------------------------------------------

  String formatTime(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;
    if (hours > 0) return '${hours}h ${minutes}m ${secs}s';
    return '${minutes}m ${secs}s';
  }

  String formatDurationMinutes(int minutes) {
    final hours = minutes ~/ 60;
    final mins = minutes % 60;
    if (hours > 0) return '${hours}h ${mins}m';
    return '${mins}m';
  }

  // --- Estadísticas (derivadas del historial) ---------------------------

  Map<String, dynamic> getStatistics() {
    final total = _history.length;
    final completed =
        _history.where((r) => r.status == ReservationStatus.completed).length;
    final cancelled =
        _history.where((r) => r.status == ReservationStatus.cancelled).length;
    final expired =
        _history.where((r) => r.status == ReservationStatus.expired).length;

    final totalUsageTime = _history.fold<int>(
      0,
      (sum, r) => sum + r.durationMinutes * 60,
    );
    final averageUsageTime = completed > 0 ? totalUsageTime ~/ completed : 0;
    final completionRate =
        total > 0 ? ((completed / total) * 100).round() : 0;
    final cancellationRate =
        total > 0 ? ((cancelled / total) * 100).round() : 0;

    // Ahorro estimado (2 €/hora frente al transporte público).
    final totalSavings = (totalUsageTime / 3600) * 2.0;

    return {
      'totalReservations': total,
      'completedReservations': completed,
      'cancelledReservations': cancelled,
      'expiredReservations': expired,
      'totalUsageTime': totalUsageTime,
      'averageUsageTime': averageUsageTime,
      'completionRate': completionRate,
      'cancellationRate': cancellationRate,
      'totalSavings': totalSavings,
      'bestMonth': total,
    };
  }

  Map<String, dynamic> getReservationStatistics() {
    final total = _history.length;
    final completed =
        _history.where((r) => r.status == ReservationStatus.completed).toList();
    final totalMinutes =
        completed.fold<int>(0, (sum, r) => sum + r.durationMinutes);
    final averageDuration =
        completed.isNotEmpty ? (totalMinutes / completed.length).round() : 0;

    return {
      'total': total,
      'completed': completed.length,
      'averageDuration': averageDuration,
    };
  }

  Map<String, dynamic> getUserStatistics() {
    final completed =
        _history.where((r) => r.status == ReservationStatus.completed);
    final totalMinutes =
        completed.fold<int>(0, (sum, r) => sum + r.durationMinutes);

    final frequency = <String, int>{};
    for (final reservation in _history) {
      frequency[reservation.parkingName] =
          (frequency[reservation.parkingName] ?? 0) + 1;
    }

    var favoriteParking = 'Ninguno aún';
    if (frequency.isNotEmpty) {
      favoriteParking = frequency.entries
          .reduce((a, b) => a.value > b.value ? a : b)
          .key;
    }

    return {
      'totalReservations': _history.length,
      'totalTimeMinutes': totalMinutes,
      'favoriteParking': favoriteParking,
    };
  }

  @override
  void dispose() {
    _stopTicker();
    super.dispose();
  }
}
