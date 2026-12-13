import 'package:material_ui/material_ui.dart';

import '../repository.dart';

/// Pozdravni zaslon naprave mize.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.tableNumber});

  final int tableNumber;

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
                'Miza $tableNumber',
                style: theme.textTheme.displayLarge,
              ),
            ),
            const SizedBox(height: 8),
            Text('Dobrodošli', style: theme.textTheme.headlineSmall),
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
