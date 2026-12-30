// test/support/quiet_maps_platform.dart
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';

/// Implementación del plugin de Google Maps para tests.
///
/// La que hay por defecto en un test habla por el canal de métodos (que los
/// tests ya simulan) pero no tiene `updateGroundOverlays`: lanza
/// `UnimplementedError` cada vez que un mapa ya pintado cambia de marcadores.
/// En un dispositivo esa llamada la atiende el plugin nativo.
class QuietMapsPlatform extends MethodChannelGoogleMapsFlutter {
  @override
  Future<void> updateGroundOverlays(
    GroundOverlayUpdates groundOverlayUpdates, {
    required int mapId,
  }) async {}
}

/// Instala [QuietMapsPlatform] y devuelve cómo dejarlo como estaba.
void Function() useQuietMapsPlatform() {
  final previous = GoogleMapsFlutterPlatform.instance;
  GoogleMapsFlutterPlatform.instance = QuietMapsPlatform();
  return () => GoogleMapsFlutterPlatform.instance = previous;
}
