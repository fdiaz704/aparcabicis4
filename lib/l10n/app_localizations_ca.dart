// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Catalan Valencian (`ca`).
class AppLocalizationsCa extends AppLocalizations {
  AppLocalizationsCa([String locale = 'ca']) : super(locale);

  @override
  String get activeCancelReservation => 'Cancel·lar reserva';

  @override
  String get activeCancelReservationError => 'Error en cancel·lar la reserva';

  @override
  String get activeDoorOpenedSuccess => 'Porta oberta correctament';

  @override
  String get activeMapLoading => 'Carregant el mapa…';

  @override
  String get activeMapUnavailable => 'No s\'ha pogut carregar el mapa';

  @override
  String get activeMapRetry => 'Reintentar';

  @override
  String get activeDoorOpenError => 'No s\'ha pogut obrir la porta';

  @override
  String get activeDoorUnavailable =>
      'La porta no respon. Torna-ho a provar o contacta amb suport.';

  @override
  String get activeFinalInstructions => 'Instruccions finals';

  @override
  String get activeFinishUsage => 'Finalitzar ús';

  @override
  String get activeFinishUsageError => 'Error en finalitzar l\'ús';

  @override
  String get activeInstructionCloseDoor => 'Tanque la porta';

  @override
  String get activeInstructionRemoveBelongings =>
      'Retire totes les seues pertinences';

  @override
  String get activeInstructionsInUse =>
      'Pots obrir i tancar la porta tantes vegades com necessites durant el teu ús.';

  @override
  String get activeInstructionSpotAvailable =>
      'La plaça quedarà disponible\nper a altres usuaris';

  @override
  String activeInstructionsReserved(int minutes) {
    return 'Obri la porta per començar a usar la plaça. Tens $minutes minuts per arribar.';
  }

  @override
  String activeMaxTime(String time) {
    return 'Temps màxim: $time';
  }

  @override
  String get activeOpenDoor => 'Obrir porta';

  @override
  String get activeReservationCancelled => 'Reserva cancel·lada';

  @override
  String get activeReservationTimeLeft => 'Temps restant de reserva';

  @override
  String get activeStatusInUse => 'En ús';

  @override
  String get activeStatusReserved => 'Reservada';

  @override
  String get activeTapToContinue => 'Toca en qualsevol lloc per\ncontinuar';

  @override
  String get activeUsageFinishedSuccess => 'Ús finalitzat correctament';

  @override
  String get activeUsageTime => 'Temps d\'ús';

  @override
  String get appName => 'Aparcabicis';

  @override
  String get biometricEnableAccept => 'Activar';

  @override
  String get biometricEnabledSuccess => 'Accés biomètric activat';

  @override
  String get biometricEnableMessage =>
      'La pròxima vegada podràs restaurar la sessió amb empremta o Face ID, sense escriure la contrasenya.';

  @override
  String get biometricEnableSkip => 'Ara no';

  @override
  String get biometricEnableTitle => 'Vols activar l\'accés biomètric?';

  @override
  String get biometricFallbackMessage =>
      'No s\'ha pogut verificar la teua identitat. Inicia sessió amb la contrasenya.';

  @override
  String get biometricForgetDevice => 'Oblida aquest dispositiu';

  @override
  String get biometricForgetDeviceCancel => 'Cancel·lar';

  @override
  String get biometricForgetDeviceConfirm => 'Oblida';

  @override
  String get biometricForgetDeviceDone =>
      'Dispositiu oblidat. Entra amb la contrasenya.';

  @override
  String get biometricForgetDeviceMessage =>
      'S\'eliminaran la sessió guardada i l\'accés amb empremta d\'aquest dispositiu. Necessitaràs la contrasenya per a tornar a entrar.';

  @override
  String get biometricForgetDeviceTitle => 'Vols oblidar aquest dispositiu?';

  @override
  String get biometricLoginButton => 'Entra amb empremta';

  @override
  String get biometricPromptReason =>
      'Confirma la teua identitat per a accedir a Aparcabicis';

  @override
  String get biometricUnavailable =>
      'Aquest dispositiu no té biometria configurada';

  @override
  String get changePasswordCancelButton => 'Cancel·lar';

  @override
  String get changePasswordConfirmNewHint => 'Repeteix la nova contrasenya';

  @override
  String get changePasswordConfirmNewLabel => 'Confirmar nova contrasenya';

  @override
  String get changePasswordConfirmNewRequired =>
      'Confirma la teua nova contrasenya';

  @override
  String get changePasswordCurrentHint => 'La teua contrasenya actual';

  @override
  String get changePasswordCurrentLabel => 'Contrasenya actual';

  @override
  String get changePasswordCurrentRequired =>
      'Introdueix la teua contrasenya actual';

  @override
  String get changePasswordEmailHint => 'El teu correu electrònic actual';

  @override
  String get changePasswordEmailInvalid =>
      'Introdueix un correu electrònic vàlid';

  @override
  String get changePasswordEmailLabel => 'Correu electrònic';

  @override
  String get changePasswordEmailRequired =>
      'Introdueix el teu correu electrònic';

  @override
  String get changePasswordError =>
      'S\'ha produït un error en canviar la contrasenya';

  @override
  String get changePasswordMismatch => 'Les noves contrasenyes no coincideixen';

  @override
  String get changePasswordNewHint => 'Mínim 8 caràcters';

  @override
  String get changePasswordNewLabel => 'Nova contrasenya';

  @override
  String get changePasswordNewRequired => 'Introdueix una nova contrasenya';

  @override
  String get changePasswordSameAsCurrent =>
      'La nova contrasenya ha de ser diferent de l\'actual';

  @override
  String get changePasswordSubmitButton => 'Canviar contrasenya';

  @override
  String get changePasswordTitle => 'Canviar contrasenya';

  @override
  String changePasswordTooShort(int count) {
    return 'La contrasenya ha de tindre com a mínim $count caràcters';
  }

  @override
  String get createUserCancelButton => 'Cancel·lar';

  @override
  String get createUserConfirmPasswordHint => 'Repeteix la contrasenya';

  @override
  String get createUserConfirmPasswordLabel => 'Confirmar contrasenya';

  @override
  String get createUserConfirmPasswordRequired =>
      'Confirma la teua contrasenya';

  @override
  String get createUserEmailHint => 'exemple@correu.com';

  @override
  String get createUserEmailInvalid => 'Introdueix un correu electrònic vàlid';

  @override
  String get createUserEmailLabel => 'Correu electrònic';

  @override
  String get createUserEmailRequired => 'Introdueix el teu correu electrònic';

  @override
  String get createUserError => 'S\'ha produït un error en crear l\'usuari';

  @override
  String get createUserPasswordHint => 'Mínim 8 caràcters';

  @override
  String get createUserPasswordLabel => 'Contrasenya';

  @override
  String get createUserPasswordMismatch => 'Les contrasenyes no coincideixen';

  @override
  String get createUserPasswordRequired => 'Introdueix una contrasenya';

  @override
  String createUserPasswordTooShort(int count) {
    return 'La contrasenya ha de tindre com a mínim $count caràcters';
  }

  @override
  String get createUserSubmitButton => 'Crear usuari';

  @override
  String get createUserTitle => 'Crear usuari';

  @override
  String get deleteUserCancelButton => 'Cancel·lar';

  @override
  String get deleteUserConfirmationInvalid =>
      'Has d\'escriure exactament \"ELIMINAR\"';

  @override
  String get deleteUserConfirmationLabel =>
      'Escriu \"ELIMINAR\" per a confirmar';

  @override
  String get deleteUserConfirmationRequired =>
      'Escriu ELIMINAR per a confirmar';

  @override
  String get deleteUserConfirmButton => 'Eliminar';

  @override
  String get deleteUserConfirmContent =>
      'Aquesta acció eliminarà permanentment el teu compte i no es pot desfer.';

  @override
  String get deleteUserConfirmPasswordHint => 'Repeteix la teua contrasenya';

  @override
  String get deleteUserConfirmPasswordLabel => 'Confirmar contrasenya';

  @override
  String get deleteUserConfirmPasswordRequired =>
      'Confirma la teua contrasenya';

  @override
  String get deleteUserConfirmTitle => 'Estàs segur?';

  @override
  String get deleteUserEmailHint => 'El teu correu electrònic actual';

  @override
  String get deleteUserEmailInvalid => 'Introdueix un correu electrònic vàlid';

  @override
  String get deleteUserEmailLabel => 'Correu electrònic';

  @override
  String get deleteUserEmailRequired => 'Introdueix el teu correu electrònic';

  @override
  String get deleteUserError => 'S\'ha produït un error en eliminar el compte';

  @override
  String get deleteUserPasswordHint => 'La teua contrasenya actual';

  @override
  String get deleteUserPasswordLabel => 'Contrasenya';

  @override
  String get deleteUserPasswordMismatch => 'Les contrasenyes no coincideixen';

  @override
  String get deleteUserPasswordRequired => 'Introdueix la teua contrasenya';

  @override
  String get deleteUserSubmitButton => 'Eliminar compte';

  @override
  String get deleteUserTitle => 'Eliminar compte';

  @override
  String get deleteUserWarning =>
      'Aquesta acció és permanent i no es pot desfer';

  @override
  String helpActiveContent(int minutes, String maxUse) {
    return 'Quan tingues una reserva activa:\n\n• Estat \"Reservada\": Tens $minutes minuts per a arribar\n• Estat \"En ús\": Pots usar la plaça fins a $maxUse\n• Pots obrir la porta tantes vegades com necessites\n• Finalitza el teu ús quan acabes';
  }

  @override
  String get helpActiveTitle => 'Reserva activa';

  @override
  String get helpCancel => 'Cancel·lar';

  @override
  String get helpContactChatDesc =>
      'Resposta immediata durant l\'horari laboral';

  @override
  String get helpContactChatTitle => 'Xat en directe';

  @override
  String get helpContactChatValue => 'Disponible de 9:00 a 18:00';

  @override
  String get helpContactEmailDesc =>
      'Per a problemes tècnics i consultes generals';

  @override
  String get helpContactEmailTitle => 'Correu de suport';

  @override
  String get helpContactPhoneDesc => 'Disponible 24/7 per a emergències';

  @override
  String get helpContactPhoneTitle => 'Telèfon d\'emergència';

  @override
  String get helpContactSocialDesc =>
      'Segueix-nos per a novetats i actualitzacions';

  @override
  String get helpContactSocialTitle => 'Xarxes socials';

  @override
  String get helpContactSocialValue => '@AparcabicisApp';

  @override
  String get helpContactTitle => 'Contacta amb nosaltres';

  @override
  String get helpDemoContent =>
      'El demo interactiu et guiarà pas a pas per totes les funcions de l\'aplicació.';

  @override
  String get helpDemoInDevelopment =>
      'Demo interactiu - Funcionalitat en desenvolupament';

  @override
  String get helpDemoTitle => 'Demo interactiu';

  @override
  String get helpFaq10Answer =>
      'El servei bàsic és gratuït. Només pagues si excedeixes el temps màxim d\'ús o per serveis premium addicionals.';

  @override
  String get helpFaq10Question => 'Hi ha algun cost per usar el servei?';

  @override
  String helpFaq1Answer(int minutes) {
    return 'Ves a la secció d\'Aparcaments, selecciona un aparcament disponible i prem \"Reservar\". Tindràs $minutes minuts per a arribar i obrir la porta.';
  }

  @override
  String get helpFaq1Question => 'Com reserve una plaça?';

  @override
  String get helpFaq2Answer =>
      'Sí, pots cancel·lar la teua reserva des de la pantalla de reserva activa prement \"Cancel·lar reserva\". Això alliberarà la plaça per a altres usuaris.';

  @override
  String get helpFaq2Question => 'Puc cancel·lar la meua reserva?';

  @override
  String helpFaq3Answer(String maxUse) {
    return 'Pots usar una plaça durant un màxim de $maxUse. El temporitzador començarà quan òbrigues la porta per primera vegada.';
  }

  @override
  String get helpFaq3Question => 'Quant de temps puc usar una plaça?';

  @override
  String helpFaq4Answer(int minutes) {
    return 'Si no obris la porta en $minutes minuts, la teua reserva es cancel·larà automàticament i la plaça quedarà disponible per a altres usuaris.';
  }

  @override
  String get helpFaq4Question => 'Què passa si no arribe a temps?';

  @override
  String get helpFaq5Answer =>
      'No, només pots tindre una reserva activa alhora. Has de finalitzar el teu ús actual abans de fer una nova reserva.';

  @override
  String get helpFaq5Question => 'Puc tindre múltiples reserves?';

  @override
  String get helpFaq6Answer =>
      'Prem la icona d\'estrela en qualsevol aparcament per a marcar-lo com a preferit. Després pots filtrar per a veure només els teus preferits.';

  @override
  String get helpFaq6Question => 'Com marque un aparcament com a preferit?';

  @override
  String get helpFaq7Answer =>
      'Sí, ves a la pestanya \"Historial\" per a veure totes les teues reserves anteriors, estadístiques d\'ús i filtrar per estat.';

  @override
  String get helpFaq7Question => 'Puc veure el meu historial de reserves?';

  @override
  String get helpFaq8Answer =>
      'Necessites connexió a internet per a fer reserves i obrir portes. No obstant això, pots veure el teu historial i configuració sense connexió.';

  @override
  String get helpFaq8Question => 'L\'aplicació funciona sense internet?';

  @override
  String get helpFaq9Answer =>
      'Ves a Perfil > Configuració de compte > Canviar contrasenya, o des d\'Ajustos > Compte > Canviar contrasenya.';

  @override
  String get helpFaq9Question => 'Com canvie la meua contrasenya?';

  @override
  String get helpOfficeSaturday => 'Dissabtes: 10:00 - 14:00';

  @override
  String get helpOfficeScheduleLabel => 'Horari d\'atenció:';

  @override
  String get helpOfficeSunday => 'Diumenges: Tancat';

  @override
  String get helpOfficeTitle => 'Oficines centrals';

  @override
  String get helpOfficeWeekdays => 'De dilluns a divendres: 9:00 - 18:00';

  @override
  String get helpQuickActionsTitle => 'Accions ràpides';

  @override
  String get helpRateDesc => 'Ajuda\'ns deixant una ressenya a la botiga';

  @override
  String get helpRateInDevelopment =>
      'Valorar app - Funcionalitat en desenvolupament';

  @override
  String get helpRateTitle => 'Valorar l\'app';

  @override
  String get helpReportDesc =>
      'Informa sobre aparcaments danyats o problemes tècnics';

  @override
  String get helpReportInDevelopment =>
      'Reportar problema - Funcionalitat en desenvolupament';

  @override
  String get helpReportTitle => 'Reportar un problema';

  @override
  String helpReserveContent(int minutes) {
    return '1. Ves a la secció \"Aparcaments\"\n2. Selecciona un aparcament disponible\n3. Prem \"Reservar\"\n4. Tens $minutes minuts per a arribar\n5. Obri la porta per a començar a usar la plaça';
  }

  @override
  String get helpReserveTitle => 'Com fer una reserva';

  @override
  String get helpStart => 'Iniciar';

  @override
  String get helpStartDemo => 'Iniciar demo interactiu';

  @override
  String get helpSuggestDesc =>
      'Comparteix les teues idees per a millorar l\'aplicació';

  @override
  String get helpSuggestInDevelopment =>
      'Suggerir millora - Funcionalitat en desenvolupament';

  @override
  String get helpSuggestTitle => 'Suggerir millora';

  @override
  String get helpTabContact => 'Contacte';

  @override
  String get helpTabFaq => 'FAQ';

  @override
  String get helpTabTutorial => 'Tutorial';

  @override
  String get helpTipsContent =>
      '• Marca com a preferits els aparcaments que uses freqüentment\n• Revisa el teu historial per a veure estadístiques d\'ús\n• Activa les notificacions per a recordatoris\n• Usa els filtres per a trobar aparcaments més ràpid\n• Cancel·la la teua reserva si no la vas a usar';

  @override
  String get helpTipsTitle => 'Consells útils';

  @override
  String get helpTitle => 'Ajuda i Tutorial';

  @override
  String get helpUsingContent =>
      '• Llista: Mostra tots els aparcaments en format llista\n• Mapa: Visualitza els aparcaments en un mapa interactiu\n• Preferits: Marca els teus aparcaments preferits\n• Filtres: Busca per disponibilitat o preferits\n• Historial: Revisa les teues reserves anteriors';

  @override
  String get helpUsingTitle => 'Usant l\'aplicació';

  @override
  String get helpWelcomeContent =>
      'La teua aplicació per a reservar places d\'aparcament per a bicicletes de manera intel·ligent.';

  @override
  String get helpWelcomeTitle => 'Benvingut a Aparcabicis';

  @override
  String get historyAll => 'Tots';

  @override
  String get historyCardCancelled => 'Cancel·lada';

  @override
  String get historyCardCompleted => 'Completada';

  @override
  String historyCardCost(String cost) {
    return '€$cost';
  }

  @override
  String get historyCardExpired => 'Expirada';

  @override
  String get historyCardUnfinished => 'Sense finalitzar';

  @override
  String get historyClose => 'Tancar';

  @override
  String get historyCompleted => 'Completades';

  @override
  String get historyLabelCost => 'Cost';

  @override
  String get historyLabelDate => 'Data';

  @override
  String get historyLabelDuration => 'Durada';

  @override
  String get historyLabelParking => 'Aparcament';

  @override
  String get historyNoReservations => 'No hi ha reserves a l\'historial';

  @override
  String historyNoReservationsFiltered(String status) {
    return 'No hi ha reserves $status';
  }

  @override
  String get historyReservationDetails => 'Detalls de la reserva';

  @override
  String get historyReservationsWillAppear =>
      'Les teues reserves apareixeran ací una vegada les completes';

  @override
  String historyResultsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reserves trobades',
      one: '$count reserva trobada',
    );
    return '$_temp0';
  }

  @override
  String get historyShowAll => 'Mostrar totes';

  @override
  String get historySortDurationAsc => '- Durada';

  @override
  String get historySortDurationDesc => '+ Durada';

  @override
  String get historySortLabel => 'Ordenar';

  @override
  String get historySortOldest => 'Antic';

  @override
  String get historySortRecent => 'Recent';

  @override
  String get historyStatistics => 'Estadístiques';

  @override
  String get historyStatus => 'Estat';

  @override
  String get historyStatusCancelled => 'Cancel·lades';

  @override
  String get historyStatusCompleted => 'Completades';

  @override
  String get historyStatusExpired => 'Expirades';

  @override
  String historySuccessRate(Object rate) {
    return '$rate% èxit';
  }

  @override
  String get historyTotalReservations => 'Total reserves';

  @override
  String get historyTotalTime => 'Temps total';

  @override
  String get historyTryChangeFilter =>
      'Prova a canviar el filtre per veure més reserves';

  @override
  String get lockMessage =>
      'Desbloqueja amb l\'empremta o Face ID per a continuar';

  @override
  String get lockRetry => 'Tornar a provar';

  @override
  String get lockTitle => 'App bloquejada';

  @override
  String get lockUsePassword => 'Usar contrasenya';

  @override
  String get loginEmailHint => 'exemple@correu.com';

  @override
  String get loginEmailInvalid => 'Introdueix un correu electrònic vàlid';

  @override
  String get loginEmailLabel => 'Correu electrònic';

  @override
  String get loginEmailRequired => 'Introdueix el teu correu electrònic';

  @override
  String get loginError => 'S\'ha produït un error en iniciar sessió';

  @override
  String get loginInvalidCredentials => 'Correu o contrasenya incorrectes';

  @override
  String get loginMenuChangePassword => 'Canviar contrasenya';

  @override
  String get loginMenuCreateUser => 'Crear usuari';

  @override
  String get loginMenuDeleteUser => 'Eliminar usuari';

  @override
  String get loginMenuRecoverPassword => 'Recuperar contrasenya';

  @override
  String get loginPasswordHint => 'Mínim 8 caràcters';

  @override
  String get loginPasswordLabel => 'Contrasenya';

  @override
  String get loginPasswordRequired => 'Introdueix la teua contrasenya';

  @override
  String loginPasswordTooShort(int count) {
    return 'La contrasenya ha de tindre com a mínim $count caràcters';
  }

  @override
  String get loginRememberMe => 'Recorda\'m';

  @override
  String get loginSignInButton => 'Iniciar sessió';

  @override
  String get loginSuccess => 'Sessió iniciada correctament';

  @override
  String get mainActiveReservation => 'Reserva activa';

  @override
  String get mainLogout => 'Tancar sessió';

  @override
  String get mainTabHistory => 'Historial';

  @override
  String get mainTabList => 'Llista';

  @override
  String get mainTabMap => 'Mapa';

  @override
  String get mainTabParkings => 'Aparcaments';

  @override
  String get mainTabProfile => 'Perfil';

  @override
  String get mainTabSettings => 'Ajustos';

  @override
  String mapAddedToFavorites(String name) {
    return '$name afegit a preferits';
  }

  @override
  String get mapAlreadyActiveReservation => 'Ja tens una reserva activa';

  @override
  String mapCenteringOn(String city) {
    return 'Centrant en $city';
  }

  @override
  String get mapEtaWarningCancel => 'Cancel·lar';

  @override
  String mapEtaWarningMessage(int minutes, int window) {
    return 'Tardaries uns $minutes min a arribar, i la reserva només es manté $window min. Vols reservar igualment?';
  }

  @override
  String get mapEtaWarningReserve => 'Reservar igualment';

  @override
  String get mapEtaWarningTitle => 'Pot ser que no arribes a temps';

  @override
  String mapFreeSpots(int count) {
    return '$count places lliures';
  }

  @override
  String get mapLocating => 'Obtenint la teua ubicació...';

  @override
  String get mapLocationDenied =>
      'Necessitem la teua ubicació per a centrar el mapa';

  @override
  String get mapLocationDeniedForever =>
      'Permís d\'ubicació bloquejat. Activa\'l en els ajustos del sistema.';

  @override
  String get mapLocationServiceDisabled =>
      'La ubicació del dispositiu està desactivada';

  @override
  String get mapLocationUnavailable =>
      'No s\'ha pogut obtindre la teua ubicació';

  @override
  String get mapNearbyTitle => 'Aparcaments pròxims';

  @override
  String get mapNoSpotsAvailable =>
      'No hi ha places disponibles en aquest aparcament';

  @override
  String get mapNotAvailable => 'No disponible';

  @override
  String get mapOpenSettings => 'Ajustos';

  @override
  String mapRemovedFromFavorites(String name) {
    return '$name eliminat de preferits';
  }

  @override
  String mapReservationCreated(String name) {
    return 'Reserva creada correctament en $name';
  }

  @override
  String get mapReservationError => 'Error en crear la reserva';

  @override
  String get mapReserve => 'Reservar';

  @override
  String mapRouteEta(int minutes, String distance) {
    return '$minutes min en bici · $distance';
  }

  @override
  String mapRouteEtaEstimated(int minutes, String distance) {
    return '~$minutes min en bici · $distance (estimat)';
  }

  @override
  String get mapRouteNeedsLocation =>
      'Activa la teua ubicació per a veure la ruta';

  @override
  String get mapRouteUnavailable => 'No s\'ha pogut calcular la ruta';

  @override
  String mapSpotsAvailable(int available, int total) {
    return '$available de $total disponibles';
  }

  @override
  String get notifOverstayBody =>
      'Recull el teu vehicle i finalitza l\'ús com abans millor.';

  @override
  String get notifOverstayTitle => 'Has superat el temps màxim d\'ús';

  @override
  String get notifReservationExpiredBody =>
      'La plaça ha quedat lliure per a altres usuaris.';

  @override
  String get notifReservationExpiredTitle => 'La teua reserva ha vençut';

  @override
  String notifReservationWarningBody(int minutes) {
    return 'La teua reserva venç en $minutes min. Obri la porta per a no perdre la plaça.';
  }

  @override
  String get notifReservationWarningTitle =>
      'La teua reserva està a punt de véncer';

  @override
  String notifUseWarningBody(int minutes) {
    return 'Queden $minutes min d\'ús. Recull el teu vehicle i finalitza l\'ús.';
  }

  @override
  String get notifUseWarningTitle => 'S\'acaba el teu temps d\'ús';

  @override
  String get parkingCardActiveReservation => 'Reserva activa';

  @override
  String parkingCardAddedToFavorites(String name) {
    return '$name afegit als preferits';
  }

  @override
  String get parkingCardAddFavorite => 'Afegir als preferits';

  @override
  String get parkingCardAlreadyReserved => 'Ja tens una reserva activa';

  @override
  String get parkingCardNoSpots => 'Sense places';

  @override
  String get parkingCardNoSpotsAvailable =>
      'No hi ha places disponibles en aquest aparcament';

  @override
  String parkingCardRemovedFromFavorites(String name) {
    return '$name eliminat dels preferits';
  }

  @override
  String get parkingCardRemoveFavorite => 'Llevar dels preferits';

  @override
  String parkingCardReservationCreated(String name) {
    return 'Reserva creada correctament en $name';
  }

  @override
  String get parkingCardReservationError => 'Error en crear la reserva';

  @override
  String get parkingCardReserve => 'Reservar';

  @override
  String get parkingsListActiveReservation => 'Reserva activa';

  @override
  String get parkingsListApplyFilters => 'Aplicar filtres';

  @override
  String get parkingsListClearAll => 'Netejar-ho tot';

  @override
  String get parkingsListClearFilters => 'Netejar filtres';

  @override
  String get parkingsListEmptySubtitle =>
      'Prova d\'ajustar els filtres de cerca';

  @override
  String get parkingsListEmptyTitle => 'No s\'han trobat aparcaments';

  @override
  String get parkingsListFilters => 'Filtres';

  @override
  String parkingsListFiltersWithCount(int count) {
    return 'Filtres ($count)';
  }

  @override
  String get parkingsListOnlyAvailable => 'Només disponibles';

  @override
  String get parkingsListOnlyAvailableSubtitle =>
      'Mostrar només aparcaments amb places lliures';

  @override
  String get parkingsListOnlyFavorites => 'Només preferits';

  @override
  String get parkingsListOnlyFavoritesSubtitle =>
      'Mostrar només aparcaments marcats com a preferits';

  @override
  String parkingsListResultsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count aparcaments trobats',
      one: '$count aparcament trobat',
    );
    return '$_temp0';
  }

  @override
  String get parkingsListSearchHint => 'Cercar aparcaments...';

  @override
  String get parkingsListSortAvailability => 'Disponibilitat (més a menys)';

  @override
  String get parkingsListSortBy => 'Ordenar per';

  @override
  String get parkingsListSortDistance => 'Distància (més pròxim)';

  @override
  String get parkingsListSortName => 'Nom (A-Z)';

  @override
  String get parkingsListSortNone => 'Sense ordenar';

  @override
  String get profileAccountSettings => 'Configuració del compte';

  @override
  String get profileActivitySummary => 'Resum d\'activitat';

  @override
  String get profileAverageTime => 'Temps mitjà';

  @override
  String get profileByTimeout => 'Per temps esgotat';

  @override
  String get profileCancel => 'Cancel·lar';

  @override
  String profileCancellationRate(String rate) {
    return '$rate% del total';
  }

  @override
  String get profileCancelled => 'Cancel·lades';

  @override
  String get profileChangePassword => 'Canviar contrasenya';

  @override
  String get profileChangePasswordSubtitle =>
      'Actualitza la teua contrasenya d\'accés';

  @override
  String get profileCompleted => 'Completades';

  @override
  String get profileDefaultUser => 'Usuari';

  @override
  String get profileDeleteAccount => 'Eliminar compte';

  @override
  String get profileDeleteAccountSubtitle =>
      'Eliminar permanentment el teu compte';

  @override
  String get profileDetailedStats => 'Estadístiques detallades';

  @override
  String get profileExpired => 'Expirades';

  @override
  String get profileFavorites => 'Preferits';

  @override
  String get profileLogout => 'Tancar sessió';

  @override
  String get profileLogoutConfirmContent =>
      'Segur que vols tancar la teua sessió?';

  @override
  String get profileLogoutConfirmTitle => 'Tancar sessió?';

  @override
  String get profileLogoutError => 'Error en tancar la sessió';

  @override
  String get profileLogoutSubtitle => 'Eixir del teu compte';

  @override
  String get profileMarkedParkings => 'Aparcaments marcats';

  @override
  String profileMemberSince(String date) {
    return 'Membre des de $date';
  }

  @override
  String get profilePerReservation => 'Per reserva';

  @override
  String profileSuccessRate(String rate) {
    return '$rate% èxit';
  }

  @override
  String get profileTotalReservations => 'Reserves totals';

  @override
  String get profileTotalTime => 'Temps total';

  @override
  String get sendPasswordAdditionalTitle => 'Instruccions addicionals:';

  @override
  String get sendPasswordBackToLoginButton => 'Tornar a l\'inici de sessió';

  @override
  String get sendPasswordCancelButton => 'Cancel·lar';

  @override
  String get sendPasswordConfirmationMessage =>
      'Hem enviat un codi per a restablir la contrasenya a:';

  @override
  String get sendPasswordEmailHint => 'exemple@correu.com';

  @override
  String get sendPasswordEmailInvalid =>
      'Introdueix un correu electrònic vàlid';

  @override
  String get sendPasswordEmailLabel => 'Correu electrònic';

  @override
  String get sendPasswordEmailRequired => 'Introdueix el teu correu electrònic';

  @override
  String get sendPasswordError => 'S\'ha produït un error en enviar el correu';

  @override
  String get sendPasswordInstructions =>
      'Introdueix el teu correu i t\'enviarem un codi per a restablir la contrasenya.';

  @override
  String get sendPasswordSendAgainButton => 'Tornar a enviar';

  @override
  String get sendPasswordSubmitButton => 'Rebre correu';

  @override
  String get sendPasswordSuccessAlert => 'Correu enviat correctament';

  @override
  String get sendPasswordTip1 => '• Revisa la teua safata d\'entrada';

  @override
  String get sendPasswordTip2 =>
      '• Si no trobes el correu, revisa la carpeta de correu brossa';

  @override
  String get sendPasswordTip3 =>
      '• El codi caduca en 1 hora i només es pot utilitzar una vegada';

  @override
  String get sendPasswordTip4 =>
      '• Si no reps el correu, pots tornar a enviar-lo';

  @override
  String get sendPasswordHaveCodeButton => 'Ja tinc un codi';

  @override
  String get sendPasswordRequestCodeButton => 'Demanar un codi';

  @override
  String get sendPasswordCodeLabel => 'Codi rebut';

  @override
  String get sendPasswordCodeHint => 'Enganxa el codi del correu';

  @override
  String get sendPasswordCodeRequired => 'Introdueix el codi del correu';

  @override
  String get sendPasswordCodeInvalid =>
      'El codi no és vàlid o ha caducat. Demana\'n un de nou.';

  @override
  String get sendPasswordResetSuccess =>
      'Contrasenya canviada. Ja pots iniciar sessió.';

  @override
  String get sendPasswordTitle => 'Recuperar contrasenya';

  @override
  String get settingsAboutSection => 'Quant a';

  @override
  String get settingsAccountSection => 'Compte';

  @override
  String get settingsAppSection => 'Configuració de l\'aplicació';

  @override
  String get settingsBiometric => 'Accés biomètric';

  @override
  String get settingsBiometricDisabled => 'Accés biomètric desactivat';

  @override
  String get settingsBiometricSubtitle =>
      'Desbloquejar l\'app amb empremta o Face ID';

  @override
  String get settingsCallSupport => 'Trucar a suport';

  @override
  String settingsCallSupportError(String phone) {
    return 'No es pot obrir el marcador automàticament.\nPer favor, truca manualment al $phone';
  }

  @override
  String get settingsCallSupportSubtitle =>
      'Contactar amb el nostre equip de suport';

  @override
  String get settingsChangePassword => 'Canviar contrasenya';

  @override
  String get settingsChangePasswordSubtitle =>
      'Actualitzar la teua contrasenya d\'accés';

  @override
  String get settingsDeleteAccount => 'Eliminar compte';

  @override
  String get settingsDeleteAccountSubtitle =>
      'Eliminar permanentment el teu compte';

  @override
  String get settingsFaq => 'Preguntes freqüents';

  @override
  String settingsFaqAnswer1(int minutes) {
    return 'Ves a la secció d\'Aparcaments, selecciona un aparcament disponible i prem \"Reservar\". Tindràs $minutes minuts per a arribar.';
  }

  @override
  String settingsFaqAnswer2(int minutes) {
    return 'Sí, pots cancel·lar la teua reserva des de la pantalla de reserva activa abans de $minutes minuts des del moment en què es va efectuar la reserva.';
  }

  @override
  String settingsFaqAnswer3(String maxUse) {
    return 'Pots usar una plaça durant un màxim de $maxUse. Després d\'este temps, la plaça s\'alliberarà automàticament.';
  }

  @override
  String settingsFaqAnswer4(int minutes) {
    return 'Si no obris la porta en $minutes minuts, la teua reserva es cancel·larà automàticament i la plaça quedarà disponible.';
  }

  @override
  String get settingsFaqAnswer5 =>
      'No, només pots tindre una reserva activa alhora. Has de finalitzar el teu ús actual abans de fer una nova reserva.';

  @override
  String get settingsFaqQuestion1 => 'Com reserve una plaça?';

  @override
  String get settingsFaqQuestion2 => 'Puc cancel·lar la meua reserva?';

  @override
  String get settingsFaqQuestion3 => 'Quant de temps puc usar una plaça?';

  @override
  String get settingsFaqQuestion4 => 'Què passa si no arribe a temps?';

  @override
  String get settingsFaqQuestion5 => 'Puc tindre múltiples reserves?';

  @override
  String get settingsFaqSubtitle => 'Troba respostes a dubtes comuns';

  @override
  String get settingsHelpSection => 'Ajuda i suport';

  @override
  String get settingsLanguage => 'Idioma';

  @override
  String get settingsNotifications => 'Notificacions';

  @override
  String get settingsNotificationsSubtitle =>
      'Preferència desada; els avisos push arribaran pròximament';

  @override
  String get settingsPrivacy => 'Política de privacitat';

  @override
  String get settingsPrivacySubtitle =>
      'Informació sobre el tractament de les teues dades';

  @override
  String get settingsTerms => 'Termes de servei';

  @override
  String get settingsTermsSubtitle => 'Llig els nostres termes i condicions';

  @override
  String get settingsTutorial => 'Tutorial';

  @override
  String get settingsTutorialSubtitle => 'Aprén a usar l\'aplicació';

  @override
  String get settingsVersion => 'Versió';

  @override
  String get splashDescription =>
      'Sistema de reserva de places\nintel·ligents per a bicicletes';

  @override
  String get splashInitializing => 'Inicialitzant...';

  @override
  String updateAvailableMessage(String version) {
    return 'Ja està disponible la versió $version. Et recomanem actualitzar.';
  }

  @override
  String get updateAvailableTitle => 'Hi ha una versió nova';

  @override
  String get updateButton => 'Actualitzar';

  @override
  String get updateLater => 'Ara no';

  @override
  String updateRequiredMessage(String version) {
    return 'Hi ha una versió més recent de l\'aplicació ($version). Has d\'actualitzar per a continuar usant-la.';
  }

  @override
  String get updateRequiredTitle => 'Actualització necessària';

  @override
  String get updateStoreError => 'No s\'ha pogut obrir la botiga.';

  @override
  String get settingsTheme => 'Tema';

  @override
  String get settingsThemeSystem => 'Automàtic (sistema)';

  @override
  String get settingsThemeLight => 'Clar';

  @override
  String get settingsThemeDark => 'Fosc';

  @override
  String get settingsLanguageSystem => 'Automàtic (sistema)';

  @override
  String get settingsLanguageSpanish => 'Castellà';

  @override
  String get settingsLanguageValencian => 'Valencià';

  @override
  String get settingsCity => 'Ciutat';

  @override
  String get settingsPlatform => 'Sistema';

  @override
  String get settingsLinkError => 'No s\'ha pogut obrir l\'enllaç';

  @override
  String get settingsThemeSubtitle => 'Tria l\'aspecte de l\'aplicació';

  @override
  String get activeFinishDoorOpen =>
      'Tanca la porta per a poder finalitzar l\'ús';

  @override
  String get errorAccountNotActive =>
      'El teu compte no està actiu en el servei. Contacta amb atenció a l\'usuari.';

  @override
  String get errorAccountSuspended =>
      'El teu compte està suspés temporalment. No pots reservar fins que acabe la sanció.';

  @override
  String get errorNetwork =>
      'No hi ha connexió amb el servidor. Comprova la teua connexió i torna-ho a intentar.';

  @override
  String get errorParkingNotOperational =>
      'Este aparcament no està operatiu en este moment';

  @override
  String get errorTooManyAttempts =>
      'Massa intents. Espera uns minuts i torna-ho a intentar.';

  @override
  String get errorWeakPassword =>
      'La contrasenya ha de tindre almenys 8 caràcters, una majúscula, un número i un caràcter especial';

  @override
  String get changePasswordInvalidCredentials =>
      'El correu o la contrasenya actual no són correctes';

  @override
  String get deleteUserInvalidCredentials =>
      'El correu o la contrasenya no són correctes';

  @override
  String get deleteUserActiveReservation =>
      'Finalitza o cancel·la la teua reserva abans d\'eliminar el compte';

  @override
  String get loginNoticeReservationExpiredTitle => 'Reserva caducada';

  @override
  String loginNoticeReservationExpiredUntil(String date) {
    return 'La teua reserva ha caducat perquè no es va obrir la porta a temps. El teu compte queda inactiu fins al $date.';
  }

  @override
  String get loginNoticeReservationExpired =>
      'La teua reserva ha caducat perquè no es va obrir la porta a temps. El teu compte ha quedat inactiu.';

  @override
  String get loginNoticeReservationExpiredPlain =>
      'La teua reserva ha caducat perquè no es va obrir la porta a temps.';

  @override
  String get loginNoticeAccept => 'Entés';

  @override
  String get parkingsLoadErrorTitle =>
      'No s\'han pogut carregar els aparcaments';

  @override
  String get parkingsLoadErrorSubtitle =>
      'Comprova la connexió i torna-ho a intentar.';

  @override
  String get parkingsLoadErrorRetry => 'Reintentar';

  @override
  String get activeReservationOverTitle => 'Reserva vençuda';

  @override
  String get activeReservationOverChecking => 'Comprovant amb el servidor…';

  @override
  String get activeReservationOverOffline =>
      'Sense connexió. Es tornarà a comprovar quan hi haja cobertura.';

  @override
  String get activeFinishConfirmTitle => 'Vols finalitzar l\'ús?';

  @override
  String get activeFinishConfirmBody =>
      'S\'obrirà la porta perquè retires el teu vehicle.';

  @override
  String get activeFinishKeepUsing => 'Continuar usant';

  @override
  String get activeFinishVehicleRemoved => 'He retirat el meu vehicle';

  @override
  String get createUserSuccess => 'Compte creat correctament';

  @override
  String get changePasswordSuccess => 'Contrasenya canviada correctament';

  @override
  String get deleteUserSuccess => 'Compte eliminat correctament';

  @override
  String get errorEmailTaken => 'Ja existeix un compte amb eixe correu';

  @override
  String get errorInvalidEmail => 'El correu no és vàlid';

  @override
  String get errorPasswordMismatch => 'Les contrasenyes no coincideixen';

  @override
  String get errorSamePassword =>
      'La contrasenya nova ha de ser diferent de l\'actual';

  @override
  String get errorRegistrationClosed =>
      'L\'alta en este servici no es fa des de l\'app';

  @override
  String get errorValidation => 'Revisa les dades introduïdes';

  @override
  String get errorGeneric => 'S\'ha produït un error. Torna-ho a intentar.';
}
