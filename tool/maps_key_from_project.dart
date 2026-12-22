// tool/maps_key_from_project.dart
//
// Copia la clave de Google Maps de OTRO proyecto de este mismo equipo a
// android/secrets.properties, sin mostrarla en pantalla.
//
//   dart run tool/maps_key_from_project.dart
//   dart run tool/maps_key_from_project.dart "C:\ruta\al\otro\proyecto"
//   dart run tool/maps_key_from_project.dart "C:\ruta\al\otro\proyecto\lib\main.dart"
//
// Admite una carpeta o un fichero concreto. Sin argumento lo pregunta (se
// puede arrastrar a la terminal).
//
// Códigos de salida: 0 copiada o ya estaba · 1 error · 2 no hay ninguna clave
// en esa carpeta · 3 hay varias y no se puede elegir sola.
import 'dart:convert';
import 'dart:io';

/// Las claves de API de Google son "AIza" + 35 caracteres.
final RegExp kGoogleKey = RegExp(r'AIza[0-9A-Za-z_\-]{35}');

/// Marcas que identifican una clave como la de Maps (y no la de Firebase).
final RegExp kMapsMarker = RegExp(
  r'MAPS_API_KEY|geo\.API_KEY|provideAPIKey|GOOGLE_MAPS|googleMapsApiKey',
  caseSensitive: false,
);

/// Carpetas generadas o de dependencias: no contienen la clave de origen.
const Set<String> kSkippedDirs = {
  '.git', '.gradle', '.dart_tool', '.idea', 'build', 'node_modules', 'Pods',
};

/// Ficheros de Firebase: su clave tiene la misma forma, pero no es la de Maps.
const Set<String> kFirebaseFiles = {
  'google-services.json', 'GoogleService-Info.plist', 'firebase_options.dart',
};

/// Un fichero mayor no es configuración ni código fuente.
const int kMaxFileBytes = 2 * 1024 * 1024;

/// Distancia máxima (en caracteres) entre la marca de Maps y la clave. Cubre
/// el `<meta-data android:name=… android:value=…/>` partido en varias líneas.
const int kMarkerWindow = 200;

const String kTargetFile = 'android/secrets.properties';
const String kTargetKey = 'MAPS_API_KEY';

class FoundKey {
  FoundKey(this.value, this.file, {required this.isMaps});

  final String value;
  final String file;
  final bool isMaps;
}

class KeyLookupException implements Exception {
  KeyLookupException(this.exitCode, this.message);

  final int exitCode;
  final String message;
}

/// Busca claves de Google en [root], que es una carpeta o un fichero concreto.
/// En una carpeta no lee las subcarpetas generadas ni los ficheros de Firebase;
/// un fichero dado expresamente se lee siempre.
List<FoundKey> findKeys(FileSystemEntity root) {
  final found = <FoundKey>[];

  void scan(File file) {
    final String text;
    try {
      if (file.lengthSync() > kMaxFileBytes) return;
      // latin1 no falla nunca: sirve para buscar texto ASCII en cualquier fichero.
      text = latin1.decode(file.readAsBytesSync());
    } on FileSystemException {
      return; // fichero sin permiso de lectura: se trata como si no tuviera clave
    }

    for (final match in kGoogleKey.allMatches(text)) {
      final from = match.start - kMarkerWindow < 0 ? 0 : match.start - kMarkerWindow;
      final to = match.end + kMarkerWindow > text.length ? text.length : match.end + kMarkerWindow;
      found.add(FoundKey(
        match.group(0)!,
        file.path,
        isMaps: kMapsMarker.hasMatch(text.substring(from, to)),
      ));
    }
  }

  void visit(Directory dir) {
    final List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } on FileSystemException {
      return; // carpeta sin permiso de lectura: no puede contener la clave útil
    }

    for (final entry in entries) {
      final name = entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (entry is Directory) {
        if (!kSkippedDirs.contains(name)) visit(entry);
        continue;
      }
      if (entry is File && !kFirebaseFiles.contains(name)) scan(entry);
    }
  }

  if (root is File) {
    scan(root);
  } else if (root is Directory) {
    visit(root);
  }
  return found;
}

/// Elige la clave de Maps entre las encontradas, o explica por qué no puede.
FoundKey chooseKey(List<FoundKey> found) {
  if (found.isEmpty) {
    throw KeyLookupException(2, 'No hay ninguna clave de Google en esa ruta.');
  }

  final marked = found.where((k) => k.isMaps).toList();
  final candidates = marked.isNotEmpty ? marked : found;
  final distinct = {for (final k in candidates) k.value: k};

  if (distinct.length == 1) return distinct.values.first;

  final files = {for (final k in candidates) k.file}.toList()..sort();
  throw KeyLookupException(
    3,
    'Hay ${distinct.length} claves distintas y no se puede saber cuál es la de '
    'Maps. Están en:\n${files.map((f) => '  $f').join('\n')}\n'
    'Repite el comando dando el fichero que contiene la buena.',
  );
}

/// Deja `MAPS_API_KEY=<clave>` en [target]. Devuelve false si ya estaba.
bool writeKey(File target, String key) {
  final line = '$kTargetKey=$key';
  final existing = target.existsSync() ? target.readAsStringSync() : '';
  final current = RegExp('^\\s*$kTargetKey\\s*=.*\$', multiLine: true);

  final String updated;
  if (current.hasMatch(existing)) {
    updated = existing.replaceFirst(current, line);
  } else {
    updated = existing.isEmpty || existing.endsWith('\n')
        ? '$existing$line\n'
        : '$existing\n$line\n';
  }

  if (updated == existing) return false;
  target.writeAsStringSync(updated);
  return true;
}

/// Quita las comillas que añade la terminal al arrastrar una carpeta.
String cleanPath(String raw) {
  var path = raw.trim();
  if (path.length >= 2 &&
      ((path.startsWith('"') && path.endsWith('"')) ||
          (path.startsWith("'") && path.endsWith("'")))) {
    path = path.substring(1, path.length - 1);
  }
  return path;
}

int run(List<String> args) {
  if (!File('pubspec.yaml').existsSync() || !Directory('android').existsSync()) {
    stderr.writeln('Ejecuta el comando desde la carpeta del proyecto (donde está pubspec.yaml).');
    return 1;
  }

  String? raw = args.isNotEmpty ? args.join(' ') : null;
  if (raw == null) {
    stdout.write('Carpeta o fichero del otro proyecto (arrástralo aquí y pulsa Intro): ');
    raw = stdin.readLineSync();
  }

  final path = cleanPath(raw ?? '');
  final FileSystemEntity root;
  if (path.isNotEmpty && FileSystemEntity.isFileSync(path)) {
    root = File(path);
  } else if (path.isNotEmpty && FileSystemEntity.isDirectorySync(path)) {
    root = Directory(path);
  } else {
    stderr.writeln('No existe esa carpeta ni ese fichero: "$path"');
    return 1;
  }

  try {
    final chosen = chooseKey(findKeys(root));
    final changed = writeKey(File(kTargetFile), chosen.value);
    stdout.writeln(changed
        ? 'Clave de Google Maps copiada a $kTargetFile.'
        : 'La clave de $kTargetFile ya era esa: no se ha cambiado nada.');
    stdout.writeln('Origen: ${chosen.file}');
    return 0;
  } on KeyLookupException catch (e) {
    stderr.writeln(e.message);
    return e.exitCode;
  } on FileSystemException catch (e) {
    stderr.writeln('No se pudo escribir $kTargetFile: ${e.message}');
    return 1;
  }
}

void main(List<String> args) {
  exitCode = run(args);
}
