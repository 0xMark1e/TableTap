import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../repository.dart';
import '../widgets.dart';
import 'cart.dart';
import 'orders_screen.dart';
import 'welcome_screen.dart' show StaffAction, showStaffDialog;

/// Meni in košarica odprtega obiska (US-01, US-02, US-12, US-13).
class MenuScreen extends StatefulWidget {
  const MenuScreen({
    super.key,
    required this.session,
    required this.onEnded,
    required this.onTableClosed,
  });

  final TableSession session;

  /// Zaposleni je obisk zaključil na svoji napravi.
  final VoidCallback onEnded;

  /// Osebje je na tej napravi izbralo »Zapri mizo« in obisk je zaključen.
  final VoidCallback onTableClosed;

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  late final _cart = Cart(widget.session.maxPieces);
  late Stream<List<MenuItem>> _menu = repo.menu();
  late final StreamSubscription<void> _ended;
  late final StreamSubscription<void> _orders;
  String _category = categories.keys.first;
  bool _sending = false;
  bool _closing = false;

  /// Konec premora po porabljeni kvoti; null, če premora ni (US-12).
  DateTime? _breakEnds;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _ended = repo.sessionEnded(widget.session.id).listen((_) {
      if (!_closing) _leave();
    }, onError: (_) {});
    // Vsaka sprememba krogov (nov krog, zavrnitev) spremeni kvoto.
    _orders = repo
        .sessionOrders(widget.session.id)
        .listen((_) => _loadQuota(), onError: (_) {});
  }

  @override
  void dispose() {
    _tick?.cancel();
    _ended.cancel();
    _orders.cancel();
    _cart.dispose();
    super.dispose();
  }

  void _leave() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    widget.onEnded();
  }

  /// Prebere kvoto s strežnika in med premorom vsako sekundo osveži odštevanje.
  Future<void> _loadQuota() async {
    try {
      final q = await repo.quota(widget.session.id);
      if (!mounted) return;
      final onBreak = q.waitSeconds > 0;
      // Med premorom gost že sestavlja naslednji krog, zato velja cela kvota.
      _cart.maxPieces = onBreak ? q.quota : q.left;
      _tick?.cancel();
      setState(() {
        _breakEnds = onBreak
            ? DateTime.now().add(Duration(seconds: q.waitSeconds))
            : null;
      });
      if (!onBreak) return;
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        // Ob izteku znova vpraša strežnik; ta klic ob uspehu ustavi odštevanje.
        if (DateTime.now().isBefore(_breakEnds!)) {
          setState(() {});
        } else {
          _loadQuota();
        }
      });
    } catch (_) {
      // Brez povezave ostane zadnje znano stanje; kvoto ob oddaji preveri strežnik.
    }
  }

  void _add(MenuItem item) {
    if (!_cart.add(item)) say(context, quotaMessage(_cart.maxPieces));
  }

  Future<void> _submit() async {
    setState(() => _sending = true);
    final error = await repo.placeOrder(widget.session.id, _cart.toJson());
    if (!mounted) return;
    setState(() => _sending = false);
    if (error == sessionClosedMessage) return _leave();
    if (error == null) _cart.clear();
    say(context, error ?? 'Naročilo oddano');
    _loadQuota();
  }

  /// Dejanja osebja po vnosu gesla: »Zapri mizo« zaključi obisk, »Odjava« odjavi napravo.
  Future<void> _staff() async {
    final action = await showStaffDialog(context);
    if (action == StaffAction.signOut) return repo.signOut();
    if (action != StaffAction.closeTable) return;
    _closing = true;
    final error = await repo.closeSession(widget.session.id);
    if (!mounted) return;
    if (error == null) return widget.onTableClosed();
    _closing = false;
    say(context, error);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Miza ${widget.session.tableNumber}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => OrdersScreen(sessionId: widget.session.id),
              ),
            ),
            child: const Text('Moja naročila'),
          ),
          TextButton(onPressed: _staff, child: const Text('Osebje')),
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
      leading: DishPhoto(category: item.category, imagePath: item.imagePath),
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
    final left = _breakEnds?.difference(DateTime.now());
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
        if (left != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Premor: naslednje naročilo čez ${countdown(left)}',
              textAlign: TextAlign.center,
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: _cart.isEmpty || _sending || left != null
                ? null
                : _submit,
            child: const Text('Oddaj naročilo'),
          ),
        ),
      ],
    );
  }
}

/// Preostanek premora v obliki »9:05«; začeta sekunda se šteje cela.
String countdown(Duration left) {
  final seconds = left.isNegative ? 0 : (left.inMilliseconds / 1000).ceil();
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}
