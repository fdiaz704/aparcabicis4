// lib/repositories/api/api_config_repository.dart

import '../../models/bootstrap_data.dart';
import '../../models/version_check.dart';
import '../../services/api_client.dart';
import '../config_repository.dart';
import '../repository_exception.dart';

/// Bootstrap y comprobación de versión contra la API real.
class ApiConfigRepository implements ConfigRepository {
  ApiConfigRepository(this._client);

  final ApiClient _client;

  @override
  Future<BootstrapData> getBootstrap() async {
    return BootstrapData.fromJson(_asMap(await _client.get('/bootstrap')));
  }

  @override
  Future<VersionCheckResult> checkVersion(VersionCheckRequest request) async {
    // Público: se llama en el splash, antes de que exista sesión (RF-A.2).
    final json = await _client.post(
      '/check_version',
      data: request.toJson(),
      authenticated: false,
    );
    return VersionCheckResult.fromJson(_asMap(json));
  }

  static Map<String, dynamic> _asMap(dynamic json) {
    if (json is Map<String, dynamic>) return json;
    throw const RepositoryException(
      RepositoryErrorCodes.internalError,
      'Respuesta inesperada del servidor.',
    );
  }
}
