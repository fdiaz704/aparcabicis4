import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/access_result.dart';
import '../models/parking.dart';
import '../models/reservation.dart';
import '../repositories/access_repository.dart';
import '../repositories/repository_exception.dart';
import '../repositories/reservations_repository.dart';
import '../services/diagnostics_log.dart';
import '../services/pending_reservation_store.dart';
import '../services/server_clock.dart';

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
    this.resyncInterval = defaultResyncInterval,
    PendingReservationStore? pendingStore,
    ServerClock? clock,
  })  : _reservationsRepository = reservationsRepository,
        _accessRepository = accessRepository,
        _pendingStore = pendingStore ?? MemoryPendingReservationStore(),
        _clock = clock ?? ServerClock.instance;

  /// Los vencimientos son del reloj del servidor: las cuentas atrás se
  /// calculan con su hora, no con la del móvil, que puede ir mal.
  final ServerClock _clock;

  final ReservationsRepository _reservationsRepository;
  final AccessRepository _accessRepository;

  /// Recuerda entre arranques la reserva sin abrir que se ha visto: si la app
  /// se cierra y la reserva caduca, al volver se puede avisar.
  final PendingReservationStore _pendingStore;

  /// Cada cuánto se pregunta al servidor por una reserva cuya cuenta atrás ya
  /// llegó a cero, hasta que confirma que ha caducado.
  static const Duration expiryPollInterval = Duration(seconds: 5);

  /// Cada cuánto se contrasta con el servidor una reserva sin abrir mientras
  /// su cuenta atrás sigue corriendo: puede caducarla, cancelarla o cambiarle
  /// la hora sin que la app haya hecho nada.
  static const Duration defaultPendingSyncInterval = Duration(seconds: 15);

  final Duration pendingSyncInterval;

  /// Cada cuánto se vuelve a preguntar por la reserva en curso cuando la
  /// consulta ha fallado (sin cobertura, error del servidor).
  static const Duration defaultResyncInterval = Duration(seconds: 10);

  final Duration resyncInterval;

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
  Timer? _resyncTimer;
  bool _syncFailed = false;
  bool _signedOut = false;
  bool _creating = false;
  Future<bool>? _goneInFlight;

  /// Cambia cada vez que se cierra la sesión. Una respuesta del servidor que
  /// llega después pertenece al usuario anterior y se descarta.
  int _sessionEpoch = 0;

  Reservation? get activeReservation => _current;
  bool get hasActiveReservation => _current != null;

  /// La última consulta de la reserva en curso falló: que no haya reserva en
  /// pantalla no significa que el servidor no tenga una. Se reintenta sola.
  bool get currentSyncFailed => _syncFailed;

  /// Los datos se han vaciado porque se ha cerrado la sesión: quien lleva al
  /// usuario al login es quien la cerró, y ninguna pantalla debe adelantarse
  /// mandándolo a la lista.
  bool get signedOut => _signedOut;

  /// Hay una petición de reserva en vuelo: los botones de reservar no deben
  /// lanzar otra (doble toque).
  bool get isCreatingReservation => _creating;

  /// La cuenta atrás de la reserva sin abrir ha llegado a cero y se está
  /// preguntando al servidor si ha caducado. Mientras tanto la reserva no se
  /// puede usar: la pantalla lo dice y desactiva los botones.
  bool get awaitingExpiryVerdict =>
      _current?.status == ReservationStatus.pending &&
      reservationTimeLeft <= 0;

  /// La última consulta de [awaitingExpiryVerdict] no llegó al servidor.
  bool get expiryCheckOffline => awaitingExpiryVerdict && _followFailed;
  bool _followFailed = false;
  bool _countdownOverShown = false;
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
    final left = current.expiresAt.difference(_clock.now()).inSeconds;
    return left > 0 ? left : 0;
  }

  /// Segundos transcurridos de uso desde el check-in.
  int get usageTime {
    final checkinAt = _current?.checkinAt;
    if (checkinAt == null) return 0;
    final elapsed = _clock.now().difference(checkinAt).inSeconds;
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
  ///
  /// Devuelve false si no se ha podido preguntar: entonces se conserva lo que
  /// había, [currentSyncFailed] pasa a true y se reintenta cada
  /// [resyncInterval] hasta saberlo.
  ///
  /// Si el servidor ya no tiene la reserva sin abrir que la app había visto
  /// (en pantalla o antes de cerrarse), se mira en el historial cómo acabó; si
  /// caducó, se avisa a [onReservationExpired] igual que hace el sondeo.
  Future<bool> syncCurrent() async {
    final before = _current;
    final epoch = _sessionEpoch;
    final Reservation? fresh;
    try {
      fresh = await _reservationsRepository.getCurrentReservation();
    } catch (e) {
      debugPrint('Sync current reservation error: $e');
      if (epoch == _sessionEpoch) _markSyncFailed(e);
      return false;
    }
    if (epoch != _sessionEpoch) return false;

    _syncFailed = false;
    _signedOut = false;
    _cancelResync();
    DiagLog.log('reservas: sincroniza -> ${fresh?.status.name ?? 'ninguna'}');

    if (fresh != null) {
      _current = fresh;
      await _rememberPending(fresh);
      _restartTicker();
      notifyListeners();
      return true;
    }

    final seenPending =
        before?.status == ReservationStatus.pending ? before : null;
    final goneId = seenPending?.id ?? _pendingStore.read();
    if (goneId != null) {
      _stopTicker();
      final sessionClosed = await _resolveGone(
        seenPending,
        goneId,
        assumeExpired: seenPending != null &&
            !seenPending.expiresAt.isAfter(_clock.now()),
      );
      if (sessionClosed) {
        clear();
        return true;
      }
    }

    _current = null;
    _restartTicker();
    notifyListeners();
    return true;
  }

  /// Adopta la reserva en curso que trae `GET /bootstrap` cuando la consulta
  /// propia ha fallado: es mejor que dejar al usuario sin su uso activo.
  void seedFromBootstrap(Reservation? reservation) {
    if (!_syncFailed || _current != null) return;
    if (reservation == null || !reservation.isOngoing) return;

    DiagLog.log('reservas: se adopta la del bootstrap (${reservation.status.name})');
    _current = reservation;
    _signedOut = false;
    unawaited(_rememberPending(reservation));
    _restartTicker();
    notifyListeners();
  }

  void _markSyncFailed(Object error) {
    _syncFailed = true;
    // Sin sesión no hay a quién preguntar: reintentar solo gastaría batería.
    if (error is RepositoryException &&
        error.code == RepositoryErrorCodes.unauthenticated) {
      return;
    }
    _scheduleResync();
  }

  void _scheduleResync() {
    _resyncTimer ??= Timer(resyncInterval, () {
      _resyncTimer = null;
      unawaited(syncCurrent());
    });
  }

  void _cancelResync() {
    _resyncTimer?.cancel();
    _resyncTimer = null;
  }

  /// Anota la reserva sin abrir que hay en pantalla; al abrirse deja de
  /// interesar, porque ya no puede caducar.
  Future<void> _rememberPending(Reservation reservation) async {
    try {
      if (reservation.status == ReservationStatus.pending) {
        if (_pendingStore.read() != reservation.id) {
          await _pendingStore.write(reservation.id);
        }
      } else if (_pendingStore.read() != null) {
        await _pendingStore.clear();
      }
    } catch (e) {
      debugPrint('Pending reservation store error: $e');
    }
  }

  Future<void> _forgetPending() async {
    try {
      if (_pendingStore.read() != null) await _pendingStore.clear();
    } catch (e) {
      debugPrint('Pending reservation store error: $e');
    }
  }

  /// El servidor ya no tiene la reserva [id]. El historial dice cómo acabó: si
  /// caducó se avisa a [onReservationExpired]. Devuelve true si quien escucha
  /// ha cerrado la sesión y se ha llevado al usuario al login.
  ///
  /// [assumeExpired]: qué suponer si el historial no la trae (solo se puede
  /// afirmar cuando se ha visto su cuenta atrás a cero).
  ///
  /// El sondeo y una acción del usuario pueden descubrirlo a la vez: comparten
  /// la misma resolución para no avisar dos veces.
  Future<bool> _resolveGone(
    Reservation? seen,
    String id, {
    required bool assumeExpired,
  }) {
    return _goneInFlight ??= _doResolveGone(seen, id, assumeExpired: assumeExpired)
        .whenComplete(() => _goneInFlight = null);
  }

  Future<bool> _doResolveGone(
    Reservation? seen,
    String id, {
    required bool assumeExpired,
  }) async {
    final historyLoaded = await _loadHistory();
    final ended = _history.where((r) => r.id == id).firstOrNull;
    final hasExpired = ended == null
        ? assumeExpired && seen != null
        : ended.status == ReservationStatus.expired;
    DiagLog.log('reservas: terminada en el servidor, caducada=$hasExpired');

    // Si el historial no ha llegado y no se puede afirmar nada, se conserva la
    // anotación: se volverá a mirar en la siguiente sincronización.
    if (ended != null || hasExpired || historyLoaded) {
      await _forgetPending();
    } else {
      // No se sabe cómo acabó (el historial no ha llegado): se vuelve a
      // preguntar enseguida, en vez de esperar al siguiente arranque. Si
      // caducó, esa vuelta lleva al login con el aviso.
      _scheduleResync();
    }
    if (!hasExpired) return false;

    // Antes de retirarla: quien escucha se lleva al usuario al login, y la
    // pantalla de reserva no debe adelantarse y mandarlo a la lista.
    try {
      return await onReservationExpired?.call(ended ?? seen!) ?? false;
    } catch (e) {
      debugPrint('Reservation expired handler error: $e');
      return false;
    }
  }

  Future<void> refreshHistory() async {
    await _loadHistory();
    notifyListeners();
  }

  /// Trae el historial sin avisar a la UI. Si falla se queda el que había y
  /// devuelve false.
  Future<bool> _loadHistory() async {
    final epoch = _sessionEpoch;
    try {
      final history = await _reservationsRepository.getHistory();
      if (epoch != _sessionEpoch) return false;
      _history = history;
      return true;
    } catch (e) {
      debugPrint('Refresh history error: $e');
      return false;
    }
  }

  /// Crea una reserva (`pending`). Devuelve el código de error del contrato si
  /// falla (p. ej. `RESERVATION_CONFLICT`, `PARKING_FULL`), o null si va bien.
  Future<String?> createReservation(Parking parking) async {
    if (_creating) return RepositoryErrorCodes.reservationConflict;
    _creating = true;
    notifyListeners();
    final epoch = _sessionEpoch;
    try {
      final created = await _reservationsRepository.createReservation(parking.id);
      if (epoch != _sessionEpoch) return 'UNKNOWN';
      _current = created;
      _syncFailed = false;
      _signedOut = false;
      _cancelResync();
      DiagLog.log('reservas: creada');
      await _rememberPending(created);
      _restartTicker();
      return null;
    } on RepositoryException catch (e) {
      debugPrint('Create reservation error: $e');
      // El servidor dice que ya hay una reserva en curso y la app no la tiene
      // (falló la consulta al arrancar, o se hizo por otro canal): se trae,
      // para que el usuario llegue a ella en vez de quedarse sin salida.
      if (e.code == RepositoryErrorCodes.reservationConflict) {
        await syncCurrent();
      }
      return e.code;
    } catch (e) {
      debugPrint('Create reservation error: $e');
      return 'UNKNOWN';
    } finally {
      _creating = false;
      notifyListeners();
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
      await _forgetPending();
      await refreshHistory();
      notifyListeners();
      return true;
    } on RepositoryException catch (e) {
      debugPrint('Cancel reservation error: $e');
      _lastErrorCode = e.code;
      // Si el servidor dice que ya no está pendiente (venció, o la abrió otro
      // canal), lo que se ve en pantalla es viejo: se resincroniza. Si resulta
      // que caducó, la resincronización lleva al login con el aviso.
      if (_isStaleReservationError(e)) {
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
      // La reserva ya no vale en el servidor (venció justo antes de pulsar).
      if (_isStaleReservationError(e)) {
        await syncCurrent();
      }
      return const AccessResult(status: AccessStatus.failed);
    } catch (e) {
      debugPrint('Open door error: $e');
      return const AccessResult(status: AccessStatus.failed);
    }
  }

  static bool _isStaleReservationError(RepositoryException e) =>
      e.code == RepositoryErrorCodes.reservationInvalidState ||
      e.code == RepositoryErrorCodes.notFound;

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
    _followFailed = false;
    _countdownOverShown = false;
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
        if (countdownOver) {
          // Un solo repintado al llegar a cero, para pasar de la cuenta atrás
          // a «reserva vencida, comprobando»; después no cambia nada visible.
          if (_countdownOverShown) return;
          _countdownOverShown = true;
        } else {
          _countdownOverShown = false;
        }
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
      _followFailed = false;

      // Mientras se esperaba la respuesta el usuario canceló o abrió la
      // puerta: esa operación ya dejó el estado bueno y esta foto es vieja.
      if (!identical(_current, expired)) return;
      DiagLog.log('reservas: el servidor dice ${fresh?.status.name ?? 'ninguna'} (cuenta a cero: $countdownOver)');

      if (fresh != null) {
        _current = fresh;
        unawaited(_rememberPending(fresh));
        notifyListeners();
        return;
      }

      _stopTicker();

      // El servidor ya no la tiene. El historial dice cómo acabó: si no fue
      // por caducidad (la canceló o la usó otro canal) no hay nada que avisar.
      final sessionClosed = await _resolveGone(
        expired,
        expired.id,
        assumeExpired: countdownOver,
      );

      if (sessionClosed) {
        // Ya no hay sesión con la que pedir el historial.
        clear();
        return;
      }

      _current = null;
      _lastExpiryPoll = null;
      notifyListeners();
    } catch (e) {
      // Sin red no se sabe nada: se reintenta en la siguiente vuelta. Con la
      // cuenta a cero, la pantalla dice que no hay conexión.
      debugPrint('Follow server error: $e');
      if (!_followFailed) {
        _followFailed = true;
        if (countdownOver && identical(_current, expired)) notifyListeners();
      }
    } finally {
      _askingServer = false;
    }
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  /// Olvida la reserva y el historial del usuario que cierra sesión.
  ///
  /// La anotación de la reserva sin abrir se conserva: si caduca con la sesión
  /// cerrada, hay que poder decírselo cuando vuelva a entrar.
  void clear() {
    DiagLog.log('reservas: se vacia (cierre de sesion)');
    _sessionEpoch++;
    _stopTicker();
    _cancelResync();
    _current = null;
    _history = [];
    _lastExpiryPoll = null;
    _syncFailed = false;
    _signedOut = true;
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
    _cancelResync();
    super.dispose();
  }
}
