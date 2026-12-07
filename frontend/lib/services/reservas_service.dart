import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:muzzi_tennis/models/reserva.dart';
import 'package:muzzi_tennis/services/dados_exemplo_quadras.dart';
import 'package:muzzi_tennis/services/dados_exemplo_reservas.dart';

/// Erro devolvido pela API de reservas (`{detail, code}`) ou falha de comunicação
/// (`statusCode` 0).
class ReservaApiException implements Exception {
  final int statusCode;
  final String? code;
  final String mensagem;

  /// Erros por campo do `422 VALIDACAO` (contrato 4.1), ex.: `{'email': 'E-mail inválido.'}`.
  final Map<String, String> erros;

  /// Corpo completo do erro, para campos extras como `limite_jogadores`.
  final Map<String, dynamic> dados;

  const ReservaApiException({
    required this.statusCode,
    required this.mensagem,
    this.code,
    this.erros = const {},
    this.dados = const {},
  });

  static const mensagemSemConexao =
      'Não foi possível falar com o servidor. Tente novamente.';

  @override
  String toString() => mensagem;
}

/// Consulta, cancelamento e avaliação da reserva pelo cliente, sem login
/// (contrato 6.14, 6.16 e 6.20).
/// A API identifica a reserva só pelo código.
class ReservasService {
  ReservasService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _timeout = Duration(seconds: 10);

  /// `GET /reservas/{codigo}`: o código da reserva basta, sem login.
  Future<Reserva> consultar(String codigo) async {
    if (usarDadosExemplo) return DadosExemploReservas.consultar(codigo);
    final dados = await _enviar(() => _client.get(_url(codigo)), sucesso: 200);
    return Reserva.fromJson(dados);
  }

  /// `POST /reservas` (contrato 6.12): cria a reserva, que nasce aguardando
  /// pagamento e já ocupa o horário até `expira_em`.
  Future<Reserva> criar(NovaReserva nova) async {
    if (usarDadosExemplo) return DadosExemploReservas.criar(nova);
    final dados = await _enviar(
      () => _client.post(
        Uri.base.resolve('/api/reservas'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(nova.toJson()),
      ),
      sucesso: 201,
    );
    return Reserva.fromJson(dados);
  }

  /// `POST /reservas/{codigo}/pagamento` (contrato 6.13). O pagamento é simulado:
  /// com [simularRecusa], a API responde `402 PAGAMENTO_RECUSADO` (CT13).
  Future<ResultadoPagamento> pagar(
    String codigo, {
    required MetodoPagamento metodo,
    bool simularRecusa = false,
  }) async {
    if (usarDadosExemplo) {
      return DadosExemploReservas.pagar(codigo, metodo: metodo, simularRecusa: simularRecusa);
    }
    final dados = await _enviar(
      () => _client.post(
        Uri.parse('${_url(codigo)}/pagamento'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'metodo': metodo.api,
          'resultado_simulado': simularRecusa ? 'recusado' : 'aprovado',
        }),
      ),
      sucesso: 201,
    );
    return ResultadoPagamento.fromJson(dados);
  }

  /// `POST /reservas/{codigo}/cancelamento`.
  Future<CancelamentoResultado> cancelar(String codigo, {String? motivo}) async {
    final motivoLimpo = motivo?.trim() ?? '';
    final corpo = <String, String>{
      if (motivoLimpo.isNotEmpty) 'motivo': motivoLimpo,
    };
    final dados = await _enviar(
      () => _client.post(
        Uri.parse('${_url(codigo)}/cancelamento'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(corpo),
      ),
      sucesso: 201,
    );
    return CancelamentoResultado.fromJson(dados);
  }

  /// `POST /reservas/{codigo}/avaliacao` (contrato 6.20): nota de 1 a 5 e
  /// comentário opcional de até 300 caracteres.
  Future<ResultadoAvaliacao> avaliar(
    String codigo, {
    required int nota,
    String? comentario,
  }) async {
    final comentarioLimpo = comentario?.trim() ?? '';
    if (usarDadosExemplo) {
      return DadosExemploReservas.avaliar(codigo, nota: nota, comentario: comentarioLimpo);
    }
    final corpo = <String, Object>{
      'nota': nota,
      if (comentarioLimpo.isNotEmpty) 'comentario': comentarioLimpo,
    };
    final dados = await _enviar(
      () => _client.post(
        Uri.parse('${_url(codigo)}/avaliacao'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(corpo),
      ),
      sucesso: 201,
    );
    return ResultadoAvaliacao.fromJson(dados);
  }

  Uri _url(String codigo) {
    final normalizado = Uri.encodeComponent(codigo.trim().toUpperCase());
    return Uri.base.resolve('/api/reservas/$normalizado');
  }

  Future<Map<String, dynamic>> _enviar(
    Future<http.Response> Function() requisicao, {
    required int sucesso,
  }) async {
    final http.Response resposta;
    try {
      resposta = await requisicao().timeout(_timeout);
    } catch (_) {
      throw const ReservaApiException(
        statusCode: 0,
        mensagem: ReservaApiException.mensagemSemConexao,
      );
    }

    Object? dados;
    try {
      dados = jsonDecode(utf8.decode(resposta.bodyBytes));
    } on FormatException {
      dados = null;
    }

    if (resposta.statusCode != sucesso) {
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
      throw ReservaApiException(
        statusCode: resposta.statusCode,
        code: erro['code'] as String?,
        mensagem: (erro['detail'] as String?) ??
            'Erro ao processar a reserva (HTTP ${resposta.statusCode}).',
        erros: erros,
        dados: erro,
      );
    }
    if (dados is! Map<String, dynamic>) {
      throw ReservaApiException(
        statusCode: resposta.statusCode,
        mensagem: 'Resposta inválida do servidor.',
      );
    }
    return dados;
  }
}
