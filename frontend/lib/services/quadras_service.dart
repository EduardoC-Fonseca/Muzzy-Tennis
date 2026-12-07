import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:muzzi_tennis/models/quadra.dart';
import 'package:muzzi_tennis/services/auth_service.dart';
import 'package:muzzi_tennis/services/dados_exemplo_quadras.dart';

/// Data no formato da API (`AAAA-MM-DD`), sem fuso.
String formatarDataApi(DateTime data) {
  final mes = data.month.toString().padLeft(2, '0');
  final dia = data.day.toString().padLeft(2, '0');
  return '${data.year}-$mes-$dia';
}

/// Erro do cadastro de quadra, com os erros por campo do `422 VALIDACAO`
/// (contrato 4.1), ex.: `{'cep': 'CEP inválido. Use o formato 00000-000.'}`.
class QuadraApiException implements Exception {
  final int statusCode;
  final String mensagem;
  final Map<String, String> erros;

  const QuadraApiException({
    required this.statusCode,
    required this.mensagem,
    this.erros = const {},
  });

  @override
  String toString() => mensagem;
}

class QuadraService {
  /// `POST /quadras` (contrato 6.5): cadastra a quadra do dono logado. Devolve a
  /// quadra criada (`QuadraPublica`), já ativa e visível para os clientes.
  Future<Map<String, dynamic>> criarQuadra(Map<String, Object?> dados) async {
    if (usarDadosExemplo) return DadosExemploQuadras.cadastrar(dados);

    final http.Response resposta;
    try {
      final tokenCsrf = await AuthService().obterTokenCsrf();
      resposta = await http
          .post(
            Uri.base.resolve('/api/quadras'),
            headers: {'Content-Type': 'application/json', 'X-CSRF-Token': tokenCsrf},
            body: jsonEncode(dados),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const QuadraApiException(
        statusCode: 0,
        mensagem: 'Não foi possível falar com o servidor. Tente novamente.',
      );
    }

    Object? corpo;
    try {
      corpo = jsonDecode(utf8.decode(resposta.bodyBytes));
    } on FormatException {
      corpo = null;
    }
    final mapa = corpo is Map<String, dynamic> ? corpo : const <String, dynamic>{};

    if (resposta.statusCode == 201 && corpo is Map<String, dynamic>) return corpo;

    final erros = <String, String>{};
    final lista = mapa['erros'];
    if (lista is List) {
      for (final item in lista.whereType<Map>()) {
        final campo = item['campo'];
        final mensagem = item['mensagem'];
        if (campo is String && mensagem is String) erros[campo] = mensagem;
      }
    }
    final mensagem = switch (resposta.statusCode) {
      401 => 'Sua sessão expirou. Faça login novamente.',
      403 => 'Só donos de quadra podem cadastrar quadras.',
      422 => 'Corrija os campos destacados.',
      _ => (mapa['detail'] as String?) ?? 'Erro ao cadastrar a quadra (HTTP ${resposta.statusCode}).',
    };
    throw QuadraApiException(statusCode: resposta.statusCode, mensagem: mensagem, erros: erros);
  }

  Future<Map<String, dynamic>> enviarFotosQuadra(
    int quadraId,
    List<({String nome, Uint8List bytes})> arquivos,
  ) async {
    if (arquivos.isEmpty) {
      throw ArgumentError('Selecione pelo menos uma fotografia.');
    }
    if (usarDadosExemplo) return DadosExemploQuadras.adicionarFotos(quadraId, arquivos);
    final tokenCsrf = await AuthService().obterTokenCsrf();
    final url = Uri.base.resolve('/api/quadras/$quadraId/fotos');
    final requisicao = http.MultipartRequest('POST', url);
    requisicao.headers['X-CSRF-Token'] = tokenCsrf;

    for (final arquivo in arquivos) {
      if (arquivo.bytes.isEmpty) {
        throw ArgumentError('O arquivo ${arquivo.nome} está vazio.');
      }

      requisicao.files.add(
        http.MultipartFile.fromBytes(
          'fotos',
          arquivo.bytes,
          filename: arquivo.nome,
        ),
      );
    }

    final respostaStream = await requisicao.send().timeout(
      const Duration(seconds: 30),
    );

    final resposta = await http.Response.fromStream(respostaStream);

    if (resposta.statusCode == 401) {
      throw Exception('Sua sessão expirou. Faça login novamente.');
    }

    if (resposta.statusCode == 403) {
      throw Exception(
        'Você não tem permissão para adicionar fotografias nesta quadra.',
      );
    }

    if (resposta.statusCode == 404) {
      throw Exception('Quadra não encontrada.');
    }

    final corpo = utf8.decode(resposta.bodyBytes);
    final dados = jsonDecode(corpo);

    if (resposta.statusCode == 422) {
      if (dados is Map<String, dynamic>) {
        final rejeitadas = dados['rejeitadas'];

        if (rejeitadas is List && rejeitadas.isNotEmpty) {
          final motivos = rejeitadas
              .whereType<Map>()
              .map((item) {
                final nome = item['nome_arquivo'] ?? 'Arquivo';
                final motivo = item['motivo'] ?? 'Fotografia rejeitada.';
                return '$nome: $motivo';
              })
              .join('\n');

          if (motivos.isNotEmpty) {
            throw Exception(motivos);
          }
        }
      }

      throw Exception('Nenhuma fotografia foi aceita pelo servidor.');
    }

    if (resposta.statusCode != 201) {
      throw Exception(
        'Erro ao enviar fotografias '
        '(HTTP ${resposta.statusCode}).',
      );
    }

    if (dados is! Map<String, dynamic> ||
        dados['fotos'] is! List ||
        dados['rejeitadas'] is! List) {
      throw const FormatException(
        'Resposta inválida após o envio das fotografias.',
      );
    }
    return dados;
  }

  /// Busca paginada das quadras ativas (`GET /quadras`, contrato 6.8). Usada pela
  /// tela `/quadras` (tarefas 45 e 56).
  Future<PaginaQuadras> buscarPaginaQuadras(
    FiltroQuadras filtro, {
    int pagina = 1,
    int porPagina = 12,
  }) async {
    if (usarDadosExemplo) {
      return DadosExemploQuadras.buscar(filtro, pagina: pagina, porPagina: porPagina);
    }
    final parametros = <String, String>{
      ...filtro.paraParametros(),
      'pagina': '$pagina',
      'por_pagina': '$porPagina',
    };
    final url = Uri.base
        .resolve('/api/quadras')
        .replace(queryParameters: parametros);
    final resposta = await http.get(url).timeout(const Duration(seconds: 10));

    if (resposta.statusCode == 422) {
      throw Exception('Filtro de busca inválido. Revise a cidade e o tipo de piso.');
    }
    if (resposta.statusCode != 200) {
      throw Exception('Erro ao buscar quadras (HTTP ${resposta.statusCode}).');
    }
    final dados = jsonDecode(utf8.decode(resposta.bodyBytes));
    if (dados is! Map<String, dynamic> || dados['itens'] is! List) {
      throw const FormatException('Resposta inválida ao consultar as quadras.');
    }
    return PaginaQuadras.fromJson(dados);
  }

  /// Detalhes da quadra já convertidos no modelo (`GET /quadras/{id}`, 6.9).
  Future<QuadraDetalhe> obterQuadra(int quadraId) async {
    if (usarDadosExemplo) return DadosExemploQuadras.detalhe(quadraId);
    final dados = await obterDetalhesQuadra(quadraId);
    return QuadraDetalhe.fromJson(dados);
  }

  /// Horários livres da quadra no período (`GET /quadras/{id}/horarios`, 6.11.2).
  /// Para o público, a API devolve só os horários `disponivel` que ainda não
  /// começaram: o que não vem na lista está reservado, bloqueado ou já passou.
  Future<List<HorarioQuadra>> listarHorariosDisponiveis(
    int quadraId, {
    required DateTime inicio,
    required DateTime fim,
  }) async {
    if (usarDadosExemplo) {
      return DadosExemploQuadras.horarios(quadraId, inicio: inicio, fim: fim);
    }
    final url = Uri.base
        .resolve('/api/quadras/$quadraId/horarios')
        .replace(queryParameters: {
          'data_inicio': formatarDataApi(inicio),
          'data_fim': formatarDataApi(fim),
          'status': 'disponivel',
        });
    final resposta = await http.get(url).timeout(const Duration(seconds: 10));

    if (resposta.statusCode == 404) {
      throw Exception('Quadra não encontrada ou indisponível para consulta.');
    }
    if (resposta.statusCode != 200) {
      throw Exception(
        'Erro ao consultar os horários da quadra '
        '(HTTP ${resposta.statusCode}).',
      );
    }
    final dados = jsonDecode(utf8.decode(resposta.bodyBytes));
    if (dados is! List) {
      throw const FormatException('Resposta inválida ao consultar os horários.');
    }
    return dados
        .cast<Map<String, dynamic>>()
        .map(HorarioQuadra.fromJson)
        .toList();
  }

  /// Nota média, distribuição e avaliações da quadra
  /// (`GET /quadras/{id}/avaliacoes`, 6.21).
  Future<AvaliacoesQuadra> obterAvaliacoes(int quadraId) async {
    if (usarDadosExemplo) return DadosExemploQuadras.avaliacoes(quadraId);
    final url = Uri.base
        .resolve('/api/quadras/$quadraId/avaliacoes')
        .replace(queryParameters: {'pagina': '1', 'por_pagina': '20'});
    final resposta = await http.get(url).timeout(const Duration(seconds: 10));

    if (resposta.statusCode == 404) {
      throw Exception('Quadra não encontrada ou indisponível para consulta.');
    }
    if (resposta.statusCode != 200) {
      throw Exception(
        'Erro ao consultar as avaliações da quadra '
        '(HTTP ${resposta.statusCode}).',
      );
    }
    final dados = jsonDecode(utf8.decode(resposta.bodyBytes));
    if (dados is! Map<String, dynamic>) {
      throw const FormatException('Resposta inválida ao consultar as avaliações.');
    }
    return AvaliacoesQuadra.fromJson(dados);
  }

  Future<List<Map<String, dynamic>>> listarMinhasQuadras() async {
    final parametros = <String, String>{'pagina': '1', 'por_pagina': '20'};
    final url = Uri.base
        .resolve('/api/quadras/minhas')
        .replace(queryParameters: parametros);
    final resposta = await http.get(url).timeout(const Duration(seconds: 10));
    if (resposta.statusCode == 401) {
      throw Exception('Sua sessão expirou. Faça login novamente.');
    }
    if (resposta.statusCode == 403) {
      throw Exception('Você não tem permissão para consultar estas quadras.');
    }
    if (resposta.statusCode != 200) {
      throw Exception(
        'Erro ao consultar suas quadras '
        '(HTTP ${resposta.statusCode}).',
      );
    }
    final dados = jsonDecode(utf8.decode(resposta.bodyBytes));
    if (dados is! Map<String, dynamic> || dados['itens'] is! List) {
      throw const FormatException(
        'Resposta inválida ao consultar suas quadras.',
      );
    }

    final itens = dados['itens'] as List;
    return itens.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Dados de quadra inválidos.');
      }
      return item;
    }).toList();
  }

  Future<Map<String, dynamic>> obterDetalhesQuadra(int quadraId) async {
    final url = Uri.base.resolve('/api/quadras/$quadraId');

    final resposta = await http.get(url).timeout(const Duration(seconds: 10));

    if (resposta.statusCode == 401) {
      throw Exception('Sua sessão expirou. Faça login novamente.');
    }
    if (resposta.statusCode == 403) {
      throw Exception('Você não tem permissão para acessar esta quadra.');
    }
    if (resposta.statusCode == 404) {
      throw Exception('Quadra não encontrada ou indisponível para consulta.');
    }
    if (resposta.statusCode != 200) {
      throw Exception(
        'Erro ao consultar os detalhes da quadra '
        '(HTTP ${resposta.statusCode}).',
      );
    }
    final dados = jsonDecode(utf8.decode(resposta.bodyBytes));
    if (dados is! Map<String, dynamic>) {
      throw const FormatException(
        'Resposta inválida ao consultar os detalhes da quadra.',
      );
    }
    return dados;
  }

  Future<Map<String, dynamic>> atualizarQuadra(
    int quadraId,
    Map<String, dynamic> alteracoes,
  ) async {
    if (alteracoes.isEmpty) {
      throw ArgumentError('Informe pelo menos um campo para atualizar.');
    }

    final tokenCsrf = await AuthService().obterTokenCsrf();
    final url = Uri.base.resolve('/api/quadras/$quadraId');
    final resposta = await http
        .patch(
          url,
          headers: {
            'Content-Type': 'application/json',
            'X-CSRF-Token': tokenCsrf,
          },
          body: jsonEncode(alteracoes),
        )
        .timeout(const Duration(seconds: 10));

    if (resposta.statusCode == 401) {
      throw Exception('Sua sessão expirou. Faça login novamente.');
    }

    if (resposta.statusCode == 403) {
      throw Exception(
        'Acesso negado. Verifique suas permissões e a segurança da sessão.',
      );
    }

    if (resposta.statusCode == 404) {
      throw Exception('Quadra não encontrada.');
    }

    if (resposta.statusCode == 422) {
      final dadosErro = jsonDecode(utf8.decode(resposta.bodyBytes));

      if (dadosErro is Map<String, dynamic>) {
        final erros = dadosErro['erros'];

        if (erros is List && erros.isNotEmpty) {
          final mensagens = erros
              .whereType<Map>()
              .map((erro) {
                final campo = erro['campo']?.toString() ?? 'Campo';
                final mensagem =
                    erro['mensagem']?.toString() ?? 'Valor inválido';
                return '$campo: $mensagem';
              })
              .join('\n');

          if (mensagens.isNotEmpty) {
            throw Exception(mensagens);
          }
        }

        throw Exception(
          dadosErro['detail']?.toString() ??
              'Dados inválidos. Verifique os campos.',
        );
      }

      throw Exception('Dados inválidos. Verifique os campos.');
    }

    if (resposta.statusCode != 200) {
      throw Exception(
        'Erro ao atualizar a quadra '
        '(HTTP ${resposta.statusCode}).',
      );
    }

    final dados = jsonDecode(utf8.decode(resposta.bodyBytes));

    if (dados is! Map<String, dynamic>) {
      throw const FormatException('Resposta inválida após atualizar a quadra.');
    }
    return dados;
  }

  Future<void> excluirFotoQuadra(int quadraId, int fotoId) async {
    final tokenCsrf = await AuthService().obterTokenCsrf();
    final url = Uri.base.resolve('/api/quadras/$quadraId/fotos/$fotoId');
    final resposta = await http.delete(
      url,
      headers: {
        'X-CSRF-Token': tokenCsrf,
      },
    ).timeout(
      const Duration(seconds: 15),
    );

    if (resposta.statusCode == 204) {
      return;
    }
    if (resposta.statusCode == 401) {
      throw Exception('Sua sessão expirou. Faça login novamente.');
    }
    if (resposta.statusCode == 403) {
      throw Exception('Você não tem permissão para excluir esta fotografia.');
    }
    if (resposta.statusCode == 404) {
      throw Exception('Fotografia não encontrada.');
    }
    throw Exception(
      'Erro ao excluir fotografia '
      '(HTTP ${resposta.statusCode}).',
    );
  }
}
