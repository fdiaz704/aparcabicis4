// lib/services/diagnostics_log.dart
import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Traza de diagnóstico que queda en el registro del sistema (logcat en
/// Android), también en compilaciones de release.
///
/// Solo anota qué pantalla entra o sale, cambios de estado y cuántos
/// fotogramas se dibujan: ni correos, ni identificadores, ni respuestas del
/// servidor. Sirve para ver desde fuera qué hace la app en un móvil real.
class DiagLog {
  DiagLog._();

  /// Prefijo de todas las líneas, para filtrarlas en el registro.
  static const String tag = 'APB';

  /// Cada cuánto se anota el número de fotogramas dibujados.
  static const Duration frameReportInterval = Duration(seconds: 2);

  static int _frames = 0;
  static Timer? _frameTimer;

  static void log(String message) => debugPrint('$tag $message');

  /// Cuenta los fotogramas que dibuja Flutter. Una pantalla quieta no dibuja
  /// ninguno; si algo se anima sin parar, aquí sale.
  static void startFrameCounter() {
    if (_frameTimer != null) return;

    SchedulerBinding.instance.addPersistentFrameCallback((_) => _frames++);
    _frameTimer = Timer.periodic(frameReportInterval, (_) {
      if (_frames == 0) return;
      log('frames $_frames en ${frameReportInterval.inSeconds}s');
      _frames = 0;
    });
  }
}

/// Anota cada pantalla que entra o sale del navegador.
class DiagNavigatorObserver extends NavigatorObserver {
  static String _name(Route<dynamic>? route) =>
      route == null ? '-' : (route.settings.name ?? route.runtimeType.toString());

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    DiagLog.log('nav push ${_name(route)} (sobre ${_name(previousRoute)})');
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    DiagLog.log('nav pop ${_name(route)} (queda ${_name(previousRoute)})');
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    DiagLog.log('nav remove ${_name(route)}');
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    DiagLog.log('nav replace ${_name(oldRoute)} por ${_name(newRoute)}');
  }
}
