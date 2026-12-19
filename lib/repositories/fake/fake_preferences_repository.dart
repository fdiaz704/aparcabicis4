// lib/repositories/fake/fake_preferences_repository.dart

import '../preferences_repository.dart';

/// Preferencias sin servidor: recuerda lo último recibido, para los tests.
class FakePreferencesRepository implements PreferencesRepository {
  bool? notificationsEnabled;
  String? locale;

  /// Número de cambios de idioma recibidos (null también cuenta).
  int localeChanges = 0;

  @override
  Future<void> setNotificationsEnabled(bool enabled) async {
    notificationsEnabled = enabled;
  }

  @override
  Future<void> setLocale(String? languageCode) async {
    locale = languageCode;
    localeChanges++;
  }
}
