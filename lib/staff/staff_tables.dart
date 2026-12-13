import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../repository.dart';
import '../widgets.dart';

/// Mize z odprtim obiskom in zaključek obiska (US-11).
class StaffTables extends StatelessWidget {
  const StaffTables({super.key});

  /// Obisk zaključi samo, če nima več krogov v pripravi, in šele po potrditvi.
  /// Isto pravilo ob zaključku še enkrat preveri strežnik.
  Future<void> _close(BuildContext context, TableSession session) =>
      attempt(context, () async {
        final active = await repo.activeOrderCount(session.id);
        if (!context.mounted) return;
        if (active > 0) {
          return say(context, openOrdersMessage(session.tableNumber, active));
        }
        final confirmed = await confirm(
          context,
          'Zaključim mizo ${session.tableNumber}?',
          'Zaključi',
        );
        if (!confirmed) return;
        final error = await repo.closeSession(session.id);
        if (error != null && context.mounted) say(context, error);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mize'),
        actions: const [LogoutButton()],
      ),
      body: Live<List<TableSession>>(
        stream: repo.openSessions,
        builder: (context, sessions) {
          if (sessions.isEmpty) {
            return const Center(child: Text('Ni odprtih miz'));
          }
          return ListView(
            children: [
              for (final session in sessions)
                ListTile(
                  title: Text('Miza ${session.tableNumber}'),
                  subtitle: Text(
                    'Gostov: ${session.guests} · začetek ob ${session.started}',
                  ),
                  trailing: FilledButton.tonal(
                    onPressed: () => _close(context, session),
                    child: const Text('Zaključi'),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// »Miza 7 ima še 2 odprti naročili« s pravilno slovensko obliko števila.
String openOrdersMessage(int table, int count) {
  final form = switch (count % 100) {
    1 => 'odprto naročilo',
    2 => 'odprti naročili',
    3 || 4 => 'odprta naročila',
    _ => 'odprtih naročil',
  };
  return 'Miza $table ima še $count $form';
}
