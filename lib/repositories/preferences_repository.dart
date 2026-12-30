// lib/repositories/preferences_repository.dart

/// Preferencias del usuario guardadas en el servidor (specs/04-API.md,
/// `PATCH /me/preferences`, RF-6.2/6.3).
abstract interface class PreferencesRepository {
  /// Conmutador de avisos.
  Future<void> setNotificationsEnabled(bool enabled);

  /// Idioma elegido (`es`, `ca`) o null para "el del sistema".
  Future<void> setLocale(String? languageCode);
}
