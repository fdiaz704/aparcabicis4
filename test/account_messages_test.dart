// test/account_messages_test.dart
//
// Los errores de las pantallas de cuenta salen de los ARB a partir del código
// (antes eran literales en castellano dentro de AuthProvider).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aparcabicis4/l10n/app_localizations.dart';
import 'package:aparcabicis4/repositories/repository_exception.dart';
import 'package:aparcabicis4/utils/api_error_messages.dart';

Future<String> _message(
  WidgetTester tester,
  Locale locale,
  String? code,
) async {
  late String message;
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) {
          message = accountErrorMessage(context, code);
          return const SizedBox();
        },
      ),
    ),
  );
  return message;
}

void main() {
  const codes = [
    RepositoryErrorCodes.emailTaken,
    RepositoryErrorCodes.invalidEmail,
    RepositoryErrorCodes.passwordMismatch,
    RepositoryErrorCodes.samePassword,
    RepositoryErrorCodes.registrationClosed,
    RepositoryErrorCodes.validationError,
    RepositoryErrorCodes.networkError,
    RepositoryErrorCodes.tooManyAttempts,
  ];

  testWidgets('cada código tiene su texto, distinto del genérico',
      (tester) async {
    const es = Locale('es');
    final generic = await _message(tester, es, 'CODIGO_QUE_NO_EXISTE');
    final seen = <String>{};

    for (final code in codes) {
      final message = await _message(tester, es, code);
      expect(message, isNot(generic), reason: code);
      expect(message, isNot(contains(code)), reason: 'no se enseña el código');
      expect(seen.add(message), isTrue, reason: '$code repite texto');
    }
  });

  testWidgets('sin código o con uno desconocido hay un texto genérico',
      (tester) async {
    const es = Locale('es');

    expect(await _message(tester, es, null), isNotEmpty);
    expect(
      await _message(tester, es, null),
      await _message(tester, es, 'CODIGO_QUE_NO_EXISTE'),
    );
  });

  testWidgets('en valenciano los textos no son los castellanos',
      (tester) async {
    for (final code in codes) {
      final es = await _message(tester, const Locale('es'), code);
      final ca = await _message(tester, const Locale('ca'), code);
      expect(ca, isNot(es), reason: code);
    }
  });
}
