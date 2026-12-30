// lib/utils/json_read.dart

/// Lectura tolerante de los campos de una respuesta JSON del servidor.
///
/// Un número puede llegar como entero, decimal o texto según la versión de PHP
/// y del driver de base de datos; aquí se aceptan las tres formas. Lo que de
/// verdad no sirve (falta, o no es convertible) lanza [FormatException] con el
/// nombre del campo, para que quien parsea una lista descarte ese elemento y
/// no la lista entera.
abstract final class JsonRead {
  static String string(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is String) return value;
    if (value is num) return value.toString();
    throw FormatException('Campo "$key" ausente o no es texto', value);
  }

  static String? stringOrNull(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is String) return value;
    if (value is num) return value.toString();
    throw FormatException('Campo "$key" no es texto', value);
  }

  static int integer(Map<String, dynamic> json, String key) {
    final value = intOrNull(json, key);
    if (value == null) throw FormatException('Campo "$key" ausente', json[key]);
    return value;
  }

  static int? intOrNull(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is int) return value;
    if (value is num && value.isFinite) return value.round();
    if (value is String) {
      final parsed = num.tryParse(value.trim());
      if (parsed != null && parsed.isFinite) return parsed.round();
    }
    throw FormatException('Campo "$key" no es un número', value);
  }

  static double decimal(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is num && value.isFinite) return value.toDouble();
    if (value is String) {
      final parsed = double.tryParse(value.trim());
      if (parsed != null && parsed.isFinite) return parsed;
    }
    throw FormatException('Campo "$key" ausente o no es un número', value);
  }

  static DateTime date(Map<String, dynamic> json, String key) {
    final value = dateOrNull(json, key);
    if (value == null) throw FormatException('Campo "$key" ausente', json[key]);
    return value;
  }

  static DateTime? dateOrNull(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    throw FormatException('Campo "$key" no es una fecha', value);
  }

  /// Lista de enteros; los elementos que no lo sean se descartan.
  static List<int>? intListOrNull(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! List) return null;
    return [
      for (final item in value)
        if (item is int)
          item
        else if (item is num && item.isFinite)
          item.round()
        else if (item is String && int.tryParse(item.trim()) != null)
          int.parse(item.trim()),
    ];
  }
}
