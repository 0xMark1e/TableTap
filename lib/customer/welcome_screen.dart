import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../repository.dart';
import '../widgets.dart';

/// Pozdravni zaslon naprave mize: število gostov in začetek obiska (US-04).
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    required this.tableNumber,
    required this.onStarted,
    required this.onTableClosed,
  });

  final int tableNumber;
  final ValueChanged<TableSession> onStarted;

  /// Osebje je izbralo »Zapri mizo«.
  final VoidCallback onTableClosed;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  int _guests = 2;
  bool _busy = false;

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      final session = await repo.startSession(widget.tableNumber, _guests);
      if (mounted) widget.onStarted(session);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      say(context, errorMessage(e));
    }
  }

  Future<void> _staff() async {
    final action = await showStaffDialog(context);
    if (action == StaffAction.signOut) await repo.signOut();
    if (action == StaffAction.closeTable) widget.onTableClosed();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        actions: [TextButton(onPressed: _staff, child: const Text('Osebje'))],
      ),
      body: SafeArea(
        child: Center(
          // Na nizkem zaslonu (telefon v ležeči legi) se vsebina pomika.
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: _content(theme),
          ),
        ),
      ),
    );
  }

  Widget _content(ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Miza ${widget.tableNumber}', style: theme.textTheme.displayLarge),
        const SizedBox(height: 8),
        Text('Dobrodošli', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 32),
        Text('Število gostov', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton.filledTonal(
              tooltip: 'Manj gostov',
              icon: const Icon(Icons.remove),
              onPressed: _guests > 1 ? () => setState(() => _guests--) : null,
            ),
            SizedBox(
              width: 72,
              child: Text(
                '$_guests',
                textAlign: TextAlign.center,
                style: theme.textTheme.displaySmall,
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Več gostov',
              icon: const Icon(Icons.add),
              onPressed: _guests < 12 ? () => setState(() => _guests++) : null,
            ),
          ],
        ),
        const SizedBox(height: 32),
        FilledButton(
          onPressed: _busy ? null : _start,
          child: const Text('Začni naročanje'),
        ),
      ],
    );
  }
}

enum StaffAction { closeTable, signOut }

/// Odpre [StaffDialog]; vrne izbrano dejanje ali null, če ga osebje prekliče.
Future<StaffAction?> showStaffDialog(BuildContext context) =>
    showDialog<StaffAction>(
      context: context,
      builder: (_) => const StaffDialog(),
    );

/// Dejanji osebja na napravi mize: »Zapri mizo« in »Odjava« (US-06).
/// Obe zahtevata geslo računa mize, da gost tablice ne more odjaviti
/// ali z novim obiskom obiti premora.
class StaffDialog extends StatefulWidget {
  const StaffDialog({super.key});

  @override
  State<StaffDialog> createState() => _StaffDialogState();
}

class _StaffDialogState extends State<StaffDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _confirm(StaffAction action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await repo.confirmPassword(_password.text);
    if (!mounted) return;
    if (error == null) return Navigator.of(context).pop(action);
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Osebje'),
      // Na nizkem zaslonu s tipkovnico se vsebina pomika.
      scrollable: true,
      content: TextField(
        controller: _password,
        obscureText: true,
        autofocus: true,
        decoration: InputDecoration(
          labelText: 'Geslo računa mize',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Prekliči'),
        ),
        FilledButton.tonal(
          onPressed: _busy ? null : () => _confirm(StaffAction.closeTable),
          child: const Text('Zapri mizo'),
        ),
        FilledButton(
          onPressed: _busy ? null : () => _confirm(StaffAction.signOut),
          child: const Text('Odjava'),
        ),
      ],
    );
  }
}
