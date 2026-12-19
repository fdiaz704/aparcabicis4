// lib/repositories/api/api_preferences_repository.dart

import '../../services/api_client.dart';
import '../preferences_repository.dart';

/// Preferencias del usuario en el servidor (`PATCH /me/preferences`).
class ApiPreferencesRepository implements PreferencesRepository {
  ApiPreferencesRepository(this._client);

  final ApiClient _client;

  @override
  Future<void> setNotificationsEnabled(bool enabled) async {
    await _client.patch(
      '/me/preferences',
      data: {'notificationsEnabled': enabled},
    );
  }

  @override
  Future<void> setLocale(String? languageCode) async {
    // `locale: null` es un valor con significado ("el del sistema"), no un
    // campo ausente: tiene que viajar en el cuerpo.
    await _client.patch('/me/preferences', data: {'locale': languageCode});
  }
}
