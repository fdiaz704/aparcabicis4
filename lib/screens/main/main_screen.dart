import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:aparcabicis4/l10n/l10n.dart';
import '../../providers/auth_provider.dart';
import '../../providers/parkings_provider.dart';
import '../../providers/reservations_provider.dart';
import '../../utils/constants.dart';
import '../../utils/platform_icons.dart';
import '../../services/diagnostics_log.dart';
import '../../services/navigation_service.dart';
import 'parkings_list.dart';
import 'parkings_map.dart';
import 'history_screen.dart';
import 'profile_screen.dart';
import 'settings_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  int _currentIndex = 0;
  late TabController _tabController;
  late ParkingsProvider _parkingsProvider;
  late final ReservationsProvider _reservations;

  @override
  void initState() {
    super.initState();
    DiagLog.log('lista: se crea');
    _tabController = TabController(length: 2, vsync: this);

    // Con una reserva en curso la pantalla es la de la reserva. Lo decide
    // este oyente y no el build: navegar mientras se pinta dependía de
    // cuántas veces se repintase la pantalla.
    _reservations = context.read<ReservationsProvider>()
      ..addListener(_goToReservationIfAny);

    // Disponibilidad al día mientras se mira el mapa o la lista: se pide al
    // entrar (tras el login todavía no hay nada cargado) y cada 30 s.
    _parkingsProvider = context.read<ParkingsProvider>();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _parkingsProvider.refresh();
      _parkingsProvider.startPolling();
      _goToReservationIfAny();
    });
  }

  void _goToReservationIfAny() {
    if (!mounted || !_reservations.hasActiveReservation) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;

    DiagLog.log('lista: hay reserva, va a la pantalla de reserva');
    NavigationService.pushNamedAndClearStack(AppRoutes.activeReservation);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // En segundo plano no se sondea; al volver se refresca de inmediato.
    if (state == AppLifecycleState.resumed) {
      _parkingsProvider.refresh();
      _parkingsProvider.startPolling();
      // Mientras la app estaba en segundo plano pudo empezar o acabar una
      // reserva por otro canal, o haber fallado la consulta del arranque.
      context.read<ReservationsProvider>().syncCurrent();
    } else {
      _parkingsProvider.stopPolling();
    }
  }

  @override
  void dispose() {
    DiagLog.log('lista: se destruye');
    WidgetsBinding.instance.removeObserver(this);
    _reservations.removeListener(_goToReservationIfAny);
    _parkingsProvider.stopPolling();
    _tabController.dispose();
    super.dispose();
  }

  final List<Widget> _screens = [
    const _ParkingsTabView(),
    const HistoryScreen(),
    const ProfileScreen(),
    const SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Consumer<ReservationsProvider>(
      builder: (context, reservationsProvider, child) {
        DiagLog.count('principal.build');
        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                Icon(PlatformIcons.bike),
                const SizedBox(width: 8),
                const Text(
                  AppConstants.appName,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            actions: [
              if (reservationsProvider.hasActiveReservation)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.reserved,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    context.l10n.mainActiveReservation,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              IconButton(
                onPressed: () async {
                  final authProvider = context.read<AuthProvider>();
                  await authProvider.logout();
                  if (mounted) {
                    NavigationService.pushNamedAndClearStack(AppRoutes.login);
                  }
                },
                icon: Icon(PlatformIcons.close),
                tooltip: context.l10n.mainLogout,
              ),
            ],
          ),
          body: _screens[_currentIndex],
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: _currentIndex,
            onTap: (index) {
              setState(() => _currentIndex = index);
            },
            type: BottomNavigationBarType.fixed,
            items: [
              BottomNavigationBarItem(
                icon: Icon(PlatformIcons.bike),
                label: context.l10n.mainTabParkings,
              ),
              BottomNavigationBarItem(
                icon: Icon(PlatformIcons.history),
                label: context.l10n.mainTabHistory,
              ),
              BottomNavigationBarItem(
                icon: Icon(PlatformIcons.profileTab),
                activeIcon: Icon(PlatformIcons.profileTabFilled),
                label: context.l10n.mainTabProfile,
              ),
              BottomNavigationBarItem(
                icon: Icon(PlatformIcons.settingsTab),
                activeIcon: Icon(PlatformIcons.settingsTabFilled),
                label: context.l10n.mainTabSettings,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ParkingsTabView extends StatefulWidget {
  const _ParkingsTabView();

  @override
  State<_ParkingsTabView> createState() => _ParkingsTabViewState();
}

class _ParkingsTabViewState extends State<_ParkingsTabView> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Tab Bar
        Container(
          color: Colors.white,
          child: TabBar(
            controller: _tabController,
            labelColor: AppColors.primary,
            unselectedLabelColor: Colors.grey,
            indicatorColor: AppColors.primary,
            tabs: [
              Tab(
                icon: Icon(PlatformIcons.menu),
                text: context.l10n.mainTabList,
              ),
              Tab(
                icon: Icon(PlatformIcons.location),
                text: context.l10n.mainTabMap,
              ),
            ],
          ),
        ),
        
        // Tab Views
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: const [
              ParkingsList(),
              ParkingsMap(),
            ],
          ),
        ),
      ],
    );
  }
}
