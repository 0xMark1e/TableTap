import 'package:material_ui/material_ui.dart';

import '../repository.dart';

/// Vmesnik zaposlenega.
class StaffHome extends StatelessWidget {
  const StaffHome({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Naročila'),
        actions: [
          IconButton(
            tooltip: 'Odjava',
            icon: const Icon(Icons.logout),
            onPressed: repo.signOut,
          ),
        ],
      ),
      body: const Center(child: Text('Ni naročil')),
    );
  }
}
