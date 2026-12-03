import 'dart:convert';
import 'auth_service.dart';

import 'package:http/http.dart' as http;

class UsuariosService {
  Future<Map<String, dynamic>> listarUsuarios({String nome = '', String email = '', String? papel, bool? status, int pagina = 1, int porPagina = 20}) async {
    final parametros = <String, String>{
      'pagina': pagina.toString(),
      'por_pagina': porPagina.toString(),
      'somente_contas': 'true',
    };

    if (nome.trim().isNotEmpty) {
      parametros['nome'] = nome.trim();
    }

    if (email.trim().isNotEmpty) {
      parametros['email'] = email.trim();
    }

    if (papel != null && papel.isNotEmpty) {
      parametros['papel'] = papel;
    }

    if (status != null) {
      parametros['status'] = status.toString();
    }

    final url = Uri.base.resolve('/api/usuarios').replace(
      queryParameters: parametros,
    );

    final resposta = await http.get(url).timeout(
      const Duration(seconds: 10),
    );

    if (resposta.statusCode == 401) {
      throw Exception('Sua sessão expirou. Faça login novamente.');
    }

    if (resposta.statusCode == 403) {
      throw Exception('Você não possui permissão para acessar o gerenciamento de usuários.');
    }

    if (resposta.statusCode == 422) {
      throw Exception('Filtros inválidos. Verifique os parâmetros da pesquisa.');
    }

    if (resposta.statusCode != 200) {
      throw Exception(
        'Erro ao consultar usuários '
        '(HTTP ${resposta.statusCode}).',
      );
    }

    final dados = jsonDecode(
      utf8.decode(resposta.bodyBytes),
    );

    if (dados is! Map<String, dynamic>) {
      throw const FormatException(
        'Resposta inválida ao consultar usuários.',
      );
    }

    if (dados['itens'] is! List ||
        dados['total'] is! int ||
        dados['pagina'] is! int ||
        dados['total_paginas'] is! int) {
      throw const FormatException('Dados de paginação inválidos.',);
    }

    final itens = (dados['itens'] as List).map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Dados de usuário inválidos.',);
      }

      return item;
    }).toList();

    return {
      'itens': itens,
      'total': dados['total'],
      'pagina': dados['pagina'],
      'por_pagina': dados['por_pagina'],
      'total_paginas': dados['total_paginas'],
    };
  }

  Future<Map<String, dynamic>> alterarStatusUsuario({required int usuarioId, required bool ativo}) async {
    final tokenCsrf = await AuthService().obterTokenCsrf();
    final url = Uri.base.resolve('/api/usuarios/$usuarioId/status');

    final resposta = await http
        .patch(
          url,
          headers: {
            'Content-Type': 'application/json',
            'X-CSRF-Token': tokenCsrf,
          },
          body: jsonEncode({'status': ativo}),
        )
        .timeout(const Duration(seconds: 30));

    if (resposta.statusCode == 401) {
      throw Exception('Sua sessão expirou. Faça login novamente.');
    }

    if (resposta.statusCode == 403) {
      throw Exception('Você não possui permissão para alterar este usuário.');
    }

    if (resposta.statusCode == 404) {
      throw Exception('Usuário não encontrado.');
    }

    if (resposta.statusCode == 422) {
      throw Exception('Não foi possível alterar o status. Verifique se você está tentando desativar sua própria conta.',
      );
    }

    if (resposta.statusCode != 200) {
      throw Exception(
        'Erro ao alterar o status do usuário '
        '(HTTP ${resposta.statusCode}).',
      );
    }

    final dados = jsonDecode(utf8.decode(resposta.bodyBytes));

    if (dados is! Map<String, dynamic>) {
      throw const FormatException('Resposta inválida ao alterar o status do usuário.');
    }

    return dados;
  }
}
