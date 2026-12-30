import '../utils/json_read.dart';

/// Estados de una reserva. Máquina de estados impuesta por el backend
/// (specs/03-MODELO-DATOS.md): pending → active → completed | cancelled | expired.
enum ReservationStatus {
  /// Reservada, a la espera del check-in (primer "abrir puerta").
  pending,

  /// En uso: el usuario ha hecho check-in y la plaza está ocupada.
  active,

  /// Uso finalizado con checkout confirmado.
  completed,

  /// Cancelada por el usuario antes del check-in.
  cancelled,

  /// Vencida: se agotó la ventana de llegada sin check-in.
  expired,
}

/// Reserva tal y como la sirve la API (specs/04-API.md).
///
/// El backend es la fuente de verdad de estados y tiempos: la app solo pinta
/// cuentas atrás contra [expiresAt] y [maxUntil].
class Reservation {
  final String id;
  final String parkingId;
  final String parkingName;

  /// Dirección del aparcamiento. El contrato de 04-API no la incluye en la
  /// respuesta de reserva; la resolvemos en el cliente (o la sirve el fake)
  /// porque el historial la muestra. Nullable a propósito.
  final String? parkingAddress;

  final ReservationStatus status;

  /// Momento de creación de la reserva.
  final DateTime createdAt;

  /// Vencimiento de la ventana de llegada (createdAt + reservationWindowMin).
  final DateTime expiresAt;

  /// Primer "abrir puerta" exitoso (check-in). Null mientras está `pending`.
  final DateTime? checkinAt;

  /// Límite de uso (checkinAt + maxUseMin). Null mientras está `pending`.
  final DateTime? maxUntil;

  /// Momento del checkout confirmado.
  final DateTime? checkoutAt;

  /// Preparado para tarifas futuras; siempre 0 en v1.
  final int priceCents;
  final String currency;

  const Reservation({
    required this.id,
    required this.parkingId,
    required this.parkingName,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    this.parkingAddress,
    this.checkinAt,
    this.maxUntil,
    this.checkoutAt,
    this.priceCents = 0,
    this.currency = 'EUR',
  });

  /// La reserva está en curso (ocupa al usuario y bloquea nuevas reservas).
  bool get isOngoing =>
      status == ReservationStatus.pending || status == ReservationStatus.active;

  /// Inicio mostrado en el historial.
  DateTime get startTime => createdAt;

  /// Fin mostrado en el historial (null si no ha finalizado).
  DateTime? get endTime => checkoutAt;

  /// Tiempo que se usó la plaza: del check-in al checkout. Null si no hubo
  /// uso (reserva cancelada o caducada) o si sigue en curso. Es la única
  /// duración que se enseña: la espera entre reservar y abrir no cuenta.
  Duration? get usageDuration {
    final start = checkinAt;
    final end = checkoutAt;
    if (start == null || end == null) return null;
    final duration = end.difference(start);
    return duration.isNegative ? Duration.zero : duration;
  }

  /// [usageDuration] en minutos (0 si no hubo uso).
  int get durationMinutes => usageDuration?.inMinutes ?? 0;

  /// Coste en euros (0 en v1).
  double get cost => priceCents / 100;

  Reservation copyWith({
    String? id,
    String? parkingId,
    String? parkingName,
    String? parkingAddress,
    ReservationStatus? status,
    DateTime? createdAt,
    DateTime? expiresAt,
    DateTime? checkinAt,
    DateTime? maxUntil,
    DateTime? checkoutAt,
    int? priceCents,
    String? currency,
  }) {
    return Reservation(
      id: id ?? this.id,
      parkingId: parkingId ?? this.parkingId,
      parkingName: parkingName ?? this.parkingName,
      parkingAddress: parkingAddress ?? this.parkingAddress,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      checkinAt: checkinAt ?? this.checkinAt,
      maxUntil: maxUntil ?? this.maxUntil,
      checkoutAt: checkoutAt ?? this.checkoutAt,
      priceCents: priceCents ?? this.priceCents,
      currency: currency ?? this.currency,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'parkingId': parkingId,
      'parkingName': parkingName,
      'parkingAddress': parkingAddress,
      'status': status.name,
      'createdAt': createdAt.toIso8601String(),
      'expiresAt': expiresAt.toIso8601String(),
      'checkinAt': checkinAt?.toIso8601String(),
      'maxUntil': maxUntil?.toIso8601String(),
      'checkoutAt': checkoutAt?.toIso8601String(),
      'priceCents': priceCents,
      'currency': currency,
    };
  }

  factory Reservation.fromJson(Map<String, dynamic> json) {
    // Lanza [FormatException] si falta algo imprescindible o el estado no es
    // uno de los que esta versión conoce: quien parsea decide qué hacer (el
    // historial descarta el elemento; la reserva en curso se reintenta).
    final statusName = JsonRead.string(json, 'status');
    final status = ReservationStatus.values.asNameMap()[statusName];
    if (status == null) {
      throw FormatException('Estado de reserva desconocido', statusName);
    }
    return Reservation(
      id: JsonRead.string(json, 'id'),
      parkingId: JsonRead.string(json, 'parkingId'),
      parkingName: JsonRead.stringOrNull(json, 'parkingName') ?? '',
      parkingAddress: JsonRead.stringOrNull(json, 'parkingAddress'),
      status: status,
      createdAt: JsonRead.date(json, 'createdAt'),
      expiresAt: JsonRead.date(json, 'expiresAt'),
      checkinAt: JsonRead.dateOrNull(json, 'checkinAt'),
      maxUntil: JsonRead.dateOrNull(json, 'maxUntil'),
      checkoutAt: JsonRead.dateOrNull(json, 'checkoutAt'),
      priceCents: JsonRead.intOrNull(json, 'priceCents') ?? 0,
      currency: JsonRead.stringOrNull(json, 'currency') ?? 'EUR',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Reservation && other.id == id);

  @override
  int get hashCode => id.hashCode;
}
