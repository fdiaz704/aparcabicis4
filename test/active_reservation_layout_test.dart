// test/active_reservation_layout_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/config/cities/demo.dart';
import 'package:aparcabicis4/config/city_config.dart';
import 'package:aparcabicis4/l10n/app_localizations.dart';
import 'package:aparcabicis4/models/parking.dart';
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

// Móvil pequeño (dp), con barra de estado y barra de navegación de tres
// botones: el caso en el que «Cancelar reserva» quedaba fuera de la vista.
const Size _smallPhone = Size(360, 780);
const double _statusBar = 28;
const double _navigationBar = 48;
const double _largeTextScale = 1.3;

// Aparcamiento con nombre y dirección mucho más largos que los de hoy.
const Parking _longAddressParking = Parking(
  id: 'largo',
  name: 'Aparcabicis Estació Intermodal Plaça d\'Espanya',
  address: 'Plaça d\'Espanya, s/n, junto a la entrada principal de la Estació '
      'Intermodal, frente al Parc de les Estacions, 07002 Palma, Illes Balears',
  availableSpots: 3,
  totalSpots: 10,
  lat: 39.5764,
  lng: 2.6540,
);

void main() {
  late ReservationsProvider reservations;
  late ParkingsProvider parkings;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await StorageService.initialize();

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

  });

  /// Pinta la pantalla de reserva de [parking] (recién reservada, o ya en uso
  /// con [inUse]) en una pantalla de [size] dp y devuelve los textos de la app.
  Future<AppLocalizations> pumpReservationScreen(
    WidgetTester tester, {
    required Size size,
    double textScale = 1.0,
    Parking? parking,
    bool inUse = false,
  }) async {
    final reserved = parking ?? demoCity.seedParkings.first;
    final backend = FakeBackend(
      seedParkings: parking == null ? demoCity.seedParkings : [parking],
      latency: Duration.zero,
    );
    reservations = ReservationsProvider(
      reservationsRepository: FakeReservationsRepository(backend),
      accessRepository: FakeAccessRepository(backend),
    );
    parkings = ParkingsProvider(
      parkingsRepository: FakeParkingsRepository(backend),
    );

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
    tester.view.padding =
        const FakeViewPadding(top: _statusBar, bottom: _navigationBar);
    tester.view.viewPadding =
        const FakeViewPadding(top: _statusBar, bottom: _navigationBar);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    await tester.runAsync(() async {
      await parkings.refresh();
      await reservations.createReservation(reserved);
      if (inUse) await reservations.openDoor();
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
            AppRoutes.main: (_) => const Scaffold(body: Text('LISTA')),
          },
        ),
      ),
    );
    await tester.pump();

    return AppLocalizations.of(
      tester.element(find.byType(ActiveReservationScreen)),
    );
  }

  /// Zona de la pantalla que no tapan las barras del sistema.
  Rect visibleArea(Size size) => Rect.fromLTRB(
        0,
        _statusBar,
        size.width,
        size.height - _navigationBar,
      );

  /// Comprueba que cada texto de [labels] se ve entero en el hueco central:
  /// bajo la barra de estado y por encima del botón «Abrir puerta».
  void expectInsideCentralArea(
    WidgetTester tester,
    Size size,
    List<String> labels,
  ) {
    final actionsTop =
        tester.getRect(find.bySubtype<ElevatedButton>()).top;
    final central = Rect.fromLTRB(0, _statusBar, size.width, actionsTop);
    for (final label in labels) {
      final rect = tester.getRect(find.text(label));
      expect(
        central.contains(rect.topLeft) && central.contains(rect.bottomRight),
        isTrue,
        reason: '«$label» queda en $rect, fuera de $central',
      );
    }
  }

  testWidgets(
      'el aparcamiento, el tiempo y el aviso caben en el hueco central sin '
      'desplazar', (tester) async {
    final l10n = await pumpReservationScreen(tester, size: _smallPhone);

    expect(find.byType(Scrollable), findsNothing);
    expectInsideCentralArea(tester, _smallPhone, [
      demoCity.seedParkings.first.name,
      demoCity.seedParkings.first.address,
      l10n.activeReservationTimeLeft,
      l10n.activeInstructionsReserved(30),
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'siguen cabiendo con un nombre y una dirección largos y la letra '
      'grande', (tester) async {
    final l10n = await pumpReservationScreen(
      tester,
      size: _smallPhone,
      textScale: _largeTextScale,
      parking: _longAddressParking,
    );

    expect(find.byType(Scrollable), findsNothing);
    expectInsideCentralArea(tester, _smallPhone, [
      _longAddressParking.name,
      _longAddressParking.address,
      l10n.activeReservationTimeLeft,
      l10n.activeInstructionsReserved(30),
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('con la plaza en uso también cabe todo y se ve «Finalizar uso»',
      (tester) async {
    final l10n = await pumpReservationScreen(
      tester,
      size: _smallPhone,
      parking: _longAddressParking,
      inUse: true,
    );

    expect(find.byType(Scrollable), findsNothing);
    expectInsideCentralArea(tester, _smallPhone, [
      _longAddressParking.name,
      _longAddressParking.address,
      l10n.activeUsageTime,
      l10n.activeInstructionsInUse,
    ]);
    final finish = tester.getRect(find.text(l10n.activeFinishUsage));
    expect(visibleArea(_smallPhone).contains(finish.bottomRight), isTrue);
    expect(tester.takeException(), isNull);
  });

  for (final textScale in [1.0, _largeTextScale]) {
    testWidgets(
        'en un móvil pequeño (letra x$textScale) «Abrir puerta» y «Cancelar '
        'reserva» se ven sin desplazar', (tester) async {
      final l10n = await pumpReservationScreen(
        tester,
        size: _smallPhone,
        textScale: textScale,
      );
      final visible = visibleArea(_smallPhone);

      for (final label in [l10n.activeOpenDoor, l10n.activeCancelReservation]) {
        final rect = tester.getRect(find.text(label));
        expect(
          visible.contains(rect.topLeft) && visible.contains(rect.bottomRight),
          isTrue,
          reason: '«$label» queda en $rect, fuera de $visible',
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('«Cancelar reserva» se puede pulsar sin desplazar y cancela',
      (tester) async {
    final l10n = await pumpReservationScreen(tester, size: _smallPhone);

    await tester.tap(find.text(l10n.activeCancelReservation));
    // La cancelación es E/S real del backend simulado: se le da tiempo.
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(reservations.hasActiveReservation, isFalse);
    expect(find.text('LISTA'), findsOneWidget);
  });

  testWidgets(
      'con el móvil apaisado no hay desbordamiento y los botones siguen '
      'alcanzables desplazando', (tester) async {
    final landscape = _smallPhone.flipped;
    final l10n = await pumpReservationScreen(tester, size: landscape);

    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text(l10n.activeCancelReservation));
    await tester.pump();
    final rect = tester.getRect(find.text(l10n.activeCancelReservation));
    expect(visibleArea(landscape).overlaps(rect), isTrue);
  });
}
