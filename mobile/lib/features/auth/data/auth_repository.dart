import '../../../core/api/api_client.dart';
import '../../../core/api/api_exceptions.dart';
import '../../../core/api/endpoints/auth_api.dart';
import '../../../core/api/models/user.dart';
import '../../../core/storage/secure_storage_service.dart';

class AuthRepository {
  AuthRepository({
    required this.api,
    required this.storage,
    required this.client,
  });
  final AuthApi api;
  final SecureStorageService storage;
  final ApiClient client;
  ApiException? restorationError;

  // Serializa escritas e limpeza para um logout não deixar uma sessão tardia.
  Future<void> _pending = Future<void>.value();
  int _generation = 0;
  Future<T> _serialize<T>(Future<T> Function() operation) {
    final next = _pending.then((_) => operation());
    _pending = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Future<User> login({required String email, required String password}) =>
      _authenticate(() => api.login(email: email, password: password));

  /// Cria a conta. [roles] são os perfis de atuação (a API aceita vários);
  /// `admin` nunca é pedido no cadastro, e quem tentar mandá-lo recebe erro
  /// aqui mesmo, antes de chegar ao servidor.
  Future<User> register({
    required String name,
    required String email,
    required String password,
    required List<UserRole> roles,
    required String address,
    required String postalCode,
    required String number,
    required String userType,
    String? cpf,
    String? cnpj,
    String? razaoSocial,
  }) {
    if (roles.isEmpty) {
      throw const ApiException('Escolha pelo menos um papel.');
    }
    return _authenticate(
      () => api.register({
        'nomeCompleto': name,
        'email': email,
        'password': password,
        'endereco': address,
        'cep': postalCode,
        'numero': number,
        'userType': userType,
        if (cpf != null && cpf.isNotEmpty) 'cpf': cpf,
        if (cnpj != null && cnpj.isNotEmpty) 'cnpj': cnpj,
        if (razaoSocial != null && razaoSocial.isNotEmpty)
          'razaoSocial': razaoSocial,
        'perfis': [
          for (final role in roles.toSet())
            switch (role) {
              UserRole.gerador => 'geradora',
              UserRole.comprador => 'compradora',
              UserRole.transportadora => 'transportadora',
              UserRole.cooperativa => 'cooperativa',
              UserRole.admin => throw const ApiException(
                'O papel de administrador não é pedido no cadastro.',
              ),
            },
        ],
      }),
    );
  }

  Future<User> _authenticate(Future<AuthResult> Function() request) async {
    final generation = ++_generation;
    try {
      final result = await request();
      if (result.accessToken.isEmpty) {
        throw const ApiException('Token de sessão inválido.');
      }
      await _serialize(() async {
        _checkGeneration(generation);
        await storage.saveToken(result.accessToken);
        _checkGeneration(generation);
        client.token = result.accessToken;
      });
      final user = await api.getProfile();
      await _serialize(() async {
        _checkGeneration(generation);
        _validateUser(user);
        await storage.saveUser(user);
      });
      _checkGeneration(generation);
      return user;
    } catch (_) {
      if (generation == _generation) await clearSession();
      rethrow;
    }
  }

  /// Guarda no aparelho a conta que acabou de ser editada (nome e endereço),
  /// para a próxima abertura do aplicativo já mostrar os dados novos. Só vale
  /// se a sessão não mudou desde [generation] (um logout no meio descarta).
  Future<void> guardarUsuario(User user) {
    final generation = _generation;
    return _serialize(() async {
      _checkGeneration(generation);
      await storage.saveUser(user);
    });
  }

  void _checkGeneration(int generation) {
    if (generation != _generation) {
      throw const UnauthorizedException('Sessão encerrada.');
    }
  }

  void _validateUser(User user) {
    if (user.roles.isEmpty) throw UnknownRoleException('ausente');
  }

  Future<void> clearSession() {
    ++_generation;
    client.token = null;
    return _serialize(storage.clearAll);
  }

  Future<void> logout() async {
    try {
      await api.logout();
    } finally {
      await clearSession();
    }
  }

  Future<User?> restoreSession() async {
    restorationError = null;
    final generation = ++_generation;
    try {
      final token = await storage.getToken();
      _checkGeneration(generation);
      if (token == null || token.isEmpty) {
        await clearSession();
        return null;
      }
      client.token = token;
      final user = await api.getProfile();
      await _serialize(() async {
        _checkGeneration(generation);
        _validateUser(user);
        await storage.saveUser(user);
      });
      _checkGeneration(generation);
      return user;
    } catch (error) {
      if (generation == _generation) {
        if (error is NetworkException) {
          // Uma falha transitória não invalida o token salvo e precisa
          // aparecer na tela em vez de virar um logout sem explicação.
          restorationError = error;
          return null;
        }
        if (error is UnknownRoleException) restorationError = error;
        await clearSession();
      }
      return null;
    }
  }

  Future<void> recoverPassword(String email) async {
    await api.forgotPassword(email);
  }

  Future<void> verifyCode({required String email, required String code}) async {
    await api.verifyCode(email: email, code: code);
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await api.resetPassword(email: email, code: code, newPassword: newPassword);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) => api.changePassword(
    currentPassword: currentPassword,
    newPassword: newPassword,
  );
}
