import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../repository.dart';
import '../widgets.dart';
import 'cart.dart';
import 'orders_screen.dart';
import 'welcome_screen.dart' show ExitDialog;

/// Meni in košarica odprtega obiska (US-01, US-02, US-12, US-13).
class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key, required this.session, required this.onEnded});

  final TableSession session;

  /// Zaposleni je obisk zaključil.
  final VoidCallback onEnded;

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  late final _cart = Cart(widget.session.maxPieces);
  late Stream<List<MenuItem>> _menu = repo.menu();
  late final StreamSubscription<void> _ended;
  String _category = categories.keys.first;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _ended = repo
        .sessionEnded(widget.session.id)
        .listen((_) => _leave(), onError: (_) {});
  }

  @override
  void dispose() {
    _ended.cancel();
    _cart.dispose();
    super.dispose();
  }

  void _leave() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    widget.onEnded();
  }

  void _add(MenuItem item) {
    if (!_cart.add(item)) {
      say(
        context,
        'V enem krogu lahko naročite največ ${_cart.maxPieces} kosov',
      );
    }
  }

  Future<void> _submit() async {
    setState(() => _sending = true);
    final error = await repo.placeOrder(widget.session.id, _cart.toJson());
    if (!mounted) return;
    setState(() => _sending = false);
    if (error == sessionClosedMessage) return _leave();
    if (error == null) _cart.clear();
    say(context, error ?? 'Naročilo oddano');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        // Dolg pritisk odpre izhod iz načina gosta, enako kot na pozdravnem zaslonu.
        title: GestureDetector(
          onLongPress: () => showDialog<void>(
            context: context,
            builder: (_) => const ExitDialog(),
          ),
          child: Text('Miza ${widget.session.tableNumber}'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => OrdersScreen(sessionId: widget.session.id),
              ),
            ),
            child: const Text('Moja naročila'),
          ),
        ],
      ),
      body: SafeArea(
        child: Row(
          children: [
            SizedBox(
              width: 168,
              child: ListView(
                children: [
                  for (final category in categories.entries)
                    ListTile(
                      title: Text(category.value),
                      selected: category.key == _category,
                      onTap: () => setState(() => _category = category.key),
                    ),
                ],
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: _dishes()),
            const VerticalDivider(width: 1),
            SizedBox(
              width: 300,
              child: ListenableBuilder(
                listenable: _cart,
                builder: (context, _) => _cartPanel(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dishes() {
    return StreamBuilder<List<MenuItem>>(
      stream: _menu,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return RetryView(onRetry: () => setState(() => _menu = repo.menu()));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = [
          for (final item in snapshot.data!)
            if (item.category == _category) item,
        ];
        if (items.isEmpty) {
          return const Center(child: Text('V tej kategoriji ni jedi'));
        }
        return ListenableBuilder(
          listenable: _cart,
          builder: (context, _) =>
              ListView(children: [for (final item in items) _dish(item)]),
        );
      },
    );
  }

  Widget _dish(MenuItem item) {
    final quantity = _cart.quantity(item.id);
    return ListTile(
      enabled: item.available,
      title: Text(item.name),
      subtitle: Text(item.available ? item.description : 'Ni na voljo'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Odstrani',
            icon: const Icon(Icons.remove),
            onPressed: quantity > 0 ? () => _cart.remove(item.id) : null,
          ),
          SizedBox(
            width: 28,
            child: Text('$quantity', textAlign: TextAlign.center),
          ),
          IconButton(
            tooltip: 'Dodaj',
            icon: const Icon(Icons.add),
            onPressed: item.available && quantity < maxQuantity
                ? () => _add(item)
                : null,
          ),
        ],
      ),
    );
  }

  Widget _cartPanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Košarica: ${_cart.pieces} / ${_cart.maxPieces} kosov',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        Expanded(
          child: _cart.isEmpty
              ? const Center(child: Text('Košarica je prazna'))
              : ListView(
                  children: [
                    for (final line in _cart.lines)
                      ListTile(
                        dense: true,
                        leading: Text('${line.quantity} ×'),
                        title: Text(line.name),
                        trailing: IconButton(
                          tooltip: 'Odstrani',
                          icon: const Icon(Icons.remove),
                          onPressed: () => _cart.remove(line.id),
                        ),
                      ),
                  ],
                ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: _cart.isEmpty || _sending ? null : _submit,
            child: const Text('Oddaj naročilo'),
          ),
        ),
      ],
    );
  }
}
