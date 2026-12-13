import 'package:material_ui/material_ui.dart';

import '../repository.dart';
import 'welcome_screen.dart';

/// Naprava mize: dokler številka mize ni izbrana, pokaže izbiro, nato vmesnik za gosta.
class TableGate extends StatefulWidget {
  const TableGate({super.key});

  @override
  State<TableGate> createState() => _TableGateState();
}

class _TableGateState extends State<TableGate> {
  late Future<int?> _tableNumber = repo.tableNumber();

  Future<void> _confirm(int number) async {
    await repo.setTableNumber(number);
    setState(() => _tableNumber = Future.value(number));
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<int?>(
      future: _tableNumber,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final number = snapshot.data;
        return number == null
            ? TableSetupScreen(onConfirmed: _confirm)
            : WelcomeScreen(tableNumber: number);
      },
    );
  }
}

/// Zaposleni tablici določi številko mize (US-06).
class TableSetupScreen extends StatefulWidget {
  const TableSetupScreen({super.key, required this.onConfirmed});

  final ValueChanged<int> onConfirmed;

  @override
  State<TableSetupScreen> createState() => _TableSetupScreenState();
}

class _TableSetupScreenState extends State<TableSetupScreen> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Izbira mize'),
        actions: [
          TextButton(onPressed: repo.signOut, child: const Text('Odjava')),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var number = 1; number <= 50; number++)
                      ChoiceChip(
                        label: SizedBox(
                          width: 32,
                          child: Text('$number', textAlign: TextAlign.center),
                        ),
                        selected: _selected == number,
                        onSelected: (_) => setState(() => _selected = number),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(
                onPressed: _selected == null
                    ? null
                    : () => widget.onConfirmed(_selected!),
                child: const Text('Potrdi'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
