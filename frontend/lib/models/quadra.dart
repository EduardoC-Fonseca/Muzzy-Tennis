/// Quadras, horários e avaliações como a API as devolve (contrato 6.8, 6.9,
/// 6.11.2 e 6.21). Os modelos só leem os dados; as regras ficam no backend.
library;

import 'package:muzzi_tennis/models/tipo_superficie.dart';

/// Monta a URL completa de um arquivo enviado (`/uploads/...`). O app roda na
/// mesma origem da API, então basta resolver o caminho relativo.
String? urlArquivo(String? caminho) {
  if (caminho == null || caminho.trim().isEmpty) return null;
  return Uri.base.resolve(caminho.trim()).toString();
}

double _numero(Object? valor) {
  if (valor is num) return valor.toDouble();
  return double.tryParse('$valor') ?? 0;
}

/// Filtros da busca de quadras (`GET /quadras`). Também é o argumento da rota
/// `/quadras`, vindo da barra de busca da página inicial.
class FiltroQuadras {
  final String cidade;
  final TipoSuperficie? superficie;
  final bool? coberta;

  const FiltroQuadras({this.cidade = '', this.superficie, this.coberta});

  Map<String, String> paraParametros() {
    return {
      if (cidade.trim().isNotEmpty) 'cidade': cidade.trim(),
      if (superficie != null) 'tipo_piso': superficie!.api,
      if (coberta != null) 'coberta': coberta.toString(),
    };
  }
}

/// Item da listagem de quadras (6.8).
class QuadraResumo {
  final int id;
  final String nome;
  final TipoSuperficie? superficie;
  final bool coberta;
  final int limiteJogadores;
  final double precoHora;
  final String bairro;
  final String cidade;
  final String estado;
  final String? fotoPrincipal;

  const QuadraResumo({
    required this.id,
    required this.nome,
    required this.superficie,
    required this.coberta,
    required this.limiteJogadores,
    required this.precoHora,
    required this.bairro,
    required this.cidade,
    required this.estado,
    required this.fotoPrincipal,
  });

  factory QuadraResumo.fromJson(Map<String, dynamic> json) {
    return QuadraResumo(
      id: json['id'] as int,
      nome: json['nome'] as String,
      superficie: TipoSuperficie.fromApi(json['tipo_piso'] as String?),
      coberta: json['coberta'] == true,
      limiteJogadores: (json['limite_jogadores'] as num).toInt(),
      precoHora: _numero(json['preco_hora']),
      bairro: (json['bairro'] ?? '') as String,
      cidade: (json['cidade'] ?? '') as String,
      estado: (json['estado'] ?? '') as String,
      fotoPrincipal: urlArquivo(json['foto_principal'] as String?),
    );
  }

  String get localizacao => '$bairro · $cidade/$estado';
}

/// Uma página de resultados de `GET /quadras`.
class PaginaQuadras {
  final List<QuadraResumo> itens;
  final int total;
  final int pagina;
  final int totalPaginas;

  const PaginaQuadras({
    required this.itens,
    required this.total,
    required this.pagina,
    required this.totalPaginas,
  });

  factory PaginaQuadras.fromJson(Map<String, dynamic> json) {
    final itens = (json['itens'] as List)
        .cast<Map<String, dynamic>>()
        .map(QuadraResumo.fromJson)
        .toList();
    return PaginaQuadras(
      itens: itens,
      total: (json['total'] as num).toInt(),
      pagina: (json['pagina'] as num).toInt(),
      totalPaginas: (json['total_paginas'] as num).toInt(),
    );
  }
}

class FotoQuadra {
  final int id;
  final String url;
  final bool principal;

  const FotoQuadra({required this.id, required this.url, required this.principal});

  factory FotoQuadra.fromJson(Map<String, dynamic> json) {
    return FotoQuadra(
      id: json['id'] as int,
      url: urlArquivo(json['url'] as String?) ?? '',
      principal: json['principal'] == true,
    );
  }
}

/// Quadra completa (6.9).
class QuadraDetalhe {
  final int id;
  final String nome;
  final String descricao;
  final TipoSuperficie? superficie;
  final bool coberta;
  final int limiteJogadores;
  final double precoHora;
  final String endereco;
  final String? numero;
  final String bairro;
  final String cidade;
  final String estado;
  final String cep;
  final List<FotoQuadra> fotos;

  const QuadraDetalhe({
    required this.id,
    required this.nome,
    required this.descricao,
    required this.superficie,
    required this.coberta,
    required this.limiteJogadores,
    required this.precoHora,
    required this.endereco,
    required this.numero,
    required this.bairro,
    required this.cidade,
    required this.estado,
    required this.cep,
    required this.fotos,
  });

  factory QuadraDetalhe.fromJson(Map<String, dynamic> json) {
    final fotos = ((json['fotos'] as List?) ?? const [])
        .cast<Map<String, dynamic>>()
        .map(FotoQuadra.fromJson)
        .where((foto) => foto.url.isNotEmpty)
        .toList();
    return QuadraDetalhe(
      id: json['id'] as int,
      nome: json['nome'] as String,
      descricao: (json['descricao'] ?? '') as String,
      superficie: TipoSuperficie.fromApi(json['tipo_piso'] as String?),
      coberta: json['coberta'] == true,
      limiteJogadores: (json['limite_jogadores'] as num).toInt(),
      precoHora: _numero(json['preco_hora']),
      endereco: (json['endereco'] ?? '') as String,
      numero: json['numero'] as String?,
      bairro: (json['bairro'] ?? '') as String,
      cidade: (json['cidade'] ?? '') as String,
      estado: (json['estado'] ?? '') as String,
      cep: (json['cep'] ?? '') as String,
      fotos: fotos,
    );
  }

  String get enderecoCompleto {
    final rua = numero == null || numero!.isEmpty ? endereco : '$endereco, $numero';
    return '$rua · $bairro · $cidade/$estado · CEP $cep';
  }
}

/// Horário de 1 hora de uma quadra (`HorarioPublico`, 6.11). `data` vem sem fuso:
/// já é o horário local da quadra.
class HorarioQuadra {
  final int id;
  final DateTime data;
  final String horaInicio;
  final String horaFim;
  final double precoEfetivo;
  final String status;

  /// Preço próprio do horário; `null` usa o preço da quadra (contrato 6.11).
  final double? preco;

  const HorarioQuadra({
    required this.id,
    required this.data,
    required this.horaInicio,
    required this.horaFim,
    required this.precoEfetivo,
    required this.status,
    this.preco,
  });

  factory HorarioQuadra.fromJson(Map<String, dynamic> json) {
    return HorarioQuadra(
      id: json['id'] as int,
      data: DateTime.parse(json['data'] as String),
      horaInicio: json['hora_inicio'] as String,
      horaFim: json['hora_fim'] as String,
      precoEfetivo: _numero(json['preco_efetivo']),
      status: json['status'] as String,
      preco: json['preco'] == null ? null : _numero(json['preco']),
    );
  }

  bool get disponivel => status == 'disponivel';
  bool get reservado => status == 'reservado';
  bool get bloqueado => status == 'bloqueado';

  /// Início do horário, no horário local da quadra.
  DateTime get inicio {
    final partes = horaInicio.split(':');
    return DateTime(data.year, data.month, data.day, int.parse(partes[0]), int.parse(partes[1]));
  }

  /// Já começou: o dono não pode mais bloquear, mudar o preço nem remover.
  bool get passado => !inicio.isAfter(DateTime.now());
}

/// Horário que o `POST /quadras/{id}/horarios` não criou (contrato 6.11.1).
class HorarioIgnorado {
  final DateTime data;
  final String horaInicio;
  final String code;
  final String motivo;

  const HorarioIgnorado({
    required this.data,
    required this.horaInicio,
    required this.code,
    required this.motivo,
  });

  factory HorarioIgnorado.fromJson(Map<String, dynamic> json) {
    return HorarioIgnorado(
      data: DateTime.parse(json['data'] as String),
      horaInicio: json['hora_inicio'] as String,
      code: (json['code'] ?? '') as String,
      motivo: (json['motivo'] ?? '') as String,
    );
  }
}

/// Resposta da geração de horários em lote (contrato 6.11.1).
class ResultadoGeracaoHorarios {
  final List<HorarioQuadra> criados;
  final List<HorarioIgnorado> ignorados;

  const ResultadoGeracaoHorarios({required this.criados, required this.ignorados});

  factory ResultadoGeracaoHorarios.fromJson(Map<String, dynamic> json) {
    return ResultadoGeracaoHorarios(
      criados: ((json['criados'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map(HorarioQuadra.fromJson)
          .toList(),
      ignorados: ((json['ignorados'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map(HorarioIgnorado.fromJson)
          .toList(),
    );
  }
}

class Avaliacao {
  final int id;
  final int nota;
  final String? comentario;
  final String autor;
  final DateTime? dataReserva;

  const Avaliacao({
    required this.id,
    required this.nota,
    required this.comentario,
    required this.autor,
    required this.dataReserva,
  });

  factory Avaliacao.fromJson(Map<String, dynamic> json) {
    final data = json['data_reserva'] as String?;
    return Avaliacao(
      id: json['id'] as int,
      nota: (json['nota'] as num).toInt(),
      comentario: json['comentario'] as String?,
      autor: (json['autor'] ?? 'Cliente') as String,
      dataReserva: data == null ? null : DateTime.tryParse(data),
    );
  }
}

/// Resumo e lista de avaliações da quadra (6.21).
class AvaliacoesQuadra {
  final double? notaMedia;
  final int totalAvaliacoes;
  final Map<int, int> distribuicao;
  final List<Avaliacao> avaliacoes;

  const AvaliacoesQuadra({
    required this.notaMedia,
    required this.totalAvaliacoes,
    required this.distribuicao,
    required this.avaliacoes,
  });

  factory AvaliacoesQuadra.fromJson(Map<String, dynamic> json) {
    final distribuicao = <int, int>{};
    final bruta = (json['distribuicao'] as Map?) ?? const {};
    for (var nota = 1; nota <= 5; nota++) {
      distribuicao[nota] = ((bruta['$nota'] ?? 0) as num).toInt();
    }
    final pagina = (json['avaliacoes'] as Map<String, dynamic>?) ?? const {};
    final itens = ((pagina['itens'] as List?) ?? const [])
        .cast<Map<String, dynamic>>()
        .map(Avaliacao.fromJson)
        .toList();
    final media = json['nota_media'];
    return AvaliacoesQuadra(
      notaMedia: media == null ? null : _numero(media),
      totalAvaliacoes: ((json['total_avaliacoes'] ?? 0) as num).toInt(),
      distribuicao: distribuicao,
      avaliacoes: itens,
    );
  }
}
