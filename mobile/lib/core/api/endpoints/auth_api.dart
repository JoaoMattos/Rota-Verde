import '../api_client.dart';
import '../models/user.dart';

class AuthResult {
  const AuthResult({required this.accessToken, required this.user});
  final String accessToken;
  final User user;

  factory AuthResult.fromJson(Map<String, dynamic> json) => AuthResult(
    accessToken: json['access_token'] as String,
    user: User.fromJson(json['user'] as Map<String, dynamic>),
  );
}

class AuthApi {
  const AuthApi(this._client);
  final ApiClient _client;

  Future<AuthResult> login({
    required String email,
    required String password,
  }) async => AuthResult.fromJson(
    await _client.post(
          'auth/login',
          body: {'email': email, 'password': password},
        )
        as Map<String, dynamic>,
  );
  Future<AuthResult> register(Map<String, dynamic> data) async =>
      AuthResult.fromJson(
        await _client.post('auth/register', body: data) as Map<String, dynamic>,
      );
  Future<dynamic> forgotPassword(String email) =>
      _client.post('auth/forgot-password', body: {'email': email});
  Future<dynamic> verifyCode({required String email, required String code}) =>
      _client.post('auth/verify-code', body: {'email': email, 'code': code});
  Future<dynamic> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) => _client.post(
    'auth/reset-password',
    body: {'email': email, 'code': code, 'newPassword': newPassword},
  );
}
