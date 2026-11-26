import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef RowData = Map<String, dynamic>;

String money(int minor) =>
    '₪ ${minor ~/ 100}.${(minor % 100).toString().padLeft(2, '0')}';

String latinDigits(String value) =>
    value.replaceAllMapped(RegExp('[٠-٩۰-۹]'), (match) {
      final code = match[0]!.codeUnitAt(0);
      return (code >= 0x6f0 ? code - 0x6f0 : code - 0x660).toString();
    });

int? parsePrice(String value) {
  final normalized = latinDigits(value.trim()).replaceAll('٫', '.');
  if (!RegExp(r'^\d{1,7}(?:\.\d{1,2})?$').hasMatch(normalized)) return null;
  final parts = normalized.split('.');
  final result =
      int.parse(parts.first) * 100 +
      (parts.length == 2 ? int.parse(parts.last.padRight(2, '0')) : 0);
  return result >= 1 && result <= 100000000 ? result : null;
}

String newId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

class Product {
  Product(RowData row)
    : id = row['id'] as String,
      name = row['name'] as String,
      description = row['description'] as String,
      categoryId = row['category_id'] as String?,
      price = row['price_minor'] as int,
      stock = row['stock'] as int,
      photos = List<String>.from(row['photos'] as List),
      published = row['published'] as bool;

  final String id, name, description;
  final String? categoryId;
  final int price, stock;
  final List<String> photos;
  final bool published;
}

class Catalog {
  const Catalog(this.products, this.categories);

  final List<Product> products;
  final List<RowData> categories;
}

class StoreData {
  StoreData(this.client);

  final SupabaseClient client;
  StorageFileApi get _photos => client.storage.from('product-photos');

  Future<List<RowData>> _pages(
    Future<List<RowData>> Function(int from, int to) fetch,
  ) async {
    const size = 100;
    final result = <RowData>[];
    for (var start = 0; ; start += size) {
      final page = await fetch(start, start + size - 1);
      result.addAll(page);
      if (page.length < size) return result;
    }
  }

  Future<Catalog> catalog({bool admin = false}) async {
    final results = await Future.wait([
      _pages((from, to) {
        final query = client.from('products').select();
        return (admin ? query : query.eq('published', true))
            .order('id', ascending: true)
            .range(from, to);
      }),
      _pages(
        (from, to) => client
            .from('categories')
            .select()
            .order('id', ascending: true)
            .range(from, to),
      ),
    ]);
    final products = results[0].map(Product.new).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final visibleCategories = products
        .map((product) => product.categoryId)
        .toSet();
    final categories = results[1]
      ..removeWhere((row) => !admin && !visibleCategories.contains(row['id']))
      ..sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
    return Catalog(products, categories);
  }

  Future<String> photoUrl(String path) => _photos.createSignedUrl(path, 300);

  Future<String> uploadPhoto(XFile file) async {
    final extension = file.name.split('.').last.toLowerCase();
    final mime = const {
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'webp': 'image/webp',
    }[extension];
    if (mime == null || await file.length() > 5 * 1024 * 1024) {
      throw const FormatException('photo');
    }
    final path = '${newId()}.$extension';
    await _photos.uploadBinary(
      path,
      await file.readAsBytes(),
      fileOptions: FileOptions(contentType: mime),
    );
    return path;
  }

  Future<bool> isAdmin() async => await client.rpc('is_store_admin') == true;

  Future<void> saveCategory(String? id, String name) async {
    if (id == null) {
      await client.from('categories').insert({'name': name});
    } else {
      await client
          .from('categories')
          .update({'name': name})
          .eq('id', id)
          .select('id')
          .single();
    }
  }

  Future<void> saveProduct(Product? product, RowData data) async {
    if (product == null) {
      await client.from('products').insert(data);
      return;
    }
    final stockChanged = data['stock'] != product.stock;
    if (!stockChanged) data.remove('stock');
    final update = client.from('products').update(data).eq('id', product.id);
    final saved =
        await (stockChanged ? update.eq('stock', product.stock) : update)
            .select('id')
            .maybeSingle();
    if (saved == null) throw StateError('stock_conflict');
  }

  Future<List<RowData>> orders() => _pages(
    (from, to) => client
        .from('orders')
        .select(
          'id,created_at,customer_name,phone,city,address,total_minor,status,order_items(product_name,unit_price_minor,quantity)',
        )
        .order('created_at')
        .order('id')
        .range(from, to),
  );

  Future<void> updateStatus(String id, String status) async {
    await client.rpc(
      'set_order_status',
      params: {'p_id': id, 'p_status': status},
    );
  }

  Future<String> checkout(RowData request) async =>
      await client.rpc('place_order', params: request) as String;
}
