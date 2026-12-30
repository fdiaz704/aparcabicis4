import 'package:flutter/widgets.dart';

import '../city_config.dart';

/// Ciudad de Palma (Palma de Mallorca).
///
/// Los aparcamientos los sirve la API, de ahí `seedParkings` vacío.
///
/// PENDIENTE DEL CLIENTE: la URL de la API, el ID de App Store, las URL
/// legales, el teléfono y el correo de soporte son de relleno. Con cualquiera
/// de ellos sin sustituir, una compilación de publicación (`ENV=prod` en
/// release) se niega a arrancar y dice cuál falta (`release_guard.dart`). La
/// URL de la API puede darse también con `--dart-define=API_BASE_URL=`.
const CityConfig palmaCity = CityConfig(
  cityId: 'palma',
  name: 'Palma',
  apiBaseUrl: 'https://api.aparcabicis4.example/v1',
  mapCenterLat: 39.5696, // Plaça de Cort, Palma de Mallorca
  mapCenterLng: 2.6502,
  branding: CityBranding(
    primaryColor: Color(0xFF7AB782),
    logoAsset: 'assets/logo.png',
  ),
  storeIds: CityStoreIds(
    androidPackageId: 'com.r3recymed.aparcabicis.palma',
    iosAppStoreId: CityConfig.placeholderAppStoreId,
  ),
  termsUrl: 'https://aparcabicis4.example/palma/terminos',
  privacyUrl: 'https://aparcabicis4.example/palma/privacidad',
  supportPhone: CityConfig.placeholderSupportPhone,
  supportEmail: 'soporte@aparcabicis4.example',
  supportedLocales: [Locale('es'), Locale('ca')],
);
