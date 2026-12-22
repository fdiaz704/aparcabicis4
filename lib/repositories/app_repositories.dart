// lib/repositories/app_repositories.dart

import '../services/api_client.dart';
import '../services/token_store.dart';
import 'access_repository.dart';
import 'api/api_access_repository.dart';
import 'api/api_auth_repository.dart';
import 'api/api_config_repository.dart';
import 'api/api_parkings_repository.dart';
import 'api/api_preferences_repository.dart';
import 'api/api_reservations_repository.dart';
import 'auth_repository.dart';
import 'config_repository.dart';
import 'fake/fake_access_repository.dart';
import 'fake/fake_auth_repository.dart';
import 'fake/fake_backend.dart';
import 'fake/fake_config_repository.dart';
import 'fake/fake_parkings_repository.dart';
import 'fake/fake_preferences_repository.dart';
import 'fake/fake_reservations_repository.dart';
import 'parkings_repository.dart';
import 'preferences_repository.dart';
import 'reservations_repository.dart';

/// El juego completo de repositorios de la app, todos contra la misma fuente
/// de datos. Es lo único que cambia entre `ENV=dev` (fakes) y
/// `ENV=staging|prod` (API): providers y pantallas no se enteran.
class AppRepositories {
  const AppRepositories({
    required this.auth,
    required this.config,
    required this.parkings,
    required this.reservations,
    required this.access,
    required this.preferences,
    this.apiClient,
  });

  /// Backend simulado, sin red (`ENV=dev` y tests).
  factory AppRepositories.fake(FakeBackend backend) {
    return AppRepositories(
      auth: FakeAuthRepository(backend),
      config: FakeConfigRepository(backend),
      parkings: FakeParkingsRepository(backend),
      reservations: FakeReservationsRepository(backend),
      access: FakeAccessRepository(backend),
      preferences: FakePreferencesRepository(),
    );
  }

  /// API real (`ENV=staging|prod`).
  factory AppRepositories.api({
    required String baseUrl,
    required String citySlug,
    TokenStore tokens = const SecureTokenStore(),
  }) {
    final client = ApiClient(baseUrl: baseUrl, tokens: tokens);
    return AppRepositories(
      auth: ApiAuthRepository(client, tokens, citySlug: citySlug),
      config: ApiConfigRepository(client),
      parkings: ApiParkingsRepository(client, citySlug: citySlug),
      reservations: ApiReservationsRepository(client),
      access: ApiAccessRepository(client),
      preferences: ApiPreferencesRepository(client),
      apiClient: client,
    );
  }

  final AuthRepository auth;
  final ConfigRepository config;
  final ParkingsRepository parkings;
  final ReservationsRepository reservations;
  final AccessRepository access;
  final PreferencesRepository preferences;

  /// Cliente de la API, o null con los fakes. Se expone para poder avisar a
  /// la app cuando la sesión deja de ser recuperable.
  final ApiClient? apiClient;
}
