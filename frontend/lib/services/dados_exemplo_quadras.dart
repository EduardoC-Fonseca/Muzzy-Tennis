/// Dados de exemplo para ver as telas de quadras sem o backend rodando.
///
/// Ligue com `flutter run -d chrome --dart-define=DADOS_EXEMPLO=true`. Sem essa
/// opção, o app usa sempre a API de verdade. Os dados seguem o formato do
/// contrato (6.8, 6.9, 6.11.2 e 6.21), para que a troca não mude nada nas telas.
library;

import 'dart:typed_data';

import 'package:muzzi_tennis/models/quadra.dart';

const bool usarDadosExemplo = bool.fromEnvironment('DADOS_EXEMPLO');

class DadosExemploQuadras {
  DadosExemploQuadras._();

  static const _atraso = Duration(milliseconds: 400);

  /// Fotos reais de quadras do Pexels (licença livre, sem atribuição obrigatória:
  /// https://www.pexels.com/license/). Carregadas direto do site do Pexels.
  static String _pexels(String caminho) =>
      'https://images.pexels.com/photos/$caminho?auto=compress&cs=tinysrgb&w=1260';

  static final List<Map<String, dynamic>> _quadras = [
    {
      'fotos': [_pexels('209977/pexels-photo-209977.jpeg'), _pexels('13789945/pexels-photo-13789945.jpeg'), _pexels('5739115/pexels-photo-5739115.jpeg')],
      'id': 1, 'nome': 'Arena Monlevade Tênis', 'tipo_piso': 'saibro', 'coberta': false,
      'limite_jogadores': 4, 'preco_hora': 80.0,
      'endereco': 'Avenida Wilson Alvarenga', 'numero': '1200', 'bairro': 'Carneirinhos',
      'cidade': 'João Monlevade', 'estado': 'MG', 'cep': '35930-001',
      'descricao': 'Quadra de saibro com iluminação para jogos à noite, vestiário e '
          'estacionamento. Raquetes disponíveis para aluguel no local.',
    },
    {
      'fotos': [_pexels('342360/pexels-photo-342360.jpeg'), _pexels('342361/pexels-photo-342361.jpeg')],
      'id': 2, 'nome': 'Clube Belmonte', 'tipo_piso': 'rapida', 'coberta': true,
      'limite_jogadores': 4, 'preco_hora': 120.0,
      'endereco': 'Rua Belo Horizonte', 'numero': '45', 'bairro': 'Belmonte',
      'cidade': 'João Monlevade', 'estado': 'MG', 'cep': '35930-210',
      'descricao': 'Quadra rápida coberta, ideal para dias de chuva. Piso renovado em 2026.',
    },
    {
      'fotos': [_pexels('11915643/pexels-photo-11915643.jpeg'), _pexels('16639183/pexels-photo-16639183/free-photo-of-man-playing-tennis-on-the-court-outdoors.jpeg')],
      'id': 3, 'nome': 'Tênis Clube Vila Tanque', 'tipo_piso': 'sintetico', 'coberta': false,
      'limite_jogadores': 2, 'preco_hora': 60.0,
      'endereco': 'Rua Sete de Setembro', 'numero': null, 'bairro': 'Vila Tanque',
      'cidade': 'João Monlevade', 'estado': 'MG', 'cep': '35930-480',
      'descricao': 'Quadra sintética para simples, com rede oficial e bebedouro.',
    },
    {
      'fotos': [_pexels('16639182/pexels-photo-16639182/free-photo-of-man-playing-tennis-on-the-court.jpeg')],
      'id': 4, 'nome': 'Itabira Tennis Center', 'tipo_piso': 'grama', 'coberta': false,
      'limite_jogadores': 4, 'preco_hora': 150.0,
      'endereco': 'Rua Água Santa', 'numero': '300', 'bairro': 'Centro',
      'cidade': 'Itabira', 'estado': 'MG', 'cep': '35900-000',
      'descricao': 'A única quadra de grama da região. Reserve com antecedência.',
    },
    {
      'fotos': [_pexels('13124397/pexels-photo-13124397.jpeg'), _pexels('5741299/pexels-photo-5741299.jpeg'), _pexels('5741292/pexels-photo-5741292.jpeg')],
      'id': 5, 'nome': 'Quadra do Bairro Novo Cruzeiro', 'tipo_piso': 'saibro', 'coberta': true,
      'limite_jogadores': 4, 'preco_hora': 90.0,
      'endereco': 'Rua das Acácias', 'numero': '18', 'bairro': 'Novo Cruzeiro',
      'cidade': 'João Monlevade', 'estado': 'MG', 'cep': '35930-650',
      'descricao': 'Saibro coberto com arquibancada pequena para acompanhantes.',
    },
  ];

  static final Map<int, Map<String, dynamic>> _avaliacoes = {
    1: {
      'quadra_id': 1, 'nota_media': 4.7, 'total_avaliacoes': 3,
      'distribuicao': {'1': 0, '2': 0, '3': 0, '4': 1, '5': 2},
      'avaliacoes': {
        'itens': [
          {'id': 3, 'nota': 5, 'comentario': 'Saibro bem cuidado e iluminação ótima.',
            'autor': 'Ana C.', 'data_reserva': '2026-11-28'},
          {'id': 2, 'nota': 5, 'comentario': null, 'autor': 'Bruno M.',
            'data_reserva': '2026-11-20'},
          {'id': 1, 'nota': 4, 'comentario': 'Boa quadra, só faltou sombra perto do banco.',
            'autor': 'Carla S.', 'data_reserva': '2026-11-15'},
        ],
        'total': 3, 'pagina': 1, 'por_pagina': 20, 'total_paginas': 1,
      },
    },
    2: {
      'quadra_id': 2, 'nota_media': 4.0, 'total_avaliacoes': 1,
      'distribuicao': {'1': 0, '2': 0, '3': 0, '4': 1, '5': 0},
      'avaliacoes': {
        'itens': [
          {'id': 4, 'nota': 4, 'comentario': 'Piso rápido de verdade. Vestiário simples.',
            'autor': 'Diego R.', 'data_reserva': '2026-11-25'},
        ],
        'total': 1, 'pagina': 1, 'por_pagina': 20, 'total_paginas': 1,
      },
    },
  };

  static String _semAcento(String texto) {
    const de = 'áàâãäéèêëíìîïóòôõöúùûüç';
    const para = 'aaaaaeeeeiiiiooooouuuuc';
    final buffer = StringBuffer();
    for (final letra in texto.toLowerCase().split('')) {
      final indice = de.indexOf(letra);
      buffer.write(indice >= 0 ? para[indice] : letra);
    }
    return buffer.toString();
  }

  static List<String> _fotos(Map<String, dynamic> quadra) =>
      ((quadra['fotos'] as List?) ?? const []).cast<String>();

  static Map<String, dynamic> _resumo(Map<String, dynamic> quadra) {
    final fotos = _fotos(quadra);
    return {
      ...quadra,
      'ativa': true,
      'foto_principal': fotos.isEmpty ? null : fotos.first,
    };
  }

  static Future<PaginaQuadras> buscar(
    FiltroQuadras filtro, {
    required int pagina,
    required int porPagina,
  }) async {
    await Future<void>.delayed(_atraso);
    final palavras = _semAcento(filtro.cidade)
        .split(RegExp(r'\s+'))
        .where((palavra) => palavra.isNotEmpty);
    final filtradas = _quadras.where((quadra) {
      final cidade = _semAcento(quadra['cidade'] as String);
      if (!palavras.every(cidade.contains)) return false;
      if (filtro.superficie != null && quadra['tipo_piso'] != filtro.superficie!.api) {
        return false;
      }
      if (filtro.coberta != null && quadra['coberta'] != filtro.coberta) return false;
      return true;
    }).toList()
      ..sort((a, b) => (a['nome'] as String).compareTo(b['nome'] as String));

    final total = filtradas.length;
    final totalPaginas = total == 0 ? 0 : (total / porPagina).ceil();
    final itens = filtradas.skip((pagina - 1) * porPagina).take(porPagina).map(_resumo).toList();
    return PaginaQuadras.fromJson({
      'itens': itens,
      'total': total,
      'pagina': pagina,
      'por_pagina': porPagina,
      'total_paginas': totalPaginas,
    });
  }

  /// Dados brutos da quadra de exemplo (formato do contrato), ou `null`.
  static Map<String, dynamic>? quadraBruta(int quadraId) =>
      _quadras.where((q) => q['id'] == quadraId).firstOrNull;

  /// Cadastro de quadra no modo de exemplo (o mesmo papel do `POST /quadras`):
  /// a quadra entra na lista e aparece na busca enquanto o app estiver aberto.
  static Future<Map<String, dynamic>> cadastrar(Map<String, Object?> dados) async {
    await Future<void>.delayed(_atraso);
    // Semeia antes de incluir a quadra nova, para ela começar sem horários.
    _semearHorarios();
    final id = _quadras.map((q) => q['id'] as int).fold(0, (maior, atual) => atual > maior ? atual : maior) + 1;
    final cep = (dados['cep'] as String).replaceAll(RegExp(r'\D'), '');
    final quadra = <String, dynamic>{
      ...dados,
      'id': id,
      'estado': (dados['estado'] as String).toUpperCase(),
      'cep': '${cep.substring(0, 5)}-${cep.substring(5)}',
      'coberta': dados['coberta'] == true,
      'fotos': <String>[],
    };
    _quadras.add(quadra);
    return {...quadra, 'ativa': true, 'fotos': const []};
  }

  /// Fotos no modo de exemplo: ficam guardadas como `data:` URL na própria quadra.
  static Future<Map<String, dynamic>> adicionarFotos(
    int quadraId,
    List<({String nome, Uint8List bytes})> arquivos,
  ) async {
    await Future<void>.delayed(_atraso);
    final quadra = quadraBruta(quadraId);
    if (quadra == null) throw Exception('Quadra não encontrada.');
    final fotos = (quadra['fotos'] as List).cast<String>();
    final aceitas = <Map<String, dynamic>>[];
    final rejeitadas = <Map<String, dynamic>>[];
    for (final arquivo in arquivos) {
      final extensao = arquivo.nome.toLowerCase().split('.').last;
      final tipo = switch (extensao) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'jpg' || 'jpeg' => 'image/jpeg',
        _ => null,
      };
      if (tipo == null) {
        rejeitadas.add({
          'nome_arquivo': arquivo.nome,
          'code': 'TIPO_NAO_SUPORTADO',
          'motivo': 'Tipo de arquivo não suportado. Envie imagens JPEG, PNG ou WebP.',
        });
        continue;
      }
      if (fotos.length >= 10) {
        rejeitadas.add({
          'nome_arquivo': arquivo.nome,
          'code': 'LIMITE_FOTOS',
          'motivo': 'A quadra já atingiu o limite de 10 fotos.',
        });
        continue;
      }
      final url = Uri.dataFromBytes(arquivo.bytes, mimeType: tipo).toString();
      fotos.add(url);
      aceitas.add({'id': quadraId * 100 + fotos.length, 'url': url, 'principal': fotos.length == 1});
    }
    quadra['fotos'] = fotos;
    return {'fotos': aceitas, 'rejeitadas': rejeitadas};
  }

  static Future<QuadraDetalhe> detalhe(int quadraId) async {
    await Future<void>.delayed(_atraso);
    final quadra = _quadras.where((q) => q['id'] == quadraId).firstOrNull;
    if (quadra == null) {
      throw Exception('Quadra não encontrada ou indisponível para consulta.');
    }
    final fotos = _fotos(quadra);
    return QuadraDetalhe.fromJson({
      ...quadra,
      'fotos': [
        for (var i = 0; i < fotos.length; i++)
          {'id': quadraId * 100 + i, 'url': fotos[i], 'principal': i == 0},
      ],
    });
  }

  // ------------------------------------------------------------ horários

  /// Horários guardados no modo de exemplo, por id. Começam com os próximos
  /// 21 dias de cada quadra de exemplo, das 07:00 às 22:00; alguns já vêm
  /// bloqueados pelo dono. Quadras cadastradas no modo de exemplo começam sem
  /// horários, como na API.
  static final Map<int, _HorarioExemplo> _horarios = {};
  static bool _horariosSemeados = false;

  /// Horários que já tiveram reserva: a API não deixa removê-los.
  static final Set<int> _horariosComHistorico = {};

  static int _idHorario(int quadraId, DateTime dia, int hora, int minuto) =>
      quadraId * 1000000000000 + (dia.year * 10000 + dia.month * 100 + dia.day) * 10000 + hora * 100 + minuto;

  static void _semearHorarios() {
    if (_horariosSemeados) return;
    _horariosSemeados = true;
    final hoje = DateTime.now();
    for (final quadra in List.of(_quadras)) {
      final quadraId = quadra['id'] as int;
      final preco = (quadra['preco_hora'] as num).toDouble();
      for (var d = 0; d < 21; d++) {
        final dia = DateTime(hoje.year, hoje.month, hoje.day + d);
        for (var hora = 7; hora < 22; hora++) {
          final id = _idHorario(quadraId, dia, hora, 0);
          _horarios[id] = _HorarioExemplo(
            id: id,
            quadraId: quadraId,
            data: dia,
            minutoInicio: hora * 60,
            // Noite mais cara, para mostrar o preço próprio do horário.
            preco: hora >= 18 ? preco + 20 : null,
            status: (dia.day + hora + quadraId) % 4 == 0 ? 'bloqueado' : 'disponivel',
          );
        }
      }
    }
  }

  static HorarioQuadra _paraHorario(_HorarioExemplo h) {
    final quadra = quadraBruta(h.quadraId);
    final precoQuadra = ((quadra?['preco_hora'] ?? 0) as num).toDouble();
    return HorarioQuadra(
      id: h.id,
      data: h.data,
      horaInicio: _hhmm(h.minutoInicio),
      horaFim: _hhmm(h.minutoInicio + 60),
      precoEfetivo: h.preco ?? precoQuadra,
      status: h.status,
      preco: h.preco,
    );
  }

  static String _hhmm(int minutos) =>
      '${(minutos ~/ 60).toString().padLeft(2, '0')}:${(minutos % 60).toString().padLeft(2, '0')}';

  static List<_HorarioExemplo> _doPeriodo(int quadraId, DateTime inicio, DateTime fim) {
    _semearHorarios();
    final primeiro = DateTime(inicio.year, inicio.month, inicio.day);
    final ultimo = DateTime(fim.year, fim.month, fim.day);
    return _horarios.values
        .where((h) => h.quadraId == quadraId && !h.data.isBefore(primeiro) && !h.data.isAfter(ultimo))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
  }

  /// Disponibilidade para o cliente: só horários livres que ainda não começaram.
  static Future<List<HorarioQuadra>> horarios(
    int quadraId, {
    required DateTime inicio,
    required DateTime fim,
  }) async {
    await Future<void>.delayed(_atraso);
    if (quadraBruta(quadraId) == null) {
      throw Exception('Quadra não encontrada ou indisponível para consulta.');
    }
    return _doPeriodo(quadraId, inicio, fim)
        .map(_paraHorario)
        .where((h) => h.disponivel && !h.passado)
        .toList();
  }

  /// Visão do dono: todos os status, inclusive os horários que já passaram.
  static Future<List<HorarioQuadra>> horariosDoDono(
    int quadraId, {
    required DateTime inicio,
    required DateTime fim,
  }) async {
    await Future<void>.delayed(_atraso);
    if (quadraBruta(quadraId) == null) throw Exception('Quadra não encontrada.');
    return _doPeriodo(quadraId, inicio, fim).map(_paraHorario).toList();
  }

  /// Geração em lote (o mesmo papel do `POST /quadras/{id}/horarios`).
  static Future<Map<String, dynamic>> gerarHorarios(
    int quadraId, {
    required DateTime dataInicio,
    required DateTime dataFim,
    required Set<int> diasSemana,
    required int minutoAbertura,
    required int minutoFechamento,
    double? preco,
  }) async {
    await Future<void>.delayed(_atraso);
    _semearHorarios();
    if (quadraBruta(quadraId) == null) throw Exception('Quadra não encontrada.');
    final criados = <Map<String, dynamic>>[];
    final ignorados = <Map<String, dynamic>>[];
    final agora = DateTime.now();
    var dia = DateTime(dataInicio.year, dataInicio.month, dataInicio.day);
    final ultimo = DateTime(dataFim.year, dataFim.month, dataFim.day);
    var algumDia = false;
    while (!dia.isAfter(ultimo)) {
      if (diasSemana.contains(dia.weekday)) {
        algumDia = true;
        for (var inicio = minutoAbertura; inicio + 60 <= minutoFechamento; inicio += 60) {
          final id = _idHorario(quadraId, dia, inicio ~/ 60, inicio % 60);
          final base = {'data': _data(dia), 'hora_inicio': _hhmm(inicio), 'hora_fim': _hhmm(inicio + 60)};
          final comeco = DateTime(dia.year, dia.month, dia.day, inicio ~/ 60, inicio % 60);
          final sobreposto = _horarios.values.where((h) =>
              h.quadraId == quadraId &&
              h.data == dia &&
              h.minutoInicio != inicio &&
              h.minutoInicio < inicio + 60 &&
              inicio < h.minutoInicio + 60).firstOrNull;
          if (_horarios.containsKey(id)) {
            ignorados.add({...base, 'code': 'HORARIO_JA_CADASTRADO', 'motivo': 'Já existe um horário com este início.'});
          } else if (sobreposto != null) {
            ignorados.add({
              ...base,
              'code': 'HORARIO_SOBREPOSTO',
              'motivo': 'Sobrepõe o horário ${_hhmm(sobreposto.minutoInicio)}–${_hhmm(sobreposto.minutoInicio + 60)}.',
            });
          } else if (!comeco.isAfter(agora)) {
            ignorados.add({...base, 'code': 'HORARIO_PASSADO', 'motivo': 'O horário já passou.'});
          } else {
            final novo = _HorarioExemplo(
              id: id,
              quadraId: quadraId,
              data: dia,
              minutoInicio: inicio,
              preco: preco,
              status: 'disponivel',
            );
            _horarios[id] = novo;
            final horario = _paraHorario(novo);
            criados.add({
              ...base,
              'id': id,
              'quadra_id': quadraId,
              'preco': preco,
              'preco_efetivo': horario.precoEfetivo,
              'status': 'disponivel',
            });
          }
        }
      }
      dia = DateTime(dia.year, dia.month, dia.day + 1);
    }
    if (!algumDia) {
      throw const _ErroExemplo(422, 'PERIODO_SEM_DATAS', 'O período não contém nenhum dos dias escolhidos.');
    }
    return {'criados': criados, 'ignorados': ignorados};
  }

  static _HorarioExemplo _horarioAlteravel(int quadraId, int horarioId) {
    _semearHorarios();
    final horario = _horarios[horarioId];
    if (horario == null || horario.quadraId != quadraId) {
      throw const _ErroExemplo(404, 'HORARIO_NAO_ENCONTRADO', 'Horário não encontrado.');
    }
    if (horario.status == 'reservado') {
      throw const _ErroExemplo(409, 'HORARIO_RESERVADO', 'Este horário está reservado e não pode ser alterado.');
    }
    if (_paraHorario(horario).passado) {
      throw const _ErroExemplo(409, 'HORARIO_PASSADO', 'Este horário já passou.');
    }
    return horario;
  }

  /// Bloquear, desbloquear ou mudar o preço (o mesmo papel do PATCH).
  static Future<HorarioQuadra> alterarHorario(
    int quadraId,
    int horarioId, {
    String? status,
    double? preco,
    bool limparPreco = false,
  }) async {
    await Future<void>.delayed(_atraso);
    final horario = _horarioAlteravel(quadraId, horarioId);
    if (status != null) horario.status = status;
    if (limparPreco) {
      horario.preco = null;
    } else if (preco != null) {
      horario.preco = preco;
    }
    return _paraHorario(horario);
  }

  static Future<void> removerHorario(int quadraId, int horarioId) async {
    await Future<void>.delayed(_atraso);
    _horarioAlteravel(quadraId, horarioId);
    if (_horariosComHistorico.contains(horarioId)) {
      throw const _ErroExemplo(
        409,
        'HORARIO_COM_HISTORICO',
        'Este horário já teve reservas e não pode ser removido. Bloqueie-o.',
      );
    }
    _horarios.remove(horarioId);
  }

  /// Horário livre e futuro para a reserva de exemplo, ou `null`.
  static HorarioQuadra? horarioLivre(int horarioId) {
    _semearHorarios();
    final horario = _horarios[horarioId];
    if (horario == null) return null;
    final convertido = _paraHorario(horario);
    return convertido.disponivel && !convertido.passado ? convertido : null;
  }

  static void ocuparHorario(int horarioId) {
    _horarios[horarioId]?.status = 'reservado';
    _horariosComHistorico.add(horarioId);
  }

  static void liberarHorario(int horarioId) {
    final horario = _horarios[horarioId];
    if (horario != null && horario.status == 'reservado') horario.status = 'disponivel';
  }

  static String _data(DateTime dia) =>
      '${dia.year}-${dia.month.toString().padLeft(2, '0')}-${dia.day.toString().padLeft(2, '0')}';

  /// Registra uma avaliação feita na tela de avaliação (modo de exemplo) e
  /// recalcula o resumo da quadra, como a API faz.
  static Map<String, Object> registrarAvaliacao(int quadraId, Map<String, dynamic> avaliacao) {
    final pagina = _avaliacoes[quadraId]?['avaliacoes'] as Map?;
    final anteriores = ((pagina?['itens'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final itens = <Map<String, dynamic>>[avaliacao, ...anteriores];
    final distribuicao = <String, int>{
      for (var nota = 1; nota <= 5; nota++) '$nota': itens.where((item) => item['nota'] == nota).length,
    };
    final soma = itens.fold<int>(0, (total, item) => total + (item['nota'] as int));
    final media = (soma / itens.length * 10).round() / 10;
    _avaliacoes[quadraId] = {
      'quadra_id': quadraId,
      'nota_media': media,
      'total_avaliacoes': itens.length,
      'distribuicao': distribuicao,
      'avaliacoes': {
        'itens': itens,
        'total': itens.length,
        'pagina': 1,
        'por_pagina': 20,
        'total_paginas': 1,
      },
    };
    return {'nota_media': media, 'total_avaliacoes': itens.length, 'distribuicao': distribuicao};
  }

  static Future<AvaliacoesQuadra> avaliacoes(int quadraId) async {
    await Future<void>.delayed(_atraso);
    final dados = _avaliacoes[quadraId] ??
        {
          'quadra_id': quadraId, 'nota_media': null, 'total_avaliacoes': 0,
          'distribuicao': {'1': 0, '2': 0, '3': 0, '4': 0, '5': 0},
          'avaliacoes': {'itens': [], 'total': 0, 'pagina': 1, 'por_pagina': 20, 'total_paginas': 0},
        };
    return AvaliacoesQuadra.fromJson(dados);
  }
}

class _HorarioExemplo {
  final int id;
  final int quadraId;
  final DateTime data;
  final int minutoInicio;
  double? preco;
  String status;

  _HorarioExemplo({
    required this.id,
    required this.quadraId,
    required this.data,
    required this.minutoInicio,
    required this.preco,
    required this.status,
  });
}

/// Erro do modo de exemplo no mesmo formato da API (`statusCode`, `code`).
/// O serviço de horários converte para a exceção da tela.
class _ErroExemplo implements Exception {
  final int statusCode;
  final String code;
  final String mensagem;

  const _ErroExemplo(this.statusCode, this.code, this.mensagem);
}

/// Permite ao serviço de horários ler o erro do modo de exemplo.
({int statusCode, String code, String mensagem})? lerErroExemplo(Object erro) =>
    erro is _ErroExemplo ? (statusCode: erro.statusCode, code: erro.code, mensagem: erro.mensagem) : null;
