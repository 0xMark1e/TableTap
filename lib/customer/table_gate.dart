import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../repository.dart';
import '../widgets.dart';
import 'menu_screen.dart';
import 'welcome_screen.dart';

/// Naprava mize: izbira mize, dokler številka ni določena; nato pozdravni zaslon
/// ali meni, če ima miza že odprt obisk (US-04, »Obisk je že odprt«).
class TableGate extends StatefulWidget {
  const TableGate({super.key});

  @override
  State<TableGate> createState() => _TableGateState();
}

class _TableGateState extends State<TableGate> {
  late Future<(int?, TableSession?)> _state = _load()..ignore();

  // Vmesnik za gosta je narejen za ležeč zaslon (NFR-08).
  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([]);
    super.dispose();
  }

  Future<(int?, TableSession?)> _load() async {
    final table = await repo.tableNumber();
    return (table, table == null ? null : await repo.openSession(table));
  }

  // Telo v zavitih oklepajih: setState ne sme dobiti funkcije, ki vrne Future.
  // ignore(): napako pokaže FutureBuilder, zato ne sme veljati za neobravnavano.
  void _reload() => setState(() {
    _state = _load()..ignore();
  });

  void _show(int table, TableSession? session) => setState(() {
    _state = Future.value((table, session));
  });

  /// »Zapri mizo«: naprava pozabi številko mize in spet pokaže izbiro mize.
  Future<void> _closeTable() async {
    await repo.clearTableNumber();
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _state,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Scaffold(body: RetryView(onRetry: _reload));
        }
        final (table, session) = snapshot.data!;
        if (table == null) {
          return TableSetupScreen(
            onConfirmed: (number) async {
              await repo.setTableNumber(number);
              _reload();
            },
          );
        }
        if (session == null) {
          return WelcomeScreen(
            tableNumber: table,
            onStarted: (session) => _show(table, session),
            onTableClosed: _closeTable,
          );
        }
        return MenuScreen(
          // Nov obisk dobi novo košarico.
          key: ValueKey(session.id),
          session: session,
          onTableClosed: _closeTable,
          onEnded: () {
            _show(table, null);
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text(sessionClosedMessage)));
          },
        );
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
