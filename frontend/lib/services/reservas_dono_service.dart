import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:muzzi_tennis/models/reserva.dart';
import 'package:muzzi_tennis/services/dados_exemplo_quadras.dart';
import 'package:muzzi_tennis/services/dados_exemplo_reservas.dart';
import 'package:muzzi_tennis/services/quadras_service.dart' show formatarDataApi;

/// Filtros de `GET /quadras/minhas/reservas` (contrato 6.17).
class FiltroReservasDono {
  final String nomeQuadra;
  final StatusReserva? status;
  final DateTime? dataInicio;
  final DateTime? dataFim;

  const FiltroReservasDono({this.nomeQuadra = '', this.status, this.dataInicio, this.dataFim});
}

/// Reservas das quadras do dono logado (tarefas 34 e 61; contrato 6.17 e 7.15).
class ReservasDonoService {
  Future<PaginaReservas> listar(FiltroReservasDono filtro, {int pagina = 1, int porPagina = 20}) async {
    if (usarDadosExemplo) {
      return DadosExemploReservas.reservasDoDono(filtro, pagina: pagina, porPagina: porPagina);
    }
    final parametros = <String, String>{
      if (filtro.nomeQuadra.trim().isNotEmpty) 'nome': filtro.nomeQuadra.trim(),
      if (filtro.status != null) 'status': filtro.status!.api,
      if (filtro.dataInicio != null) 'data_inicio': formatarDataApi(filtro.dataInicio!),
      if (filtro.dataFim != null) 'data_fim': formatarDataApi(filtro.dataFim!),
      'pagina': '$pagina',
      'por_pagina': '$porPagina',
    };
    final url = Uri.base.resolve('/api/quadras/minhas/reservas').replace(queryParameters: parametros);

    final http.Response resposta;
    try {
      resposta = await http.get(url).timeout(const Duration(seconds: 10));
    } catch (_) {
      throw Exception('Não foi possível falar com o servidor. Tente novamente.');
    }
    Object? dados;
    try {
      dados = jsonDecode(utf8.decode(resposta.bodyBytes));
    } on FormatException {
      dados = null;
    }
    final erro = dados is Map<String, dynamic> ? dados : const <String, dynamic>{};
    switch (resposta.statusCode) {
      case 200:
        if (dados is Map<String, dynamic>) return PaginaReservas.fromJson(dados);
        throw Exception('Resposta inválida do servidor.');
      case 401:
        throw Exception('Sua sessão expirou. Faça login novamente.');
      case 403:
        throw Exception((erro['detail'] as String?) ?? 'Só donos de quadra podem ver estas reservas.');
      case 422:
        throw Exception(erro['code'] == 'PERIODO_INVALIDO'
            ? 'A data final não pode ser antes da data inicial.'
            : (erro['detail'] as String?) ?? 'Filtro inválido.');
      default:
        throw Exception('Erro ao consultar as reservas (HTTP ${resposta.statusCode}).');
    }
  }
}
