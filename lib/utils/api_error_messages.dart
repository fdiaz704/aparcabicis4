// lib/utils/api_error_messages.dart

import 'package:flutter/widgets.dart';

import 'package:aparcabicis4/l10n/l10n.dart';

import '../repositories/repository_exception.dart';

/// Mensaje de UI para los códigos de error del contrato que significan lo
/// mismo en cualquier pantalla, o null si el código es propio de la operación
/// y le toca a la pantalla decidir el texto.
///
/// La app enruta por el código, nunca por el `message` del servidor: ese texto
/// no está traducido y puede cambiar.
/// Texto para un fallo de las pantallas de cuenta (alta, cambio y borrado,
/// recuperación). Siempre devuelve algo: lo que no tiene texto propio sale
/// como error genérico, nunca con el mensaje sin traducir del servidor.
String accountErrorMessage(BuildContext context, String? code) {
  final l10n = context.l10n;
  return apiErrorMessage(context, code) ??
      switch (code) {
        RepositoryErrorCodes.emailTaken => l10n.errorEmailTaken,
        RepositoryErrorCodes.invalidEmail => l10n.errorInvalidEmail,
        RepositoryErrorCodes.passwordMismatch => l10n.errorPasswordMismatch,
        RepositoryErrorCodes.samePassword => l10n.errorSamePassword,
        RepositoryErrorCodes.registrationClosed =>
          l10n.errorRegistrationClosed,
        RepositoryErrorCodes.validationError => l10n.errorValidation,
        _ => l10n.errorGeneric,
      };
}

String? apiErrorMessage(BuildContext context, String? code) {
  final l10n = context.l10n;
  return switch (code) {
    RepositoryErrorCodes.networkError => l10n.errorNetwork,
    RepositoryErrorCodes.tooManyAttempts => l10n.errorTooManyAttempts,
    RepositoryErrorCodes.accountSuspended => l10n.errorAccountSuspended,
    RepositoryErrorCodes.accountNotActive => l10n.errorAccountNotActive,
    RepositoryErrorCodes.parkingNotOperational =>
      l10n.errorParkingNotOperational,
    RepositoryErrorCodes.doorOpen => l10n.activeFinishDoorOpen,
    RepositoryErrorCodes.weakPassword => l10n.errorWeakPassword,
    _ => null,
  };
}
