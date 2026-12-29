import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

http.Client createSessionClient() => SessionClient(
  http.Client(),
  Uri.parse(shopApiBaseUrl),
  storage: Platform.isAndroid ? const FlutterSecureStorage() : null,
);

Future<void> restoreSession(http.Client client) async {
  if (client is SessionClient) await client._ensureRestored();
}

class SessionClient extends http.BaseClient {
  SessionClient(this._client, this._apiBaseUrl, {this._storage});

  static const _cookieName = 'online_shop_session';
  final http.Client _client;
  final Uri _apiBaseUrl;
  final FlutterSecureStorage? _storage;
  late final _storageKey = '$_cookieName:$_apiBaseUrl';
  Future<void>? _restore;
  String? _token;

  Future<void> _ensureRestored() => _restore ??= _restoreToken();

  Future<void> _restoreToken() async {
    try {
      _token = await _storage?.read(key: _storageKey);
    } catch (_) {
      _restore = null;
      rethrow;
    }
  }

  Future<void> _setToken(String? token) async {
    _token = token;
    if (token == null) {
      await _storage?.delete(key: _storageKey);
    } else {
      await _storage?.write(key: _storageKey, value: token);
    }
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final url = request.url;
    final basePath = _apiBaseUrl.path;
    if ((url.scheme != 'http' && url.scheme != 'https') ||
        url.origin != _apiBaseUrl.origin ||
        !url.path.startsWith('$basePath/')) {
      return _client.send(request);
    }

    await _ensureRestored();
    final token = _token;
    final endpoint = url.path.substring(basePath.length);
    final sessionStatus = request.method == 'POST'
        ? switch (endpoint) {
            '/auth/login' => 204,
            '/auth/register' => 201,
            _ => null,
          }
        : null;
    // Keep the session cookie scoped to the configured API even on redirects.
    if (token != null || sessionStatus != null) request.followRedirects = false;
    if (token != null) request.headers['Cookie'] = '$_cookieName=$token';

    final response = await _client.send(request);
    final endsSession =
        (request.method == 'GET' &&
            endpoint == '/auth/me' &&
            response.statusCode == 401) ||
        (request.method == 'POST' &&
            (endpoint == '/auth/logout' || endpoint == '/auth/password') &&
            response.statusCode == 204);
    if (endsSession && token == _token) {
      await _setToken(null);
    } else if (response.statusCode == sessionStatus) {
      final cookie = response.headers['set-cookie']?.split(';').first;
      const prefix = '$_cookieName=';
      if (cookie != null && cookie.startsWith(prefix)) {
        final value = cookie.substring(prefix.length);
        if (value.isNotEmpty && value != '""') await _setToken(value);
      }
    }
    return response;
  }

  @override
  void close() => _client.close();
}
