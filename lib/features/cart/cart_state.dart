import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_api.dart';
import '../catalog/products_api.dart';

typedef CartLine = ({int id, String? color, String? size});

class CustomerCart extends ChangeNotifier {
  //custom cart class that manages the state of the shopping cart for a specific user
  CustomerCart._(this._preferences, this._key) {
    for (final line in _preferences.getStringList(_key) ?? const <String>[]) {
      if (line.startsWith('[')) {
        try {
          if (jsonDecode(line) case [
            int id,
            String? color,
            String? size,
            int quantity,
          ] when id > 0 && quantity > 0) {
            _quantities[(id: id, color: color, size: size)] = quantity;
          }
        } on FormatException {
          continue;
        }
      } else {
        final parts = line.split(':');
        if (parts.length != 2) continue;
        final id = int.tryParse(parts.first);
        final quantity = int.tryParse(parts.last);
        if (id != null && quantity != null && quantity > 0) {
          _quantities[(id: id, color: null, size: null)] = quantity;
        }
      }
    }
  }

  final SharedPreferences _preferences;
  final String _key;
  final _quantities = <CartLine, int>{};//Map

  static Future<CustomerCart> load(ShopUser user) async => CustomerCart._(
    //load the cart from shared pref
    await SharedPreferences.getInstance(),
    'cart:${ProductsApi.baseUrl}:${user.email}',
  );

  int quantity(CartLine line) => _quantities[line] ?? 0;
  int productQuantity(int? id) => _quantities.entries.fold(
    0,
    (sum, entry) => entry.key.id == id ? sum + entry.value : sum,
  );
  int get itemCount => _quantities.values.fold(0, (sum, count) => sum + count);
  Map<CartLine, int> get quantities => Map.unmodifiable(_quantities);
  String? get pendingOrder => _preferences.getString('$_key:order');

  Future<void> savePendingOrder(String payload) async {
    //save the pending order to shared preferences
    if (!await _preferences.setString('$_key:order', payload)) {
      throw StateError('Could not save pending order');
    }
  }

  Future<void> clearPendingOrder() async {
    //clear the pending order from shared preferences
    if (!await _preferences.remove('$_key:order')) {
      throw StateError('Could not clear pending order');
    }
    notifyListeners();
  }

  Future<void> completeOrder(String payload) async {
    //remove items from the cart that were part of the completed order
    final items = (jsonDecode(payload) as Map)['items'] as List;
    for (final item in items) {
      final row = item as Map;
      _quantities.remove((
        id: row['product_id'] as int,
        color: row['color'] as String?,
        size: row['size'] as String?,
      ));
    }
    await _save();
    await clearPendingOrder();
  }

  Future<void> changeQuantity(CartLine line, int quantity) async {
    //update the quantity of a specific item in the cart

    if (pendingOrder != null) return;
    if (quantity <= 0) {
      _quantities.remove(line);
    } else {
      _quantities[line] = quantity;
    }
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    //save the current state of the cart to shared preferences
    final saved = await _preferences.setStringList(_key, [
      for (final entry in _quantities.entries)
        jsonEncode([
          entry.key.id,
          entry.key.color,
          entry.key.size,
          entry.value,
        ]),
    ]);
    if (!saved) throw StateError('Could not save cart');
  }
}
