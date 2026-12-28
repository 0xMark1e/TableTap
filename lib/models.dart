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

/// Kosov na gosta do premora. Ista vrednost kot c_per_guest v funkciji quota_state.
const piecesPerGuest = 5;

/// Število kosov v tožilniku: »1 kos«, »2 kosa«, »3 kose«, »10 kosov«.
String piecesLabel(int count) {
  final form = switch (count % 100) {
    1 => 'kos',
    2 => 'kosa',
    3 || 4 => 'kose',
    _ => 'kosov',
  };
  return '$count $form';
}

/// Največja količina ene jedi v krogu (omejitev stolpca order_items.quantity).
const maxQuantity = 20;

class MenuItem {
  MenuItem.fromJson(Map<String, dynamic> json)
    : id = json['id'],
      name = json['name'],
      description = json['description'],
      category = json['category'],
      available = json['available'],
      imagePath = json['image_path'];

  final int id;
  final String name;
  final String description;
  final String category;
  final bool available;

  /// Ime fotografije v shrambi ali null, če je jed nima.
  final String? imagePath;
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

  /// Kvota obiska: toliko kosov lahko miza naroči do premora.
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
