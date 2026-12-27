// test/support_call_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/config/cities/demo.dart';
import 'package:aparcabicis4/config/city_config.dart';
import 'package:aparcabicis4/l10n/app_localizations.dart';
import 'package:aparcabicis4/models/access_result.dart';
import 'package:aparcabicis4/providers/parkings_provider.dart';
import 'package:aparcabicis4/providers/reservations_provider.dart';
import 'package:aparcabicis4/repositories/fake/fake_access_repository.dart';
import 'package:aparcabicis4/repositories/fake/fake_backend.dart';
import 'package:aparcabicis4/repositories/fake/fake_parkings_repository.dart';
import 'package:aparcabicis4/repositories/fake/fake_reservations_repository.dart';
import 'package:aparcabicis4/screens/main/active_reservation_screen.dart';
import 'package:aparcabicis4/services/navigation_service.dart';
import 'package:aparcabicis4/services/storage_service.dart';
import 'package:aparcabicis4/utils/constants.dart';
import 'package:aparcabicis4/utils/helpers.dart';

/// Lo mismo que lanza url_launcher en Android cuando ninguna app atiende el
/// enlace.
Future<bool> _noDialer(Uri uri) async {
  throw PlatformException(
    code: 'ACTIVITY_NOT_FOUND',
    message: 'No Activity found to handle intent { $uri }',
  );
}

void main() {
  late FakeBackend backend;
  late ReservationsProvider reservations;
  late ParkingsProvider parkings;
  late Future<bool> Function(Uri uri) realUrlOpener;

  final parking = demoCity.seedParkings.first;
  final supportPhone = demoCity.supportPhone;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await StorageService.initialize();

    realUrlOpener = AppHelpers.urlOpener;
    addTearDown(() => AppHelpers.urlOpener = realUrlOpener);

    // El mapa de cabecera es una vista nativa de Google Maps: en tests no hay
    // plataforma que la cree ni que responda a su canal, así que se simulan.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .allMessagesHandler = (channel, handler, message) async {
      const codec = StandardMethodCodec();
      if (channel == SystemChannels.platform_views.name) {
        final call = codec.decodeMethodCall(message);
        return codec.encodeSuccessEnvelope(call.method == 'create' ? 1 : null);
      }
      if (channel.startsWith('plugins.flutter.io/google_maps')) {
        return codec.encodeSuccessEnvelope(null);
      }
      return handler?.call(message);
    };
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger.allMessagesHandler = null);

    backend = FakeBackend(
      seedParkings: demoCity.seedParkings,
      latency: Duration.zero,
    );
    reservations = ReservationsProvider(
      reservationsRepository: FakeReservationsRepository(backend),
      // La pasarela no responde: la pantalla entra en modo degradado (RF-4.7).
      accessRepository: FakeAccessRepository(
        backend,
        simulatedStatus: AccessStatus.timeout,
      ),
    );
    parkings = ParkingsProvider(
      parkingsRepository: FakeParkingsRepository(backend),
    );
  });

  /// Deja la pantalla de reserva con el aviso de puerta no disponible a la
  /// vista y devuelve los textos de la app.
  Future<AppLocalizations> pumpDoorUnavailable(WidgetTester tester) async {
    await tester.runAsync(() async {
      await parkings.refresh();
      await reservations.createReservation(parking);
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<CityConfig>.value(value: demoCity),
          ChangeNotifierProvider.value(value: reservations),
          ChangeNotifierProvider.value(value: parkings),
        ],
        child: MaterialApp(
          navigatorKey: NavigationService.navigatorKey,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          initialRoute: AppRoutes.activeReservation,
          routes: {
            AppRoutes.activeReservation: (_) => const ActiveReservationScreen(),
          },
        ),
      ),
    );
    await tester.pump();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(ActiveReservationScreen)),
    );
    await tester.ensureVisible(find.text(l10n.activeOpenDoor));
    await tester.tap(find.text(l10n.activeOpenDoor));
    // La apertura es E/S real del backend simulado: se le da tiempo.
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.text(l10n.activeDoorUnavailable), findsOneWidget);
    return l10n;
  }

  group('AppHelpers.launchPhoneCall', () {
    test('abre el marcador con un enlace tel: y sin preguntar antes', () async {
      final opened = <Uri>[];
      AppHelpers.urlOpener = (uri) async {
        opened.add(uri);
        return true;
      };

      expect(await AppHelpers.launchPhoneCall(supportPhone), isTrue);
      expect(opened, [Uri.parse('tel:$supportPhone')]);
    });

    test('si no hay marcador devuelve false en vez de lanzar', () async {
      AppHelpers.urlOpener = _noDialer;

      expect(await AppHelpers.launchPhoneCall(supportPhone), isFalse);
    });
  });

  group('El aviso de puerta no disponible', () {
    /// La reserva sigue en pantalla, sin aviso, y «Abrir puerta» se puede
    /// volver a pulsar.
    void expectBackOnReservation(AppLocalizations l10n, List<Uri> opened) {
      expect(find.text(l10n.activeDoorUnavailable), findsNothing);
      expect(find.byType(ActiveReservationScreen), findsOneWidget);
      expect(find.text(l10n.activeOpenDoor).hitTestable(), findsOneWidget);
      expect(reservations.hasActiveReservation, isTrue);
      expect(opened, isEmpty, reason: 'no se debe llamar a soporte');
    }

    late List<Uri> opened;

    setUp(() {
      opened = [];
      AppHelpers.urlOpener = (uri) async {
        opened.add(uri);
        return true;
      };
    });

    testWidgets('se cierra al tocar fuera de él y vuelve a la reserva',
        (tester) async {
      final l10n = await pumpDoorUnavailable(tester);

      // Una esquina de la pantalla, lejos del aviso.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expectBackOnReservation(l10n, opened);
    });

    testWidgets('se cierra al tocar el propio aviso, fuera del botón',
        (tester) async {
      final l10n = await pumpDoorUnavailable(tester);

      await tester.tap(find.text(l10n.activeDoorUnavailable));
      await tester.pumpAndSettle();

      expectBackOnReservation(l10n, opened);
    });

    testWidgets('tras cerrarlo se puede volver a intentar abrir la puerta',
        (tester) async {
      final l10n = await pumpDoorUnavailable(tester);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      await tester.tap(find.text(l10n.activeOpenDoor));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      // La puerta simulada sigue sin responder: el reintento se ha hecho y
      // vuelve a salir el aviso.
      expect(find.text(l10n.activeDoorUnavailable), findsOneWidget);
      expect(opened, isEmpty);
    });
  });

  group('«Llamar a soporte» en el aviso de puerta no disponible', () {
    testWidgets('abre el marcador con el teléfono de la ciudad',
        (tester) async {
      final opened = <Uri>[];
      AppHelpers.urlOpener = (uri) async {
        opened.add(uri);
        return true;
      };
      final l10n = await pumpDoorUnavailable(tester);

      await tester.tap(find.text(l10n.settingsCallSupport));
      await tester.pumpAndSettle();

      expect(opened, [Uri.parse('tel:$supportPhone')]);
      expect(find.text(l10n.settingsCallSupportError(supportPhone)),
          findsNothing);
    });

    testWidgets('si el marcador no se abre, enseña el número y no deja '
        'ninguna excepción sin capturar', (tester) async {
      AppHelpers.urlOpener = _noDialer;
      final l10n = await pumpDoorUnavailable(tester);

      await tester.tap(find.text(l10n.settingsCallSupport));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text(l10n.settingsCallSupportError(supportPhone)),
          findsOneWidget);
      expect(find.textContaining(supportPhone), findsOneWidget);
    });

    testWidgets('si el sistema rechaza abrirlo (false), también enseña el '
        'número', (tester) async {
      AppHelpers.urlOpener = (uri) async => false;
      final l10n = await pumpDoorUnavailable(tester);

      await tester.tap(find.text(l10n.settingsCallSupport));
      await tester.pumpAndSettle();

      expect(find.text(l10n.settingsCallSupportError(supportPhone)),
          findsOneWidget);
    });
  });
}
