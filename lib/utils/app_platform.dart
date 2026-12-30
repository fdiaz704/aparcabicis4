// lib/utils/app_platform.dart
import 'package:flutter/foundation.dart';

/// Único punto donde la app pregunta en qué plataforma corre.
///
/// Se pregunta a `defaultTargetPlatform` y no a `dart:io`: da lo mismo en un
/// dispositivo, y en un test se puede sustituir (`TargetPlatformVariant`), que
/// es lo que permite probar la rama de iOS sin un iPhone. Con `Platform.isIOS`
/// esa rama no pasaba por ningún test.
abstract final class AppPlatform {
  static bool get isIOS => defaultTargetPlatform == TargetPlatform.iOS;

  static bool get isAndroid => defaultTargetPlatform == TargetPlatform.android;

  /// Nombre de la plataforma en el contrato de la API (`POST /check_version`).
  static String get apiName => isIOS ? 'ios' : 'android';
}
