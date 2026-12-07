import 'package:flutter/foundation.dart' show kIsWeb;

String get shopApiBaseUrl {
  const configured = String.fromEnvironment('PRODUCTS_API_URL');
  if (configured.isNotEmpty) return configured;
  final host = kIsWeb && Uri.base.host == 'localhost'
      ? 'localhost'
      : '127.0.0.1';
  return 'http://$host:8000';
}
