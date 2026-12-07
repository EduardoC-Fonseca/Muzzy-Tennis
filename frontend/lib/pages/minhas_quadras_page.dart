import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/services/quadras_service.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';
import 'package:muzzi_tennis/widgets/editar_quadra.dart';

class MinhasQuadrasPage extends StatefulWidget {
  const MinhasQuadrasPage({super.key});

  @override
  State<MinhasQuadrasPage> createState() => _MinhasQuadrasPageState();
}

class _MinhasQuadrasPageState extends State<MinhasQuadrasPage> {
  final QuadraService _servico = QuadraService();
  int? _quadraAbrindoId;
  late Future<List<Map<String, dynamic>>> _quadras;

  @override
  void initState() {
    super.initState();
    _quadras = _servico.listarMinhasQuadras();
  }

  void _atualizar() {
    setState(() {
      _quadras = _servico.listarMinhasQuadras();
    });
  }

  String _texto(dynamic valor, {String padrao = 'Não informado'}) {
    final texto = valor?.toString().trim();
    return texto == null || texto.isEmpty ? padrao : texto;
  }

  String _localizacao(Map<String, dynamic> quadra) {
    final cidade = _texto(quadra['cidade'], padrao: '');
    final estado = _texto(quadra['estado'], padrao: '');
    if (cidade.isEmpty && estado.isEmpty) {
      return 'Localização não informada';
    }
    if (cidade.isEmpty) return estado;
    if (estado.isEmpty) return cidade;
    return '$cidade - $estado';
  }

  String _situacao(Map<String, dynamic> quadra) {
    final valor = quadra['ativa'] ?? quadra['ativo'] ?? quadra['status'];
    if (valor == true || valor == 1) return 'ATIVA';
    if (valor == false || valor == 0) return 'INATIVA';
    if (valor is String && valor.trim().isNotEmpty) {
      return valor.toUpperCase();
    }
    return 'NÃO INFORMADA';
  }

  Widget _painelInformativo({
    required IconData icone,
    required String titulo,
    required String mensagem,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
      decoration: BoxDecoration(
        color: AppTheme.superficiePreta,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.bordaPreta),
      ),
      child: Column(
        children: [
          Icon(icone, size: 52, color: AppTheme.verdeMuzziTennis),
          const SizedBox(height: 20),
          Text(
            titulo,
            textAlign: TextAlign.center,
            style: GoogleFonts.barlowCondensed(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: AppTheme.textoBranco,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            mensagem,
            textAlign: TextAlign.center,
            style: GoogleFonts.barlow(
              fontSize: 15,
              height: 1.6,
              color: AppTheme.textoCinza,
            ),
          ),
        ],
      ),
    );
  }

  Widget _cardQuadra(Map<String, dynamic> quadra) {
    final nome = _texto(quadra['nome'], padrao: 'Quadra sem nome');
    final localizacao = _localizacao(quadra);
    final situacao = _situacao(quadra);
    final corSituacao = situacao == 'ATIVA' ? AppTheme.verdeMuzziTennis : situacao == 'INATIVA' ? AppTheme.laranjaOcupado : AppTheme.textoCinza;
    final superficie = switch (quadra['tipo_piso']) {
      'saibro' => 'Saibro',
      'rapida' => 'Rápida',
      'grama' => 'Grama',
      'sintetico' => 'Sintético',
      _ => 'Não informado',
    };
    final valorCobertura = quadra['coberta'];
    final cobertura = valorCobertura == true || valorCobertura == 1 ? 'Coberta' : valorCobertura == false || valorCobertura == 0 ? 'Descoberta' : 'Não informado';
    final capacidade = quadra['limite_jogadores'];
    final textoCapacidade = capacidade == null ? 'Não informada' : '$capacidade jogadores';
    final valorPreco = quadra['preco_hora'];
    final preco = valorPreco is num ? valorPreco.toDouble() : double.tryParse(valorPreco?.toString() ?? '');
    final textoPreco = preco == null ? 'Preço não informado' : 'R\$ ${preco.toStringAsFixed(2).replaceAll('.', ',')}/hora';
    
    Widget informacao(String titulo, String valor) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: GoogleFonts.barlowCondensed(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.verdeMuzziTennis,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            valor,
            style: GoogleFonts.barlow(
              fontSize: 15,
              color: AppTheme.textoBranco,
            ),
          ),
        ],
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppTheme.superficiePreta,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.bordaPreta),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _imagemQuadra(quadra),
          const SizedBox(height: 24),
          Text(
            nome.toUpperCase(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.barlowCondensed(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppTheme.textoBranco,
            ),
          ),

          const SizedBox(height: 20),
          Text(
            'SITUAÇÃO',
            style: GoogleFonts.barlowCondensed(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.textoCinza,
            ),
          ),

          const SizedBox(height: 6),
          Text(
            situacao,
            style: GoogleFonts.barlowCondensed(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
              color: corSituacao,
            ),
          ),

          const SizedBox(height: 24),
          informacao('LOCALIZAÇÃO', localizacao),
          const SizedBox(height: 20),
          informacao('SUPERFÍCIE', superficie),
          const SizedBox(height: 20),
          Wrap(
            spacing: 36,
            runSpacing: 20,
            children: [
              informacao('COBERTURA', cobertura),
              informacao('CAPACIDADE', textoCapacidade),
            ],
          ),

          const SizedBox(height: 24),
          Divider(color: AppTheme.bordaPreta),

          const SizedBox(height: 16),
          Text(
            'VALOR DO ALUGUEL',
            style: GoogleFonts.barlowCondensed(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.textoCinza,
            ),
          ),

          const SizedBox(height: 8),
          Text(
            textoPreco,
            style: GoogleFonts.barlowCondensed(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppTheme.verdeMuzziTennis,
            ),
          ),

          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _quadraAbrindoId != null ? null : () async {
                      final quadraId = (quadra['id'] as num).toInt();
                      setState(() {
                        _quadraAbrindoId = quadraId;
                      });

                      try {
                        final detalhes = await _servico.obterDetalhesQuadra(
                          quadraId,
                        );
                        if (!mounted) return;
                          final salvou = await showDialog<bool>(
                            context: context,
                            barrierDismissible: false,
                            builder: (context) => EditarQuadraDialog(
                              quadra: detalhes,
                            ),
                          );

                          if (!mounted) return;

                          if (salvou == true) {
                            _atualizar();

                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Quadra atualizada com sucesso!',
                                ),
                              ),
                            );
                          }
                      } 
                      catch (erro) {
                        if (!mounted) return;

                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              erro.toString().replaceFirst('Exception: ', ''),
                            ),
                          ),
                        );
                      } 
                      finally {
                        if (mounted) {
                          setState(() {
                            _quadraAbrindoId = null;
                          });
                        }
                      }
                    },
              icon: _quadraAbrindoId == quadra['id'] ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.settings_outlined),
              label: Text(
                _quadraAbrindoId == quadra['id'] ? 'CARREGANDO...' : 'GERENCIAR QUADRA',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.verdeMuzziTennis,
                side: const BorderSide(color: AppTheme.verdeMuzziTennis),
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => Navigator.pushNamed(
                context,
                '/horarios-quadra?id=${(quadra['id'] as num).toInt()}',
              ),
              icon: const Icon(Icons.schedule_rounded),
              label: const Text('HORÁRIOS'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.verdeMuzziTennis,
                foregroundColor: AppTheme.fundoPreto,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _listaQuadras(List<Map<String, dynamic>> quadras) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const espacamento = 20.0;
        final colunas = constraints.maxWidth >= 1100 ? 3 : constraints.maxWidth >= 700 ? 2 : 1;
        final larguraCard = (constraints.maxWidth - (colunas - 1) * espacamento) / colunas;
        return Wrap(
          spacing: espacamento,
          runSpacing: espacamento,
          children: quadras.map((quadra) {
            return SizedBox(width: larguraCard, child: _cardQuadra(quadra));
          }).toList(),
        );
      },
    );
  }

  Widget _conteudoQuadras() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _quadras,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _painelInformativo(
            icone: Icons.hourglass_top_rounded,
            titulo: 'CARREGANDO QUADRAS',
            mensagem: 'Consultando suas quadras cadastradas...',
          );
        }
        if (snapshot.hasError) {
          return _painelInformativo(
            icone: Icons.error_outline_rounded,
            titulo: 'ERRO AO CARREGAR QUADRAS',
            mensagem: snapshot.error.toString().replaceFirst('Exception: ', ''),
          );
        }
        final quadras = snapshot.data ?? [];

        if (quadras.isEmpty) {
          return _painelInformativo(
            icone: Icons.sports_tennis_rounded,
            titulo: 'NENHUMA QUADRA CADASTRADA',
            mensagem:
                'Você ainda não possui quadras cadastradas.\n'
                'Quando uma quadra for vinculada à sua conta, '
                'ela aparecerá aqui.',
          );
        }

        return _listaQuadras(quadras);
      },
    );
  }

  Widget _imagemQuadra(Map<String, dynamic> quadra) {
    final foto = quadra['foto_principal'];
    String? caminho;
    if (foto is Map) {
      caminho = foto['url']?.toString();
    } else if (foto is String) {
      caminho = foto;
    }

    Widget imagemIndisponivel() {
      return Container(
        width: double.infinity,
        height: 220,
        decoration: BoxDecoration(
          color: AppTheme.fundoPreto,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.sports_tennis_rounded,
              size: 48,
              color: AppTheme.verdeMuzziTennis,
            ),
            const SizedBox(height: 12),
            Text(
              'SEM FOTO CADASTRADA',
              style: GoogleFonts.barlowCondensed(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
                color: AppTheme.textoCinza,
              ),
            ),
          ],
        ),
      );
    }

    if (caminho == null || caminho.trim().isEmpty) {
      return imagemIndisponivel();
    }
    final url = Uri.base.resolve(caminho.trim()).toString();
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        url,
        width: double.infinity,
        height: 220,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return imagemIndisponivel();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.fundoPreto,
      body: Column(
        children: [
          const AppNavebar(),
          Expanded(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(48, 20, 48, 40),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ÁREA DO PROPRIETÁRIO',
                        style: GoogleFonts.barlowCondensed(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2,
                          color: AppTheme.verdeMuzziTennis,
                        ),
                      ),

                      const SizedBox(height: 1),
                      Text(
                        'MINHAS QUADRAS',
                        style: GoogleFonts.barlowCondensed(
                          fontSize: 56,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.textoBranco,
                        ),
                      ),

                      const SizedBox(height: 1),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Acompanhe as quadras cadastradas '
                              'e gerencie seus espaços.',
                              style: GoogleFonts.barlow(
                                fontSize: 16,
                                color: AppTheme.textoCinza,
                              ),
                            ),
                          ),

                          const SizedBox(width: 16),

                          ElevatedButton.icon(
                            onPressed: () async {
                              await Navigator.pushNamed(context, '/cadastro-quadras');
                              if (mounted) _atualizar();
                            },
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('NOVA QUADRA'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.verdeMuzziTennis,
                              foregroundColor: AppTheme.fundoPreto,
                            ),
                          ),

                          const SizedBox(width: 12),

                          OutlinedButton.icon(
                            onPressed: _atualizar,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('ATUALIZAR'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.verdeMuzziTennis,
                              side: const BorderSide(
                                color: AppTheme.verdeMuzziTennis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      _conteudoQuadras(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
