import 'package:flutter/foundation.dart';
import '../../../../core/api/api_exceptions.dart';
import '../../../../core/api/models/user.dart';
import '../../data/auth_repository.dart';

enum AuthStatus {
  initial,
  authenticating,
  authenticated,
  unauthenticated,
  error,
}

class AuthState {
  const AuthState._(
    this.status, {
    this.user,
    this.roles = const [],
    this.message,
    this.sessaoExpirada = false,
  });
  const AuthState.initial() : this._(AuthStatus.initial);
  const AuthState.authenticating() : this._(AuthStatus.authenticating);
  factory AuthState.authenticated(User user) {
    if (user.roles.isEmpty) throw UnknownRoleException('ausente');
    return AuthState._(
      AuthStatus.authenticated,
      user: user,
      roles: List.unmodifiable(user.roles),
    );
  }
  const AuthState.unauthenticated() : this._(AuthStatus.unauthenticated);

  /// Sem sessão porque o acesso **venceu** (o servidor respondeu 401 a quem
  /// estava dentro), e não porque a pessoa saiu: a entrada avisa (tela 12.4).
  const AuthState.sessaoExpirada()
    : this._(AuthStatus.unauthenticated, sessaoExpirada: true);
  const AuthState.error(String message)
    : this._(AuthStatus.error, message: message);
  final AuthStatus status;
  final User? user;
  final List<UserRole> roles;
  final String? message;
  final bool sessaoExpirada;
}

class AuthController extends ChangeNotifier {
  AuthController(this.repository) {
    repository.client.onUnauthorized = _onUnauthorized;
  }
  final AuthRepository repository;
  AuthState _state = const AuthState.initial();
  AuthState get state => _state;
  bool _disposed = false;
  bool _restoring = false;
  bool get isRestoring => _restoring;
  int _generation = 0;
  void _set(AuthState value) {
    if (_disposed) return;
    _state = value;
    notifyListeners();
  }

  Future<void> _onUnauthorized() async {
    // Não chama uma rota remota aqui: evita recursão/deadlock de 401.
    ++_generation;
    // "Expirou" só vale para quem tinha sessão (dentro do app, ou restaurando a
    // guardada): um 401 durante o login é senha errada, e não sessão vencida.
    final tinhaSessao = _state.status == AuthStatus.authenticated || _restoring;
    try {
      await repository.clearSession();
    } catch (_) {
      // Memória já invalidada; a UI sempre deve conseguir voltar ao login.
    } finally {
      _set(
        tinhaSessao
            ? const AuthState.sessaoExpirada()
            : const AuthState.unauthenticated(),
      );
    }
  }

  Future<void> _authenticate(Future<User?> Function() action) async {
    final generation = ++_generation;
    _set(const AuthState.authenticating());
    try {
      final user = await action();
      if (generation != _generation) return;
      _set(
        user == null
            ? const AuthState.unauthenticated()
            : AuthState.authenticated(user),
      );
    } catch (error) {
      if (generation != _generation) return;
      _set(
        AuthState.error(
          error is ApiException
              ? error.message
              : 'Não foi possível acessar a sessão. Tente novamente.',
        ),
      );
    }
  }

  Future<void> restoreSession() async {
    _restoring = true;
    try {
      await _authenticate(() async {
        final user = await repository.restoreSession();
        if (repository.restorationError case final error?) throw error;
        return user;
      });
    } finally {
      _restoring = false;
      _set(_state);
    }
  }

  Future<void> login({required String email, required String password}) =>
      _authenticate(() => repository.login(email: email, password: password));
  Future<void> register({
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
  }) => _authenticate(
    () => repository.register(
      name: name,
      email: email,
      password: password,
      roles: roles,
      address: address,
      postalCode: postalCode,
      number: number,
      userType: userType,
      cpf: cpf,
      cnpj: cnpj,
      razaoSocial: razaoSocial,
    ),
  );

  /// Troca a conta da sessão pela que o servidor acabou de devolver depois de
  /// uma edição (nome, endereço), para o nome do aplicativo todo mudar junto.
  /// Só vale para a mesma conta que está logada; os papéis também vêm do
  /// servidor, então a casca se ajusta sozinha se eles mudaram.
  Future<void> atualizarUsuario(User user) async {
    final atual = _state.user;
    if (_state.status != AuthStatus.authenticated || atual?.id != user.id) {
      return;
    }
    _set(AuthState.authenticated(user));
    try {
      await repository.guardarUsuario(user);
    } catch (_) {
      // O que está na memória já vale; o que o aparelho guarda se corrige no
      // próximo login.
    }
  }

  /// O que precisa acontecer **antes** de a sessão acabar, com o token ainda
  /// valendo (desligar a posição compartilhada, por exemplo). Nunca atrasa nem
  /// impede a saída: erros são ignorados.
  Future<void> Function()? antesDeSair;

  Future<void> logout() async {
    ++_generation;
    try {
      await antesDeSair?.call();
    } catch (_) {
      // Sair da conta não depende disso.
    }
    try {
      await repository.logout();
    } catch (_) {
      // A limpeza é tentada mesmo quando o serviço falha.
    } finally {
      _set(const AuthState.unauthenticated());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (repository.client.onUnauthorized == _onUnauthorized) {
      repository.client.onUnauthorized = null;
    }
    super.dispose();
  }
}
