// lib/repositories/api/api_access_repository.dart

import '../../models/access_result.dart';
import '../../services/api_client.dart';
import '../access_repository.dart';
import '../repository_exception.dart';

/// Apertura de puerta contra la API real (`POST /reservations/{id}/open`).
class ApiAccessRepository implements AccessRepository {
  ApiAccessRepository(this._client);

  final ApiClient _client;

  @override
  Future<AccessResult> openDoor(String reservationId) async {
    try {
      final json = await _client.post(
        '/reservations/${Uri.encodeComponent(reservationId)}/open',
      );
      final result = json is Map ? json['result'] : null;

      return AccessResult(
        status: switch (result) {
          'opened' => AccessStatus.opened,
          'timeout' => AccessStatus.timeout,
          _ => AccessStatus.failed,
        },
      );
    } on RepositoryException catch (e) {
      // La pasarela no contesta: no es un error que enseñar sin más, es el
      // modo degradado (RF-4.7) y la pantalla ofrece el teléfono de soporte.
      if (e.code == RepositoryErrorCodes.gatewayUnavailable) {
        return const AccessResult(status: AccessStatus.timeout);
      }
      rethrow;
    }
  }
}
