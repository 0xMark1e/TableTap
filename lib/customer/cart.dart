import 'package:flutter/foundation.dart';

import '../models.dart';

/// Košarica enega kroga. Omejitev kosov preveri že ob dodajanju (US-12),
/// strežnik jo ob oddaji preveri še enkrat.
class Cart extends ChangeNotifier {
  Cart(this._maxPieces);

  /// Koliko kosov je do premora še na voljo; po vsakem krogu se zmanjša.
  int get maxPieces => _maxPieces;
  int _maxPieces;
  set maxPieces(int value) {
    _maxPieces = value;
    notifyListeners();
  }

  final _lines = <int, ({String name, int quantity})>{};

  bool get isEmpty => _lines.isEmpty;

  int get pieces => _lines.values.fold(0, (sum, line) => sum + line.quantity);

  int quantity(int id) => _lines[id]?.quantity ?? 0;

  List<({int id, String name, int quantity})> get lines => [
    for (final e in _lines.entries)
      (id: e.key, name: e.value.name, quantity: e.value.quantity),
  ];

  /// Doda en kos. Vrne false, če bi krog presegel omejitev.
  bool add(MenuItem item) {
    if (pieces >= maxPieces || quantity(item.id) >= maxQuantity) return false;
    _lines[item.id] = (name: item.name, quantity: quantity(item.id) + 1);
    notifyListeners();
    return true;
  }

  /// Odstrani en kos.
  void remove(int id) {
    final line = _lines[id];
    if (line == null) return;
    if (line.quantity == 1) {
      _lines.remove(id);
    } else {
      _lines[id] = (name: line.name, quantity: line.quantity - 1);
    }
    notifyListeners();
  }

  void clear() {
    _lines.clear();
    notifyListeners();
  }

  /// Oblika parametra p_items funkcije place_order.
  List<Map<String, int>> toJson() => [
    for (final e in _lines.entries)
      {'menu_item_id': e.key, 'quantity': e.value.quantity},
  ];
}
