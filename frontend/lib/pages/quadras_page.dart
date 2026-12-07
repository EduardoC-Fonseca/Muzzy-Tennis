import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/models/quadra.dart';
import 'package:muzzi_tennis/models/tipo_superficie.dart';
import 'package:muzzi_tennis/services/quadras_service.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';
import 'package:muzzi_tennis/widgets/quadra_card.dart';

/// Consulta das quadras (tarefas 45 e 56): filtros por cidade, tipo de piso e
/// cobertura, cards no estilo do protótipo e paginação. Recebe um
/// [FiltroQuadras] como argumento quando vem da busca da página inicial.
class QuadrasPage extends StatefulWidget {
  const QuadrasPage({super.key});

  @override
  State<QuadrasPage> createState() => _QuadrasPageState();
}

class _QuadrasPageState extends State<QuadrasPage> {
  static const _porPagina = 12;

  final _servico = QuadraService();
  final _cidadeController = TextEditingController();

  TipoSuperficie? _superficie;
  bool? _coberta;
  int _pagina = 1;

  bool _carregando = true;
  String? _erro;
  PaginaQuadras? _resultado;
  bool _iniciado = false;

  /// Muda ao limpar os filtros, para os campos de seleção voltarem ao padrão
  /// (o `initialValue` só é lido na criação do campo).
  int _versaoFiltros = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_iniciado) return;
    _iniciado = true;
    final argumento = ModalRoute.of(context)?.settings.arguments;
    if (argumento is FiltroQuadras) {
      _cidadeController.text = argumento.cidade;
      _superficie = argumento.superficie;
      _coberta = argumento.coberta;
    }
    // _buscar chama setState, que não deve rodar durante a montagem da tela.
    WidgetsBinding.instance.addPostFrameCallback((_) => _buscar());
  }

  @override
  void dispose() {
    _cidadeController.dispose();
    super.dispose();
  }

  FiltroQuadras get _filtro => FiltroQuadras(
        cidade: _cidadeController.text,
        superficie: _superficie,
        coberta: _coberta,
      );

  bool get _temFiltro =>
      _cidadeController.text.trim().isNotEmpty || _superficie != null || _coberta != null;

  Future<void> _buscar({int pagina = 1}) async {
    setState(() {
      _carregando = true;
      _erro = null;
      _pagina = pagina;
    });
    try {
      final resultado = await _servico.buscarPaginaQuadras(
        _filtro,
        pagina: pagina,
        porPagina: _porPagina,
      );
      if (!mounted) return;
      setState(() => _resultado = resultado);
    } catch (erro) {
      if (!mounted) return;
      setState(() => _erro = erro.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  void _limparFiltros() {
    _cidadeController.clear();
    setState(() {
      _superficie = null;
      _coberta = null;
      _versaoFiltros++;
    });
    _buscar();
  }

  void _abrirQuadra(QuadraResumo quadra) {
    Navigator.pushNamed(context, '/quadra?id=${quadra.id}');
  }

  @override
  Widget build(BuildContext context) {
    final larguraTela = MediaQuery.sizeOf(context).width;
    final margemHorizontal = larguraTela < 600 ? 16.0 : larguraTela < 900 ? 24.0 : 48.0;

    return Scaffold(
      backgroundColor: AppTheme.fundoPreto,
      body: Column(
        children: [
          const AppNavebar(),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                margemHorizontal, 24, margemHorizontal, 40,
              ),
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _cabecalho(),
                    const SizedBox(height: 24),
                    _barraFiltros(),
                    const SizedBox(height: 28),
                    _conteudo(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cabecalho() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ENCONTRE SUA QUADRA',
          style: GoogleFonts.barlowCondensed(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 2,
            color: AppTheme.verdeMuzziTennis,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'QUADRAS DISPONÍVEIS',
          style: GoogleFonts.barlowCondensed(
            fontSize: 44,
            fontWeight: FontWeight.w800,
            color: AppTheme.textoBranco,
          ),
        ),
        Text(
          'Escolha a quadra, veja os horários livres e reserve sem precisar criar conta.',
          style: GoogleFonts.barlow(fontSize: 16, color: AppTheme.textoCinza),
        ),
      ],
    );
  }

  InputDecoration _decoracao(String rotulo, IconData icone) {
    return InputDecoration(
      labelText: rotulo,
      prefixIcon: Icon(icone, size: 20),
      isDense: true,
      filled: true,
      fillColor: AppTheme.superficiePreta,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppTheme.bordaPreta),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppTheme.bordaPreta),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppTheme.verdeMuzziTennis),
      ),
    );
  }

  Widget _barraFiltros() {
    final cidade = SizedBox(
      width: 320,
      child: TextField(
        controller: _cidadeController,
        onSubmitted: (_) => _buscar(),
        decoration: _decoracao('Cidade', Icons.place_outlined).copyWith(
          hintText: 'Ex.: João Monlevade',
        ),
      ),
    );

    final superficie = SizedBox(
      width: 220,
      child: DropdownButtonFormField<TipoSuperficie?>(
        key: ValueKey('piso-$_versaoFiltros'),
        initialValue: _superficie,
        isExpanded: true,
        decoration: _decoracao('Tipo de piso', Icons.layers_outlined),
        items: [
          const DropdownMenuItem<TipoSuperficie?>(value: null, child: Text('Qualquer tipo')),
          for (final tipo in TipoSuperficie.values)
            DropdownMenuItem<TipoSuperficie?>(value: tipo, child: Text(tipo.descricao)),
        ],
        onChanged: (valor) {
          setState(() => _superficie = valor);
          _buscar();
        },
      ),
    );

    final coberta = SizedBox(
      width: 200,
      child: DropdownButtonFormField<bool?>(
        key: ValueKey('coberta-$_versaoFiltros'),
        initialValue: _coberta,
        isExpanded: true,
        decoration: _decoracao('Cobertura', Icons.roofing),
        items: const [
          DropdownMenuItem<bool?>(value: null, child: Text('Todas')),
          DropdownMenuItem<bool?>(value: true, child: Text('Coberta')),
          DropdownMenuItem<bool?>(value: false, child: Text('Descoberta')),
        ],
        onChanged: (valor) {
          setState(() => _coberta = valor);
          _buscar();
        },
      ),
    );

    final botaoBuscar = SizedBox(
      height: 48,
      child: ElevatedButton.icon(
        onPressed: _carregando ? null : () => _buscar(),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.verdeMuzziTennis,
          foregroundColor: AppTheme.fundoPreto,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: GoogleFonts.barlowCondensed(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            letterSpacing: 1,
          ),
        ),
        icon: const Icon(Icons.search),
        label: const Text('BUSCAR'),
      ),
    );

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        cidade,
        superficie,
        coberta,
        botaoBuscar,
        if (_temFiltro)
          TextButton(
            onPressed: _carregando ? null : _limparFiltros,
            child: const Text('Limpar filtros'),
          ),
      ],
    );
  }

  Widget _conteudo() {
    if (_carregando && _resultado == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 80),
        child: Center(
          child: CircularProgressIndicator(color: AppTheme.verdeMuzziTennis),
        ),
      );
    }

    if (_erro != null) {
      return _mensagem(
        icone: Icons.wifi_off_rounded,
        titulo: 'Não foi possível carregar as quadras',
        texto: _erro!,
        acao: TextButton.icon(
          onPressed: () => _buscar(pagina: _pagina),
          icon: const Icon(Icons.refresh),
          label: const Text('Tentar novamente'),
        ),
      );
    }

    final resultado = _resultado!;
    if (resultado.itens.isEmpty) {
      return _mensagem(
        icone: Icons.search_off_rounded,
        titulo: 'Nenhuma quadra encontrada',
        texto: _temFiltro
            ? 'Tente outra cidade ou remova algum filtro.'
            : 'Ainda não há quadras cadastradas na plataforma.',
        acao: _temFiltro
            ? TextButton(onPressed: _limparFiltros, child: const Text('Limpar filtros'))
            : null,
      );
    }

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: _carregando ? 0.4 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            resultado.total == 1 ? '1 quadra encontrada' : '${resultado.total} quadras encontradas',
            style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoCinza),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              const espaco = 20.0;
              final largura = constraints.maxWidth;
              final colunas = largura >= 1000 ? 3 : (largura >= 650 ? 2 : 1);
              final larguraCard = (largura - espaco * (colunas - 1)) / colunas;
              return Wrap(
                spacing: espaco,
                runSpacing: espaco,
                children: [
                  for (final quadra in resultado.itens)
                    SizedBox(
                      width: larguraCard,
                      child: QuadraCard(
                        quadra: quadra,
                        onTap: () => _abrirQuadra(quadra),
                      ),
                    ),
                ],
              );
            },
          ),
          if (resultado.totalPaginas > 1) ...[
            const SizedBox(height: 28),
            _paginacao(resultado),
          ],
        ],
      ),
    );
  }

  Widget _paginacao(PaginaQuadras resultado) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'Página anterior',
          onPressed: _carregando || _pagina <= 1 ? null : () => _buscar(pagina: _pagina - 1),
          icon: const Icon(Icons.chevron_left),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'Página $_pagina de ${resultado.totalPaginas}',
            style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoBranco),
          ),
        ),
        IconButton(
          tooltip: 'Próxima página',
          onPressed: _carregando || _pagina >= resultado.totalPaginas
              ? null
              : () => _buscar(pagina: _pagina + 1),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }

  Widget _mensagem({
    required IconData icone,
    required String titulo,
    required String texto,
    Widget? acao,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
      decoration: BoxDecoration(
        color: AppTheme.superficiePreta,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.bordaPreta),
      ),
      child: Column(
        children: [
          Icon(icone, size: 48, color: AppTheme.textoCinza),
          const SizedBox(height: 16),
          Text(
            titulo,
            textAlign: TextAlign.center,
            style: GoogleFonts.barlowCondensed(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: AppTheme.textoBranco,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoCinza),
          ),
          if (acao != null) ...[const SizedBox(height: 16), acao],
        ],
      ),
    );
  }
}
