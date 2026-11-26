import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import 'shop_preview.dart';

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
            'price_minor': product.price,
            'stock': product.stock,
            if (expectedStock != null) 'expected_stock': expectedStock,
            'available_for_sale': product.availableForSale,
            'category': product.category,
            if (product.image != null) ...{
              'image_name': product.imageName,
              'image': base64Encode(product.image!),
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

  Future<int> placeOrder(String payload) async {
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
    return (jsonDecode(utf8.decode(response.bodyBytes)) as Map)['id'] as int;
  }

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

  static PreviewProduct decodeProduct(Map<String, dynamic> row) =>
      PreviewProduct(
        row['ar'] as String,
        row['en'] as String,
        row['description'] as String,
        row['price_minor'] as int,
        row['stock'] as int,
        row['category'] as String,
        id: row['id'] as int,
        availableForSale: row['available_for_sale'] as bool? ?? true,
        published: row['published'] as bool? ?? true,
        deleted: row['deleted'] as bool? ?? false,
        imageName: row['image_name'] as String?,
        image: row['image'] == null
            ? null
            : base64Decode(row['image'] as String),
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
