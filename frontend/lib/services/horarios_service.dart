import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:muzzi_tennis/models/quadra.dart';
import 'package:muzzi_tennis/services/auth_service.dart';
import 'package:muzzi_tennis/services/dados_exemplo_quadras.dart';
import 'package:muzzi_tennis/services/quadras_service.dart' show formatarDataApi;

/// Erro das rotas de horários (`{detail, code}`), com os erros por campo do
/// `422 VALIDACAO`. `statusCode` 0 indica falha de comunicação.
class HorarioApiException implements Exception {
  final int statusCode;
  final String? code;
  final String mensagem;
  final Map<String, String> erros;

  const HorarioApiException({
    required this.statusCode,
    required this.mensagem,
    this.code,
    this.erros = const {},
  });

  @override
  String toString() => mensagem;
}

/// Gerenciamento dos horários da quadra pelo dono (tarefa 60; contrato 6.11 e 7.7).
class HorariosService {
  static const _timeout = Duration(seconds: 15);

  Uri _url(int quadraId, [String resto = '']) => Uri.base.resolve('/api/quadras/$quadraId/horarios$resto');

  String _hhmm(int minutos) =>
      '${(minutos ~/ 60).toString().padLeft(2, '0')}:${(minutos % 60).toString().padLeft(2, '0')}';

  /// `GET /quadras/{id}/horarios` como dono: todos os status, inclusive passados.
  Future<List<HorarioQuadra>> listar(
    int quadraId, {
    required DateTime inicio,
    required DateTime fim,
  }) async {
    if (usarDadosExemplo) {
      return _exemplo(() => DadosExemploQuadras.horariosDoDono(quadraId, inicio: inicio, fim: fim));
    }
    final url = _url(quadraId).replace(queryParameters: {
      'data_inicio': formatarDataApi(inicio),
      'data_fim': formatarDataApi(fim),
    });
    final dados = await _enviar(() => http.get(url), sucesso: 200);
    if (dados is! List) throw const HorarioApiException(statusCode: 200, mensagem: 'Resposta inválida do servidor.');
    return dados.cast<Map<String, dynamic>>().map(HorarioQuadra.fromJson).toList();
  }

  /// `POST /quadras/{id}/horarios`: cria horários de 1 hora em lote. Os que já
  /// existem, se sobrepõem ou já passaram voltam em `ignorados`.
  Future<ResultadoGeracaoHorarios> gerar(
    int quadraId, {
    required DateTime dataInicio,
    required DateTime dataFim,
    required Set<int> diasSemana,
    required int minutoAbertura,
    required int minutoFechamento,
    double? preco,
  }) async {
    if (usarDadosExemplo) {
      final dados = await _exemplo(() => DadosExemploQuadras.gerarHorarios(
            quadraId,
            dataInicio: dataInicio,
            dataFim: dataFim,
            diasSemana: diasSemana,
            minutoAbertura: minutoAbertura,
            minutoFechamento: minutoFechamento,
            preco: preco,
          ));
      return ResultadoGeracaoHorarios.fromJson(dados);
    }
    final corpo = {
      'data_inicio': formatarDataApi(dataInicio),
      'data_fim': formatarDataApi(dataFim),
      'dias_semana': (diasSemana.toList()..sort()),
      'hora_abertura': _hhmm(minutoAbertura),
      'hora_fechamento': _hhmm(minutoFechamento),
      if (preco != null) 'preco': preco,
    };
    final csrf = await _csrf();
    final dados = await _enviar(
      () => http.post(_url(quadraId), headers: _cabecalhos(csrf), body: jsonEncode(corpo)),
      sucesso: 201,
    );
    return ResultadoGeracaoHorarios.fromJson(dados as Map<String, dynamic>);
  }

  /// `PATCH /quadras/{id}/horarios/{horario_id}`: bloquear (`status: bloqueado`),
  /// desbloquear (`disponivel`) ou mudar o preço. [limparPreco] volta ao preço da quadra.
  Future<HorarioQuadra> alterar(
    int quadraId,
    int horarioId, {
    String? status,
    double? preco,
    bool limparPreco = false,
  }) async {
    if (usarDadosExemplo) {
      return _exemplo(() => DadosExemploQuadras.alterarHorario(
            quadraId,
            horarioId,
            status: status,
            preco: preco,
            limparPreco: limparPreco,
          ));
    }
    final corpo = <String, Object?>{
      if (status != null) 'status': status,
      if (limparPreco) 'preco': null else if (preco != null) 'preco': preco,
    };
    final csrf = await _csrf();
    final dados = await _enviar(
      () => http.patch(_url(quadraId, '/$horarioId'), headers: _cabecalhos(csrf), body: jsonEncode(corpo)),
      sucesso: 200,
    );
    return HorarioQuadra.fromJson(dados as Map<String, dynamic>);
  }

  /// `DELETE /quadras/{id}/horarios/{horario_id}`: só horário livre e futuro, sem
  /// reservas no histórico (`409 HORARIO_COM_HISTORICO`: bloqueie em vez de remover).
  Future<void> remover(int quadraId, int horarioId) async {
    if (usarDadosExemplo) {
      return _exemplo(() => DadosExemploQuadras.removerHorario(quadraId, horarioId));
    }
    final csrf = await _csrf();
    await _enviar(
      () => http.delete(_url(quadraId, '/$horarioId'), headers: {'X-CSRF-Token': csrf}),
      sucesso: 204,
    );
  }

  // --------------------------------------------------------------- apoio

  Map<String, String> _cabecalhos(String csrf) => {'Content-Type': 'application/json', 'X-CSRF-Token': csrf};

  Future<String> _csrf() async {
    try {
      return await AuthService().obterTokenCsrf();
    } catch (_) {
      throw const HorarioApiException(statusCode: 401, mensagem: 'Sua sessão expirou. Faça login novamente.');
    }
  }

  Future<T> _exemplo<T>(Future<T> Function() acao) async {
    try {
      return await acao();
    } catch (erro) {
      final lido = lerErroExemplo(erro);
      if (lido == null) rethrow;
      throw HorarioApiException(statusCode: lido.statusCode, code: lido.code, mensagem: lido.mensagem);
    }
  }

  Future<Object?> _enviar(Future<http.Response> Function() requisicao, {required int sucesso}) async {
    final http.Response resposta;
    try {
      resposta = await requisicao().timeout(_timeout);
    } catch (_) {
      throw const HorarioApiException(
        statusCode: 0,
        mensagem: 'Não foi possível falar com o servidor. Tente novamente.',
      );
    }
    Object? dados;
    if (resposta.bodyBytes.isNotEmpty) {
      try {
        dados = jsonDecode(utf8.decode(resposta.bodyBytes));
      } on FormatException {
        dados = null;
      }
    }
    if (resposta.statusCode == sucesso) return dados;

    final erro = dados is Map<String, dynamic> ? dados : const <String, dynamic>{};
    final erros = <String, String>{};
    final lista = erro['erros'];
    if (lista is List) {
      for (final item in lista.whereType<Map>()) {
        final campo = item['campo'];
        final mensagem = item['mensagem'];
        if (campo is String && mensagem is String) erros[campo] = mensagem;
      }
    }
    final mensagem = switch (resposta.statusCode) {
      401 => 'Sua sessão expirou. Faça login novamente.',
      403 => (erro['detail'] as String?) ?? 'Você não tem permissão para gerenciar esta quadra.',
      _ => (erro['detail'] as String?) ?? 'Erro ao processar os horários (HTTP ${resposta.statusCode}).',
    };
    throw HorarioApiException(
      statusCode: resposta.statusCode,
      code: erro['code'] as String?,
      mensagem: erros.isEmpty ? mensagem : '$mensagem ${erros.values.join(' ')}',
      erros: erros,
    );
  }
}
