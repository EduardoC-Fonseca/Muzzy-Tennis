import 'dart:convert';
import 'package:http/http.dart' as http;

class AdminReservasService {
  Future<Map<String, dynamic>> listarReservas({
    String nome = '',
    String? status,
    String? dataInicio,
    String? dataFim,
    int pagina = 1,
    int porPagina = 20,
  }) async {
    final parametros = <String, String>{
      'pagina': pagina.toString(),
      'por_pagina': porPagina.toString(),
    };

    if (nome.trim().isNotEmpty) {
      parametros['nome'] = nome.trim();
    }

    if (status != null && status.isNotEmpty) {
      parametros['status'] = status;
    }

    if (dataInicio != null && dataInicio.isNotEmpty) {
      parametros['data_inicio'] = dataInicio;
    }

    if (dataFim != null && dataFim.isNotEmpty) {
      parametros['data_fim'] = dataFim;
    }

    final url = Uri.base.resolve('/api/admin/reservas').replace(
      queryParameters: parametros,
    );

    final resposta = await http.get(url).timeout(
      const Duration(seconds: 10),
    );

    if (resposta.statusCode == 401) {
      throw Exception('Sua sessão expirou. Faça login novamente.');
    }

    if (resposta.statusCode == 403) {
      throw Exception('Você não possui permissão para visualizar as reservas.');
    }

    if (resposta.statusCode == 422) {
      throw Exception('Filtros inválidos. Verifique os parâmetros da pesquisa.');
    }

    if (resposta.statusCode != 200) {
      throw Exception('Erro ao consultar reservas (HTTP ${resposta.statusCode}).');
    }

    final dados = jsonDecode(utf8.decode(resposta.bodyBytes));

    if (dados is! Map<String, dynamic>) {
      throw const FormatException('Resposta inválida ao consultar reservas.');
    }

    if (dados['itens'] is! List ||
        dados['total'] is! int ||
        dados['pagina'] is! int ||
        dados['total_paginas'] is! int) {
      throw const FormatException('Dados de paginação inválidos.');
    }

    final itens = (dados['itens'] as List).map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Dados de reserva inválidos.');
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
}
