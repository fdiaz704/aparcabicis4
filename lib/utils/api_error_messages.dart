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
