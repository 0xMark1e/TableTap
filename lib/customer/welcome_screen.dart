import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../repository.dart';

/// Pozdravni zaslon naprave mize: število gostov in začetek obiska (US-04).
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    required this.tableNumber,
    required this.onStarted,
  });

  final int tableNumber;
  final ValueChanged<TableSession> onStarted;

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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(startErrorMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Dolg pritisk odpre izhod iz načina gosta (US-06).
            GestureDetector(
              onLongPress: () => showDialog<void>(
                context: context,
                builder: (_) => const ExitDialog(),
              ),
              child: Text(
                'Miza ${widget.tableNumber}',
                style: theme.textTheme.displayLarge,
              ),
            ),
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
                  onPressed: _guests > 1
                      ? () => setState(() => _guests--)
                      : null,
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
                  onPressed: _guests < 12
                      ? () => setState(() => _guests++)
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 32),
            FilledButton(
              onPressed: _busy ? null : _start,
              child: const Text('Začni naročanje'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Izhod iz načina gosta: zahteva geslo računa mize, nato napravo odjavi.
class ExitDialog extends StatefulWidget {
  const ExitDialog({super.key});

  @override
  State<ExitDialog> createState() => _ExitDialogState();
}

class _ExitDialogState extends State<ExitDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await repo.confirmPassword(_password.text);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop();
    await repo.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Izhod iz načina gosta'),
      content: TextField(
        controller: _password,
        obscureText: true,
        autofocus: true,
        onSubmitted: (_) => _confirm(),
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
        FilledButton(
          onPressed: _busy ? null : _confirm,
          child: const Text('Odjava'),
        ),
      ],
    );
  }
}
