// lib/services/pending_reservation_store.dart
import '../utils/constants.dart';
import 'storage_service.dart';

/// Dónde se anota la reserva sin abrir que la app ha visto por última vez.
///
/// Sirve para un solo caso: la app se cierra (o se cierra la sesión) con una
/// reserva pendiente y esta caduca. Al volver, el servidor ya no la tiene; con
/// la anotación se puede buscar en el historial y avisar de que caducó.
abstract class PendingReservationStore {
  /// Id anotado, o null si no hay ninguno.
  String? read();

  Future<void> write(String reservationId);

  Future<void> clear();
}

/// Anotación en las preferencias del dispositivo (sobrevive al cierre de la
/// app). Solo guarda el id: no es un dato sensible.
class StoragePendingReservationStore implements PendingReservationStore {
  const StoragePendingReservationStore();

  @override
  String? read() =>
      StorageService.getString(AppConstants.prefKeyPendingReservationId);

  @override
  Future<void> write(String reservationId) async {
    await StorageService.setString(
      AppConstants.prefKeyPendingReservationId,
      reservationId,
    );
  }

  @override
  Future<void> clear() async {
    await StorageService.remove(AppConstants.prefKeyPendingReservationId);
  }
}

/// Anotación solo en memoria: para tests y para quien no necesite recordarla
/// entre arranques.
class MemoryPendingReservationStore implements PendingReservationStore {
  MemoryPendingReservationStore([this._reservationId]);

  String? _reservationId;

  @override
  String? read() => _reservationId;

  @override
  Future<void> write(String reservationId) async {
    _reservationId = reservationId;
  }

  @override
  Future<void> clear() async {
    _reservationId = null;
  }
}
