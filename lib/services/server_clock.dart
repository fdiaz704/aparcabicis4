// lib/services/server_clock.dart

import 'package:flutter/foundation.dart';

// --- Supuestos ---------------------------------------------------------------

/// Desfase por debajo del cual el reloj del móvil se da por bueno. La cabecera
/// `Date` solo tiene resolución de un segundo y la red añade lo suyo: corregir
/// diferencias menores haría bailar la cuenta atrás sin ganar nada.
const Duration kClockTolerance = Duration(seconds: 3);

/// Una respuesta que tarda más que esto no sirve para medir: no se sabe en qué
/// momento de la espera se puso la hora.
const Duration kClockMaxRoundTrip = Duration(seconds: 5);

/// La hora del servidor, estimada con la cabecera `Date` de sus respuestas.
///
/// Los vencimientos (`expiresAt`, `maxUntil`) los decide el reloj del servidor.
/// Si el del móvil va atrasado o adelantado, una cuenta atrás calculada con
/// `DateTime.now()` enseña un tiempo que no es, y los avisos saltan a deshora.
/// Con las respuestas simuladas (sin cabecera) el desfase es cero.
class ServerClock {
  ServerClock();

  /// El reloj que usa la app. Los tests pueden crear el suyo.
  static final ServerClock instance = ServerClock();

  Duration _offset = Duration.zero;

  /// Lo que hay que sumar a la hora del móvil para obtener la del servidor.
  Duration get offset => _offset;

  /// La hora actual según el servidor.
  DateTime now() => DateTime.now().add(_offset);

  /// A qué hora del móvil corresponde un instante del servidor (para programar
  /// alarmas, que el sistema dispara con su propio reloj).
  DateTime toDeviceTime(DateTime serverTime) => serverTime.subtract(_offset);

  /// Anota la hora que traía una respuesta pedida en [sentAt] y recibida en
  /// [receivedAt] (ambas del reloj del móvil).
  void observe({
    required DateTime serverDate,
    required DateTime sentAt,
    required DateTime receivedAt,
  }) {
    final roundTrip = receivedAt.difference(sentAt);
    if (roundTrip.isNegative || roundTrip > kClockMaxRoundTrip) return;

    // `Date` viene truncada al segundo: de media, medio segundo atrasada.
    final serverInstant = serverDate.add(const Duration(milliseconds: 500));
    final deviceInstant = sentAt.add(roundTrip ~/ 2);
    final measured = serverInstant.difference(deviceInstant);

    if ((measured - _offset).abs() <= kClockTolerance) return;
    _offset = measured.abs() <= kClockTolerance ? Duration.zero : measured;
  }

  @visibleForTesting
  void reset() => _offset = Duration.zero;

  @visibleForTesting
  set offsetForTesting(Duration value) => _offset = value;
}
