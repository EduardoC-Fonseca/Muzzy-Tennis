import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:muzzi_tennis/models/tipo_superficie.dart';
import 'package:muzzi_tennis/services/auth_service.dart';

class QuadraService {
  Future<List<Map<String, dynamic>>> buscarQuadras({
    String cidade = '',
    TipoSuperficie? superficie,
  }) async {
    final parametros = <String, String>{'pagina': '1', 'por_pagina': '20'};

    if (cidade.trim().isNotEmpty) {
      parametros['cidade'] = cidade.trim();
    }
    if (superficie != null) {
      parametros['tipo_piso'] = superficie.api;
    }

    final url = Uri.base
        .resolve('/api/quadras')
        .replace(queryParameters: parametros);
    final resposta = await http.get(url).timeout(const Duration(seconds: 10));

    if (resposta.statusCode != 200) {
      throw Exception('Erro ao buscar quadras (HTTP ${resposta.statusCode}).');
    }
    final dados = jsonDecode(utf8.decode(resposta.bodyBytes));

    if (dados is! Map<String, dynamic> || dados['itens'] is! List) {
      throw const FormatException('Resposta inválida ao consultar as quadras.');
    }
    final itens = dados['itens'] as List;
    return itens.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Dados de quadra inválidos.');
      }
      return item;
    }).toList();
  }

  Future<List<Map<String, dynamic>>> listarMinhasQuadras() async {
    final parametros = <String, String>{'pagina': '1', 'por_pagina': '20'};
    final url = Uri.base
        .resolve('/api/quadras/minhas')
        .replace(queryParameters: parametros);
    final resposta = await http.get(url).timeout(const Duration(seconds: 10));
    if (resposta.statusCode == 401) {
      throw Exception('Sua sessão expirou. Faça login novamente.');
    }
    if (resposta.statusCode == 403) {
      throw Exception('Você não tem permissão para consultar estas quadras.');
    }
    if (resposta.statusCode != 200) {
      throw Exception(
        'Erro ao consultar suas quadras '
        '(HTTP ${resposta.statusCode}).',
      );
    }
    final dados = jsonDecode(utf8.decode(resposta.bodyBytes));
    if (dados is! Map<String, dynamic> || dados['itens'] is! List) {
      throw const FormatException(
        'Resposta inválida ao consultar suas quadras.',
      );
    }

    final itens = dados['itens'] as List;
    return itens.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Dados de quadra inválidos.');
      }
      return item;
    }).toList();
  }

  Future<Map<String, dynamic>> obterDetalhesQuadra(int quadraId) async {
    final url = Uri.base.resolve('/api/quadras/$quadraId');

    final resposta = await http.get(url).timeout(const Duration(seconds: 10));

    if (resposta.statusCode == 401) {
      throw Exception('Sua sessão expirou. Faça login novamente.');
    }
    if (resposta.statusCode == 403) {
      throw Exception('Você não tem permissão para acessar esta quadra.');
    }
    if (resposta.statusCode == 404) {
      throw Exception('Quadra não encontrada ou indisponível para consulta.');
    }
    if (resposta.statusCode != 200) {
      throw Exception(
        'Erro ao consultar os detalhes da quadra '
        '(HTTP ${resposta.statusCode}).',
      );
    }
    final dados = jsonDecode(utf8.decode(resposta.bodyBytes));
    if (dados is! Map<String, dynamic>) {
      throw const FormatException(
        'Resposta inválida ao consultar os detalhes da quadra.',
      );
    }
    return dados;
  }

  Future<Map<String, dynamic>> atualizarQuadra(
    int quadraId,
    Map<String, dynamic> alteracoes,
  ) async {
    if (alteracoes.isEmpty) {
      throw ArgumentError('Informe pelo menos um campo para atualizar.');
    }

    final tokenCsrf = await AuthService().obterTokenCsrf();
    final url = Uri.base.resolve('/api/quadras/$quadraId');
    final resposta = await http
        .patch(
          url,
          headers: {
            'Content-Type': 'application/json',
            'X-CSRF-Token': tokenCsrf,
          },
          body: jsonEncode(alteracoes),
        )
        .timeout(const Duration(seconds: 10));

    if (resposta.statusCode == 401) {
      throw Exception('Sua sessão expirou. Faça login novamente.');
    }

    if (resposta.statusCode == 403) {
      throw Exception(
        'Acesso negado. Verifique suas permissões e a segurança da sessão.',
      );
    }

    if (resposta.statusCode == 404) {
      throw Exception('Quadra não encontrada.');
    }

    if (resposta.statusCode == 422) {
      final dadosErro = jsonDecode(utf8.decode(resposta.bodyBytes));

      if (dadosErro is Map<String, dynamic>) {
        final erros = dadosErro['erros'];

        if (erros is List && erros.isNotEmpty) {
          final mensagens = erros
              .whereType<Map>()
              .map((erro) {
                final campo = erro['campo']?.toString() ?? 'Campo';
                final mensagem =
                    erro['mensagem']?.toString() ?? 'Valor inválido';
                return '$campo: $mensagem';
              })
              .join('\n');

          if (mensagens.isNotEmpty) {
            throw Exception(mensagens);
          }
        }

        throw Exception(
          dadosErro['detail']?.toString() ??
              'Dados inválidos. Verifique os campos.',
        );
      }

      throw Exception('Dados inválidos. Verifique os campos.');
    }

    if (resposta.statusCode != 200) {
      throw Exception(
        'Erro ao atualizar a quadra '
        '(HTTP ${resposta.statusCode}).',
      );
    }

    final dados = jsonDecode(utf8.decode(resposta.bodyBytes));

    if (dados is! Map<String, dynamic>) {
      throw const FormatException('Resposta inválida após atualizar a quadra.');
    }
    return dados;
  }
}
