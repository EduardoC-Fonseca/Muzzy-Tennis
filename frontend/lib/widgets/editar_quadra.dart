import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/services/quadras_service.dart';

class EditarQuadraDialog extends StatefulWidget {
  final Map<String, dynamic> quadra;
  const EditarQuadraDialog({super.key, required this.quadra});

  @override
  State<EditarQuadraDialog> createState() => _EditarQuadraDialogState();
}

class _EditarQuadraDialogState extends State<EditarQuadraDialog> {
  late final Map<String, TextEditingController> _campos;
  final QuadraService _servico = QuadraService();
  late List<Map<String, dynamic>> _fotos;
  bool _enviandoFotos = false;
  bool _fotosAlteradas = false;
  int? _excluindoFotoId;
  String? _mensagemFotos;
  String? _erroFotos;
  String? _tipoPiso;
  bool _coberta = false;
  bool _ativa = false;
  bool _salvando = false;
  String? _erroSalvar;

  @override
  void initState() {
    super.initState();
    final fotosRecebidas = widget.quadra['fotos'];
    _fotos = fotosRecebidas is List
        ? fotosRecebidas.whereType<Map<String, dynamic>>().toList()
        : <Map<String, dynamic>>[];
    final quadra = widget.quadra;

    _campos = {
      for (final chave in [
        'nome',
        'descricao',
        'preco_hora',
        'limite_jogadores',
        'endereco',
        'numero',
        'bairro',
        'cidade',
        'estado',
        'cep',
      ])
        chave: TextEditingController(text: quadra[chave]?.toString() ?? ''),
    };

    final piso = quadra['tipo_piso']?.toString();
    _tipoPiso = ['saibro', 'rapida', 'grama', 'sintetico'].contains(piso)
        ? piso
        : null;
    _coberta = quadra['coberta'] == true || quadra['coberta'] == 1;
    _ativa = quadra['ativa'] == true || quadra['ativa'] == 1;
  }

  @override
  void dispose() {
    for (final controller in _campos.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _tituloSecao(String titulo, IconData icone) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        children: [
          Icon(icone, color: AppTheme.verdeMuzziTennis, size: 20),
          const SizedBox(width: 10),
          Text(
            titulo,
            style: GoogleFonts.barlowCondensed(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: AppTheme.textoBranco,
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _decoracao(String dica) {
    return InputDecoration(
      hintText: dica,
      hintStyle: GoogleFonts.barlow(color: AppTheme.textoCinza),
      filled: true,
      fillColor: AppTheme.fundoPreto,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: AppTheme.bordaPreta),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: AppTheme.verdeMuzziTennis, width: 1.5),
      ),
    );
  }

  Widget _rotulo(String titulo) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        titulo.toUpperCase(),
        style: GoogleFonts.barlowCondensed(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
          color: AppTheme.textoCinza,
        ),
      ),
    );
  }

  Widget _campo(
    String titulo,
    String chave, {
    int linhas = 1,
    TextInputType? teclado,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _rotulo(titulo),
        TextFormField(
          controller: _campos[chave],
          maxLines: linhas,
          keyboardType: teclado,
          style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoBranco),
          decoration: _decoracao('Digite o $titulo'),
        ),
      ],
    );
  }

  Widget _linha(Widget primeiro, Widget segundo) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 620) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [primeiro, const SizedBox(height: 18), segundo],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: primeiro),
            const SizedBox(width: 18),
            Expanded(child: segundo),
          ],
        );
      },
    );
  }

  Widget _campoPiso() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _rotulo('Tipo de piso'),
        DropdownButtonFormField<String>(
          initialValue: _tipoPiso,
          isExpanded: true,
          dropdownColor: AppTheme.superficiePreta,
          style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoBranco),
          decoration: _decoracao('Selecione a superfície'),
          items: const [
            DropdownMenuItem(value: 'saibro', child: Text('Saibro')),
            DropdownMenuItem(value: 'rapida', child: Text('Rápida')),
            DropdownMenuItem(value: 'grama', child: Text('Grama')),
            DropdownMenuItem(value: 'sintetico', child: Text('Sintético')),
          ],
          onChanged: (valor) {
            setState(() => _tipoPiso = valor);
          },
        ),
      ],
    );
  }

  Widget _alternador(
    String titulo,
    String descricao,
    bool valor,
    ValueChanged<bool> alterar,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.fundoPreto,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.bordaPreta),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: GoogleFonts.barlow(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textoBranco,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  descricao,
                  style: GoogleFonts.barlow(
                    fontSize: 12,
                    color: AppTheme.textoCinza,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: valor,
            activeThumbColor: AppTheme.verdeMuzziTennis,
            onChanged: alterar,
          ),
        ],
      ),
    );
  }

  Map<String, dynamic> _obterAlteracoes() {
    final original = widget.quadra;
    final alteracoes = <String, dynamic>{};

    const camposTexto = {
      'nome': 'nome da quadra',
      'descricao': 'descrição',
      'endereco': 'endereço',
      'numero': 'número',
      'bairro': 'bairro',
      'cidade': 'cidade',
      'estado': 'estado',
      'cep': 'CEP',
    };

    for (final campo in camposTexto.entries) {
      final chave = campo.key;
      var novo = _campos[chave]!.text.trim();
      var anterior = (original[chave] ?? '').toString().trim();

      if (chave == 'estado') {
        novo = novo.toUpperCase();
        anterior = anterior.toUpperCase();
      }

      if (chave == 'cep') {
        final novoSemMascara = novo.replaceAll(RegExp(r'\D'), '');
        final anteriorSemMascara = anterior.replaceAll(RegExp(r'\D'), '');
        if (novoSemMascara == anteriorSemMascara) {
          continue;
        }
      } else if (novo == anterior) {
        continue;
      }
      if (novo.isEmpty && chave != 'numero') {
        throw FormatException('O campo ${campo.value} não pode ficar vazio.');
      }

      alteracoes[chave] = chave == 'numero' && novo.isEmpty ? null : novo;
    }

    final precoTexto = _campos['preco_hora']!.text.trim().replaceAll(',', '.');
    final preco = double.tryParse(precoTexto);
    final precoAnterior = double.tryParse(original['preco_hora'].toString());

    if (preco == null || !preco.isFinite || preco <= 0) {
      throw const FormatException(
        'Informe um preço por hora válido e maior que zero.',
      );
    }

    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(precoTexto)) {
      throw const FormatException(
        'O preço deve ter no máximo duas casas decimais.',
      );
    }

    if (preco != precoAnterior) {
      alteracoes['preco_hora'] = preco;
    }

    final capacidade = int.tryParse(_campos['limite_jogadores']!.text.trim());

    final capacidadeAnterior = int.tryParse(
      original['limite_jogadores'].toString(),
    );

    if (capacidade == null || capacidade <= 0) {
      throw const FormatException(
        'A capacidade deve ser um número inteiro maior que zero.',
      );
    }

    if (capacidade != capacidadeAnterior) {
      alteracoes['limite_jogadores'] = capacidade;
    }

    if (_tipoPiso != original['tipo_piso']) {
      if (_tipoPiso == null) {
        throw const FormatException('Selecione o tipo de piso.');
      }
      alteracoes['tipo_piso'] = _tipoPiso;
    }

    final coberturaAnterior =
        original['coberta'] == true || original['coberta'] == 1;
    if (_coberta != coberturaAnterior) {
      alteracoes['coberta'] = _coberta;
    }
    final situacaoAnterior =
        original['ativa'] == true || original['ativa'] == 1;
    if (_ativa != situacaoAnterior) {
      alteracoes['ativa'] = _ativa;
    }
    return alteracoes;
  }

  Future<void> _salvarAlteracoes() async {
    if (_salvando || _enviandoFotos || _excluindoFotoId != null) return;

    try {
      final alteracoes = _obterAlteracoes();
      if (alteracoes.isEmpty) {
        setState(() {
          _erroSalvar = 'Nenhuma alteração foi realizada.';
        });
        return;
      }

      setState(() {
        _salvando = true;
        _erroSalvar = null;
      });

      final quadraId = (widget.quadra['id'] as num).toInt();
      await _servico.atualizarQuadra(quadraId, alteracoes);

      if (!mounted) return;

      Navigator.of(context).pop(true);
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _erroSalvar = erro
            .toString()
            .replaceFirst('Exception: ', '')
            .replaceFirst('FormatException: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _salvando = false;
        });
      }
    }
  }

  Future<void> _confirmarEExcluirFoto(Map<String, dynamic> foto) async {
    if (_salvando || _enviandoFotos || _excluindoFotoId != null) return;

    final idRecebido = foto['id'];
    if (idRecebido is! num) {
      setState(() {
        _erroFotos = 'Não foi possível identificar a fotografia.';
      });
      return;
    }

    final fotoId = idRecebido.toInt();

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.superficiePreta,
        title: Text(
          'EXCLUIR FOTOGRAFIA?',
          style: GoogleFonts.barlowCondensed(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: AppTheme.textoBranco,
          ),
        ),
        content: Text(
          'Esta fotografia será excluída permanentemente. '
          'Se for a principal, outra fotografia poderá assumir a capa. '
          'Deseja continuar?',
          style: GoogleFonts.barlow(color: AppTheme.textoCinza),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('CANCELAR'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'EXCLUIR',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );

    if (!mounted || confirmar != true) return;

    setState(() {
      _excluindoFotoId = fotoId;
      _erroFotos = null;
      _mensagemFotos = null;
    });

    try {
      final quadraId = (widget.quadra['id'] as num).toInt();
      await _servico.excluirFotoQuadra(quadraId, fotoId);

      if (!mounted) return;

      setState(() {
        _fotos.removeWhere((item) => item['id'] == fotoId);
        _fotosAlteradas = true;
        _mensagemFotos = 'Fotografia excluída com sucesso.';
      });

      try {
        final detalhes = await _servico.obterDetalhesQuadra(quadraId);
        if (!mounted) return;

        final fotosAtualizadas = detalhes['fotos'];
        setState(() {
          _fotos = fotosAtualizadas is List ? fotosAtualizadas.whereType<Map<String, dynamic>>().toList() : <Map<String, dynamic>>[];
        });
      } 
      catch (_) {
        if (!mounted) return;
        setState(() {
          _erroFotos = 'A fotografia foi excluída, mas não foi possível '
              'recarregar a galeria. Feche e abra o gerenciamento novamente.';
        });
      }
    } 
    catch (erro) {
      if (!mounted) return;
      setState(() {
        _erroFotos = erro
            .toString()
            .replaceFirst('Exception: ', '')
            .replaceFirst('FormatException: ', '');
      });
    } 
    finally {
      if (mounted) {
        setState(() {
          _excluindoFotoId = null;
        });
      }
    }
  }

  Widget _secaoFotografias() {
    final fotos = List<Map<String, dynamic>>.from(_fotos);
    fotos.sort((a, b) {
      final ordemA = (a['ordem'] as num?)?.toInt() ?? 0;
      final ordemB = (b['ordem'] as num?)?.toInt() ?? 0;
      return ordemA.compareTo(ordemB);
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tituloSecao('FOTOGRAFIAS DA QUADRA', Icons.photo_library_outlined),

        Text(
          '${fotos.length} fotografia(s) cadastrada(s)',
          style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.textoCinza),
        ),

        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: _enviandoFotos || _salvando || _excluindoFotoId != null || fotos.length >= 10 ? null : _selecionarEEnviarFotos,
          icon: _enviandoFotos
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.add_photo_alternate_outlined),
          label: Text(
            _enviandoFotos ? 'ENVIANDO FOTOGRAFIAS...' : 'ADICIONAR FOTOGRAFIAS',
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.verdeMuzziTennis,
            side: BorderSide(color: AppTheme.verdeMuzziTennis),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          ),
        ),
        if (_mensagemFotos != null) ...[
          const SizedBox(height: 12),
          Text(
            _mensagemFotos!,
            style: GoogleFonts.barlow(color: AppTheme.verdeMuzziTennis),
          ),
        ],
        if (_erroFotos != null) ...[
          const SizedBox(height: 12),
          Text(_erroFotos!, style: GoogleFonts.barlow(color: Colors.redAccent)),
        ],

        const SizedBox(height: 20),

        if (fotos.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            decoration: BoxDecoration(
              color: AppTheme.fundoPreto,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.bordaPreta),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 44,
                  color: AppTheme.textoCinza,
                ),
                const SizedBox(height: 12),
                Text(
                  'NENHUMA FOTOGRAFIA CADASTRADA',
                  style: GoogleFonts.barlowCondensed(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textoBranco,
                  ),
                ),
              ],
            ),
          )
        else
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: fotos.map((foto) {
              final caminho = foto['url']?.toString() ?? '';
              final url = Uri.base.resolve(caminho).toString();
              final principal = foto['principal'] == true;

              return Container(
                width: 190,
                decoration: BoxDecoration(
                  color: AppTheme.fundoPreto,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: principal ? AppTheme.verdeMuzziTennis : AppTheme.bordaPreta,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(9),
                      ),
                      child: Image.network(
                        url,
                        width: 190,
                        height: 135,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            height: 135,
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: AppTheme.textoCinza,
                            ),
                          );
                        },
                      ),
                    ),

                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(
                            principal ? Icons.star_rounded : Icons.image_outlined,
                            color: principal ? AppTheme.verdeMuzziTennis : AppTheme.textoCinza,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              principal ? 'FOTO PRINCIPAL' : 'FOTOGRAFIA',
                              style: GoogleFonts.barlowCondensed(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textoBranco,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          if (_excluindoFotoId == foto['id'])
                            const SizedBox(
                              width: 32,
                              height: 32,
                              child: Padding(
                                padding: EdgeInsets.all(6),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          else
                            IconButton(
                              tooltip: 'Excluir fotografia',
                              onPressed: _salvando || _enviandoFotos || _excluindoFotoId != null ? null : () => _confirmarEExcluirFoto(foto),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                color: AppTheme.vermelhoErro,
                              ),
                              iconSize: 20,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  Future<void> _selecionarEEnviarFotos() async {
    if (_enviandoFotos || _salvando) return;

    try {
      final selecionados = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      );

      if (selecionados.isEmpty || !mounted) {
        return;
      }

      if (_fotos.length + selecionados.length > 10) {
        throw const FormatException('O limite é de 10 fotografias por quadra.');
      }

      final arquivos = <({String nome, Uint8List bytes})>[];
      for (final arquivo in selecionados) {
        final bytes = await arquivo.readAsBytes();

        if (bytes.isEmpty) {
          throw FormatException(
            'Não foi possível ler o arquivo ${arquivo.name}.',
          );
        }

        if (bytes.lengthInBytes > 5 * 1024 * 1024) {
          throw FormatException('O arquivo ${arquivo.name} ultrapassa 5 MB.');
        }

        arquivos.add((nome: arquivo.name, bytes: bytes));
      }

      setState(() {
        _enviandoFotos = true;
        _mensagemFotos = null;
        _erroFotos = null;
      });

      final quadraId = (widget.quadra['id'] as num).toInt();
      final resposta = await _servico.enviarFotosQuadra(quadraId, arquivos);
      final aceitas = resposta['fotos'] as List;
      final rejeitadas = resposta['rejeitadas'] as List;

      if (aceitas.isNotEmpty) {
        _fotosAlteradas = true;
        final detalhes = await _servico.obterDetalhesQuadra(quadraId);

        if (!mounted) return;

        final novasFotos = detalhes['fotos'];

        setState(() {
          _fotos = novasFotos is List ? novasFotos.whereType<Map<String, dynamic>>().toList() : <Map<String, dynamic>>[];
        });
      }

      if (!mounted) return;

      final motivos = rejeitadas
          .whereType<Map>()
          .map((item) {
            final nome = item['nome_arquivo'] ?? item['nome'] ?? 'Arquivo';
            final motivo = item['motivo'] ?? 'Fotografia rejeitada.';
            return '$nome: $motivo';
          })
          .join('\n');

      setState(() {
        _mensagemFotos = '${aceitas.length} fotografia(s) adicionada(s).';
        if (motivos.isNotEmpty) {
          _erroFotos = motivos;
        }
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _erroFotos = erro
            .toString()
            .replaceFirst('Exception: ', '')
            .replaceFirst('FormatException: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _enviandoFotos = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final alturaTela = MediaQuery.sizeOf(context).height;
    return Dialog(
      backgroundColor: AppTheme.superficiePreta,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppTheme.bordaPreta),
      ),
      child: SizedBox(
        width: 940,
        height: alturaTela * 0.84,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 22, 18, 20),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'GERENCIAR QUADRA',
                          style: GoogleFonts.barlowCondensed(
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                            color: AppTheme.textoBranco,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${widget.quadra['nome'] ?? 'Quadra'} '
                          '• ID ${widget.quadra['id']}',
                          style: GoogleFonts.barlow(
                            fontSize: 14,
                            color: AppTheme.textoCinza,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar',
                    onPressed: _salvando || _enviandoFotos || _excluindoFotoId != null ? null : () => Navigator.pop(context, _fotosAlteradas),
                    icon: Icon(
                      Icons.close_rounded,
                      color: AppTheme.textoBranco,
                    ),
                  ),
                ],
              ),
            ),

            Divider(height: 1, color: AppTheme.bordaPreta),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _tituloSecao(
                      'INFORMAÇÕES GERAIS',
                      Icons.sports_tennis_rounded,
                    ),

                    _campo('Nome da quadra', 'nome'),

                    const SizedBox(height: 18),
                    _campo('Descrição', 'descricao', linhas: 3),

                    const SizedBox(height: 18),
                    _linha(
                      _campoPiso(),
                      _campo(
                        'Preço por hora (R\$)',
                        'preco_hora',
                        teclado: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),
                    _campo(
                      'Capacidade máxima de jogadores',
                      'limite_jogadores',
                      teclado: TextInputType.number,
                    ),

                    const SizedBox(height: 22),
                    _linha(
                      _alternador(
                        'Quadra coberta',
                        'Possui cobertura',
                        _coberta,
                        (valor) {
                          setState(() => _coberta = valor);
                        },
                      ),
                      _alternador(
                        'Quadra ativa',
                        'Disponível na plataforma',
                        _ativa,
                        (valor) {
                          setState(() => _ativa = valor);
                        },
                      ),
                    ),

                    const SizedBox(height: 30),
                    Divider(color: AppTheme.bordaPreta),
                    const SizedBox(height: 24),
                    _tituloSecao(
                      'ENDEREÇO DA QUADRA',
                      Icons.location_on_outlined,
                    ),

                    _linha(
                      _campo('Rua / Avenida', 'endereco'),
                      _campo('Número', 'numero'),
                    ),

                    const SizedBox(height: 18),
                    _linha(
                      _campo('Bairro', 'bairro'),
                      _campo('Cidade', 'cidade'),
                    ),

                    const SizedBox(height: 18),
                    _linha(
                      _campo('Estado (UF)', 'estado'),
                      _campo('CEP', 'cep'),
                    ),
                    const SizedBox(height: 30),

                    Divider(color: AppTheme.bordaPreta),
                    const SizedBox(height: 24),

                    _secaoFotografias(),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),

            Divider(height: 1, color: AppTheme.bordaPreta),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 14, 28, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_erroSalvar != null) ...[
                    Text(
                      _erroSalvar!,
                      style: GoogleFonts.barlow(
                        fontSize: 13,
                        color: Colors.redAccent,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: _salvando || _enviandoFotos || _excluindoFotoId != null ? null : () => Navigator.pop(context, _fotosAlteradas),
                        child: const Text('CANCELAR'),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: _salvando || _enviandoFotos || _excluindoFotoId != null ? null : _salvarAlteracoes,
                        child: _salvando
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('SALVAR ALTERAÇÕES'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
