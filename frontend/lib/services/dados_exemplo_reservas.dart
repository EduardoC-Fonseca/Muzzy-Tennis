/// Reservas de exemplo para testar a consulta e a avaliação sem o backend
/// (`--dart-define=DADOS_EXEMPLO=true`). Códigos:
/// - `MZ-AVALIAR1`: concluída e ainda sem avaliação (mostra o formulário);
/// - `MZ-AVALIADO`: concluída e já avaliada (mostra a avaliação feita);
/// - `MZ-FUTURA01`: confirmada, com o horário ainda por vir (avaliação bloqueada).
///
/// Reservas feitas no formulário também ficam guardadas enquanto o app estiver
/// aberto: dá para pagar, consultar e ver o horário sumir da disponibilidade.
library;

import 'dart:math';

import 'package:muzzi_tennis/models/reserva.dart';
import 'package:muzzi_tennis/services/dados_exemplo_quadras.dart';
import 'package:muzzi_tennis/services/reservas_dono_service.dart';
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

  // ------------------------------------------------ reservas do formulário

  static const _prazoPagamento = Duration(minutes: 60);
  static const _limitePorDia = 2;
  static final _aleatorio = Random();

  /// Reservas criadas nesta sessão, por código, no formato `ReservaPublica`.
  static final Map<String, Map<String, dynamic>> _criadas = {};

  /// Horário de cada reserva criada, para liberar quando ela expira.
  static final Map<String, int> _horarioDaReserva = {};

  static String _novoCodigo() {
    // Sem letras e números fáceis de confundir (0/O, 1/I/L), como a API.
    const alfabeto = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
    String codigo;
    do {
      codigo = 'MZ-${List.generate(8, (_) => alfabeto[_aleatorio.nextInt(alfabeto.length)]).join()}';
    } while (_criadas.containsKey(codigo));
    return codigo;
  }

  /// Expira a reserva não paga cujo prazo venceu e libera o horário.
  static void _expirarSeVenceu(String codigo) {
    final reserva = _criadas[codigo];
    if (reserva == null || reserva['status'] != 'aguardando_pagamento') return;
    final prazo = DateTime.parse(reserva['expira_em'] as String);
    if (DateTime.now().isBefore(prazo)) return;
    reserva['status'] = 'expirada';
    final horario = _horarioDaReserva[codigo];
    if (horario != null) DadosExemploQuadras.liberarHorario(horario);
  }

  static Future<Reserva> criar(NovaReserva nova) async {
    await Future<void>.delayed(_atraso);
    final quadra = DadosExemploQuadras.quadraBruta(nova.quadraId);
    final horario = DadosExemploQuadras.horarioLivre(nova.horarioId);
    if (quadra == null || horario == null) {
      throw const ReservaApiException(
        statusCode: 409,
        code: 'HORARIO_INDISPONIVEL',
        mensagem: 'Este horário acabou de ser reservado. Escolha outro.',
      );
    }
    final limite = quadra['limite_jogadores'] as int;
    if (nova.quantidadeJogadores > limite) {
      throw ReservaApiException(
        statusCode: 422,
        code: 'LIMITE_JOGADORES_EXCEDIDO',
        mensagem: 'Esta quadra permite no máximo $limite jogadores.',
        dados: {'limite_jogadores': limite},
      );
    }
    final email = nova.email.trim().toLowerCase();
    final data = _data(horario.data);
    final noMesmoDia = _criadas.values.where((r) =>
        (r['cliente'] as Map)['email'] == email &&
        (r['horario'] as Map)['data'] == data &&
        const {'aguardando_pagamento', 'confirmada', 'concluida'}.contains(r['status']));
    if (noMesmoDia.length >= _limitePorDia) {
      throw const ReservaApiException(
        statusCode: 422,
        code: 'LIMITE_RESERVAS_DIA',
        mensagem: 'Você já tem 2 reservas ativas nesta data. Esse é o limite por dia.',
        dados: {'limite': _limitePorDia},
      );
    }

    final dadosNova = nova.toJson();
    final codigo = _novoCodigo();
    final agora = DateTime.now();
    _criadas[codigo] = {
      'codigo': codigo,
      'status': 'aguardando_pagamento',
      'quantidade_jogadores': nova.quantidadeJogadores,
      'valor_total': horario.precoEfetivo,
      'observacoes': dadosNova['observacoes'],
      'expira_em': agora.add(_prazoPagamento).toIso8601String(),
      'confirmada_em': null,
      'criado_em': agora.toIso8601String(),
      'quadra': {
        'id': quadra['id'], 'nome': quadra['nome'], 'endereco': quadra['endereco'],
        'numero': quadra['numero'], 'bairro': quadra['bairro'],
        'cidade': quadra['cidade'], 'estado': quadra['estado'],
      },
      'horario': {
        'id': horario.id, 'data': data,
        'hora_inicio': horario.horaInicio, 'hora_fim': horario.horaFim,
      },
      'cliente': {'nome': dadosNova['nome'], 'email': email, 'telefone': dadosNova['telefone']},
      'avaliacao': null,
      'avaliacao_permitida': false,
    };
    _horarioDaReserva[codigo] = horario.id;
    DadosExemploQuadras.ocuparHorario(horario.id);
    return Reserva.fromJson(_criadas[codigo]!);
  }

  static Future<ResultadoPagamento> pagar(
    String codigo, {
    required MetodoPagamento metodo,
    required bool simularRecusa,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    final normalizado = codigo.trim().toUpperCase();
    _expirarSeVenceu(normalizado);
    final reserva = _criadas[normalizado];
    if (reserva == null) {
      throw const ReservaApiException(
        statusCode: 404,
        code: 'RESERVA_NAO_ENCONTRADA',
        mensagem: 'Reserva não encontrada.',
      );
    }
    switch (reserva['status']) {
      case 'expirada':
        throw const ReservaApiException(
          statusCode: 409,
          code: 'RESERVA_EXPIRADA',
          mensagem: 'O prazo para pagar terminou e o horário foi liberado. Faça uma nova reserva.',
        );
      case 'confirmada':
        throw const ReservaApiException(
          statusCode: 409,
          code: 'RESERVA_JA_CONFIRMADA',
          mensagem: 'Esta reserva já está paga.',
        );
    }
    if (simularRecusa) {
      throw ReservaApiException(
        statusCode: 402,
        code: 'PAGAMENTO_RECUSADO',
        mensagem: 'O pagamento não foi aprovado e a reserva não foi confirmada. Tente '
            'novamente ou use outro método antes do fim do prazo.',
        dados: {'motivo': 'Pagamento recusado pela operadora (simulação).', 'expira_em': reserva['expira_em']},
      );
    }
    final agora = DateTime.now().toIso8601String();
    reserva['status'] = 'confirmada';
    reserva['confirmada_em'] = agora;
    final transacao = 'SIM-${List.generate(12, (_) => _aleatorio.nextInt(16).toRadixString(16)).join().toUpperCase()}';
    return ResultadoPagamento.fromJson({
      'pagamento': {
        'codigo_transacao': transacao, 'metodo': metodo.api, 'valor': reserva['valor_total'],
        'status': 'pago', 'pago_em': agora, 'criado_em': agora,
      },
      'reserva': reserva,
    });
  }

  // ------------------------------------------------------ reservas do dono

  /// Lista do dono no modo de exemplo: as reservas fixas e as feitas no formulário.
  static Future<PaginaReservas> reservasDoDono(
    FiltroReservasDono filtro, {
    required int pagina,
    required int porPagina,
  }) async {
    await Future<void>.delayed(_atraso);
    for (final codigo in _criadas.keys) {
      _expirarSeVenceu(codigo);
    }
    final todas = [
      for (final codigo in const ['MZ-AVALIAR1', 'MZ-AVALIADO', 'MZ-FUTURA01']) _reserva(codigo),
      ..._criadas.values,
    ].map(Reserva.fromJson);

    final palavras = filtro.nomeQuadra.toLowerCase().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    DateTime? soData(DateTime? d) => d == null ? null : DateTime(d.year, d.month, d.day);
    final inicio = soData(filtro.dataInicio);
    final fim = soData(filtro.dataFim);
    final filtradas = todas.where((r) {
      final nome = r.quadraNome.toLowerCase();
      if (!palavras.every(nome.contains)) return false;
      if (filtro.status != null && r.status != filtro.status) return false;
      if (inicio != null && r.data.isBefore(inicio)) return false;
      if (fim != null && r.data.isAfter(fim)) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.inicio.compareTo(b.inicio));

    final total = filtradas.length;
    return PaginaReservas(
      itens: filtradas.skip((pagina - 1) * porPagina).take(porPagina).toList(),
      total: total,
      pagina: pagina,
      totalPaginas: total == 0 ? 0 : (total / porPagina).ceil(),
    );
  }

  // --------------------------------------------------------------- consulta

  static Future<Reserva> consultar(String codigo) async {
    await Future<void>.delayed(_atraso);
    final normalizado = codigo.trim().toUpperCase();
    _expirarSeVenceu(normalizado);
    final criada = _criadas[normalizado];
    if (criada != null) return Reserva.fromJson(criada);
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
