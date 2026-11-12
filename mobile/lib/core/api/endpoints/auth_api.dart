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

  Future<User> getProfile() async =>
      User.fromJson(await _client.get('users/me') as Map<String, dynamic>);

  // O servidor usa JWT sem endpoint de revogação. A saída é local.
  Future<void> logout() async => _client.token = null;

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _client.patch(
      'auth/senha',
      body: {'senhaAtual': currentPassword, 'novaSenha': newPassword},
    );
  }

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
