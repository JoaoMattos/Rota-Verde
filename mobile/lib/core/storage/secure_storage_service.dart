import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/models/user.dart';

class SecureStorageService {
  SecureStorageService({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(resetOnError: true),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock,
            ),
          );

  final FlutterSecureStorage _storage;
  static const _tokenKey = 'auth.token';
  static const _userKey = 'auth.user';

  Future<void> saveToken(String token) =>
      _storage.write(key: _tokenKey, value: token);
  Future<String?> getToken() => _storage.read(key: _tokenKey);
  Future<void> deleteToken() => _storage.delete(key: _tokenKey);
  Future<void> saveUser(User user) =>
      _storage.write(key: _userKey, value: jsonEncode(user.toJson()));
  Future<User?> getUser() async {
    final value = await _storage.read(key: _userKey);
    return value == null
        ? null
        : User.fromJson(jsonDecode(value) as Map<String, dynamic>);
  }

  Future<void> deleteUser() => _storage.delete(key: _userKey);
  Future<void> clearAll() async {
    // Tenta remover ambos mesmo se uma operação do keychain falhar.
    try {
      await deleteToken();
    } finally {
      await deleteUser();
    }
  }
}
