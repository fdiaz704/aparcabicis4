// lib/repositories/api/api_parkings_repository.dart

import '../../models/parking.dart';
import '../../services/api_client.dart';
import '../../services/diagnostics_log.dart';
import '../parkings_repository.dart';
import '../repository_exception.dart';

/// Aparcamientos y favoritos contra la API real.
class ApiParkingsRepository implements ParkingsRepository {
  ApiParkingsRepository(this._client, {required String citySlug})
      : _citySlug = citySlug;

  final ApiClient _client;

  /// Ciudad del flavor. El backend filtra por la ciudad del usuario
  /// autenticado; el parámetro se manda porque lo pide el contrato.
  final String _citySlug;

  @override
  Future<List<Parking>> getParkings() async {
    final json = await _client.get('/parkings', query: {'city': _citySlug});
    return _parkingsFrom(json);
  }

  @override
  Future<Parking?> getParking(String parkingId) async {
    try {
      final json = await _client.get('/parkings/${_segment(parkingId)}');
      if (json is! Map<String, dynamic>) throw _unexpected;
      return Parking.fromJson(json);
    } on FormatException {
      throw _unexpected;
    } on RepositoryException catch (e) {
      if (e.code == RepositoryErrorCodes.notFound) return null;
      rethrow;
    }
  }

  @override
  Future<List<String>> getFavoriteIds() async {
    final parkings = _parkingsFrom(await _client.get('/me/favorites'));
    return [for (final parking in parkings) parking.id];
  }

  @override
  Future<void> setFavorite(String parkingId, {required bool favorite}) async {
    final path = '/parkings/${_segment(parkingId)}/favorite';
    if (favorite) {
      await _client.put(path);
    } else {
      await _client.delete(path);
    }
  }

  static const RepositoryException _unexpected = RepositoryException(
    RepositoryErrorCodes.internalError,
    'Respuesta inesperada del servidor.',
  );

  /// Un aparcamiento que no se entiende se descarta y se enseñan los demás.
  /// Si no se entiende NINGUNO es un fallo, no una ciudad sin aparcamientos.
  static List<Parking> _parkingsFrom(dynamic json) {
    if (json is! List) throw _unexpected;

    final parkings = <Parking>[];
    var discarded = 0;
    for (final item in json) {
      try {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('El elemento no es un objeto');
        }
        parkings.add(Parking.fromJson(item));
      } on FormatException catch (e) {
        discarded++;
        DiagLog.log('estaciones: elemento descartado (${e.message})');
      }
    }
    if (discarded > 0 && parkings.isEmpty) throw _unexpected;
    return parkings;
  }

  /// Los ids viajan en la ruta: se codifican para que ninguno pueda cambiarla.
  static String _segment(String id) => Uri.encodeComponent(id);
}
