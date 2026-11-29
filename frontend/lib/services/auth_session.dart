import 'package:flutter/foundation.dart';
import 'package:muzzi_tennis/services/auth_service.dart';

class AuthSession extends ChangeNotifier {
  AuthSession._();

  static final AuthSession instance = AuthSession._();

  Map<String, dynamic>? _usuario;
  Map<String, dynamic>? get usuario => _usuario;
  bool get autenticado => _usuario != null;
  bool get ehAdministrador => _usuario?['papel'] == 'administrador';
  bool get ehDonoQuadra =>  _usuario?['papel'] == 'dono_quadra';
  bool get podeAnunciarQuadra => ehAdministrador || ehDonoQuadra;

  void iniciarSessao({required Map<String, dynamic> usuario}) {
    _usuario = Map<String, dynamic>.unmodifiable(usuario);
    notifyListeners();
  }

  Future<void> restaurarSessao() async {
    final usuario = await AuthService().obterUsuario();
   iniciarSessao(usuario: usuario);
  }

  void encerrarSessao() {
    _usuario = null;
    notifyListeners();
  }
}
