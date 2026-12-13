import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tabletap/staff/staff_menu.dart';
import 'package:tabletap/staff/staff_tables.dart';
import 'package:tabletap/widgets.dart';

void main() {
  // US-11, scenarij »Miza ima še odprte kroge«.
  test('sporočilo o odprtih naročilih uporabi pravo obliko števila', () {
    expect(openOrdersMessage(7, 1), 'Miza 7 ima še 1 odprto naročilo');
    expect(openOrdersMessage(7, 2), 'Miza 7 ima še 2 odprti naročili');
    expect(openOrdersMessage(7, 3), 'Miza 7 ima še 3 odprta naročila');
    expect(openOrdersMessage(7, 4), 'Miza 7 ima še 4 odprta naročila');
    expect(openOrdersMessage(7, 5), 'Miza 7 ima še 5 odprtih naročil');
    expect(openOrdersMessage(7, 11), 'Miza 7 ima še 11 odprtih naročil');
  });

  // US-09, scenarija »Prazno ime« in »Predolgo ime«.
  testWidgets('obrazec jedi zahteva ime in ga omeji na 60 znakov', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: DishForm()));

    await tester.enterText(find.widgetWithText(TextFormField, 'Ime'), '   ');
    await tester.tap(find.widgetWithText(FilledButton, 'Shrani'));
    await tester.pump();
    expect(find.text('Vnesi ime jedi'), findsOneWidget);

    final name = tester.widget<TextField>(
      find.descendant(
        of: find.widgetWithText(TextFormField, 'Ime'),
        matching: find.byType(TextField),
      ),
    );
    expect(name.maxLength, 60);
    // Nova jed nima gumba za brisanje.
    expect(find.text('Izbriši'), findsNothing);
  });

  // US-07, scenarij »Ni povezave«: pasica in samodejna ponovna povezava.
  testWidgets('sprotni seznam ob napaki pokaže pasico in se znova poveže', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Live<String>(
            stream: () => ++attempts == 1
                ? Stream.error('offline')
                : Stream.value('seznam'),
            builder: (context, data) => Text(data),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Ni povezave'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('seznam'), findsOneWidget);
    expect(find.text('Ni povezave'), findsNothing);
  });
}
