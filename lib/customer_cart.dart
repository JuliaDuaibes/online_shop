import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_api.dart';
import 'products_api.dart';

class CustomerCart extends ChangeNotifier {
  CustomerCart._(this._preferences, this._key) {
    for (final line in _preferences.getStringList(_key) ?? const <String>[]) {
      final parts = line.split(':');
      if (parts.length != 2) continue;
      final id = int.tryParse(parts.first);
      final quantity = int.tryParse(parts.last);
      if (id != null && quantity != null && quantity > 0) {
        _quantities[id] = quantity;
      }
    }
  }

  final SharedPreferences _preferences;
  final String _key;
  final _quantities = <int, int>{};

  static Future<CustomerCart> load(ShopUser user) async => CustomerCart._(
    await SharedPreferences.getInstance(),
    'cart:${ProductsApi.baseUrl}:${user.email}',
  );

  int quantity(int? id) => _quantities[id] ?? 0;
  int get itemCount => _quantities.values.fold(0, (sum, count) => sum + count);
  Map<int, int> get quantities => Map.unmodifiable(_quantities);
  String? get pendingOrder => _preferences.getString('$_key:order');

  Future<void> savePendingOrder(String payload) async {
    if (!await _preferences.setString('$_key:order', payload)) {
      throw StateError('Could not save pending order');
    }
  }

  Future<void> clearPendingOrder() async {
    if (!await _preferences.remove('$_key:order')) {
      throw StateError('Could not clear pending order');
    }
    notifyListeners();
  }

  Future<void> completeOrder(String payload) async {
    final items = (jsonDecode(payload) as Map)['items'] as List;
    for (final item in items) {
      _quantities.remove((item as Map)['product_id']);
    }
    await _save();
    await clearPendingOrder();
  }

  Future<void> changeQuantity(int id, int quantity) async {
    if (pendingOrder != null) return;
    if (quantity <= 0) {
      _quantities.remove(id);
    } else {
      _quantities[id] = quantity;
    }
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    final saved = await _preferences.setStringList(_key, [
      for (final entry in _quantities.entries) '${entry.key}:${entry.value}',
    ]);
    if (!saved) throw StateError('Could not save cart');
  }
}
