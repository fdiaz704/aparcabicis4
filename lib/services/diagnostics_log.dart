// lib/services/diagnostics_log.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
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

  /// Commit del que salió esta compilación (`--dart-define=BUILD_COMMIT=`).
  /// El número de versión lo pone el empaquetado de Android y puede cambiar
  /// aunque el código Dart del APK sea antiguo; esto viaja dentro del código.
  static const String buildCommit = String.fromEnvironment('BUILD_COMMIT');

  /// Texto que `tool/instalar_movil.ps1` busca dentro del APK y en el
  /// registro del móvil para comprobar qué código se está ejecutando.
  static const String buildMarker = 'build:$buildCommit';

  /// Los mensajes de error se recortan: basta para reconocer el fallo.
  static const int maxErrorLength = 300;

  static int _frames = 0;
  static Timer? _frameTimer;
  static final Map<String, int> _counters = <String, int>{};
  static bool _probesStarted = false;

  static void log(String message) => debugPrint('$tag $message');

  /// Suma uno a un contador que sale junto al número de fotogramas. Para lo
  /// que pasa demasiadas veces como para anotarlo línea a línea (un `build`).
  static void count(String name) {
    _counters[name] = (_counters[name] ?? 0) + 1;
  }

  /// Cuenta los fotogramas que dibuja Flutter. Una pantalla quieta no dibuja
  /// ninguno; si algo se anima sin parar, aquí sale.
  static void startFrameCounter() {
    if (_frameTimer != null) return;

    log('arranque $buildMarker');
    SchedulerBinding.instance.addPersistentFrameCallback((_) => _frames++);
    _frameTimer = Timer.periodic(frameReportInterval, (_) {
      if (_frames == 0 && _counters.isEmpty) return;
      final counters = _counters.entries
          .map((entry) => '${entry.key}=${entry.value}')
          .join(' ');
      log('frames $_frames en ${frameReportInterval.inSeconds}s $counters');
      _frames = 0;
      _counters.clear();
    });
  }

  /// Anota lo que puede mover la pantalla sin que cambie de ruta: errores de
  /// dibujo (en release dejan un recuadro gris y nada más), cambios de tamaño
  /// de la ventana o del teclado, y cambios de foco.
  static void startProbes() {
    if (_probesStarted) return;
    _probesStarted = true;

    final previousFlutterError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      log('error flutter: ${_short(details.exceptionAsString())}'
          ' | en ${details.library ?? '-'}'
          ' | ${details.context?.toDescription() ?? '-'}');
      previousFlutterError?.call(details);
    };

    final previousPlatformError = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      log('error dart: ${_short(error.toString())}');
      return previousPlatformError?.call(error, stack) ?? false;
    };

    WidgetsBinding.instance.addObserver(_MetricsProbe());

    FocusManager.instance.addListener(() {
      final focus = FocusManager.instance.primaryFocus;
      log('foco: ${focus?.context?.widget.runtimeType ?? 'ninguno'}');
    });
  }

  static String _short(String text) {
    final oneLine = text.replaceAll('\n', ' ');
    return oneLine.length <= maxErrorLength
        ? oneLine
        : '${oneLine.substring(0, maxErrorLength)}…';
  }
}

/// Anota cada cambio de tamaño de la ventana, del teclado o de las barras del
/// sistema: si la pantalla "tiembla" por esto, sale una línea por sacudida.
class _MetricsProbe with WidgetsBindingObserver {
  @override
  void didChangeMetrics() {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return;

    final view = views.first;
    final ratio = view.devicePixelRatio;
    String px(double physical) => (physical / ratio).toStringAsFixed(0);

    DiagLog.log('ventana ${px(view.physicalSize.width)}x'
        '${px(view.physicalSize.height)}'
        ' teclado=${px(view.viewInsets.bottom)}'
        ' barras=${px(view.padding.top)}/${px(view.padding.bottom)}');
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
