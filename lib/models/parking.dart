import '../utils/json_read.dart';

class Parking {
  final String id;
  final String name;
  final String address;
  final int availableSpots;
  final int totalSpots;
  final double lat;
  final double lng;

  const Parking({
    required this.id,
    required this.name,
    required this.address,
    required this.availableSpots,
    required this.totalSpots,
    required this.lat,
    required this.lng,
  });

  Parking copyWith({
    String? id,
    String? name,
    String? address,
    int? availableSpots,
    int? totalSpots,
    double? lat,
    double? lng,
  }) {
    return Parking(
      id: id ?? this.id,
      name: name ?? this.name,
      address: address ?? this.address,
      availableSpots: availableSpots ?? this.availableSpots,
      totalSpots: totalSpots ?? this.totalSpots,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'address': address,
      'availableSpots': availableSpots,
      'totalSpots': totalSpots,
      'lat': lat,
      'lng': lng,
    };
  }

  factory Parking.fromJson(Map<String, dynamic> json) {
    // Lanza [FormatException] si falta algo imprescindible (id, nombre,
    // coordenadas): sin eso el aparcamiento no se puede pintar ni reservar.
    final total = JsonRead.intOrNull(json, 'totalSpots') ?? 0;
    return Parking(
      id: JsonRead.string(json, 'id'),
      name: JsonRead.string(json, 'name'),
      address: JsonRead.stringOrNull(json, 'address') ?? '',
      // Sin dato de plazas libres se enseña como completo: es lo prudente.
      availableSpots: JsonRead.intOrNull(json, 'availableSpots') ?? 0,
      totalSpots: total,
      lat: JsonRead.decimal(json, 'lat'),
      lng: JsonRead.decimal(json, 'lng'),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Parking && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'Parking(id: $id, name: $name, availableSpots: $availableSpots/$totalSpots)';
  }
}
