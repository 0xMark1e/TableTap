import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../repository.dart';
import '../widgets.dart';

/// Naročila vseh miz po zavihkih, s spremembo statusa (US-07, US-08).
class StaffOrders extends StatelessWidget {
  const StaffOrders({super.key});

  static const _tabs = {
    'Prejeto': ['received'],
    'V pripravi': ['preparing'],
    'Zaključeno': ['served', 'cancelled'],
  };

  /// Status spremeni samo, če ga medtem ni spremenil nekdo drug.
  Future<void> _move(BuildContext context, Order order, String to) =>
      attempt(context, () async {
        final changed = await repo.setOrderStatus(
          order.id,
          from: order.status,
          to: to,
        );
        if (!changed && context.mounted) {
          say(context, 'Naročilo je medtem spremenil nekdo drug');
        }
      });

  Future<void> _cancel(BuildContext context, Order order) async {
    final confirmed = await confirm(
      context,
      'Zavrnem naročilo mize ${order.tableNumber}?',
      'Zavrni',
    );
    if (confirmed && context.mounted) await _move(context, order, 'cancelled');
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Naročila'),
          actions: [
            IconButton(
              tooltip: 'Odjava',
              icon: const Icon(Icons.logout),
              onPressed: repo.signOut,
            ),
          ],
          bottom: TabBar(
            tabs: [for (final label in _tabs.keys) Tab(text: label)],
          ),
        ),
        body: Live<List<Order>>(
          stream: repo.recentOrders,
          builder: (context, orders) => TabBarView(
            children: [
              for (final statuses in _tabs.values)
                _list(context, [
                  for (final order in orders)
                    if (statuses.contains(order.status)) order,
                ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(BuildContext context, List<Order> orders) {
    if (orders.isEmpty) return const Center(child: Text('Ni naročil'));
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [for (final order in orders) _card(context, order)],
    );
  }

  Widget _card(BuildContext context, Order order) {
    final theme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Miza ${order.tableNumber}', style: theme.titleLarge),
                const Spacer(),
                Text(order.time, style: theme.titleMedium),
              ],
            ),
            const SizedBox(height: 8),
            Text(order.lines, style: theme.bodyLarge),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: switch (order.status) {
                'received' => [
                  TextButton(
                    onPressed: () => _cancel(context, order),
                    child: const Text('Zavrni'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => _move(context, order, 'preparing'),
                    child: const Text('V pripravo'),
                  ),
                ],
                'preparing' => [
                  FilledButton(
                    onPressed: () => _move(context, order, 'served'),
                    child: const Text('Postreženo'),
                  ),
                ],
                _ => [Text(statusLabels[order.status] ?? order.status)],
              },
            ),
          ],
        ),
      ),
    );
  }
}
