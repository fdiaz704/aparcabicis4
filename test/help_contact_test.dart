// test/help_contact_test.dart
// Los datos de contacto de Ayuda y Ajustes son de la ciudad (CityConfig), no
// textos fijos de la app.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/config/cities/demo.dart';
import 'package:aparcabicis4/config/cities/palma.dart';
import 'package:aparcabicis4/config/city_config.dart';
import 'package:aparcabicis4/l10n/app_localizations.dart';
import 'package:aparcabicis4/providers/auth_provider.dart';
import 'package:aparcabicis4/providers/preferences_provider.dart';
import 'package:aparcabicis4/repositories/fake/fake_auth_repository.dart';
import 'package:aparcabicis4/repositories/fake/fake_backend.dart';
import 'package:aparcabicis4/screens/main/help_screen.dart';
import 'package:aparcabicis4/providers/session_provider.dart';
import 'package:aparcabicis4/repositories/fake/fake_config_repository.dart';
import 'package:aparcabicis4/screens/main/settings_screen.dart';
import 'package:aparcabicis4/services/storage_service.dart';
import 'package:aparcabicis4/utils/helpers.dart';

Widget _app(CityConfig city, Widget home) {
  final backend = FakeBackend(seedParkings: const [], latency: Duration.zero);
  return MultiProvider(
    providers: [
      Provider<CityConfig>.value(value: city),
      ChangeNotifierProvider(create: (_) => PreferencesProvider()),
      ChangeNotifierProvider(
        create: (_) =>
            SessionProvider(configRepository: FakeConfigRepository(backend)),
      ),
      ChangeNotifierProvider(
        create: (_) => AuthProvider(authRepository: FakeAuthRepository(backend)),
      ),
    ],
    child: MaterialApp(
      locale: const Locale('es'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: city.supportedLocales,
      home: home,
    ),
  );
}

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Aparcabicis',
      packageName: 'com.r3recymed.aparcabicis.demo',
      version: '1.2.3',
      buildNumber: '42',
      buildSignature: '',
    );
    await StorageService.initialize();
  });

  Future<void> openContactTab(WidgetTester tester, CityConfig city) async {
    await tester.pumpWidget(_app(city, const HelpScreen()));
    await tester.tap(find.text('Contacto'));
    await tester.pumpAndSettle();
  }

  testWidgets('Ayuda enseña el teléfono, el correo y la oficina de la ciudad',
      (tester) async {
    await openContactTab(tester, demoCity);

    expect(find.text(demoCity.supportPhone), findsOneWidget);
    expect(find.text(demoCity.supportEmail), findsOneWidget);

    await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.text('Oficinas centrales'), findsOneWidget);
    expect(find.text(demoCity.office!.street), findsOneWidget);
    expect(find.text(demoCity.office!.cityLine), findsOneWidget);
  });

  testWidgets('una ciudad sin oficina no enseña la de otra', (tester) async {
    expect(palmaCity.office, isNull);
    await openContactTab(tester, palmaCity);

    expect(find.text(palmaCity.supportEmail), findsOneWidget);
    await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.text('Oficinas centrales'), findsNothing);
    expect(find.textContaining('Madrid'), findsNothing);
  });

  testWidgets('«Llamar a soporte» de Ajustes marca el teléfono de la ciudad',
      (tester) async {
    final realUrlOpener = AppHelpers.urlOpener;
    addTearDown(() => AppHelpers.urlOpener = realUrlOpener);
    final opened = <Uri>[];
    AppHelpers.urlOpener = (uri) async {
      opened.add(uri);
      return true;
    };

    await tester.pumpWidget(
      _app(palmaCity, const Scaffold(body: SettingsScreen())),
    );
    await tester.pumpAndSettle();
    final callSupport = find.text('Llamar a soporte');
    await tester.ensureVisible(callSupport);
    await tester.pumpAndSettle();
    await tester.tap(callSupport);
    await tester.pumpAndSettle();

    expect(opened, [Uri(scheme: 'tel', path: palmaCity.supportPhone)]);
  });
}
