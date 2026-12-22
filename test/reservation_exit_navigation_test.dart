// test/reservation_exit_navigation_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aparcabicis4/config/cities/demo.dart';
import 'package:aparcabicis4/config/city_config.dart';
import 'package:aparcabicis4/l10n/app_localizations.dart';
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

/// Anota las rutas que se apilan, para contar cuántas veces se navega.
class _PushRecorder extends NavigatorObserver {
  final List<String?> pushed = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route.settings.name);
  }
}

void main() {
  late FakeBackend backend;
  late ReservationsProvider reservations;
  late ParkingsProvider parkings;
  late _PushRecorder recorder;

  final parking = demoCity.seedParkings.first;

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

    backend = FakeBackend(
      seedParkings: demoCity.seedParkings,
      latency: Duration.zero,
    );
    reservations = ReservationsProvider(
      reservationsRepository: FakeReservationsRepository(backend),
      accessRepository: FakeAccessRepository(backend),
    );
    parkings = ParkingsProvider(
      parkingsRepository: FakeParkingsRepository(backend),
    );
    recorder = _PushRecorder();
  });

  /// La pantalla de reserva real, con la lista sustituida por un rótulo: lo que
  /// se comprueba es cuántas veces se navega a ella, no lo que pinta.
  Future<void> pumpReservationScreen(WidgetTester tester) async {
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
          navigatorObservers: [recorder],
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
    recorder.pushed.clear();
  }

  testWidgets('al cancelar la reserva se vuelve a la lista una sola vez',
      (tester) async {
    await pumpReservationScreen(tester);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(ActiveReservationScreen)),
    );
    await tester.ensureVisible(find.text(l10n.activeCancelReservation));
    await tester.tap(find.text(l10n.activeCancelReservation));
    // La cancelación es E/S real del backend simulado: se le da tiempo.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(reservations.hasActiveReservation, isFalse);
    expect(find.text('LISTA'), findsOneWidget);
    expect(
      recorder.pushed.where((name) => name == AppRoutes.main),
      hasLength(1),
      reason: 'cada navegación de más es otra transición encima de la anterior',
    );
  });

  testWidgets('pedir dos veces la misma pantalla no la apila dos veces',
      (tester) async {
    await pumpReservationScreen(tester);

    NavigationService.pushNamedAndClearStack(AppRoutes.main);
    NavigationService.pushNamedAndClearStack(AppRoutes.main);
    await tester.pumpAndSettle();

    expect(recorder.pushed, [AppRoutes.main]);
  });

  testWidgets('se puede ir a otra pantalla y volver a la primera',
      (tester) async {
    await pumpReservationScreen(tester);
    await tester.runAsync(() => reservations.cancelReservation());

    NavigationService.pushNamedAndClearStack(AppRoutes.main);
    await tester.pumpAndSettle();
    await tester.runAsync(() => reservations.createReservation(parking));
    NavigationService.pushNamedAndClearStack(AppRoutes.activeReservation);
    await tester.pumpAndSettle();

    expect(find.byType(ActiveReservationScreen), findsOneWidget);
    expect(recorder.pushed, [AppRoutes.main, AppRoutes.activeReservation]);
  });
}
