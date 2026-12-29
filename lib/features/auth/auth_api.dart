import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../catalog/products_api.dart';

class ShopUser {
  const ShopUser(this.email, this.role, {this.photo});

  final String email;
  final String role;
  final Uint8List? photo;
  bool get isAdmin => role == 'admin';
}

class AuthFailure implements Exception {
  const AuthFailure(this.status);
  final int status;
}

class AccountProfile {
  AccountProfile.fromJson(Map<String, dynamic> json)
    : email = json['email'] as String,
      fullName = json['full_name'] as String,
      phone = json['phone'] as String,
      photo = _decodePhoto(json['photo'] as String?);

  final String email;
  final String fullName;
  final String phone;
  final Uint8List? photo;
}

Uint8List? _decodePhoto(String? photo) =>
    photo == null ? null : base64Decode(photo);

class AuthApi {
  AuthApi(this.client);
  final http.Client client;

  Future<ShopUser?> currentUser() async {
    final response = await client
        .get(Uri.parse('${ProductsApi.baseUrl}/auth/me'))
        .timeout(const Duration(seconds: 30));
    if (response.statusCode == 401) return null;
    if (response.statusCode != 200) throw AuthFailure(response.statusCode);
    final user = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
    return ShopUser(
      user['email'] as String,
      user['role'] as String,
      photo: _decodePhoto(user['photo'] as String?),
    );
  }

  Future<ShopUser> signIn(String email, String password) async {
    await _post('login', 204, {'email': email, 'password': password});
    return await currentUser() ?? (throw const AuthFailure(401));
  }

  Future<ShopUser> signUp({
    required String fullName,
    required String phone,
    required String email,
    required String password,
    required String confirmation,
  }) async {
    await _post('register', 201, {
      'full_name': fullName.trim(),
      'phone': phone.trim(),
      'email': email.trim(),
      'password': password,
      'confirm_password': confirmation,
    });
    return await currentUser() ?? (throw const AuthFailure(401));
  }

  Future<void> signOut() => _post('logout', 204);

  Future<AccountProfile> profile() => _profile();

  Future<AccountProfile> saveProfile(
    String fullName,
    String phone, {
    Uint8List? photo,
  }) => _profile({
    'full_name': fullName,
    'phone': phone,
    if (photo != null) 'photo': base64Encode(photo),
  });

  Future<void> changePassword(String current, String replacement) => _post(
    'password',
    204,
    {'current_password': current, 'new_password': replacement},
  );

  Future<AccountProfile> _profile([Map<String, String>? values]) async {
    final uri = Uri.parse('${ProductsApi.baseUrl}/auth/profile');
    final response =
        await (values == null
                ? client.get(uri)
                : client.put(
                    uri,
                    headers: {'Content-Type': 'application/json'},
                    body: jsonEncode(values),
                  ))
            .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw AuthFailure(response.statusCode);
    return AccountProfile.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<void> _post(
    String path,
    int expectedStatus, [
    Map<String, String>? body,
  ]) async {
    final response = await client
        .post(
          Uri.parse('${ProductsApi.baseUrl}/auth/$path'),
          headers: body == null ? null : {'Content-Type': 'application/json'},
          body: body == null ? null : jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != expectedStatus) {
      throw AuthFailure(response.statusCode);
    }
  }
}
