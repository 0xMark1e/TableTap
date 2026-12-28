import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'repository.dart';

/// Kratko sporočilo na dnu zaslona.
void say(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(message)));

/// Izvede dejanje na strežniku in ob napaki izpiše sporočilo. Vrne true ob uspehu.
Future<bool> attempt(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } catch (e) {
    if (context.mounted) say(context, errorMessage(e));
    return false;
  }
}

/// Vprašanje z gumboma »Prekliči« in [action]. Vrne true, če uporabnik potrdi.
Future<bool> confirm(
  BuildContext context,
  String question,
  String action,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      content: Text(question),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Prekliči'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(action),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

const _categoryIcons = {
  'predjedi': Icons.tapas,
  'juhe': Icons.soup_kitchen,
  'sushi': Icons.set_meal,
  'glavne_jedi': Icons.dinner_dining,
  'priloge': Icons.rice_bowl,
  'sladice': Icons.icecream,
};

/// Fotografija jedi. Jed brez fotografije dobi ikono svoje kategorije (US-14);
/// ikona se pokaže tudi, če se fotografija ne naloži.
// ponytail: fotografija se dekodira v polni velikosti (do 800 px). Če bo meni na počasni
// tablici zatikal, dodaj cacheWidth.
class DishPhoto extends StatelessWidget {
  const DishPhoto({
    super.key,
    required this.category,
    this.imagePath,
    this.bytes,
    this.size = 56,
  });

  final String category;

  /// Ime fotografije v shrambi.
  final String? imagePath;

  /// Pravkar izbrana fotografija, ki še ni naložena; ima prednost pred [imagePath].
  final Uint8List? bytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final icon = Icon(
      _categoryIcons[category],
      size: size / 2,
      color: colors.onSurfaceVariant,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: size,
        height: size,
        color: colors.surfaceContainerHighest,
        child: bytes != null
            ? Image.memory(bytes!, fit: BoxFit.cover)
            : imagePath != null
            ? Image.network(
                repo.photoUrl(imagePath!),
                headers: repo.photoHeaders,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => icon,
              )
            : icon,
      ),
    );
  }
}

/// Odjava zaposlenega v naslovni vrstici; aplikacija nato pokaže prijavo (US-05).
class LogoutButton extends StatelessWidget {
  const LogoutButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Odjava',
    icon: const Icon(Icons.logout),
    onPressed: repo.signOut,
  );
}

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

/// Sprotni seznam za zaposlenega: ob napaki pokaže pasico »Ni povezave«,
/// obdrži zadnje podatke in se vsake 3 s sam poskusi znova povezati (US-07).
class Live<T> extends StatefulWidget {
  const Live({super.key, required this.stream, required this.builder});

  final Stream<T> Function() stream;
  final Widget Function(BuildContext context, T data) builder;

  @override
  State<Live<T>> createState() => _LiveState<T>();
}

class _LiveState<T> extends State<Live<T>> {
  StreamSubscription<T>? _subscription;
  Timer? _retry;
  T? _data;
  bool _hasData = false;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  void _listen() {
    _subscription?.cancel();
    _subscription = widget.stream().listen(
      (data) => setState(() {
        _data = data;
        _hasData = true;
        _offline = false;
      }),
      onError: (_) {
        setState(() => _offline = true);
        _retry ??= Timer(const Duration(seconds: 3), () {
          _retry = null;
          _listen();
        });
      },
    );
  }

  @override
  void dispose() {
    _retry?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        if (_offline)
          Container(
            width: double.infinity,
            color: colors.errorContainer,
            padding: const EdgeInsets.all(8),
            child: Text(
              'Ni povezave',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onErrorContainer),
            ),
          ),
        Expanded(
          child: _hasData
              ? widget.builder(context, _data as T)
              : _offline
              ? const SizedBox()
              : const Center(child: CircularProgressIndicator()),
        ),
      ],
    );
  }
}
