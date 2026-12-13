import 'package:material_ui/material_ui.dart';

import 'staff_menu.dart';
import 'staff_orders.dart';
import 'staff_tables.dart';

/// Vmesnik zaposlenega: naročila, meni in mize s spodnjo navigacijo.
class StaffHome extends StatefulWidget {
  const StaffHome({super.key});

  @override
  State<StaffHome> createState() => _StaffHomeState();
}

class _StaffHomeState extends State<StaffHome> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // IndexedStack obdrži vse tri sezname povezane, tudi ko niso na zaslonu.
      body: IndexedStack(
        index: _index,
        children: const [StaffOrders(), StaffMenu(), StaffTables()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.receipt_long),
            label: 'Naročila',
          ),
          NavigationDestination(
            icon: Icon(Icons.restaurant_menu),
            label: 'Meni',
          ),
          NavigationDestination(
            icon: Icon(Icons.table_restaurant),
            label: 'Mize',
          ),
        ],
      ),
    );
  }
}
