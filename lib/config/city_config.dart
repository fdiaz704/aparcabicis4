import 'package:flutter/widgets.dart';

import '../models/parking.dart';

/// Identidad visual por ciudad (flavor).
class CityBranding {
  /// Color primario de la marca de la ciudad.
  final Color primaryColor;

  /// Ruta del logo en assets para esta ciudad.
  final String logoAsset;

  const CityBranding({
    required this.primaryColor,
    required this.logoAsset,
  });
}

/// Identificadores de tienda por ciudad (para la comprobación de versión y
/// los enlaces "Actualizar" de RF-A).
class CityStoreIds {
  /// applicationId publicado en Google Play.
  final String androidPackageId;

  /// Identificador numérico de la app en App Store.
  final String iosAppStoreId;

  const CityStoreIds({
    required this.androidPackageId,
    required this.iosAppStoreId,
  });
}

/// Oficina de atención al público de una ciudad, tal como se muestra en Ayuda.
class CityOffice {
  final String name;
  final String street;

  /// Código postal y población, en una línea.
  final String cityLine;

  const CityOffice({
    required this.name,
    required this.street,
    required this.cityLine,
  });
}

/// Configuración específica de una ciudad (flavor).
///
/// Es la ÚNICA fuente de datos dependientes de ciudad. Por diseño (RF-0), fuera
/// de `lib/config/` ninguna clase debe conocer una ciudad concreta: todo lo
/// dependiente de ciudad (nombre, coordenadas del mapa, URL de API, branding,
/// IDs de tienda, textos legales, idiomas) llega a través de este objeto
/// inyectado.
class CityConfig {
  /// Valores de relleno para una ciudad cuyos datos reales aún no ha dado el
  /// cliente. Una compilación de publicación (`ENV=prod` en release) no
  /// arranca mientras quede alguno: ver `release_guard.dart`.
  static const String placeholderSupportPhone = '+34900000000';
  static const String placeholderAppStoreId = '0000000000';

  /// Dominio reservado (RFC 2606) de las URL y correos de relleno.
  static const String placeholderDomainSuffix = '.example';

  /// Slug de la ciudad; coincide con el flavor y con `--dart-define=CITY=`.
  final String cityId;

  /// Nombre mostrado (p. ej. en "Acerca de").
  final String name;

  /// URL base de la API REST para esta ciudad.
  final String apiBaseUrl;

  /// Centro por defecto del mapa.
  final double mapCenterLat;
  final double mapCenterLng;

  /// Nivel de zoom inicial del mapa.
  final double mapZoom;

  /// Identidad visual.
  final CityBranding branding;

  /// Identificadores de tienda.
  final CityStoreIds storeIds;

  /// URL de términos y condiciones.
  final String termsUrl;

  /// URL de política de privacidad.
  final String privacyUrl;

  /// Teléfono de soporte en formato internacional, sin el esquema `tel:`
  /// (p. ej. `+34600000000`). Se marca en el modo degradado (RF-4.7) y se
  /// muestra tal cual al usuario si el marcador no se puede abrir.
  final String supportPhone;

  /// Correo de soporte que se muestra en Ayuda.
  final String supportEmail;

  /// Oficina de atención al público, o null si la ciudad no tiene.
  final CityOffice? office;

  /// Ciudad de demostración: la única que puede publicarse en release contra
  /// el backend simulado (`ENV=dev`).
  final bool isDemo;

  /// Idiomas soportados por la ciudad (RF-0.2).
  final List<Locale> supportedLocales;

  /// Aparcamientos semilla para desarrollo/pruebas sin backend. En producción
  /// se sustituyen por los servidos por la API (fase 4). Vacío por defecto.
  final List<Parking> seedParkings;

  const CityConfig({
    required this.cityId,
    required this.name,
    required this.apiBaseUrl,
    required this.mapCenterLat,
    required this.mapCenterLng,
    this.mapZoom = 13,
    required this.branding,
    required this.storeIds,
    required this.termsUrl,
    required this.privacyUrl,
    required this.supportPhone,
    required this.supportEmail,
    this.office,
    this.isDemo = false,
    required this.supportedLocales,
    this.seedParkings = const [],
  });
}
