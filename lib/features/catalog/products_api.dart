import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import 'product_options.dart';
import 'shop_preview.dart';

enum OrderStatus {
  newOrder('new'),
  preparing('preparing'),
  shipped('shipped'),
  delivered('delivered'),
  cancelled('cancelled');

  const OrderStatus(this.code);
  final String code;

  List<OrderStatus> get next => switch (this) {
    newOrder => [preparing, cancelled],
    preparing => [shipped, cancelled],
    shipped => [delivered],
    _ => const [],
  };
}

typedef OrderReceipt = ({int id, bool demoPaid});
typedef OrderLine = ({
  String ar,
  String en,
  int quantity,
  int price,
  String? color,
  String? colorAr,
  String? colorEn,
  String? size,
});
typedef ShopOrder = ({
  OrderReceipt receipt,
  OrderStatus status,
  int total,
  DateTime createdAt,
  String name,
  String phone,
  String address,
  List<OrderLine> items,
});

class ProductsApi {
  const ProductsApi(this.client);

  final http.Client client;
  static String get baseUrl {
    const configured = String.fromEnvironment('PRODUCTS_API_URL');
    if (configured.isNotEmpty) return configured;
    final host = kIsWeb && Uri.base.host == 'localhost'
        ? 'localhost'
        : '127.0.0.1';
    return 'http://$host:8000';
  }

  Future<List<PreviewProduct>> list({bool admin = false}) async {
    final path = admin ? '/admin/products' : '/products';
    final response = await client.get(Uri.parse('$baseUrl$path'));
    if (response.statusCode != 200) {
      throw StateError('Product listing failed (${response.statusCode})');
    }
    final rows = jsonDecode(utf8.decode(response.bodyBytes)) as List;
    return rows
        .map((row) => decodeProduct(row as Map<String, dynamic>))
        .toList();
  }

  Future<PreviewProduct> save(
    PreviewProduct product, {
    int? expectedStock,
    ProductOptions? options,
  }) async {
    final id = product.id;
    final request =
        http.Request(
            id == null ? 'POST' : 'PUT',
            Uri.parse(
              id == null ? '$baseUrl/products' : '$baseUrl/products/$id',
            ),
          )
          ..headers['Content-Type'] = 'application/json; charset=utf-8'
          ..body = jsonEncode({
            'ar': product.ar,
            'en': product.en,
            'description': product.description,
            if (product.descriptionAr != null)
              'description_ar': product.descriptionAr,
            if (product.descriptionEn != null)
              'description_en': product.descriptionEn,
            'price_minor': product.price,
            'stock': product.stock,
            'expected_stock': ?expectedStock,
            'available_for_sale': product.availableForSale,
            'category': product.category,
            if (product.image != null) ...{
              'image_name': product.imageName,
              'image': base64Encode(product.image!),
            },
            if (options != null)
              'options': {
                'gallery': options.gallery.map(encodePhoto).toList(),
                'colors': options.colors.map(encodeColor).toList(),
                'sizes': options.sizes,
              },
          });
    final response = await client.send(request).then(http.Response.fromStream);
    if (response.statusCode != (id == null ? 201 : 200)) {
      throw ProductsApiException.fromResponse(response);
    }
    return decodeProduct(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<void> delete(int id) async {
    final response = await client
        .delete(Uri.parse('$baseUrl/products/$id'))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 204) {
      throw ProductsApiException.fromResponse(response);
    }
  }

  Future<void> setAvailability(int id, bool available) async {
    final response = await client
        .patch(
          Uri.parse('$baseUrl/products/$id/availability'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'available_for_sale': available}),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 204) {
      throw ProductsApiException.fromResponse(response);
    }
  }

  Future<OrderReceipt> placeOrder(String payload) async {
    final response = await client
        .post(
          Uri.parse('$baseUrl/orders'),
          headers: {'Content-Type': 'application/json; charset=utf-8'},
          body: utf8.encode(payload),
        )
        .timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw ProductsApiException.fromResponse(response);
    }
    return decodeReceipt(jsonDecode(utf8.decode(response.bodyBytes)) as Map);
  }

  Future<List<ShopOrder>> orders({required bool admin}) async {
    final path = admin ? '/admin/orders' : '/orders';
    final response = await client
        .get(Uri.parse('$baseUrl$path'))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw ProductsApiException.fromResponse(response);
    }
    final rows = jsonDecode(utf8.decode(response.bodyBytes)) as List;
    return [
      for (final row in rows.cast<Map>())
        (
          receipt: decodeReceipt(row),
          status: OrderStatus.values.byName(
            row['status'] == 'new' ? 'newOrder' : row['status'] as String,
          ),
          total: row['total_minor'] as int,
          createdAt: DateTime.parse(row['created_at'] as String),
          name: row['delivery_name'] as String,
          phone: row['delivery_phone'] as String,
          address: row['delivery_address'] as String,
          items: [
            for (final item in (row['items'] as List).cast<Map>())
              (
                ar: item['ar'] as String,
                en: item['en'] as String,
                quantity: item['quantity'] as int,
                color: item['color'] as String?,
                colorAr: item['color_ar'] as String?,
                colorEn: item['color_en'] as String?,
                size: item['size'] as String?,
                price: item['price_minor'] as int,
              ),
          ],
        ),
    ];
  }

  Future<void> updateOrder(int id, OrderStatus status) async {
    final response = await client
        .patch(
          Uri.parse('$baseUrl/admin/orders/$id'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'status': status.code}),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 204) {
      throw ProductsApiException.fromResponse(response);
    }
  }

  Future<void> cancelOrder(int id) async {
    final response = await client
        .patch(Uri.parse('$baseUrl/orders/$id/cancel'))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 204) {
      throw ProductsApiException.fromResponse(response);
    }
  }

  static OrderReceipt decodeReceipt(Map row) => (
    id: row['id'] as int,
    demoPaid: row['payment_status'] == 'simulated_paid',
  );

  Future<List<Category>> categories() async {
    final response = await client
        .get(Uri.parse('$baseUrl/categories'))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw ProductsApiException.fromResponse(response);
    }
    return (jsonDecode(utf8.decode(response.bodyBytes)) as List)
        .map((row) => decodeCategory(row as Map<String, dynamic>))
        .toList();
  }

  Future<Category> addCategory(String ar, String en) async {
    final response = await client
        .post(
          Uri.parse('$baseUrl/categories'),
          headers: {'Content-Type': 'application/json; charset=utf-8'},
          body: jsonEncode({'ar': ar, 'en': en}),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 201) {
      throw ProductsApiException.fromResponse(response);
    }
    return decodeCategory(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  static Category decodeCategory(Map<String, dynamic> row) =>
      Category(row['id'] as String, row['ar'] as String, row['en'] as String);

  static Map<String, String> encodePhoto(ProductPhoto photo) => {
    'image_name': photo.name,
    'image': base64Encode(photo.bytes),
  };

  static Map<String, dynamic> encodeColor(ProductColor color) => {
    'name': color.name,
    if (color.ar != null) 'ar': color.ar,
    if (color.en != null) 'en': color.en,
    'photo': encodePhoto(color.photo),
  };

  static ProductPhoto decodePhoto(Map photo) => ProductPhoto(
    photo['image_name'] as String,
    base64Decode(photo['image'] as String),
  );

  static ProductOptions decodeOptions(Map? options) => ProductOptions(
    gallery: [
      for (final photo in (options?['gallery'] as List? ?? const []))
        decodePhoto(photo as Map),
    ],
    colors: [
      for (final color in (options?['colors'] as List? ?? const []).cast<Map>())
        ProductColor(
          color['name'] as String,
          decodePhoto(color['photo'] as Map),
          ar: color['ar'] as String?,
          en: color['en'] as String?,
        ),
    ],
    sizes: (options?['sizes'] as List? ?? const []).cast<String>(),
  );

  static PreviewProduct decodeProduct(Map<String, dynamic> row) =>
      PreviewProduct(
        row['ar'] as String,
        row['en'] as String,
        row['description'] as String,
        row['price_minor'] as int,
        row['stock'] as int,
        row['category'] as String,
        id: row['id'] as int,
        descriptionAr: row['description_ar'] as String?,
        descriptionEn: row['description_en'] as String?,
        availableForSale: row['available_for_sale'] as bool? ?? true,
        published: row['published'] as bool? ?? true,
        deleted: row['deleted'] as bool? ?? false,
        imageName: row['image_name'] as String?,
        image: row['image'] == null
            ? null
            : base64Decode(row['image'] as String),
        options: decodeOptions(row['options'] as Map?),
      );
}

class ProductsApiException implements Exception {
  const ProductsApiException(this.status, this.detail, {this.code});

  factory ProductsApiException.fromResponse(http.Response response) {
    String? detail;
    String? code;
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is Map && body['detail'] is String) {
        detail = body['detail'] as String;
      } else if (body is Map && body['detail'] is Map) {
        code = (body['detail'] as Map)['code'] as String?;
      }
    } on FormatException {
      // A proxy may return a non-JSON error page.
    }
    return ProductsApiException(response.statusCode, detail, code: code);
  }

  final int status;
  final String? detail;
  final String? code;
}
