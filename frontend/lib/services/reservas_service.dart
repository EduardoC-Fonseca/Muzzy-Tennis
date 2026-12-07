import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:muzzi_tennis/models/reserva.dart';

/// Erro devolvido pela API de reservas (`{detail, code}`) ou falha de comunicação
/// (`statusCode` 0).
class ReservaApiException implements Exception {
  final int statusCode;
  final String? code;
  final String mensagem;

  const ReservaApiException({
    required this.statusCode,
    required this.mensagem,
    this.code,
  });

  static const mensagemSemConexao =
      'Não foi possível falar com o servidor. Tente novamente.';

  @override
  String toString() => mensagem;
}

/// Consulta e cancelamento da reserva pelo cliente, sem login (contrato 6.14).
/// A API identifica a reserva só pelo código.
class ReservasService {
  ReservasService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _timeout = Duration(seconds: 10);

  /// `GET /reservas/{codigo}`: o código da reserva basta, sem login.
  Future<Reserva> consultar(String codigo) async {
    final dados = await _enviar(() => _client.get(_url(codigo)), sucesso: 200);
    return Reserva.fromJson(dados);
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
      final erro = dados is Map<String, dynamic> ? dados : const {};
      throw ReservaApiException(
        statusCode: resposta.statusCode,
        code: erro['code'] as String?,
        mensagem: (erro['detail'] as String?) ??
            'Erro ao processar a reserva (HTTP ${resposta.statusCode}).',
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
