import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/services/quadras_service.dart';

class EditarQuadraDialog extends StatefulWidget {
  final Map<String, dynamic> quadra;

  const EditarQuadraDialog({
    super.key,
    required this.quadra,
  });

  @override
  State<EditarQuadraDialog> createState() =>
      _EditarQuadraDialogState();
}

class _EditarQuadraDialogState extends State<EditarQuadraDialog> {
  late final Map<String, TextEditingController> _campos;
  final QuadraService _servico = QuadraService();

  String? _tipoPiso;
  bool _coberta = false;
  bool _ativa = false;
  bool _salvando = false;
  String? _erroSalvar;

  @override
  void initState() {
    super.initState();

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
        chave: TextEditingController(
          text: quadra[chave]?.toString() ?? '',
        ),
    };

    final piso = quadra['tipo_piso']?.toString();

    _tipoPiso = [
      'saibro',
      'rapida',
      'grama',
      'sintetico',
    ].contains(piso) ? piso : null;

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
          Icon(
            icone,
            color: AppTheme.verdeMuzziTennis,
            size: 20,
          ),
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
      hintStyle: GoogleFonts.barlow(
        color: AppTheme.textoCinza,
      ),
      filled: true,
      fillColor: AppTheme.fundoPreto,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 16,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(
          color: AppTheme.bordaPreta,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(
          color: AppTheme.verdeMuzziTennis,
          width: 1.5,
        ),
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

  Widget _campo(String titulo, String chave, {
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
          style: GoogleFonts.barlow(
            fontSize: 15,
            color: AppTheme.textoBranco,
          ),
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
            children: [
              primeiro,
              const SizedBox(height: 18),
              segundo,
            ],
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
          style: GoogleFonts.barlow(
            fontSize: 15,
            color: AppTheme.textoBranco,
          ),
          decoration: _decoracao('Selecione a superfície'),
          items: const [
            DropdownMenuItem(
              value: 'saibro',
              child: Text('Saibro'),
            ),
            DropdownMenuItem(
              value: 'rapida',
              child: Text('Rápida'),
            ),
            DropdownMenuItem(
              value: 'grama',
              child: Text('Grama'),
            ),
            DropdownMenuItem(
              value: 'sintetico',
              child: Text('Sintético'),
            ),
          ],
          onChanged: (valor) {
            setState(() => _tipoPiso = valor);
          },
        ),
      ],
    );
  }

  Widget _alternador(String titulo, String descricao, bool valor, ValueChanged<bool> alterar) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: AppTheme.fundoPreto,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: AppTheme.bordaPreta,
        ),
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
      } 
      else if (novo == anterior) {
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

    final capacidade = int.tryParse(
      _campos['limite_jogadores']!.text.trim(),
    );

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
        throw const FormatException(
          'Selecione o tipo de piso.',
        );
      }

      alteracoes['tipo_piso'] = _tipoPiso;
    }

    final coberturaAnterior = original['coberta'] == true || original['coberta'] == 1;

    if (_coberta != coberturaAnterior) {
      alteracoes['coberta'] = _coberta;
    }

    final situacaoAnterior = original['ativa'] == true || original['ativa'] == 1;

    if (_ativa != situacaoAnterior) {
      alteracoes['ativa'] = _ativa;
    }
    return alteracoes;
  }

  Future<void> _salvarAlteracoes() async {
    if (_salvando) return;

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
    } 
    catch (erro) {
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

  @override
  Widget build(BuildContext context) {
    final alturaTela = MediaQuery.sizeOf(context).height;
    return Dialog(
      backgroundColor: AppTheme.superficiePreta,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 20,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: AppTheme.bordaPreta,
        ),
      ),
      child: SizedBox(
        width: 940,
        height: alturaTela * 0.84,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                28, 22, 18, 20,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.start,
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
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(
                      Icons.close_rounded,
                      color: AppTheme.textoBranco,
                    ),
                  ),
                ],
              ),
            ),

            Divider(
              height: 1,
              color: AppTheme.bordaPreta,
            ),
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
                    _campo(
                      'Descrição',
                      'descricao',
                      linhas: 3,
                    ),

                    const SizedBox(height: 18),
                    _linha(
                      _campoPiso(),
                      _campo(
                        'Preço por hora (R\$)',
                        'preco_hora',
                        teclado:
                            const TextInputType.numberWithOptions(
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

                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),

            Divider(
              height: 1,
              color: AppTheme.bordaPreta,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                28, 14, 28, 18,
              ),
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
                        onPressed: _salvando ? null : () => Navigator.pop(context, false),
                        child: const Text('CANCELAR'),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: _salvando ? null : _salvarAlteracoes,
                        child: _salvando ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ) : const Text('SALVAR ALTERAÇÕES')),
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
