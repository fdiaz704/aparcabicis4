// lib/repositories/api/api_parkings_repository.dart

import '../../models/parking.dart';
import '../../services/api_client.dart';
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
      return Parking.fromJson(json as Map<String, dynamic>);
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

  static List<Parking> _parkingsFrom(dynamic json) {
    if (json is! List) {
      throw const RepositoryException(
        RepositoryErrorCodes.internalError,
        'Respuesta inesperada del servidor.',
      );
    }
    return [
      for (final item in json) Parking.fromJson(item as Map<String, dynamic>),
    ];
  }

  /// Los ids viajan en la ruta: se codifican para que ninguno pueda cambiarla.
  static String _segment(String id) => Uri.encodeComponent(id);
}
