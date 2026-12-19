// lib/repositories/api/api_reservations_repository.dart

import '../../models/reservation.dart';
import '../../services/api_client.dart';
import '../repository_exception.dart';
import '../reservations_repository.dart';

// --- Supuestos ---------------------------------------------------------------

/// Tamaño de página al traer el historial (el backend admite hasta 100).
const int kHistoryPageSize = 100;

/// Tope de páginas del historial: 3 meses de uso de una persona caben de sobra
/// en una; el tope solo evita un bucle si el servidor paginase mal.
const int kHistoryMaxPages = 10;

/// Reservas contra la API real. El backend es la fuente de verdad de estados
/// y tiempos; aquí solo se piden y se parsean.
class ApiReservationsRepository implements ReservationsRepository {
  ApiReservationsRepository(this._client);

  final ApiClient _client;

  @override
  Future<Reservation> createReservation(String parkingId) async {
    final json = await _client.post(
      '/reservations',
      data: {'parkingId': parkingId},
    );
    return _reservationFrom(json);
  }

  @override
  Future<Reservation?> getCurrentReservation() async {
    try {
      return _reservationFrom(await _client.get('/reservations/current'));
    } on RepositoryException catch (e) {
      // 404 es la forma que tiene el contrato de decir "no hay ninguna".
      if (e.code == RepositoryErrorCodes.notFound) return null;
      rethrow;
    }
  }

  @override
  Future<Reservation> cancelReservation(String reservationId) async {
    final json = await _client.post(
      '/reservations/${_segment(reservationId)}/cancel',
    );
    return _reservationFrom(json);
  }

  @override
  Future<Reservation> checkout(String reservationId) async {
    final json = await _client.post(
      '/reservations/${_segment(reservationId)}/checkout',
    );
    return _reservationFrom(json);
  }

  @override
  Future<List<Reservation>> getHistory() async {
    final history = <Reservation>[];

    for (var page = 1; page <= kHistoryMaxPages; page++) {
      final json = await _client.get(
        '/reservations',
        query: {'page': page, 'perPage': kHistoryPageSize},
      );
      if (json is! Map<String, dynamic> || json['items'] is! List) {
        throw const RepositoryException(
          RepositoryErrorCodes.internalError,
          'Respuesta inesperada del servidor.',
        );
      }

      final items = json['items'] as List;
      for (final item in items) {
        final reservation = _reservationFrom(item);
        // El historial son los usos terminados: la reserva en curso, que el
        // servidor también lista, tiene su propia pantalla.
        if (!reservation.isOngoing) history.add(reservation);
      }

      final total = (json['total'] as int?) ?? 0;
      if (items.isEmpty || page * kHistoryPageSize >= total) break;
    }

    return history;
  }

  static Reservation _reservationFrom(dynamic json) {
    if (json is Map<String, dynamic>) return Reservation.fromJson(json);
    throw const RepositoryException(
      RepositoryErrorCodes.internalError,
      'Respuesta inesperada del servidor.',
    );
  }

  static String _segment(String id) => Uri.encodeComponent(id);
}
