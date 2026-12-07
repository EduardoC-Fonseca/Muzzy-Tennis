/// Reserva como a API a devolve (`ReservaPublica`, contrato 6.12) e as regras de
/// exibição do cancelamento (contrato 6.14 e 7.12).
library;

import 'package:muzzi_tennis/models/quadra.dart';

/// Antecedência mínima para cancelar uma reserva confirmada. A API faz a mesma
/// verificação: aqui serve só para esconder o botão de cancelar.
const int antecedenciaCancelamentoHoras = 24;

enum StatusReserva {
  aguardandoPagamento('aguardando_pagamento', 'Aguardando pagamento'),
  confirmada('confirmada', 'Confirmada'),
  cancelada('cancelada', 'Cancelada'),
  expirada('expirada', 'Expirada'),
  concluida('concluida', 'Concluída');

  const StatusReserva(this.api, this.rotulo);

  final String api;
  final String rotulo;

  static StatusReserva fromApi(String valor) {
    return StatusReserva.values.firstWhere(
      (status) => status.api == valor,
      orElse: () => throw FormatException('Status de reserva inválido: $valor'),
    );
  }
}

class Reserva {
  final String codigo;
  final StatusReserva status;
  final int quantidadeJogadores;
  final double valorTotal;
  final String? observacoes;
  final String quadraNome;
  final String quadraEndereco;
  final DateTime data;
  final String horaInicio;
  final String horaFim;
  final String clienteNome;
  final String clienteEmail;
  final String? clienteTelefone;
  final int? quadraId;

  /// Prazo para pagar a reserva aguardando pagamento, no horário local.
  final DateTime? expiraEm;

  /// Avaliação já feita pelo cliente (contrato 6.16), ou `null`.
  final Avaliacao? avaliacao;

  /// Se o formulário de avaliação pode aparecer: reserva concluída, sem
  /// avaliação e de cliente ativo. É a mesma regra da API.
  final bool avaliacaoPermitida;

  const Reserva({
    required this.codigo,
    required this.status,
    required this.quantidadeJogadores,
    required this.valorTotal,
    required this.observacoes,
    required this.quadraNome,
    required this.quadraEndereco,
    required this.data,
    required this.horaInicio,
    required this.horaFim,
    required this.clienteNome,
    required this.clienteEmail,
    this.clienteTelefone,
    this.quadraId,
    this.expiraEm,
    this.avaliacao,
    this.avaliacaoPermitida = false,
  });

  factory Reserva.fromJson(Map<String, dynamic> json) {
    final quadra = json['quadra'] as Map<String, dynamic>;
    final horario = json['horario'] as Map<String, dynamic>;
    final cliente = json['cliente'] as Map<String, dynamic>;
    final dataHorario = DateTime.parse(horario['data'] as String);

    final rua = [quadra['endereco'], quadra['numero']]
        .whereType<String>()
        .where((parte) => parte.trim().isNotEmpty)
        .join(', ');
    final endereco = '$rua - ${quadra['bairro']}, '
        '${quadra['cidade']}/${quadra['estado']}';

    return Reserva(
      codigo: json['codigo'] as String,
      status: StatusReserva.fromApi(json['status'] as String),
      quantidadeJogadores: json['quantidade_jogadores'] as int,
      valorTotal: lerValor(json['valor_total']),
      observacoes: json['observacoes'] as String?,
      quadraNome: quadra['nome'] as String,
      quadraEndereco: endereco,
      data: DateTime(dataHorario.year, dataHorario.month, dataHorario.day),
      horaInicio: _hhmm(horario['hora_inicio'] as String),
      horaFim: _hhmm(horario['hora_fim'] as String),
      clienteNome: cliente['nome'] as String,
      clienteEmail: cliente['email'] as String,
      clienteTelefone: cliente['telefone'] as String?,
      quadraId: quadra['id'] as int?,
      expiraEm: json['expira_em'] is String
          ? DateTime.tryParse(json['expira_em'] as String)?.toLocal()
          : null,
      avaliacao: json['avaliacao'] is Map<String, dynamic>
          ? Avaliacao.fromJson(json['avaliacao'] as Map<String, dynamic>)
          : null,
      avaliacaoPermitida: json['avaliacao_permitida'] == true,
    );
  }

  /// Início do horário, no horário local da quadra.
  DateTime get inicio {
    final partes = horaInicio.split(':');
    return DateTime(
      data.year,
      data.month,
      data.day,
      int.parse(partes[0]),
      int.parse(partes[1]),
    );
  }

  /// Até quando uma reserva confirmada pode ser cancelada com estorno.
  DateTime? get cancelavelAte {
    if (status != StatusReserva.confirmada) return null;
    return inicio.subtract(const Duration(hours: antecedenciaCancelamentoHoras));
  }

  /// `null` quando a reserva pode ser cancelada; senão, o mesmo código de erro que a
  /// API devolveria no cancelamento.
  String? motivoNaoCancelavel({DateTime? agora}) {
    switch (status) {
      case StatusReserva.aguardandoPagamento:
        return null;
      case StatusReserva.confirmada:
        final momento = agora ?? DateTime.now();
        final antecedencia = inicio.difference(momento);
        return antecedencia >= const Duration(hours: antecedenciaCancelamentoHoras)
            ? null
            : 'PRAZO_CANCELAMENTO_EXCEDIDO';
      case StatusReserva.cancelada:
        return 'RESERVA_CANCELADA';
      case StatusReserva.expirada:
        return 'RESERVA_EXPIRADA';
      case StatusReserva.concluida:
        return 'RESERVA_CONCLUIDA';
    }
  }

  bool podeCancelar({DateTime? agora}) =>
      motivoNaoCancelavel(agora: agora) == null;
}

class CancelamentoResultado {
  final double valorEstorno;
  final Reserva reserva;

  const CancelamentoResultado({
    required this.valorEstorno,
    required this.reserva,
  });

  factory CancelamentoResultado.fromJson(Map<String, dynamic> json) {
    final cancelamento = json['cancelamento'] as Map<String, dynamic>;
    return CancelamentoResultado(
      valorEstorno: lerValor(cancelamento['valor_estorno']),
      reserva: Reserva.fromJson(json['reserva'] as Map<String, dynamic>),
    );
  }
}

/// Fim do horário da reserva. A avaliação só é liberada depois dele.
extension FimDaReserva on Reserva {
  DateTime get fim {
    final partes = horaFim.split(':');
    return DateTime(data.year, data.month, data.day, int.parse(partes[0]), int.parse(partes[1]));
  }
}

/// Página de `GET /quadras/minhas/reservas` (contrato 6.17).
class PaginaReservas {
  final List<Reserva> itens;
  final int total;
  final int pagina;
  final int totalPaginas;

  const PaginaReservas({
    required this.itens,
    required this.total,
    required this.pagina,
    required this.totalPaginas,
  });

  factory PaginaReservas.fromJson(Map<String, dynamic> json) {
    return PaginaReservas(
      itens: ((json['itens'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map(Reserva.fromJson)
          .toList(),
      total: ((json['total'] ?? 0) as num).toInt(),
      pagina: ((json['pagina'] ?? 1) as num).toInt(),
      totalPaginas: ((json['total_paginas'] ?? 0) as num).toInt(),
    );
  }
}

/// Dados enviados em `POST /reservas` (contrato 6.12 e 7.10).
class NovaReserva {
  final int quadraId;
  final int horarioId;
  final int quantidadeJogadores;
  final String nome;
  final String email;
  final String? telefone;
  final String? observacoes;

  const NovaReserva({
    required this.quadraId,
    required this.horarioId,
    required this.quantidadeJogadores,
    required this.nome,
    required this.email,
    this.telefone,
    this.observacoes,
  });

  Map<String, Object> toJson() {
    final telefoneLimpo = telefone?.trim() ?? '';
    final observacoesLimpas = observacoes?.trim() ?? '';
    return {
      'quadra_id': quadraId,
      'horario_id': horarioId,
      'quantidade_jogadores': quantidadeJogadores,
      'nome': nome.trim().split(RegExp(r'\s+')).join(' '),
      'email': email.trim(),
      if (telefoneLimpo.isNotEmpty) 'telefone': telefoneLimpo,
      if (observacoesLimpas.isNotEmpty) 'observacoes': observacoesLimpas,
    };
  }
}

/// Formas de pagamento aceitas pela API (enum `metodo_pagamento`, contrato 6.13).
enum MetodoPagamento {
  pix('pix', 'Pix'),
  cartaoCredito('cartao_credito', 'Cartão de crédito'),
  cartaoDebito('cartao_debito', 'Cartão de débito');

  const MetodoPagamento(this.api, this.rotulo);

  final String api;
  final String rotulo;

  static MetodoPagamento? fromApi(String? valor) {
    for (final metodo in values) {
      if (metodo.api == valor) return metodo;
    }
    return null;
  }
}

/// Resposta de `POST /reservas/{codigo}/pagamento` aprovado (contrato 6.13).
class ResultadoPagamento {
  final Reserva reserva;
  final MetodoPagamento? metodo;
  final String codigoTransacao;
  final double valor;

  const ResultadoPagamento({
    required this.reserva,
    required this.metodo,
    required this.codigoTransacao,
    required this.valor,
  });

  factory ResultadoPagamento.fromJson(Map<String, dynamic> json) {
    final pagamento = json['pagamento'] as Map<String, dynamic>;
    return ResultadoPagamento(
      reserva: Reserva.fromJson(json['reserva'] as Map<String, dynamic>),
      metodo: MetodoPagamento.fromApi(pagamento['metodo'] as String?),
      codigoTransacao: (pagamento['codigo_transacao'] ?? '') as String,
      valor: lerValor(pagamento['valor']),
    );
  }
}

/// Resposta de `POST /reservas/{codigo}/avaliacao` (contrato 6.20): a avaliação
/// publicada e a nota média da quadra já atualizada.
class ResultadoAvaliacao {
  final Avaliacao avaliacao;
  final String quadraNome;
  final double? notaMedia;
  final int totalAvaliacoes;

  const ResultadoAvaliacao({
    required this.avaliacao,
    required this.quadraNome,
    required this.notaMedia,
    required this.totalAvaliacoes,
  });

  factory ResultadoAvaliacao.fromJson(Map<String, dynamic> json) {
    final quadra = json['quadra'] as Map<String, dynamic>;
    final media = quadra['nota_media'];
    return ResultadoAvaliacao(
      avaliacao: Avaliacao.fromJson(json['avaliacao'] as Map<String, dynamic>),
      quadraNome: (quadra['nome'] ?? '') as String,
      notaMedia: media is num ? media.toDouble() : double.tryParse('$media'),
      totalAvaliacoes: ((quadra['total_avaliacoes'] ?? 0) as num).toInt(),
    );
  }
}

/// Explica por que a reserva ainda não pode ser avaliada (contrato 7.17).
String mensagemAvaliacaoIndisponivel(Reserva reserva) {
  switch (reserva.status) {
    case StatusReserva.confirmada:
      return 'A avaliação fica disponível depois do horário da reserva, '
          'a partir de ${formatarDataHora(reserva.fim)}.';
    case StatusReserva.aguardandoPagamento:
      return 'Esta reserva ainda não foi paga. Só quem utilizou a quadra pode avaliar.';
    case StatusReserva.cancelada:
    case StatusReserva.expirada:
      return 'Esta reserva foi ${reserva.status.rotulo.toLowerCase()}. '
          'Só quem utilizou a quadra pode avaliar.';
    case StatusReserva.concluida:
      return 'Não é possível avaliar esta reserva.';
  }
}

/// Texto exibido quando a reserva não pode ser cancelada.
String mensagemNaoCancelavel(String code) {
  switch (code) {
    case 'PRAZO_CANCELAMENTO_EXCEDIDO':
      return 'O prazo para cancelar terminou: o cancelamento só é permitido até '
          '$antecedenciaCancelamentoHoras horas antes do início.';
    case 'RESERVA_CANCELADA':
      return 'Esta reserva já foi cancelada.';
    case 'RESERVA_EXPIRADA':
      return 'O prazo de pagamento terminou e a reserva expirou.';
    case 'RESERVA_CONCLUIDA':
      return 'Esta reserva já foi concluída.';
    default:
      return 'Esta reserva não pode ser cancelada.';
  }
}

/// Mensagem de sucesso do cancelamento, com o estorno quando houver.
String mensagemCancelamentoSucesso(double valorEstorno) {
  final estorno = valorEstorno > 0
      ? ' Estorno de ${formatarReais(valorEstorno)} solicitado.'
      : '';
  return 'Reserva cancelada com sucesso.$estorno';
}

/// `R$ 1.234,50`.
String formatarReais(num valor) {
  final partes = valor.toStringAsFixed(2).split('.');
  final inteiros = partes[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  return 'R\$ $inteiros,${partes[1]}';
}

/// `dd/MM/yyyy`.
String formatarData(DateTime data) {
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(data.day)}/${dois(data.month)}/${data.year}';
}

/// `dd/MM/yyyy às HH:mm`.
String formatarDataHora(DateTime data) {
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${formatarData(data)} às ${dois(data.hour)}:${dois(data.minute)}';
}

/// A API envia dinheiro como string (`"80.00"`).
double lerValor(Object? valor) {
  if (valor is num) return valor.toDouble();
  return double.parse(valor as String);
}

String _hhmm(String hora) => hora.length >= 5 ? hora.substring(0, 5) : hora;
