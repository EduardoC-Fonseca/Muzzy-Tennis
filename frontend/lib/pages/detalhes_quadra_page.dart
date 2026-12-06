import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/models/quadra.dart';
import 'package:muzzi_tennis/services/quadras_service.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';
import 'package:muzzi_tennis/widgets/quadra_card.dart';
import 'package:muzzi_tennis/widgets/warning_app_snackbar.dart';

const _diasSemana = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

String _dataCurta(DateTime data) {
  final dia = data.day.toString().padLeft(2, '0');
  final mes = data.month.toString().padLeft(2, '0');
  return '$dia/$mes';
}

DateTime _soData(DateTime data) => DateTime(data.year, data.month, data.day);

/// Soma dias pelo calendário (sem depender de 24 horas exatas por dia).
DateTime _maisDias(DateTime data, int dias) => DateTime(data.year, data.month, data.day + dias);

/// Página da quadra (tarefas 45, 56 e 40): fotos, dados da quadra, horários
/// livres dos próximos dias e avaliações com a nota média. Aberta pela rota
/// `/quadra?id=`.
class DetalhesQuadraPage extends StatefulWidget {
  final int quadraId;

  const DetalhesQuadraPage({super.key, required this.quadraId});

  @override
  State<DetalhesQuadraPage> createState() => _DetalhesQuadraPageState();
}

class _DetalhesQuadraPageState extends State<DetalhesQuadraPage> {
  /// Quantos dias aparecem de cada vez no seletor de datas.
  static const _diasPorSemana = 7;

  /// Até onde o cliente pode avançar: a API aceita períodos de até 92 dias.
  static const _diasMaximosAFrente = 84;

  final _servico = QuadraService();

  QuadraDetalhe? _quadra;
  String? _erroQuadra;
  bool _carregandoQuadra = true;

  AvaliacoesQuadra? _avaliacoes;
  String? _erroAvaliacoes;

  late DateTime _inicioSemana;
  List<HorarioQuadra> _horarios = const [];
  bool _carregandoHorarios = true;
  String? _erroHorarios;
  DateTime? _diaSelecionado;
  HorarioQuadra? _horarioSelecionado;

  int _fotoSelecionada = 0;

  @override
  void initState() {
    super.initState();
    _inicioSemana = _soData(DateTime.now());
    // As cargas chamam setState, que não pode rodar dentro do initState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _carregarQuadra();
      _carregarAvaliacoes();
      _carregarHorarios();
    });
  }

  Future<void> _carregarQuadra() async {
    setState(() {
      _carregandoQuadra = true;
      _erroQuadra = null;
    });
    try {
      final quadra = await _servico.obterQuadra(widget.quadraId);
      if (!mounted) return;
      setState(() => _quadra = quadra);
    } catch (erro) {
      if (!mounted) return;
      setState(() => _erroQuadra = erro.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _carregandoQuadra = false);
    }
  }

  Future<void> _carregarAvaliacoes() async {
    try {
      final avaliacoes = await _servico.obterAvaliacoes(widget.quadraId);
      if (!mounted) return;
      setState(() {
        _avaliacoes = avaliacoes;
        _erroAvaliacoes = null;
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() => _erroAvaliacoes = erro.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _carregarHorarios() async {
    setState(() {
      _carregandoHorarios = true;
      _erroHorarios = null;
      _horarioSelecionado = null;
    });
    final fim = _maisDias(_inicioSemana, _diasPorSemana - 1);
    try {
      final horarios = await _servico.listarHorariosDisponiveis(
        widget.quadraId,
        inicio: _inicioSemana,
        fim: fim,
      );
      if (!mounted) return;
      setState(() {
        _horarios = horarios;
        // Abre no primeiro dia com horário livre, se houver.
        _diaSelecionado = horarios.isEmpty ? _inicioSemana : _soData(horarios.first.data);
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _horarios = const [];
        _erroHorarios = erro.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _carregandoHorarios = false);
    }
  }

  void _mudarSemana(int sentido) {
    _inicioSemana = _maisDias(_inicioSemana, _diasPorSemana * sentido);
    _carregarHorarios();
  }

  List<HorarioQuadra> _horariosDoDia(DateTime dia) {
    return _horarios.where((horario) => _soData(horario.data) == dia).toList();
  }

  void _reservar() {
    final horario = _horarioSelecionado;
    if (horario == null) return;
    // O formulário de reserva é a tarefa 28; quando existir, esta ação abre ele
    // com a quadra e o horário escolhidos.
    AppSnackBar.aviso(
      context,
      'Horário ${horario.horaInicio}–${horario.horaFim} de ${_dataCurta(horario.data)} '
      'selecionado. O formulário de reserva ainda será implementado.',
    );
  }

  void _voltar() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.pushReplacementNamed(context, '/quadras');
    }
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
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextButton.icon(
                        onPressed: _voltar,
                        icon: const Icon(Icons.arrow_back, size: 18),
                        label: const Text('Voltar para as quadras'),
                      ),
                      const SizedBox(height: 12),
                      _conteudo(),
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

  Widget _conteudo() {
    if (_carregandoQuadra) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 120),
        child: Center(child: CircularProgressIndicator(color: AppTheme.verdeMuzziTennis)),
      );
    }
    if (_erroQuadra != null || _quadra == null) {
      return _Painel(
        child: Column(
          children: [
            const Icon(Icons.error_outline, size: 48, color: AppTheme.textoCinza),
            const SizedBox(height: 12),
            Text(
              _erroQuadra ?? 'Quadra não encontrada.',
              textAlign: TextAlign.center,
              style: GoogleFonts.barlow(fontSize: 16, color: AppTheme.textoBranco),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: _carregarQuadra,
              icon: const Icon(Icons.refresh),
              label: const Text('Tentar novamente'),
            ),
          ],
        ),
      );
    }

    final quadra = _quadra!;
    return LayoutBuilder(
      builder: (context, constraints) {
        final largo = constraints.maxWidth >= 920;
        final principal = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _galeria(quadra),
            const SizedBox(height: 24),
            _informacoes(quadra),
            const SizedBox(height: 24),
            _secaoAvaliacoes(),
          ],
        );
        final lateral = _painelHorarios(quadra);

        if (!largo) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [principal, const SizedBox(height: 24), lateral],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 3, child: principal),
            const SizedBox(width: 28),
            Expanded(flex: 2, child: lateral),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------- fotos

  Widget _galeria(QuadraDetalhe quadra) {
    final fotos = quadra.fotos;
    final indice = _fotoSelecionada < fotos.length ? _fotoSelecionada : 0;
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            children: [
              ImagemQuadra(url: fotos.isEmpty ? null : fotos[indice].url, altura: 380),
              Positioned(
                top: 16,
                left: 16,
                child: EtiquetaSuperficie(tipo: quadra.superficie),
              ),
            ],
          ),
        ),
        if (fotos.length > 1) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 70,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: fotos.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                return GestureDetector(
                  onTap: () => setState(() => _fotoSelecionada = i),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Container(
                      width: 100,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          width: 2,
                          color: i == indice ? AppTheme.verdeMuzziTennis : Colors.transparent,
                        ),
                      ),
                      child: ImagemQuadra(url: fotos[i].url, altura: 70),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  // ----------------------------------------------------------- informações

  Widget _informacoes(QuadraDetalhe quadra) {
    final media = _avaliacoes?.notaMedia;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          quadra.nome.toUpperCase(),
          style: GoogleFonts.barlowCondensed(
            fontSize: 40,
            fontWeight: FontWeight.w800,
            color: AppTheme.textoBranco,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.place_outlined, size: 18, color: AppTheme.textoCinza),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                quadra.enderecoCompleto,
                style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoCinza),
              ),
            ),
          ],
        ),
        if (media != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              _Estrelas(nota: media, tamanho: 18),
              const SizedBox(width: 8),
              Text(
                '${media.toStringAsFixed(1).replaceAll('.', ',')} '
                '(${_avaliacoes!.totalAvaliacoes})',
                style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoBranco),
              ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _Caracteristica(
              icone: Icons.person_outline,
              texto: 'Até ${quadra.limiteJogadores} jogadores',
            ),
            _Caracteristica(
              icone: quadra.coberta ? Icons.roofing : Icons.wb_sunny_outlined,
              texto: quadra.coberta ? 'Quadra coberta' : 'Quadra descoberta',
            ),
            _Caracteristica(
              icone: Icons.layers_outlined,
              texto: 'Piso ${quadra.superficie?.descricao.toLowerCase() ?? 'não informado'}',
            ),
            _Caracteristica(
              icone: Icons.schedule,
              texto: 'A partir de ${formatarReais(quadra.precoHora)}/h',
            ),
          ],
        ),
        const SizedBox(height: 24),
        const _TituloSecao('SOBRE A QUADRA'),
        const SizedBox(height: 8),
        Text(
          quadra.descricao,
          style: GoogleFonts.barlow(fontSize: 16, color: AppTheme.textoBranco, height: 1.5),
        ),
      ],
    );
  }

  // -------------------------------------------------------------- horários

  Widget _painelHorarios(QuadraDetalhe quadra) {
    final hoje = _soData(DateTime.now());
    final podeVoltar = _inicioSemana.isAfter(hoje);
    final podeAvancar =
        _maisDias(_inicioSemana, _diasPorSemana).difference(hoje).inDays <=
            _diasMaximosAFrente;
    final fimSemana = _maisDias(_inicioSemana, _diasPorSemana - 1);

    return _Painel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: formatarReais(quadra.precoHora),
                  style: GoogleFonts.barlowCondensed(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.verdeMuzziTennis,
                  ),
                ),
                TextSpan(
                  text: ' / hora',
                  style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoCinza),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const _TituloSecao('ESCOLHA DATA E HORÁRIO'),
          const SizedBox(height: 10),
          Row(
            children: [
              IconButton(
                tooltip: 'Semana anterior',
                onPressed: _carregandoHorarios || !podeVoltar ? null : () => _mudarSemana(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  '${_dataCurta(_inicioSemana)} a ${_dataCurta(fimSemana)}',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoBranco),
                ),
              ),
              IconButton(
                tooltip: 'Próxima semana',
                onPressed: _carregandoHorarios || !podeAvancar ? null : () => _mudarSemana(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _seletorDias(),
          const SizedBox(height: 16),
          _listaHorarios(),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _horarioSelecionado == null ? null : _reservar,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.verdeMuzziTennis,
                foregroundColor: AppTheme.fundoPreto,
                disabledBackgroundColor: AppTheme.bordaPreta,
                disabledForegroundColor: AppTheme.textoCinza,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                textStyle: GoogleFonts.barlowCondensed(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
              child: Text(
                _horarioSelecionado == null
                    ? 'SELECIONE UM HORÁRIO'
                    : 'RESERVAR · ${formatarReais(_horarioSelecionado!.precoEfetivo)}',
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Sem cadastro: você só informa nome e e-mail. Cancelamento com reembolso '
            'integral até 24 horas antes do horário.',
            style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.textoCinza, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _seletorDias() {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var i = 0; i < _diasPorSemana; i++)
          Builder(
            builder: (context) {
              final dia = _maisDias(_inicioSemana, i);
              final quantidade = _carregandoHorarios ? null : _horariosDoDia(dia).length;
              final selecionado = dia == _diaSelecionado;
              final semHorario = quantidade == 0;
              final corTexto = selecionado
                  ? AppTheme.fundoPreto
                  : (semHorario ? AppTheme.textoCinza : AppTheme.textoBranco);
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _carregandoHorarios
                    ? null
                    : () => setState(() {
                          _diaSelecionado = dia;
                          _horarioSelecionado = null;
                        }),
                child: Container(
                  width: 62,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: selecionado ? AppTheme.verdeMuzziTennis : AppTheme.fundoPreto,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: selecionado ? AppTheme.verdeMuzziTennis : AppTheme.bordaPreta,
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        _diasSemana[dia.weekday - 1].toUpperCase(),
                        style: GoogleFonts.barlowCondensed(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: corTexto,
                        ),
                      ),
                      Text(
                        _dataCurta(dia),
                        style: GoogleFonts.barlow(fontSize: 13, color: corTexto),
                      ),
                      Text(
                        quantidade == null ? '·' : (semHorario ? 'lotado' : '$quantidade livres'),
                        style: GoogleFonts.barlow(
                          fontSize: 11,
                          color: selecionado ? AppTheme.fundoPreto : AppTheme.textoCinza,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _listaHorarios() {
    if (_carregandoHorarios) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator(color: AppTheme.verdeMuzziTennis)),
      );
    }
    if (_erroHorarios != null) {
      return Column(
        children: [
          Text(
            _erroHorarios!,
            textAlign: TextAlign.center,
            style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.textoCinza),
          ),
          TextButton.icon(
            onPressed: _carregarHorarios,
            icon: const Icon(Icons.refresh),
            label: const Text('Tentar novamente'),
          ),
        ],
      );
    }

    final dia = _diaSelecionado;
    final doDia = dia == null ? const <HorarioQuadra>[] : _horariosDoDia(dia);
    if (doDia.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          _horarios.isEmpty
              ? 'Nenhum horário livre nesta semana. Tente a próxima.'
              : 'Nenhum horário livre neste dia. Escolha outra data.',
          style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.textoCinza),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final horario in doDia)
              ChoiceChip(
                label: Text('${horario.horaInicio} – ${horario.horaFim}'),
                tooltip: formatarReais(horario.precoEfetivo),
                selected: _horarioSelecionado?.id == horario.id,
                showCheckmark: false,
                selectedColor: AppTheme.verdeMuzziTennis,
                backgroundColor: AppTheme.fundoPreto,
                side: BorderSide(
                  color: _horarioSelecionado?.id == horario.id
                      ? AppTheme.verdeMuzziTennis
                      : AppTheme.bordaPreta,
                ),
                labelStyle: GoogleFonts.barlow(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: _horarioSelecionado?.id == horario.id
                      ? AppTheme.fundoPreto
                      : AppTheme.textoBranco,
                ),
                onSelected: (_) => setState(() => _horarioSelecionado = horario),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Só aparecem os horários livres. Os que não estão na lista já foram '
          'reservados ou estão bloqueados pelo proprietário.',
          style: GoogleFonts.barlow(fontSize: 12, color: AppTheme.textoCinza, height: 1.4),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ avaliações

  Widget _secaoAvaliacoes() {
    final avaliacoes = _avaliacoes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _TituloSecao('AVALIAÇÕES'),
        const SizedBox(height: 12),
        if (_erroAvaliacoes != null)
          Text(
            'Não foi possível carregar as avaliações. $_erroAvaliacoes',
            style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.textoCinza),
          )
        else if (avaliacoes == null)
          const LinearProgressIndicator(color: AppTheme.verdeMuzziTennis)
        else if (avaliacoes.totalAvaliacoes == 0)
          Text(
            'Esta quadra ainda não tem avaliações. Depois de jogar, você recebe um '
            'e-mail com o link para avaliar.',
            style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoCinza),
          )
        else ...[
          _resumoAvaliacoes(avaliacoes),
          const SizedBox(height: 16),
          for (final avaliacao in avaliacoes.avaliacoes) _ItemAvaliacao(avaliacao: avaliacao),
        ],
      ],
    );
  }

  Widget _resumoAvaliacoes(AvaliacoesQuadra avaliacoes) {
    final media = avaliacoes.notaMedia ?? 0;
    final total = avaliacoes.totalAvaliacoes;
    return _Painel(
      child: Row(
        children: [
          Column(
            children: [
              Text(
                media.toStringAsFixed(1).replaceAll('.', ','),
                style: GoogleFonts.barlowCondensed(
                  fontSize: 48,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textoBranco,
                ),
              ),
              _Estrelas(nota: media, tamanho: 18),
              const SizedBox(height: 4),
              Text(
                total == 1 ? '1 avaliação' : '$total avaliações',
                style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.textoCinza),
              ),
            ],
          ),
          const SizedBox(width: 28),
          Expanded(
            child: Column(
              children: [
                for (var nota = 5; nota >= 1; nota--)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 14,
                          child: Text(
                            '$nota',
                            style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.textoCinza),
                          ),
                        ),
                        const Icon(Icons.star, size: 13, color: AppTheme.verdeMuzziTennis),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: total == 0 ? 0 : (avaliacoes.distribuicao[nota] ?? 0) / total,
                              minHeight: 8,
                              color: AppTheme.verdeMuzziTennis,
                              backgroundColor: AppTheme.bordaPreta,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 24,
                          child: Text(
                            '${avaliacoes.distribuicao[nota] ?? 0}',
                            textAlign: TextAlign.right,
                            style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.textoCinza),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ widgets

class _Painel extends StatelessWidget {
  final Widget child;

  const _Painel({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.superficiePreta,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.bordaPreta),
      ),
      child: child,
    );
  }
}

class _TituloSecao extends StatelessWidget {
  final String texto;

  const _TituloSecao(this.texto);

  @override
  Widget build(BuildContext context) {
    return Text(
      texto,
      style: GoogleFonts.barlowCondensed(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        letterSpacing: 2,
        color: AppTheme.verdeMuzziTennis,
      ),
    );
  }
}

class _Caracteristica extends StatelessWidget {
  final IconData icone;
  final String texto;

  const _Caracteristica({required this.icone, required this.texto});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.superficiePreta,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.bordaPreta),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 16, color: AppTheme.verdeMuzziTennis),
          const SizedBox(width: 6),
          Text(texto, style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.textoBranco)),
        ],
      ),
    );
  }
}

/// Estrelas de 0 a 5, com meia estrela.
class _Estrelas extends StatelessWidget {
  final double nota;
  final double tamanho;

  const _Estrelas({required this.nota, required this.tamanho});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            nota >= i
                ? Icons.star
                : (nota >= i - 0.5 ? Icons.star_half : Icons.star_border),
            size: tamanho,
            color: AppTheme.verdeMuzziTennis,
          ),
      ],
    );
  }
}

class _ItemAvaliacao extends StatelessWidget {
  final Avaliacao avaliacao;

  const _ItemAvaliacao({required this.avaliacao});

  @override
  Widget build(BuildContext context) {
    final comentario = avaliacao.comentario;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.bordaPreta)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Estrelas(nota: avaliacao.nota.toDouble(), tamanho: 15),
              const SizedBox(width: 10),
              Text(
                avaliacao.autor,
                style: GoogleFonts.barlow(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textoBranco,
                ),
              ),
              if (avaliacao.dataReserva != null) ...[
                const SizedBox(width: 8),
                Text(
                  'jogou em ${_dataCurta(avaliacao.dataReserva!)}',
                  style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.textoCinza),
                ),
              ],
            ],
          ),
          if (comentario != null && comentario.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              comentario,
              style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoBranco, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}
