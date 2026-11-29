import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:muzzi_tennis/models/tipo_superficie.dart';

class QuadraService {
  Future<List<Map<String, dynamic>>> buscarQuadras({String cidade = '', TipoSuperficie? superficie}) async {
    final parametros = <String, String>{
      'pagina': '1',
      'por_pagina': '20',
    };

    if (cidade.trim().isNotEmpty) {
      parametros['cidade'] = cidade.trim();
    }
    if (superficie != null) {
      parametros['tipo_piso'] = superficie.api;
    }

    final url = Uri.base.resolve('/api/quadras').replace(
      queryParameters: parametros,
    );
    final resposta = await http.get(url).timeout(
      const Duration(seconds: 10),
    );

    if (resposta.statusCode != 200) {
      throw Exception(
        'Erro ao buscar quadras (HTTP ${resposta.statusCode}).',
      );
    }

    final dados = jsonDecode(
      utf8.decode(resposta.bodyBytes),
    );

    if (dados is! Map<String, dynamic> || dados['itens'] is! List) {
      throw const FormatException(
        'Resposta inválida ao consultar as quadras.',
      );
    }

    final itens = dados['itens'] as List;
    return itens.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException(
          'Dados de quadra inválidos.',
        );
      }
      return item;
    }).toList();
  }

  Future<List<Map<String, dynamic>>> listarMinhasQuadras() async {
    final parametros = <String, String>{
      'pagina': '1',
      'por_pagina': '20',
    };
    final url = Uri.base.resolve('/api/quadras/minhas').replace(
      queryParameters: parametros,
    );
    final resposta = await http.get(url).timeout(
      const Duration(seconds: 10),
    );
    if (resposta.statusCode == 401) {
      throw Exception(
        'Sua sessão expirou. Faça login novamente.',
      );
    }
    if (resposta.statusCode == 403) {
      throw Exception(
        'Você não tem permissão para consultar estas quadras.',
      );
    }
    if (resposta.statusCode != 200) {
      throw Exception(
        'Erro ao consultar suas quadras '
        '(HTTP ${resposta.statusCode}).',
      );
    }
    final dados = jsonDecode(
      utf8.decode(resposta.bodyBytes),
    );
    if (dados is! Map<String, dynamic> || dados['itens'] is! List) {
      throw const FormatException(
        'Resposta inválida ao consultar suas quadras.',
      );
    }

    final itens = dados['itens'] as List;
    return itens.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException(
          'Dados de quadra inválidos.',
        );
      }
      return item;
    }).toList();
  }
}