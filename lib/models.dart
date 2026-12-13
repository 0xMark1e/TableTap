/// Kategorije menija: vrednost v bazi in napis na zaslonu.
const categories = {
  'predjedi': 'Predjedi',
  'juhe': 'Juhe',
  'sushi': 'Sushi',
  'glavne_jedi': 'Glavne jedi',
  'priloge': 'Priloge',
  'sladice': 'Sladice',
};

/// Statusi kroga: vrednost v bazi in napis na zaslonu.
const statusLabels = {
  'received': 'Prejeto',
  'preparing': 'V pripravi',
  'served': 'Postreženo',
  'cancelled': 'Zavrnjeno',
};

/// Največ kosov na gosta v enem krogu. Ista vrednost kot c_max_per_guest v place_order.
const piecesPerGuest = 5;

/// Največja količina ene jedi v krogu (omejitev stolpca order_items.quantity).
const maxQuantity = 20;

class MenuItem {
  MenuItem.fromJson(Map<String, dynamic> json)
    : id = json['id'],
      name = json['name'],
      description = json['description'],
      category = json['category'],
      available = json['available'];

  final int id;
  final String name;
  final String description;
  final String category;
  final bool available;
}

class TableSession {
  TableSession.fromJson(Map<String, dynamic> json)
    : id = json['id'],
      tableNumber = json['table_number'],
      guests = json['guests'],
      started = _time(json['started_at']);

  final String id;
  final int tableNumber;
  final int guests;

  /// Ura začetka obiska.
  final String started;

  int get maxPieces => guests * piecesPerGuest;
}

class Order {
  Order.fromJson(Map<String, dynamic> json)
    : id = json['id'],
      status = json['status'],
      time = _time(json['created_at']),
      tableNumber = json['table_sessions']?['table_number'],
      items = [
        for (final item in json['order_items'])
          (name: item['name'] as String, quantity: item['quantity'] as int),
      ];

  final int id;
  final String status;

  /// Ura oddaje kroga.
  final String time;

  /// Številka mize; izpolnjena samo v seznamu za zaposlenega.
  final int? tableNumber;
  final List<({String name, int quantity})> items;

  /// Postavke kroga, vsaka v svoji vrstici: »2 × Pomladni zavitek«.
  String get lines =>
      items.map((item) => '${item.quantity} × ${item.name}').join('\n');
}

/// Čas iz baze (UTC) v lokalno uro v obliki 18:05.
String _time(String timestamp) {
  final t = DateTime.parse(timestamp).toLocal();
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}
