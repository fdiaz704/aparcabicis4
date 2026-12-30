import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import '../utils/app_platform.dart';

class NavigationService {
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  static BuildContext? get context => navigatorKey.currentContext;

  static Future<T?> pushNamed<T extends Object?>(String routeName, {Object? arguments}) {
    return navigatorKey.currentState!.pushNamed<T>(routeName, arguments: arguments);
  }

  static Future<T?> pushReplacementNamed<T extends Object?, TO extends Object?>(
    String routeName, {
    Object? arguments,
    TO? result,
  }) {
    return navigatorKey.currentState!.pushReplacementNamed<T, TO>(
      routeName,
      arguments: arguments,
      result: result,
    );
  }

  static void pop<T extends Object?>([T? result]) {
    return navigatorKey.currentState!.pop<T>(result);
  }

  /// Deja [routeName] como única pantalla.
  ///
  /// Si ya es la pantalla visible no hace nada. Varias partes de la app piden
  /// la misma pantalla ante el mismo cambio de estado (la pantalla de reserva
  /// al quedarse sin reserva, y quien la canceló); sin esta guarda cada
  /// petición apila otra copia y otra transición sobre la anterior, y la
  /// pantalla se ve temblar.
  ///
  /// Con [arguments] sí se sustituye aunque ya sea la visible: quien los manda
  /// trae algo que enseñar (el aviso de reserva caducada en el login) y
  /// descartarlo lo dejaría sin mostrar.
  static Future<T?> pushNamedAndClearStack<T extends Object?>(String routeName, {Object? arguments}) {
    if (arguments == null && _topRouteName() == routeName) {
      return Future<T?>.value();
    }

    return navigatorKey.currentState!.pushNamedAndRemoveUntil<T>(
      routeName,
      (route) => false,
      arguments: arguments,
    );
  }

  /// Nombre de la ruta que está arriba de la pila. `popUntil` con un predicado
  /// que acepta la primera ruta no desapila nada: solo la deja ver.
  static String? _topRouteName() {
    String? name;
    navigatorKey.currentState!.popUntil((route) {
      name = route.settings.name;
      return true;
    });
    return name;
  }

  static bool canPop() {
    return navigatorKey.currentState!.canPop();
  }

  // Platform-adaptive navigation methods
  static Future<T?> pushAdaptive<T extends Object?>(Widget page, {String? routeName}) {
    if (AppPlatform.isIOS) {
      return navigatorKey.currentState!.push<T>(
        CupertinoPageRoute<T>(
          builder: (context) => page,
          settings: routeName != null ? RouteSettings(name: routeName) : null,
        ),
      );
    } else {
      return navigatorKey.currentState!.push<T>(
        MaterialPageRoute<T>(
          builder: (context) => page,
          settings: routeName != null ? RouteSettings(name: routeName) : null,
        ),
      );
    }
  }

  static Future<T?> pushReplacementAdaptive<T extends Object?, TO extends Object?>(
    Widget page, {
    String? routeName,
    TO? result,
  }) {
    if (AppPlatform.isIOS) {
      return navigatorKey.currentState!.pushReplacement<T, TO>(
        CupertinoPageRoute<T>(
          builder: (context) => page,
          settings: routeName != null ? RouteSettings(name: routeName) : null,
        ),
        result: result,
      );
    } else {
      return navigatorKey.currentState!.pushReplacement<T, TO>(
        MaterialPageRoute<T>(
          builder: (context) => page,
          settings: routeName != null ? RouteSettings(name: routeName) : null,
        ),
        result: result,
      );
    }
  }

  static Future<T?> pushModalAdaptive<T extends Object?>(Widget page) {
    if (AppPlatform.isIOS) {
      return navigatorKey.currentState!.push<T>(
        CupertinoPageRoute<T>(
          builder: (context) => page,
          fullscreenDialog: true,
        ),
      );
    } else {
      return navigatorKey.currentState!.push<T>(
        MaterialPageRoute<T>(
          builder: (context) => page,
          fullscreenDialog: true,
        ),
      );
    }
  }
}
