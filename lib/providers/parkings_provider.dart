import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models/parking.dart';
import '../repositories/parkings_repository.dart';
import '../services/diagnostics_log.dart';
import '../services/location_service.dart';

/// Aparcamientos, favoritos, filtros y orden.
///
/// No conoce la fuente de datos ni la persistencia: todo pasa por
/// [ParkingsRepository].
class ParkingsProvider with ChangeNotifier {
  ParkingsProvider({required ParkingsRepository parkingsRepository})
      : _parkingsRepository = parkingsRepository;

  final ParkingsRepository _parkingsRepository;

  List<Parking> _parkings = [];
  List<String> _favoriteParkings = [];

  /// Última posición conocida del usuario. Con ella se calculan las distancias
  /// y la lista de aparcamientos más cercanos (RF-2.5).
  UserLocation? _userLocation;

  List<Parking> get parkings => _parkings;

  /// La última carga falló. Con la lista vacía, la pantalla debe decirlo y
  /// ofrecer reintentar: no es lo mismo que «ningún aparcamiento coincide».
  bool get loadFailed => _loadFailed;
  bool _loadFailed = false;

  List<String> get favoriteParkings => _favoriteParkings;
  UserLocation? get userLocation => _userLocation;

  /// Fija la posición del usuario (la aporta el mapa al geolocalizar).
  void setUserLocation(UserLocation? location) {
    _userLocation = location;
    notifyListeners();
  }

  /// Distancia en metros del usuario a un aparcamiento, o null si aún no se
  /// conoce su posición.
  double? distanceTo(Parking parking) {
    final origin = _userLocation;
    if (origin == null) return null;
    return _haversineMeters(
      origin.lat,
      origin.lng,
      parking.lat,
      parking.lng,
    );
  }

  /// Aparcamientos ordenados por cercanía al usuario (RF-2.5). Si no hay
  /// posición conocida, devuelve la lista tal cual.
  List<Parking> get nearestParkings {
    if (_userLocation == null) return List<Parking>.from(_parkings);
    final sorted = List<Parking>.from(_parkings)
      ..sort((a, b) => distanceTo(a)!.compareTo(distanceTo(b)!));
    return sorted;
  }

  static double _haversineMeters(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const earthRadius = 6371000.0;
    double rad(double deg) => deg * math.pi / 180;

    final dLat = rad(lat2 - lat1);
    final dLng = rad(lng2 - lng1);
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return 2 * earthRadius * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  }

  // Estado de filtros
  String _searchQuery = '';
  bool _showOnlyAvailable = false;
  bool _showOnlyFavorites = false;
  String _sortBy = 'none';

  String get searchQuery => _searchQuery;
  bool get showOnlyAvailable => _showOnlyAvailable;
  bool get showOnlyFavorites => _showOnlyFavorites;
  String get sortBy => _sortBy;

  /// Carga aparcamientos y favoritos desde el repositorio.
  Future<void> initialize() async {
    await refresh();
  }

  // --- Sondeo de disponibilidad (specs/04-API.md: cada 30 s) -------------

  /// Cada cuánto se vuelve a pedir la lista mientras se está mirando.
  static const Duration pollingInterval = Duration(seconds: 30);

  Timer? _poller;

  bool get isPolling => _poller != null;

  /// Empieza a refrescar la lista periódicamente. Las plazas libres cambian
  /// por lo que hacen otros usuarios, y sin esto solo se verían al reservar.
  /// Llamarlo dos veces no crea dos temporizadores.
  void startPolling({Duration interval = pollingInterval}) {
    if (_poller != null) return;
    _poller = Timer.periodic(interval, (_) => refresh());
  }

  /// Deja de refrescar (pantalla cerrada o app en segundo plano): sondear sin
  /// que nadie mire solo gasta batería y datos.
  void stopPolling() {
    _poller?.cancel();
    _poller = null;
  }

  @override
  void dispose() {
    stopPolling();
    super.dispose();
  }

  /// Resincroniza con el repositorio (la ocupación la calcula el backend).
  Future<void> refresh() async {
    try {
      _parkings = await _parkingsRepository.getParkings();
      _loadFailed = false;
      DiagLog.log('estaciones: refresco (${_parkings.length})');
    } catch (e) {
      DiagLog.log('estaciones: refresco fallido');
      debugPrint('Refresh parkings error: $e');
      // Se conserva la lista que hubiera: mejor datos de hace un minuto que
      // una pantalla vacía.
      _loadFailed = true;
      notifyListeners();
      return;
    }

    // Los favoritos van aparte: que fallen no debe dejar sin aparcamientos.
    try {
      _favoriteParkings = await _parkingsRepository.getFavoriteIds();
    } catch (e) {
      debugPrint('Refresh favorites error: $e');
    }
    notifyListeners();
  }

  /// Olvida lo que es del usuario que cierra sesión (sus favoritos). La lista
  /// de aparcamientos es la misma para todos y se conserva.
  void clearUserData() {
    if (_favoriteParkings.isEmpty) return;
    _favoriteParkings = [];
    notifyListeners();
  }

  Future<void> toggleFavorite(String parkingId) async {
    try {
      final isNowFavorite = !_favoriteParkings.contains(parkingId);
      await _parkingsRepository.setFavorite(parkingId, favorite: isNowFavorite);
      _favoriteParkings = await _parkingsRepository.getFavoriteIds();
      notifyListeners();
    } catch (e) {
      debugPrint('Toggle favorite error: $e');
    }
  }

  bool isFavorite(String parkingId) => _favoriteParkings.contains(parkingId);

  Parking? getParkingById(String parkingId) {
    for (final parking in _parkings) {
      if (parking.id == parkingId) return parking;
    }
    return null;
  }

  // Filtros
  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setFilters({
    bool? showOnlyAvailable,
    bool? showOnlyFavorites,
    String? sortBy,
  }) {
    if (showOnlyAvailable != null) _showOnlyAvailable = showOnlyAvailable;
    if (showOnlyFavorites != null) _showOnlyFavorites = showOnlyFavorites;
    if (sortBy != null) _sortBy = sortBy;
    notifyListeners();
  }

  void resetFilters() {
    _searchQuery = '';
    _showOnlyAvailable = false;
    _showOnlyFavorites = false;
    _sortBy = 'none';
    notifyListeners();
  }

  List<Parking> getFilteredParkings() {
    var filtered = List<Parking>.from(_parkings);

    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      filtered = filtered
          .where((parking) =>
              parking.name.toLowerCase().contains(query) ||
              parking.address.toLowerCase().contains(query))
          .toList();
    }

    if (_showOnlyAvailable) {
      filtered = filtered.where((parking) => parking.availableSpots > 0).toList();
    }

    if (_showOnlyFavorites) {
      filtered = filtered
          .where((parking) => _favoriteParkings.contains(parking.id))
          .toList();
    }

    switch (_sortBy) {
      case 'name':
        filtered.sort((a, b) => a.name.compareTo(b.name));
      case 'availability':
        filtered.sort((a, b) => b.availableSpots.compareTo(a.availableSpots));
      case 'distance':
        // Solo tiene sentido si conocemos la posición del usuario (RF-2.7).
        if (_userLocation != null) {
          filtered.sort((a, b) => distanceTo(a)!.compareTo(distanceTo(b)!));
        }
      default:
        break;
    }

    return filtered;
  }

  int getActiveFilterCount() {
    var count = 0;
    if (_showOnlyAvailable) count++;
    if (_showOnlyFavorites) count++;
    return count;
  }
}
