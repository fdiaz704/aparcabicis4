import 'app_params.dart';
import 'reservation.dart';
import 'user.dart';

/// Estadísticas de uso del usuario servidas en `GET /bootstrap`.
class UserStats {
  final int totalUses;
  final int totalMinutes;
  final String? favoriteParkingId;

  const UserStats({
    this.totalUses = 0,
    this.totalMinutes = 0,
    this.favoriteParkingId,
  });

  Map<String, dynamic> toJson() {
    return {
      'totalUses': totalUses,
      'totalMinutes': totalMinutes,
      'favoriteParkingId': favoriteParkingId,
    };
  }

  factory UserStats.fromJson(Map<String, dynamic> json) {
    return UserStats(
      totalUses: (json['totalUses'] as int?) ?? 0,
      totalMinutes: (json['totalMinutes'] as int?) ?? 0,
      favoriteParkingId: json['favoriteParkingId'] as String?,
    );
  }
}

/// Estado de la cuenta para operar, servido en `GET /bootstrap`.
///
/// `suspended` es una sanción vigente (p. ej. por dejar caducar una reserva sin
/// abrir la puerta): el usuario no puede reservar hasta [suspendedUntil].
class AccountState {
  final bool isSuspended;

  /// Fin de la sanción, o null si no tiene fecha de fin (o no hay sanción).
  final DateTime? suspendedUntil;

  const AccountState({this.isSuspended = false, this.suspendedUntil});

  static const AccountState active = AccountState();

  Map<String, dynamic> toJson() {
    return {
      'status': isSuspended ? 'suspended' : 'active',
      'suspendedUntil': suspendedUntil?.toUtc().toIso8601String(),
    };
  }

  /// Un backend que aún no sirve `account` equivale a una cuenta activa.
  factory AccountState.fromJson(Map<String, dynamic>? json) {
    if (json == null || json['status'] != 'suspended') return active;

    final until = json['suspendedUntil'] as String?;
    return AccountState(
      isSuspended: true,
      suspendedUntil: until == null ? null : DateTime.parse(until),
    );
  }
}

/// Respuesta completa de `GET /bootstrap` (specs/04-API.md, RF-B.1).
///
/// Una sola llamada tras login o restauración de sesión: perfil, parámetros
/// del sistema, estadísticas y **uso actual** (reserva `pending`/`active` o null).
class BootstrapData {
  final User user;
  final AppParams params;
  final UserStats stats;

  /// Reserva en curso, o null si el usuario no tiene ninguna (RF-B.3).
  final Reservation? currentReservation;

  /// Si la cuenta puede operar o tiene una sanción vigente.
  final AccountState account;

  const BootstrapData({
    required this.user,
    required this.params,
    required this.stats,
    this.currentReservation,
    this.account = AccountState.active,
  });

  /// Si hay uso en curso, la app navega directamente al uso activo y bloquea
  /// nuevas reservas (RF-B.3).
  bool get hasOngoingReservation => currentReservation != null;

  Map<String, dynamic> toJson() {
    return {
      'user': user.toJson(),
      'params': params.toJson(),
      'stats': stats.toJson(),
      'currentReservation': currentReservation?.toJson(),
      'account': account.toJson(),
    };
  }

  factory BootstrapData.fromJson(Map<String, dynamic> json) {
    final params = json['params'];
    return BootstrapData(
      user: User.fromJson(json['user'] as Map<String, dynamic>),
      params: params is Map<String, dynamic>
          ? AppParams.fromJson(params)
          : AppParams.defaults,
      stats: UserStats.fromJson(json['stats'] as Map<String, dynamic>),
      currentReservation: _currentFrom(json['currentReservation']),
      account: AccountState.fromJson(json['account'] as Map<String, dynamic>?),
    );
  }

  /// La reserva en curso del arranque es un atajo: si no se entiende, se deja
  /// en null y la pide `GET /reservations/current`, que sí reintenta.
  static Reservation? _currentFrom(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    try {
      return Reservation.fromJson(json);
    } on FormatException {
      return null;
    }
  }
}
