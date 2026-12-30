// lib/widgets/build_config_error_app.dart

import 'package:flutter/widgets.dart';

/// Pantalla única de una compilación mal configurada (ciudad o entorno
/// desconocidos, flavor que no coincide, datos de relleno en una publicación).
///
/// Sustituye a la pantalla en blanco que dejaba la excepción al arrancar. Va
/// sin tema ni traducciones a propósito: se muestra antes de montar la app y
/// solo la ve quien compila, nunca un usuario (una compilación publicable no
/// llega aquí).
class BuildConfigErrorApp extends StatelessWidget {
  const BuildConfigErrorApp({required this.message, super.key});

  static const String title = 'Compilación no válida';

  final String message;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFFFFFFFF),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  title,
                  style: TextStyle(
                    color: Color(0xFFB00020),
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  message,
                  style: const TextStyle(color: Color(0xFF000000), fontSize: 16),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
