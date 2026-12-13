import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tabletap/customer/cart.dart';
import 'package:tabletap/customer/welcome_screen.dart';
import 'package:tabletap/models.dart';
import 'package:tabletap/repository.dart';

MenuItem _dish(int id, String name) => MenuItem.fromJson({
  'id': id,
  'name': name,
  'description': '',
  'category': 'sushi',
  'available': true,
});

Cart _cartFor(int guests) => Cart(
  TableSession.fromJson({
    'id': 's',
    'table_number': 7,
    'guests': guests,
    'started_at': '2026-12-13T18:02:00Z',
  }).maxPieces,
);

void main() {
  // US-12, scenarij »Preveč kosov«: obisk z 2 gostoma, 11. kos se ne doda.
  test('košarica zavrne kos nad omejitvijo kroga', () {
    final cart = _cartFor(2);
    final sushi = _dish(1, 'Sushi losos');
    final juha = _dish(2, 'Miso juha');

    for (var i = 0; i < 9; i++) {
      expect(cart.add(sushi), isTrue);
    }
    expect(cart.add(juha), isTrue);
    expect(cart.add(juha), isFalse);
    expect(cart.pieces, 10);
    expect(cart.toJson(), [
      {'menu_item_id': 1, 'quantity': 9},
      {'menu_item_id': 2, 'quantity': 1},
    ]);

    cart.remove(2);
    expect(cart.quantity(2), 0);
    expect(cart.lines.single, (id: 1, name: 'Sushi losos', quantity: 9));

    cart.clear();
    expect(cart.isEmpty, isTrue);
  });

  test('ena jed je omejena na 20 kosov', () {
    final cart = _cartFor(12);
    final sushi = _dish(1, 'Sushi losos');

    for (var i = 0; i < 20; i++) {
      expect(cart.add(sushi), isTrue);
    }
    expect(cart.add(sushi), isFalse);
    expect(cart.add(_dish(2, 'Miso juha')), isTrue);
  });

  // US-02, US-12 in US-13: sporočila ob zavrnjeni oddaji kroga.
  test('napaka pri oddaji se prevede v sporočilo', () {
    PostgrestException error(String message, [String? details]) =>
        PostgrestException(message: message, details: details);

    expect(
      orderErrorMessage(error('ROUND_LIMIT', '10')),
      'V enem krogu lahko naročite največ 10 kosov',
    );
    expect(
      orderErrorMessage(error('COOLDOWN', '420')),
      'Naslednji krog lahko oddate čez 7 min',
    );
    expect(
      orderErrorMessage(error('COOLDOWN', '241')),
      'Naslednji krog lahko oddate čez 5 min',
    );
    expect(
      orderErrorMessage(error('ITEM_UNAVAILABLE', 'Sushi losos')),
      'Jed Sushi losos ni več na voljo',
    );
    expect(orderErrorMessage(error('BAD_QUANTITY')), 'Neveljavna količina');
    expect(orderErrorMessage(error('SESSION_CLOSED')), 'Obisk je zaključen');
    expect(
      orderErrorMessage(const SocketException('offline')),
      'Ni povezave. Naročilo ni bilo oddano.',
    );
  });

  // US-04, scenarij »Število gostov izven dovoljenega obsega«.
  testWidgets('število gostov ostane med 1 in 12', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: WelcomeScreen(tableNumber: 7, onStarted: (_) {})),
    );
    final minus = find.widgetWithIcon(IconButton, Icons.remove);
    final plus = find.widgetWithIcon(IconButton, Icons.add);

    await tester.tap(minus);
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
    expect(tester.widget<IconButton>(minus).onPressed, isNull);

    for (var i = 0; i < 11; i++) {
      await tester.tap(plus);
      await tester.pump();
    }
    expect(find.text('12'), findsOneWidget);
    expect(tester.widget<IconButton>(plus).onPressed, isNull);
  });
}
