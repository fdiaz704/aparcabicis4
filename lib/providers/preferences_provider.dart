import 'package:flutter/material.dart';

import '../repositories/preferences_repository.dart';
import '../services/storage_service.dart';
import '../utils/constants.dart';

/// Preferencias de la app (Ajustes): idioma, tema y avisos.
///
/// Se leen de forma **síncrona** en el constructor: si se cargaran con un
/// `Future`, el primer frame saldría con el idioma y el tema equivocados y el
/// usuario vería el parpadeo.
///
/// Idioma y avisos viajan además al servidor (`PATCH /me/preferences`). El
/// dispositivo manda: el cambio se aplica y se guarda en local al momento, y la
/// subida es de "mejor esfuerzo" — si no hay cobertura, el ajuste ya está hecho
/// aquí y no se le enseña un error al usuario por algo que no puede arreglar.
class PreferencesProvider extends ChangeNotifier {
  PreferencesProvider({PreferencesRepository? preferencesRepository})
      : _repository = preferencesRepository {
    _themeMode = _readThemeMode();
    _locale = _readLocale();
    _notificationsEnabled =
        StorageService.getBool(AppConstants.prefKeyNotificationsEnabled) ?? true;
  }

  final PreferencesRepository? _repository;

  late ThemeMode _themeMode;
  late Locale? _locale;
  late bool _notificationsEnabled;

  /// Tema activo. `system` sigue al del dispositivo.
  ThemeMode get themeMode => _themeMode;

  /// Idioma elegido, o `null` si se sigue al del sistema.
  Locale? get locale => _locale;

  /// Preferencia de avisos push. De momento **solo se guarda**: los avisos de
  /// reserva y uso son locales y no la consultan. El backend la usará cuando
  /// haya push (fase 4+).
  bool get notificationsEnabled => _notificationsEnabled;

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    await StorageService.setString(AppConstants.prefKeyThemeMode, mode.name);
  }

  /// [locale] `null` = seguir al idioma del sistema.
  Future<void> setLocale(Locale? locale) async {
    if (_locale?.languageCode == locale?.languageCode) return;
    _locale = locale;
    notifyListeners();
    if (locale == null) {
      await StorageService.remove(AppConstants.prefKeyLocale);
    } else {
      await StorageService.setString(
        AppConstants.prefKeyLocale,
        locale.languageCode,
      );
    }
    await _sync((repository) => repository.setLocale(locale?.languageCode));
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    if (_notificationsEnabled == enabled) return;
    _notificationsEnabled = enabled;
    notifyListeners();
    await StorageService.setBool(
      AppConstants.prefKeyNotificationsEnabled,
      enabled,
    );
    await _sync((repository) => repository.setNotificationsEnabled(enabled));
  }

  Future<void> _sync(
    Future<void> Function(PreferencesRepository repository) upload,
  ) async {
    final repository = _repository;
    if (repository == null) return;

    try {
      await upload(repository);
    } catch (e) {
      debugPrint('No se pudo sincronizar la preferencia: $e');
    }
  }

  static ThemeMode _readThemeMode() {
    final stored = StorageService.getString(AppConstants.prefKeyThemeMode);
    return ThemeMode.values.firstWhere(
      (mode) => mode.name == stored,
      orElse: () => ThemeMode.system,
    );
  }

  static Locale? _readLocale() {
    final stored = StorageService.getString(AppConstants.prefKeyLocale);
    return stored == null || stored.isEmpty ? null : Locale(stored);
  }
}
