import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:aparcabicis4/l10n/l10n.dart';
import '../../config/city_config.dart';
import '../../models/access_result.dart';
import '../../models/parking.dart';
import '../../providers/reservations_provider.dart';
import '../../providers/parkings_provider.dart';
import '../../utils/api_error_messages.dart';
import '../../utils/constants.dart';
import '../../utils/helpers.dart';
import '../../services/diagnostics_log.dart';
import '../../services/navigation_service.dart';

/// Tiempo en pantalla del aviso con el teléfono de soporte: el usuario tiene
/// que poder leer el número y marcarlo a mano.
const Duration _manualDialMessageDuration = Duration(seconds: 15);

/// Líneas que ocupan como mucho el nombre y la dirección del aparcamiento. Lo
/// que no quepa se corta con puntos suspensivos: sin este tope, una dirección
/// muy larga obligaría a encoger demasiado el resto de la pantalla.
const int _parkingNameMaxLines = 2;
const int _parkingAddressMaxLines = 3;

class ActiveReservationScreen extends StatefulWidget {
  const ActiveReservationScreen({super.key});

  @override
  State<ActiveReservationScreen> createState() => _ActiveReservationScreenState();
}

class _ActiveReservationScreenState extends State<ActiveReservationScreen> {
  bool _showFinishModal = false;

  /// Lo último que se pintó con reserva. Al quedarse sin ella la pantalla está
  /// saliendo: se deja esto tal cual hasta que entra la siguiente, en vez de
  /// vaciarla, que se veía como un parpadeo en blanco.
  Widget? _lastContent;

  /// El usuario ha pulsado cancelar o finalizar: quien navega al terminar es
  /// esa acción (después de dar su mensaje), no el build.
  bool _userIsLeaving = false;

  /// Hay una acción del usuario en vuelo (abrir, cancelar, finalizar): los
  /// botones se desactivan hasta que termina, para que un doble toque no
  /// accione la puerta dos veces ni cancele dos veces. Es un notificador y no
  /// un `setState` para repintar solo los botones y no el mapa.
  final ValueNotifier<bool> _busy = ValueNotifier<bool>(false);

  /// Se están pidiendo los aparcamientos porque falta el de esta reserva.
  bool _loadingParking = false;

  @override
  void initState() {
    super.initState();
    DiagLog.log('reserva: se crea');
    // Se llega aquí sin pasar por la lista al iniciar sesión con un uso en
    // curso: puede que los aparcamientos aún no estén cargados.
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureParkingLoaded());
  }

  /// Pide los aparcamientos si falta el de la reserva. La pantalla funciona
  /// sin él (los botones no dependen del mapa); solo falta el mapa.
  Future<void> _ensureParkingLoaded() async {
    if (!mounted || _loadingParking) return;
    final reservation = context.read<ReservationsProvider>().activeReservation;
    final parkingsProvider = context.read<ParkingsProvider>();
    if (reservation == null ||
        parkingsProvider.getParkingById(reservation.parkingId) != null) {
      return;
    }

    setState(() => _loadingParking = true);
    await parkingsProvider.refresh();
    if (mounted) setState(() => _loadingParking = false);
  }

  /// Ejecuta una acción de botón sin dejar que se lance otra encima.
  Future<void> _runExclusive(Future<void> Function() action) async {
    if (_busy.value) return;
    _busy.value = true;
    try {
      await action();
    } finally {
      if (mounted) _busy.value = false;
    }
  }

  @override
  void dispose() {
    DiagLog.log('reserva: se destruye');
    _busy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ReservationsProvider>(
      builder: (context, reservationsProvider, child) {
        DiagLog.count('reserva.build');
        // If no active reservation, navigate back to main
        if (!reservationsProvider.hasActiveReservation) {
          // Sin sesión (reserva caducada, «Usar contraseña», sesión rechazada)
          // quien la cerró lleva al login: aquí no se manda a la lista.
          if (!_userIsLeaving && !reservationsProvider.signedOut) {
            // Solo si esta pantalla sigue siendo la visible: si la app ya ha
            // llevado al usuario al login (reserva caducada con sanción), no
            // hay que devolverlo a la lista.
            final route = ModalRoute.of(context);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (route?.isCurrent ?? true) {
                DiagLog.log('reserva: ya no hay reserva, va a la lista');
                NavigationService.pushNamedAndClearStack(AppRoutes.main);
              }
            });
          }
          return _lastContent ??
              const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
        }

        // La reserva la sirve el backend; el aparcamiento (coordenadas, plazas)
        // se resuelve por su id contra la lista de aparcamientos. Si la lista
        // aún no ha llegado, la pantalla se pinta igual con el nombre que trae
        // la reserva: «Abrir puerta» y «Cancelar» no pueden depender del mapa.
        final reservation = reservationsProvider.activeReservation!;
        final parking =
            context.watch<ParkingsProvider>().getParkingById(reservation.parkingId);

        final isReserved = reservationsProvider.reservationState == ReservationState.reserved;
        final isInUse = reservationsProvider.reservationState == ReservationState.inUse;

        // Los botones van fijos al pie para que «Abrir puerta» y «Cancelar
        // reserva» se vean siempre: dentro del scroll quedaban fuera de la
        // vista en pantallas pequeñas o con la letra grande. Con muy poca
        // altura (móvil apaisado) no caben fijos junto al mapa y vuelven al
        // scroll.
        final media = MediaQuery.of(context);
        final pinActions = media.size.height - media.padding.vertical >=
            AppDimensions.minHeightForPinnedActions;
        final actions = _buildActionButtons(
          reservationsProvider,
          isReserved,
          isInUse,
        );
        // Aparcamiento, tiempo y aviso.
        final blocks = [
          _buildParkingInfo(
            parking?.name ?? reservation.parkingName,
            parking?.address ?? reservation.parkingAddress ?? '',
          ),
          if (isReserved)
            _buildReservationTimer(reservationsProvider)
          else if (isInUse)
            _buildUsageTimer(reservationsProvider),
          _buildInstructions(isReserved, isInUse),
        ];

        return _lastContent = Stack(
          fit: StackFit.expand,
          children: [
            Scaffold(
              body: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFEFF6FF), Colors.white],
                  ),
                ),
                child: SafeArea(
                  child: Column(
                    children: [
                      // Header Map
                      _buildHeaderMap(parking, isReserved, isInUse),

                      // Content
                      Expanded(
                        child: pinActions
                            ? _buildFittedContent(blocks)
                            : SingleChildScrollView(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                child: Column(
                                  spacing: AppSpacing.md,
                                  children: [...blocks, actions],
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              // Los botones van en el pie del Scaffold y no en el cuerpo: así
              // los avisos inferiores salen por encima de ellos y no tapan
              // «Abrir puerta», que hay que poder volver a pulsar.
              bottomNavigationBar:
                  pinActions ? _buildPinnedActions(actions) : null,
            ),

            // Finish Modal: por encima de todo, botones incluidos.
            if (_showFinishModal)
              Material(
                type: MaterialType.transparency,
                child: _buildFinishModal(),
              ),
          ],
        );
      },
    );
  }

  /// Contenido central ajustado al hueco que queda entre el mapa y los
  /// botones: se ve entero, sin desplazar. Si sobra altura se reparte entre
  /// los bloques; si falta (pantalla pequeña, letra grande, dirección larga)
  /// se encoge todo en proporción en vez de quedar algo fuera de la vista.
  Widget _buildFittedContent(List<Widget> blocks) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: LayoutBuilder(
        builder: (context, constraints) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: constraints.maxWidth,
              maxWidth: constraints.maxWidth,
              minHeight: constraints.maxHeight,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              spacing: AppSpacing.md,
              children: blocks,
            ),
          ),
        ),
      ),
    );
  }

  /// Hueco del mapa cuando aún no se conoce el aparcamiento de la reserva:
  /// mientras se pide, un indicador; si no llega, el motivo y «Reintentar».
  Widget _buildMapPlaceholder() {
    return Container(
      height: AppDimensions.mapHeight,
      width: double.infinity,
      color: Colors.grey[200],
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: _loadingParking
          ? Column(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.sm,
              children: [
                const CircularProgressIndicator(),
                Text(
                  context.l10n.activeMapLoading,
                  style: AppTextStyles.bodySmall,
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.xs,
              children: [
                Icon(Icons.map_outlined, color: Colors.grey[600]),
                Text(
                  context.l10n.activeMapUnavailable,
                  style: AppTextStyles.bodySmall,
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: _ensureParkingLoaded,
                  child: Text(context.l10n.activeMapRetry),
                ),
              ],
            ),
    );
  }

  Widget _buildHeaderMap(Parking? parking, bool isReserved, bool isInUse) {
    if (parking == null) return _buildMapPlaceholder();

    // Get all parkings to show nearby ones
    final parkingsProvider = Provider.of<ParkingsProvider>(context, listen: false);

    final Set<Marker> markers = parkingsProvider.parkings.map((s) {
      final isTargetParking = s.id == parking.id;

      // Determine marker hue
      double markerHue;
      if (isTargetParking) {
        markerHue = BitmapDescriptor.hueBlue; // Reserved/Target
      } else if (s.availableSpots > 0) {
        markerHue = BitmapDescriptor.hueGreen; // Available
      } else {
        markerHue = BitmapDescriptor.hueRed; // Unavailable
      }

      return Marker(
        markerId: MarkerId(s.id),
        position: LatLng(s.lat, s.lng),
        icon: BitmapDescriptor.defaultMarkerWithHue(markerHue),
      );
    }).toSet();

    return SizedBox(
      height: AppDimensions.mapHeight,
      child: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: LatLng(parking.lat, parking.lng),
              zoom: 15, // Close enough to see nearby context
            ),
            markers: markers,
            zoomControlsEnabled: false,
            zoomGesturesEnabled: false, // Disabled as requested
            scrollGesturesEnabled: false, // Disabled as requested
            rotateGesturesEnabled: false,
            tiltGesturesEnabled: false,
            mapToolbarEnabled: false,
          ),
          
          // Status Badge Overlay
          Positioned(
            top: AppSpacing.md,
            right: AppSpacing.md,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: isReserved ? Colors.grey[600] : AppColors.primary,
                borderRadius: BorderRadius.circular(AppDimensions.borderRadius),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                isReserved ? context.l10n.activeStatusReserved : context.l10n.activeStatusInUse,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParkingInfo(String name, String address) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              style: AppTextStyles.heading2,
              maxLines: _parkingNameMaxLines,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                const Icon(Icons.location_on, size: 16, color: Colors.grey),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    address,
                    style: AppTextStyles.bodySmall.copyWith(color: Colors.grey[600]),
                    maxLines: _parkingAddressMaxLines,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReservationTimer(ReservationsProvider reservationsProvider) {
    final timeLeft = reservationsProvider.reservationTimeLeft;
    final progress = timeLeft / AppConstants.reservationTimeoutSeconds;
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          children: [
            Text(
              context.l10n.activeReservationTimeLeft,
              style: AppTextStyles.heading3,
            ),
            const SizedBox(height: AppSpacing.sm),
            
            // Timer Display
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(LucideIcons.clock, color: AppColors.primary),
                const SizedBox(width: AppSpacing.sm),
                // Con la letra del sistema muy grande el contador no cabe
                // en una línea: se encoge en vez de desbordar la tarjeta.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      reservationsProvider.formatTime(timeLeft),
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: AppSpacing.sm),
            
            // Progress Bar
            LinearProgressIndicator(
              value: progress,
              backgroundColor: Colors.grey[300],
              valueColor: AlwaysStoppedAnimation<Color>(
                timeLeft <= 300 ? Colors.red : AppColors.primary, // Red when <= 5 min
              ),
              minHeight: 8,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUsageTimer(ReservationsProvider reservationsProvider) {
    final usageTime = reservationsProvider.usageTime;
    final maxUsage = reservationsProvider.maxUsageSeconds;
    final progress = maxUsage > 0 ? usageTime / maxUsage : 0.0;
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          children: [
            Text(
              context.l10n.activeUsageTime,
              style: AppTextStyles.heading3,
            ),
            const SizedBox(height: AppSpacing.sm),
            
            // Timer Display
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(LucideIcons.clock, color: AppColors.primary),
                const SizedBox(width: AppSpacing.sm),
                // Con la letra del sistema muy grande el contador no cabe
                // en una línea: se encoge en vez de desbordar la tarjeta.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      reservationsProvider.formatTime(usageTime),
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: AppSpacing.sm),
            
            Text(
              context.l10n.activeMaxTime(reservationsProvider.formatTime(maxUsage)),
              style: AppTextStyles.bodySmall.copyWith(color: Colors.grey[600]),
            ),
            
            const SizedBox(height: AppSpacing.sm),
            
            // Progress Bar
            LinearProgressIndicator(
              value: progress,
              backgroundColor: Colors.grey[300],
              valueColor: AlwaysStoppedAnimation<Color>(
                progress > 0.8 ? Colors.orange : AppColors.primary, // Orange when > 80%
              ),
              minHeight: 8,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInstructions(bool isReserved, bool isInUse) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.blue[50],
        borderRadius: BorderRadius.circular(AppDimensions.borderRadius),
        border: Border.all(color: Colors.blue[200]!),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info,
            color: Colors.blue[700],
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              isReserved
                  ? context.l10n.activeInstructionsReserved
                  : context.l10n.activeInstructionsInUse,
              style: TextStyle(
                color: Colors.blue[700],
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Pie fijo con los botones de acción, separado del contenido que se
  /// desplaza por debajo.
  Widget _buildPinnedActions(Widget actions) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey[300]!)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: actions,
        ),
      ),
    );
  }

  Widget _buildActionButtons(
    ReservationsProvider reservationsProvider,
    bool isReserved,
    bool isInUse,
  ) {
    return ValueListenableBuilder<bool>(
      valueListenable: _busy,
      builder: (context, busy, _) => Column(
        // En el pie del Scaffold la altura disponible es toda la pantalla.
        mainAxisSize: MainAxisSize.min,
        children: [
          // Open Door Button
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton.icon(
              onPressed: busy
                  ? null
                  : () => _runExclusive(
                        () => _handleOpenDoor(reservationsProvider),
                      ),
              icon: const Icon(Icons.lock_open, size: 24),
              label: Text(
                context.l10n.activeOpenDoor,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ),
        
          const SizedBox(height: AppSpacing.md),
        
          // Secondary Button
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: busy
                  ? null
                  : () => _runExclusive(
                        () => isReserved
                            ? _handleCancelReservation(reservationsProvider)
                            : _handleFinishUsage(reservationsProvider),
                      ),
              style: OutlinedButton.styleFrom(
                foregroundColor: isReserved ? Colors.red : AppColors.primary,
                side: BorderSide(
                  color: isReserved ? Colors.red : AppColors.primary,
                ),
              ),
              child: Text(
                isReserved ? context.l10n.activeCancelReservation : context.l10n.activeFinishUsage,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFinishModal() {
    return GestureDetector(
      onTap: () => _runExclusive(_closeFinishModal),
      child: Container(
        color: Colors.black.withValues(alpha: 0.5),
        child: Center(
          child: GestureDetector(
            onTap: () => _runExclusive(_closeFinishModal),
            child: Card(
              margin: const EdgeInsets.all(AppSpacing.xl),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.l10n.activeFinalInstructions,
                      style: AppTextStyles.heading2,
                      textAlign: TextAlign.center,
                    ),
                    
                    const SizedBox(height: AppSpacing.xl),
                    
                    // Instructions List
                    _buildInstructionItem(1, context.l10n.activeInstructionRemoveBelongings),
                    const SizedBox(height: AppSpacing.lg),
                    _buildInstructionItem(2, context.l10n.activeInstructionCloseDoor),
                    const SizedBox(height: AppSpacing.lg),
                    _buildInstructionItem(3, context.l10n.activeInstructionSpotAvailable),
                    
                    const SizedBox(height: AppSpacing.xl),
                    
                    Text(
                      context.l10n.activeTapToContinue,
                      style: AppTextStyles.bodySmall.copyWith(color: Colors.grey[600]),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInstructionItem(int number, String text) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: const BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              number.toString(),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            text,
            style: AppTextStyles.body,
          ),
        ),
      ],
    );
  }

  /// Abre la puerta (RF-4.2). Sobre una reserva `pending` esto provoca el
  /// check-in en el servidor (pending → active, RF-4.3).
  Future<void> _handleOpenDoor(ReservationsProvider reservationsProvider) async {
    // Un reintento retira el aviso inferior que quedara del intento anterior.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final result = await reservationsProvider.openDoor();
    if (!mounted) return;

    if (result.isOpened) {
      AppHelpers.showSuccessSnackBar(context, context.l10n.activeDoorOpenedSuccess);
    } else {
      _showDoorFailure(result);
    }
  }

  /// Fallo de apertura. Si la pasarela no responde (`timeout`) se entra en modo
  /// degradado: mensaje + acceso al teléfono de soporte (RF-4.7).
  void _showDoorFailure(AccessResult result) {
    if (!result.isDegraded) {
      AppHelpers.showErrorSnackBar(context, context.l10n.activeDoorOpenError);
      return;
    }

    _showDoorUnavailableNotice();
  }

  /// Aviso de puerta no disponible. Tocar en cualquier sitio que no sea
  /// «Llamar a soporte», dentro o fuera del aviso, lo cierra y devuelve a la
  /// reserva tal como estaba, para volver a intentar la apertura.
  Future<void> _showDoorUnavailableNotice() async {
    final callSupport = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(dialogContext).pop(false),
        child: Center(
          child: Card(
            margin: const EdgeInsets.all(AppSpacing.xl),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: AppColors.error,
                    size: AppSpacing.xxl,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    dialogContext.l10n.activeDoorUnavailable,
                    style: AppTextStyles.body,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    icon: const Icon(Icons.phone),
                    label: Text(dialogContext.l10n.settingsCallSupport),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    dialogContext.l10n.activeTapToContinue,
                    style: AppTextStyles.bodySmall
                        .copyWith(color: Colors.grey[600]),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (callSupport == true && mounted) await _callSupport();
  }

  /// Abre el marcador con el teléfono de soporte de la ciudad. Si el móvil no
  /// puede abrirlo, deja el número a la vista para marcarlo a mano.
  Future<void> _callSupport() async {
    final phone = context.read<CityConfig>().supportPhone;
    final opened = await AppHelpers.launchPhoneCall(phone);
    if (opened || !mounted) return;

    AppHelpers.showSnackBar(
      context,
      context.l10n.settingsCallSupportError(phone),
      backgroundColor: AppColors.error,
      duration: _manualDialMessageDuration,
    );
  }

  Future<void> _handleCancelReservation(
    ReservationsProvider reservationsProvider,
  ) async {
    // La liberación de la plaza la hace el backend al cancelar; la lista pide
    // la disponibilidad nueva al entrar.
    _userIsLeaving = true;
    DiagLog.log('reserva: pulsa cancelar');
    final cancelled = await reservationsProvider.cancelReservation();
    DiagLog.log('reserva: cancelar ${cancelled ? 'hecho' : 'fallo ${reservationsProvider.lastErrorCode}'}, montada=$mounted');

    if (!mounted) return;

    if (cancelled) {
      AppHelpers.showInfoSnackBar(context, context.l10n.activeReservationCancelled);
      NavigationService.pushNamedAndClearStack(AppRoutes.main);
    } else {
      // Sigue en esta pantalla; si el servidor ya no tenía la reserva, el build
      // vuelve a ser quien lleva a la lista.
      setState(() => _userIsLeaving = false);
      AppHelpers.showErrorSnackBar(
        context,
        apiErrorMessage(context, reservationsProvider.lastErrorCode) ??
            context.l10n.activeCancelReservationError,
      );
    }
  }

  /// Finalizar uso (RF-4.5): se abre la puerta para retirar el vehículo y, tras
  /// confirmar la retirada en el modal, se hace el checkout.
  Future<void> _handleFinishUsage(
    ReservationsProvider reservationsProvider,
  ) async {
    final result = await reservationsProvider.openDoor();
    if (!mounted) return;

    if (!result.isOpened) {
      _showDoorFailure(result);
      return;
    }

    setState(() {
      _showFinishModal = true;
    });
  }

  /// Confirmación de "he retirado mi vehículo" ⇒ checkout (`completed`).
  Future<void> _closeFinishModal() async {
    setState(() {
      _showFinishModal = false;
    });

    final reservationsProvider = context.read<ReservationsProvider>();

    _userIsLeaving = true;
    final finished = await reservationsProvider.finishUsage();

    if (!mounted) return;

    if (finished) {
      AppHelpers.showSuccessSnackBar(context, context.l10n.activeUsageFinishedSuccess);
      NavigationService.pushNamedAndClearStack(AppRoutes.main);
    } else {
      setState(() => _userIsLeaving = false);
      // Con la puerta abierta el servidor no deja finalizar: se dice el motivo,
      // que el usuario puede arreglar, en vez de un error genérico.
      AppHelpers.showErrorSnackBar(
        context,
        apiErrorMessage(context, reservationsProvider.lastErrorCode) ??
            context.l10n.activeFinishUsageError,
      );
    }
  }
}


