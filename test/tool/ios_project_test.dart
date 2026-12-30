// test/tool/ios_project_test.dart
//
// El proyecto de Xcode no se puede compilar fuera de un Mac. Lo que sí se
// vigila aquí es que no se desajuste respecto de Android: las mismas ciudades,
// los mismos identificadores y nombres, y las reglas de publicación (solo
// móviles, iOS mínimo, permisos).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// iOS mínimo. El mismo que MIN_IOS en tool/ios_flavors.rb.
const String kMinIos = '15.0';

String read(String path) => File(path).readAsStringSync();

/// Ciudad => nombre visible, tal como los declara Android.
Map<String, String> androidFlavors() {
  final gradle = read('android/app/build.gradle.kts');
  final flavor = RegExp(
    r'create\("(\w+)"\)\s*\{[^}]*?applicationIdSuffix = "\.(\w+)"[^}]*?'
    r'resValue\("string", "app_name", "([^"]+)"\)',
  );
  return {
    for (final match in flavor.allMatches(gradle))
      if (match.group(1) == match.group(2)) match.group(1)!: match.group(3)!,
  };
}

String androidBaseId() => RegExp(
  r'applicationId = "([\w.]+)"',
).firstMatch(read('android/app/build.gradle.kts'))!.group(1)!;

void main() {
  final project = read('ios/Runner.xcodeproj/project.pbxproj');
  final plist = read('ios/Runner/Info.plist');
  final podfile = read('ios/Podfile');
  final flavors = androidFlavors();

  test('Android declara las ciudades que este test sabe leer', () {
    expect(flavors.keys, containsAll(<String>['demo', 'palma']));
    final cityFiles = Directory('lib/config/cities').listSync().map(
      (file) => file.uri.pathSegments.last.replaceAll('.dart', ''),
    );
    expect(flavors.keys.toSet(), cityFiles.toSet());
  });

  test('cada ciudad de Android tiene en iOS sus configuraciones, su esquema, '
      'su identificador y su nombre', () {
    for (final entry in flavors.entries) {
      final city = entry.key;
      for (final type in ['Debug', 'Profile', 'Release']) {
        final config = '$type-$city';
        // Proyecto, Runner y RunnerTests.
        expect(
          RegExp('/\\* $config \\*/ = \\{').allMatches(project),
          hasLength(3),
          reason: config,
        );
        final xcconfig = File('ios/Flutter/$config.xcconfig');
        expect(xcconfig.existsSync(), isTrue, reason: xcconfig.path);
        expect(
          xcconfig.readAsStringSync(),
          allOf(
            contains('Pods-Runner.${type.toLowerCase()}-$city.xcconfig'),
            contains('#include "Generated.xcconfig"'),
            contains('#include? "Secrets.xcconfig"'),
          ),
        );
        expect(
          podfile,
          contains("'$config' => :${type == 'Debug' ? 'debug' : 'release'}"),
        );
      }

      final scheme = read(
        'ios/Runner.xcodeproj/xcshareddata/xcschemes/$city.xcscheme',
      );
      expect(scheme, contains('buildConfiguration = "Debug-$city"'));
      expect(scheme, contains('buildConfiguration = "Profile-$city"'));
      expect(scheme, contains('buildConfiguration = "Release-$city"'));
      expect(scheme, isNot(contains('buildConfiguration = "Debug"')));

      expect(
        'PRODUCT_BUNDLE_IDENTIFIER = ${androidBaseId()}.$city;'.allMatches(
          project,
        ),
        hasLength(3),
        reason: 'identificador de $city',
      );
      expect(
        'APP_DISPLAY_NAME = "${entry.value}";'.allMatches(project),
        hasLength(3),
        reason: 'nombre de $city',
      );
    }
    expect(plist, contains(r'<string>$(APP_DISPLAY_NAME)</string>'));
  });

  test('iOS mínimo: el mismo en el proyecto y en el Podfile', () {
    final targets = RegExp(
      r'IPHONEOS_DEPLOYMENT_TARGET = ([\d.]+);',
    ).allMatches(project).map((match) => match.group(1)).toSet();
    expect(targets, {kMinIos});
    expect(podfile, contains("platform :ios, '$kMinIos'"));
  });

  test('solo móviles: ni iPad ni tabletas', () {
    final families = RegExp(
      r'TARGETED_DEVICE_FAMILY = ([^;]+);',
    ).allMatches(project).map((match) => match.group(1)).toSet();
    expect(families, {'1'});
    expect(plist, isNot(contains('~ipad')));
    expect(
      plist,
      matches(
        RegExp(
          r'<key>UIRequiredDeviceCapabilities</key>\s*<array>\s*'
          r'<string>telephony</string>',
        ),
      ),
    );
    expect(
      read('android/app/src/main/AndroidManifest.xml'),
      contains(
        '<uses-feature android:name="android.hardware.telephony" '
        'android:required="true" />',
      ),
    );
  });

  test('Info.plist: solo la ubicación en uso, sin pregunta de cifrado y con '
      'ciclo de vida por escenas', () {
    expect(plist, contains('NSLocationWhenInUseUsageDescription'));
    expect(plist, isNot(contains('NSLocationAlways')));
    expect(
      plist,
      matches(RegExp(r'<key>ITSAppUsesNonExemptEncryption</key>\s*<false/>')),
    );
    expect(plist, contains('UIApplicationSceneManifest'));
    expect(plist, contains('<string>FlutterSceneDelegate</string>'));
    expect(
      read('ios/Runner/AppDelegate.swift'),
      contains('FlutterImplicitEngineDelegate'),
    );
  });

  test('la clave de Google Maps no está en el repositorio y sin ella no se '
      'archiva', () {
    expect(plist, contains(r'<string>$(MAPS_API_KEY)</string>'));
    expect(project, contains('Comprobar la clave de Google Maps'));
    expect(project, contains(r'[ \"${ACTION:-}\" = \"install\" ]'));
    for (final path in [
      'ios/Runner.xcodeproj/project.pbxproj',
      'ios/Runner/Info.plist',
      'ios/Runner/AppDelegate.swift',
      'ios/Flutter/Secrets.xcconfig.example',
    ]) {
      expect(
        RegExp(r'AIza[0-9A-Za-z_-]{35}').hasMatch(read(path)),
        isFalse,
        reason: path,
      );
    }
  });

  test('Podfile.lock, si existe, corresponde a los plugins de hoy', () {
    final lock = File('ios/Podfile.lock');
    if (!lock.existsSync()) return;
    final content = lock.readAsStringSync();
    expect(content, contains('google_maps_flutter_ios'));
    expect(content, contains('flutter_secure_storage'));
    expect(content, isNot(contains('fluttertoast')));
    expect(content, isNot(contains('video_player')));
  });
}
