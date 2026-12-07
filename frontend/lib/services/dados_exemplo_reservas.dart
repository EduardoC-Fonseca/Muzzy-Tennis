/// Reservas de exemplo para testar a consulta e a avaliação sem o backend
/// (`--dart-define=DADOS_EXEMPLO=true`). Códigos:
/// - `MZ-AVALIAR1`: concluída e ainda sem avaliação (mostra o formulário);
/// - `MZ-AVALIADO`: concluída e já avaliada (mostra a avaliação feita);
/// - `MZ-FUTURA01`: confirmada, com o horário ainda por vir (avaliação bloqueada).
library;

import 'package:muzzi_tennis/models/reserva.dart';
import 'package:muzzi_tennis/services/dados_exemplo_quadras.dart';
import 'package:muzzi_tennis/services/reservas_service.dart';

class DadosExemploReservas {
  DadosExemploReservas._();

  static const _atraso = Duration(milliseconds: 400);

  /// Avaliações feitas nesta sessão do app, por código.
  static final Map<String, Map<String, dynamic>> _avaliacoesFeitas = {
    'MZ-AVALIADO': {
      'id': 90, 'nota': 5, 'comentario': 'Quadra impecável e atendimento ótimo.',
      'autor': 'Eduardo C.', 'data_reserva': '2026-11-29',
      'criado_em': '2026-11-30T09:12:00-03:00',
    },
  };

  static String _data(DateTime data) =>
      '${data.year}-${data.month.toString().padLeft(2, '0')}-${data.day.toString().padLeft(2, '0')}';

  static Map<String, dynamic> _reserva(String codigo) {
    final hoje = DateTime.now();
    final futura = codigo == 'MZ-FUTURA01';
    final dia = futura
        ? DateTime(hoje.year, hoje.month, hoje.day + 3)
        : DateTime(hoje.year, hoje.month, hoje.day - 2);
    final avaliacao = _avaliacoesFeitas[codigo];
    return {
      'codigo': codigo,
      'status': futura ? 'confirmada' : 'concluida',
      'quantidade_jogadores': 2,
      'valor_total': '80.00',
      'observacoes': null,
      'quadra': {
        'id': 1, 'nome': 'Arena Monlevade Tênis', 'endereco': 'Avenida Wilson Alvarenga',
        'numero': '1200', 'bairro': 'Carneirinhos', 'cidade': 'João Monlevade', 'estado': 'MG',
      },
      'horario': {'id': 7, 'data': _data(dia), 'hora_inicio': '18:00', 'hora_fim': '19:00'},
      'cliente': {'nome': 'Cliente Exemplo', 'email': 'cliente@exemplo.com', 'telefone': null},
      'avaliacao': avaliacao,
      'avaliacao_permitida': !futura && avaliacao == null,
    };
  }

  static bool _existe(String codigo) =>
      const {'MZ-AVALIAR1', 'MZ-AVALIADO', 'MZ-FUTURA01'}.contains(codigo);

  static Future<Reserva> consultar(String codigo) async {
    await Future<void>.delayed(_atraso);
    final normalizado = codigo.trim().toUpperCase();
    if (!_existe(normalizado)) {
      throw const ReservaApiException(
        statusCode: 404,
        code: 'RESERVA_NAO_ENCONTRADA',
        mensagem: 'Reserva não encontrada.',
      );
    }
    return Reserva.fromJson(_reserva(normalizado));
  }

  static Future<ResultadoAvaliacao> avaliar(
    String codigo, {
    required int nota,
    required String comentario,
  }) async {
    await Future<void>.delayed(_atraso);
    final normalizado = codigo.trim().toUpperCase();
    if (!_existe(normalizado)) {
      throw const ReservaApiException(
        statusCode: 404,
        code: 'RESERVA_NAO_ENCONTRADA',
        mensagem: 'Reserva não encontrada.',
      );
    }
    if (normalizado == 'MZ-FUTURA01') {
      throw const ReservaApiException(
        statusCode: 422,
        code: 'AVALIACAO_NAO_PERMITIDA',
        mensagem: 'Só quem utilizou a quadra pode avaliar. A reserva ainda não foi concluída.',
      );
    }
    if (_avaliacoesFeitas.containsKey(normalizado)) {
      throw const ReservaApiException(
        statusCode: 409,
        code: 'AVALIACAO_JA_REALIZADA',
        mensagem: 'Esta reserva já foi avaliada.',
      );
    }
    final avaliacao = <String, dynamic>{
      'id': 100 + _avaliacoesFeitas.length,
      'nota': nota,
      'comentario': comentario.isEmpty ? null : comentario,
      'autor': 'Cliente E.',
      'data_reserva': _reserva(normalizado)['horario']['data'],
      'criado_em': DateTime.now().toIso8601String(),
    };
    _avaliacoesFeitas[normalizado] = avaliacao;
    final resumo = DadosExemploQuadras.registrarAvaliacao(1, avaliacao);
    return ResultadoAvaliacao.fromJson({
      'avaliacao': avaliacao,
      'quadra': {'id': 1, 'nome': 'Arena Monlevade Tênis', ...resumo},
    });
  }
}
