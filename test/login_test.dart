import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tabletap/customer/table_gate.dart';
import 'package:tabletap/login_screen.dart';
import 'package:tabletap/repository.dart';

void main() {
  // US-05, scenarij »Prazna polja«.
  testWidgets('prijava s praznima poljema izpiše obe napaki', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.tap(find.widgetWithText(FilledButton, 'Prijava'));
    await tester.pump();

    expect(find.text('Vnesi e-pošto'), findsOneWidget);
    expect(find.text('Vnesi geslo'), findsOneWidget);
  });

  // US-05, scenarija »Napačno geslo« in »Ni povezave«.
  test('napaka pri prijavi se prevede v sporočilo', () {
    expect(
      authErrorMessage(
        const AuthApiException('Invalid login', code: 'invalid_credentials'),
      ),
      'Napačna e-pošta ali geslo',
    );
    expect(authErrorMessage(AuthRetryableFetchException()), 'Ni povezave');
    expect(authErrorMessage(const SocketException('offline')), 'Ni povezave');
    expect(
      authErrorMessage(
        const AuthApiException('Rate limit', code: 'over_request_rate_limit'),
      ),
      'Prijava ni uspela: Rate limit',
    );
  });

  // US-06, scenarij »Nastavitev mize«: potrditev je mogoča šele po izbiri številke.
  testWidgets('izbira mize potrdi izbrano številko', (tester) async {
    int? confirmed;
    await tester.pumpWidget(
      MaterialApp(home: TableSetupScreen(onConfirmed: (n) => confirmed = n)),
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Potrdi'));
    expect(confirmed, isNull);

    await tester.tap(find.text('7'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Potrdi'));
    expect(confirmed, 7);
  });

  // US-06: po potrditvi si naprava zapomni mizo in preveri, ali ima odprt obisk.
  // Strežnika v testu ni, zato mora ponuditi ponovni poskus.
  testWidgets('potrjena miza se shrani, brez strežnika sledi »Poskusi znova«', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    await tester.pumpWidget(const MaterialApp(home: TableGate()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('7'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Potrdi'));
    await tester.pumpAndSettle();

    expect(find.text('Poskusi znova'), findsOneWidget);
    expect(await repo.tableNumber(), 7);
  });
}
