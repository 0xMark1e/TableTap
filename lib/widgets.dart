import 'package:material_ui/material_ui.dart';

/// Sporočilo o napaki z gumbom »Poskusi znova«.
class RetryView extends StatelessWidget {
  const RetryView({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Ni povezave', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          FilledButton(onPressed: onRetry, child: const Text('Poskusi znova')),
        ],
      ),
    );
  }
}
