// test/tool/maps_key_from_project_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/maps_key_from_project.dart';

/// Clave con la forma de las de Google. Se compone aquí para que en el
/// repositorio no haya ningún literal que un escáner de secretos confunda.
String fakeKey(String fill) => 'AIza${fill * 35}';

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('maps_key_test'));
  tearDown(() => root.deleteSync(recursive: true));

  File write(String relative, String content) =>
      File('${root.path}/$relative')
        ..createSync(recursive: true)
        ..writeAsStringSync(content);

  test('encuentra la clave del manifiesto aunque el meta-data ocupe varias líneas', () {
    write('android/app/src/main/AndroidManifest.xml', '''
<meta-data
    android:name="com.google.android.geo.API_KEY"
    android:value="${fakeKey('a')}"/>
''');

    final chosen = chooseKey(findKeys(root));

    expect(chosen.value, fakeKey('a'));
    expect(chosen.isMaps, isTrue);
  });

  test('prefiere la clave marcada como de Maps a la de Firebase y a otras', () {
    write('android/secrets.properties', 'MAPS_API_KEY=${fakeKey('m')}\n');
    write('android/app/google-services.json', '{"current_key": "${fakeKey('f')}"}');
    write('lib/otra.dart', "const k = '${fakeKey('o')}';\n${'// relleno\n' * 40}");

    expect(chooseKey(findKeys(root)).value, fakeKey('m'));
  });

  test('dado un fichero concreto solo mira ese, aunque la clave no lleve marca de Maps', () {
    write('android/secrets.properties', 'MAPS_API_KEY=${fakeKey('m')}\n');
    final main = write('lib/main.dart', "const apiKey = '${fakeKey('d')}';\n");

    final chosen = chooseKey(findKeys(main));

    expect(chosen.value, fakeKey('d'));
    expect(chosen.file, main.path);
  });

  test('una clave sin marca en main.dart se elige si es la única de la carpeta', () {
    write('lib/main.dart', "const apiKey = '${fakeKey('d')}';\n");
    write('lib/firebase_options.dart', "apiKey: '${fakeKey('f')}'");

    expect(chooseKey(findKeys(root)).value, fakeKey('d'));
  });

  test('no entra en carpetas generadas', () {
    write('build/app/intermediates/AndroidManifest.xml', 'geo.API_KEY ${fakeKey('b')}');

    expect(
      () => chooseKey(findKeys(root)),
      throwsA(isA<KeyLookupException>().having((e) => e.exitCode, 'exitCode', 2)),
    );
  });

  test('con dos claves de Maps distintas no elige y nombra los ficheros, no las claves', () {
    write('a/secrets.properties', 'MAPS_API_KEY=${fakeKey('1')}\n');
    write('b/secrets.properties', 'MAPS_API_KEY=${fakeKey('2')}\n');

    expect(
      () => chooseKey(findKeys(root)),
      throwsA(isA<KeyLookupException>()
          .having((e) => e.exitCode, 'exitCode', 3)
          .having((e) => e.message, 'message', contains('secrets.properties'))
          .having((e) => e.message, 'message', isNot(contains('AIza')))),
    );
  });

  test('sustituye el texto de relleno y repetirlo no cambia nada', () {
    final target = write('destino/secrets.properties',
        '# comentario\nMAPS_API_KEY=PASTE_YOUR_ROTATED_KEY_HERE\nOTRA=1\n');

    expect(writeKey(target, fakeKey('k')), isTrue);
    expect(target.readAsStringSync(),
        '# comentario\nMAPS_API_KEY=${fakeKey('k')}\nOTRA=1\n');
    expect(writeKey(target, fakeKey('k')), isFalse);
  });

  test('crea el fichero si no existe', () {
    final target = File('${root.path}/nuevo.properties');

    expect(writeKey(target, fakeKey('n')), isTrue);
    expect(target.readAsStringSync(), 'MAPS_API_KEY=${fakeKey('n')}\n');
  });

  test('quita las comillas de una carpeta arrastrada a la terminal', () {
    expect(cleanPath(' "C:\\Mis proyectos\\otro" '), 'C:\\Mis proyectos\\otro');
    expect(cleanPath("'/home/u/otro'"), '/home/u/otro');
    expect(cleanPath('C:\\otro'), 'C:\\otro');
  });
}
