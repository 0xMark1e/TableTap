import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../repository.dart';
import '../widgets.dart';

/// Krogi tega obiska s statusi, ki se osvežujejo sproti (US-03).
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  late Stream<List<Order>> _orders = repo.sessionOrders(widget.sessionId);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Moja naročila')),
      body: StreamBuilder<List<Order>>(
        stream: _orders,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return RetryView(
              onRetry: () => setState(
                () => _orders = repo.sessionOrders(widget.sessionId),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final orders = snapshot.data!;
          if (orders.isEmpty) {
            return const Center(child: Text('Niste še oddali naročila'));
          }
          return ListView(
            padding: const EdgeInsets.all(8),
            children: [
              for (final order in orders)
                Card(
                  child: ListTile(
                    title: Text('Krog ob ${order.time}'),
                    subtitle: Text(
                      order.items
                          .map((item) => '${item.quantity} × ${item.name}')
                          .join('\n'),
                    ),
                    trailing: Chip(
                      label: Text(statusLabels[order.status] ?? order.status),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
