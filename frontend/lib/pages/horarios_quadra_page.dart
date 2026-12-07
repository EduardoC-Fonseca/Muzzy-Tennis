import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/core/validadores_quadra.dart' show validarPreco, lerPreco;
import 'package:muzzi_tennis/models/quadra.dart';
import 'package:muzzi_tennis/services/auth_session.dart';
import 'package:muzzi_tennis/services/dados_exemplo_quadras.dart';
import 'package:muzzi_tennis/services/horarios_service.dart';
import 'package:muzzi_tennis/services/quadras_service.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';
import 'package:muzzi_tennis/widgets/quadra_card.dart' show formatarReais;
import 'package:muzzi_tennis/widgets/warning_app_snackbar.dart';

const _diasCurtos = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

String _dataCurta(DateTime data) =>
    '${data.day.toString().padLeft(2, '0')}/${data.month.toString().padLeft(2, '0')}';

DateTime _soData(DateTime data) => DateTime(data.year, data.month, data.day);

DateTime _maisDias(DateTime data, int dias) => DateTime(data.year, data.month, data.day + dias);

Color _corStatus(HorarioQuadra horario) {
  if (horario.reservado) return const Color(0xFF4A90D9);
  if (horario.bloqueado) return AppTheme.textoCinza;
  return AppTheme.verdeMuzziTennis;
}

String _rotuloStatus(HorarioQuadra horario) {
  if (horario.reservado) return 'Reservado';
  if (horario.bloqueado) return 'Bloqueado';
  return 'Livre';
}

/// Horários da quadra para o dono (tarefa 60; contrato 6.11, 7.7 e 7.8): semana a
/// semana, com o status de cada horário, geração em lote e ações de bloquear,
/// desbloquear, mudar o preço e remover. Rota `/horarios-quadra?id=`.
class HorariosQuadraPage extends StatelessWidget {
  final int quadraId;

  const HorariosQuadraPage({super.key, required this.quadraId});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthSession.instance,
      builder: (context, _) {
        final sessao = AuthSession.instance;
        final liberado = sessao.ehDonoQuadra || sessao.ehAdministrador || usarDadosExemplo;
        return Scaffold(
          backgroundColor: AppTheme.fundoPreto,
          body: Column(
            children: [
              const AppNavebar(),
              Expanded(
                child: liberado
                    ? _GerenciarHorarios(quadraId: quadraId)
                    : Center(
                        child: Text(
                          'Entre com a conta do proprietário para gerenciar os horários.',
                          style: GoogleFonts.barlow(fontSize: 16, color: AppTheme.textoCinza),
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GerenciarHorarios extends StatefulWidget {
  final int quadraId;

  const _GerenciarHorarios({required this.quadraId});

  @override
  State<_GerenciarHorarios> createState() => _GerenciarHorariosState();
}

class _GerenciarHorariosState extends State<_GerenciarHorarios> {
  final _horariosService = HorariosService();
  final _quadrasService = QuadraService();

  QuadraDetalhe? _quadra;
  late DateTime _inicioSemana;
  DateTime? _diaSelecionado;
  List<HorarioQuadra> _horarios = const [];
  bool _carregando = true;
  String? _erro;
  int? _horarioOcupado;

  @override
  void initState() {
    super.initState();
    _inicioSemana = _soData(DateTime.now());
    _diaSelecionado = _inicioSemana;
    WidgetsBinding.instance.addPostFrameCallback((_) => _carregarTudo());
  }

  Future<void> _carregarTudo() async {
    try {
      final quadra = await _quadrasService.obterQuadra(widget.quadraId);
      if (mounted) setState(() => _quadra = quadra);
    } catch (_) {
      // Sem o nome da quadra a tela ainda funciona: só o título fica genérico.
    }
    await _carregarSemana();
  }

  Future<void> _carregarSemana() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final horarios = await _horariosService.listar(
        widget.quadraId,
        inicio: _inicioSemana,
        fim: _maisDias(_inicioSemana, 6),
      );
      if (!mounted) return;
      setState(() => _horarios = horarios);
    } on HorarioApiException catch (erro) {
      if (!mounted) return;
      setState(() => _erro = erro.mensagem);
    } catch (erro) {
      if (!mounted) return;
      setState(() => _erro = erro.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  void _mudarSemana(int sentido) {
    _inicioSemana = _maisDias(_inicioSemana, 7 * sentido);
    _diaSelecionado = _inicioSemana;
    _carregarSemana();
  }

  List<HorarioQuadra> _doDia(DateTime dia) => _horarios.where((h) => _soData(h.data) == dia).toList();

  // ------------------------------------------------------------ ações

  Future<void> _executar(HorarioQuadra horario, Future<void> Function() acao, String sucesso) async {
    setState(() => _horarioOcupado = horario.id);
    try {
      await acao();
      if (!mounted) return;
      AppSnackBar.sucesso(context, sucesso);
      await _carregarSemana();
    } on HorarioApiException catch (erro) {
      if (!mounted) return;
      if (erro.code == 'HORARIO_COM_HISTORICO') {
        await _oferecerBloqueio(horario, erro.mensagem);
      } else {
        AppSnackBar.erro(context, erro.mensagem);
        if (erro.code == 'HORARIO_RESERVADO' || erro.code == 'HORARIO_PASSADO') await _carregarSemana();
      }
    } finally {
      if (mounted) setState(() => _horarioOcupado = null);
    }
  }

  Future<void> _oferecerBloqueio(HorarioQuadra horario, String mensagem) async {
    final bloquear = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: const Text('Não dá para remover'),
        content: Text('$mensagem\n\nBloquear este horário faz ele sumir para os clientes.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(contexto, false), child: const Text('CANCELAR')),
          ElevatedButton(onPressed: () => Navigator.pop(contexto, true), child: const Text('BLOQUEAR')),
        ],
      ),
    );
    if (bloquear == true && mounted) {
      await _executar(
        horario,
        () => _horariosService.alterar(widget.quadraId, horario.id, status: 'bloqueado'),
        'Horário bloqueado.',
      );
    }
  }

  Future<void> _alterarPreco(HorarioQuadra horario) async {
    final controller = TextEditingController(
      text: horario.preco == null ? '' : horario.preco!.toStringAsFixed(2).replaceAll('.', ','),
    );
    final chave = GlobalKey<FormState>();
    final resultado = await showDialog<({bool limpar, double? preco})>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text('Preço de ${horario.horaInicio} em ${_dataCurta(horario.data)}'),
        content: Form(
          key: chave,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Preço deste horário (R\$)',
              helperText: 'Deixe vazio para usar o preço da quadra'
                  '${_quadra == null ? '' : ' (${formatarReais(_quadra!.precoHora)})'}.',
              border: const OutlineInputBorder(),
            ),
            validator: (valor) => (valor ?? '').trim().isEmpty ? null : validarPreco(valor),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(contexto), child: const Text('CANCELAR')),
          ElevatedButton(
            onPressed: () {
              if (!(chave.currentState?.validate() ?? false)) return;
              final texto = controller.text.trim();
              Navigator.pop(contexto, (limpar: texto.isEmpty, preco: texto.isEmpty ? null : lerPreco(texto)));
            },
            child: const Text('SALVAR'),
          ),
        ],
      ),
    );
    // O controller não é descartado aqui: o diálogo ainda pode estar animando a saída.
    if (resultado == null || !mounted) return;
    await _executar(
      horario,
      () => _horariosService.alterar(
        widget.quadraId,
        horario.id,
        preco: resultado.preco,
        limparPreco: resultado.limpar,
      ),
      resultado.limpar ? 'O horário voltou ao preço da quadra.' : 'Preço atualizado.',
    );
  }

  Future<void> _remover(HorarioQuadra horario) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: const Text('Remover horário?'),
        content: Text('${horario.horaInicio}–${horario.horaFim} de ${_dataCurta(horario.data)} deixa de existir.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(contexto, false), child: const Text('CANCELAR')),
          ElevatedButton(onPressed: () => Navigator.pop(contexto, true), child: const Text('REMOVER')),
        ],
      ),
    );
    if (confirmar == true && mounted) {
      await _executar(
        horario,
        () => _horariosService.remover(widget.quadraId, horario.id),
        'Horário removido.',
      );
    }
  }

  Future<void> _gerar() async {
    final pedido = await showDialog<_PedidoGeracao>(
      context: context,
      builder: (_) => _DialogoGerarHorarios(precoQuadra: _quadra?.precoHora),
    );
    if (pedido == null || !mounted) return;
    try {
      final resultado = await _horariosService.gerar(
        widget.quadraId,
        dataInicio: pedido.inicio,
        dataFim: pedido.fim,
        diasSemana: pedido.dias,
        minutoAbertura: pedido.abertura,
        minutoFechamento: pedido.fechamento,
        preco: pedido.preco,
      );
      if (!mounted) return;
      await _mostrarResultadoGeracao(resultado);
      // Mostra a semana em que a geração começou.
      _inicioSemana = _soData(pedido.inicio);
      _diaSelecionado = _inicioSemana;
      await _carregarSemana();
    } on HorarioApiException catch (erro) {
      if (!mounted) return;
      AppSnackBar.erro(
        context,
        erro.code == 'PERIODO_SEM_DATAS' ? 'O período não tem nenhum dos dias escolhidos.' : erro.mensagem,
      );
    }
  }

  Future<void> _mostrarResultadoGeracao(ResultadoGeracaoHorarios resultado) {
    final motivos = <String, int>{};
    for (final ignorado in resultado.ignorados) {
      final motivo = switch (ignorado.code) {
        'HORARIO_JA_CADASTRADO' => 'já existiam',
        'HORARIO_SOBREPOSTO' => 'se sobrepunham a outro horário',
        'HORARIO_PASSADO' => 'já tinham passado',
        _ => ignorado.motivo,
      };
      motivos[motivo] = (motivos[motivo] ?? 0) + 1;
    }
    final criados = resultado.criados.length;
    return showDialog<void>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text(criados == 0 ? 'Nenhum horário novo' : '$criados horário(s) criado(s)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (resultado.ignorados.isEmpty)
              const Text('Todos os horários do período foram criados.')
            else ...[
              Text('${resultado.ignorados.length} não foram criados:'),
              const SizedBox(height: 6),
              for (final entrada in motivos.entries) Text('• ${entrada.value} ${entrada.key}'),
            ],
          ],
        ),
        actions: [ElevatedButton(onPressed: () => Navigator.pop(contexto), child: const Text('OK'))],
      ),
    );
  }

  // ------------------------------------------------------------- telas

  @override
  Widget build(BuildContext context) {
    final fimSemana = _maisDias(_inicioSemana, 6);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('Voltar'),
              ),
              Text(
                'HORÁRIOS',
                style: GoogleFonts.barlowCondensed(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                  color: AppTheme.verdeMuzziTennis,
                ),
              ),
              Text(
                (_quadra?.nome ?? 'Quadra').toUpperCase(),
                style: GoogleFonts.barlowCondensed(
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.textoBranco,
                ),
              ),
              Text(
                'Os clientes só veem e reservam os horários livres que ainda não começaram. '
                'Horários reservados não podem ser alterados.',
                style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoCinza),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: _gerar,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('GERAR HORÁRIOS'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.verdeMuzziTennis,
                      foregroundColor: AppTheme.fundoPreto,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    ),
                  ),
                  _legenda(AppTheme.verdeMuzziTennis, 'Livre'),
                  _legenda(const Color(0xFF4A90D9), 'Reservado'),
                  _legenda(AppTheme.textoCinza, 'Bloqueado'),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Semana anterior',
                    onPressed: _carregando ? null : () => _mudarSemana(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text(
                    '${_dataCurta(_inicioSemana)} a ${_dataCurta(fimSemana)}',
                    style: GoogleFonts.barlow(fontSize: 16, color: AppTheme.textoBranco),
                  ),
                  IconButton(
                    tooltip: 'Próxima semana',
                    onPressed: _carregando ? null : () => _mudarSemana(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Atualizar',
                    onPressed: _carregando ? null : _carregarSemana,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _seletorDias(),
              const SizedBox(height: 16),
              _listaDoDia(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _legenda(Color cor, String texto) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: cor, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(texto, style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.textoCinza)),
      ],
    );
  }

  Widget _seletorDias() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < 7; i++)
          Builder(builder: (context) {
            final dia = _maisDias(_inicioSemana, i);
            final doDia = _carregando ? const <HorarioQuadra>[] : _doDia(dia);
            final livres = doDia.where((h) => h.disponivel && !h.passado).length;
            final reservados = doDia.where((h) => h.reservado).length;
            final selecionado = dia == _diaSelecionado;
            final corTexto = selecionado ? AppTheme.fundoPreto : AppTheme.textoBranco;
            return InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _diaSelecionado = dia),
              child: Container(
                width: 96,
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                decoration: BoxDecoration(
                  color: selecionado ? AppTheme.verdeMuzziTennis : AppTheme.superficiePreta,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: selecionado ? AppTheme.verdeMuzziTennis : AppTheme.bordaPreta),
                ),
                child: Column(
                  children: [
                    Text(
                      '${_diasCurtos[dia.weekday - 1].toUpperCase()} ${_dataCurta(dia)}',
                      style: GoogleFonts.barlowCondensed(fontSize: 15, fontWeight: FontWeight.w700, color: corTexto),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _carregando
                          ? '·'
                          : doDia.isEmpty
                              ? 'sem horários'
                              : '$livres livres · $reservados res.',
                      style: GoogleFonts.barlow(
                        fontSize: 11,
                        color: selecionado ? AppTheme.fundoPreto : AppTheme.textoCinza,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _listaDoDia() {
    if (_carregando) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator(color: AppTheme.verdeMuzziTennis)),
      );
    }
    if (_erro != null) {
      return Column(
        children: [
          Text(_erro!, style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.vermelhoErro)),
          TextButton.icon(
            onPressed: _carregarSemana,
            icon: const Icon(Icons.refresh),
            label: const Text('Tentar novamente'),
          ),
        ],
      );
    }
    final dia = _diaSelecionado ?? _inicioSemana;
    final doDia = _doDia(dia);
    if (doDia.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: AppTheme.superficiePreta,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.bordaPreta),
        ),
        child: Column(
          children: [
            const Icon(Icons.event_busy_outlined, size: 40, color: AppTheme.textoCinza),
            const SizedBox(height: 10),
            Text(
              'Nenhum horário neste dia. Use "Gerar horários" para criar.',
              textAlign: TextAlign.center,
              style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoCinza),
            ),
          ],
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.superficiePreta,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.bordaPreta),
      ),
      child: Column(
        children: [
          for (var i = 0; i < doDia.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppTheme.bordaPreta),
            _linhaHorario(doDia[i]),
          ],
        ],
      ),
    );
  }

  Widget _linhaHorario(HorarioQuadra horario) {
    final cor = _corStatus(horario);
    final ocupado = _horarioOcupado == horario.id;
    final semAcoes = horario.reservado || horario.passado;
    return Opacity(
      opacity: horario.passado ? 0.5 : 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: cor, shape: BoxShape.circle)),
            const SizedBox(width: 12),
            SizedBox(
              width: 120,
              child: Text(
                '${horario.horaInicio} – ${horario.horaFim}',
                style: GoogleFonts.barlow(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textoBranco),
              ),
            ),
            SizedBox(
              width: 110,
              child: Text(
                horario.passado ? '${_rotuloStatus(horario)} · passou' : _rotuloStatus(horario),
                style: GoogleFonts.barlow(fontSize: 14, color: cor),
              ),
            ),
            Expanded(
              child: Text(
                horario.preco == null
                    ? formatarReais(horario.precoEfetivo)
                    : '${formatarReais(horario.precoEfetivo)} (preço próprio)',
                style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.textoCinza),
              ),
            ),
            if (ocupado)
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.verdeMuzziTennis),
              )
            else if (semAcoes)
              Tooltip(
                message: horario.reservado
                    ? 'Horários reservados não podem ser alterados.'
                    : 'Este horário já passou.',
                child: const Icon(Icons.lock_outline, size: 20, color: AppTheme.textoCinza),
              )
            else
              PopupMenuButton<String>(
                tooltip: 'Ações',
                icon: const Icon(Icons.more_vert, color: AppTheme.textoBranco),
                onSelected: (acao) {
                  switch (acao) {
                    case 'bloquear':
                      _executar(
                        horario,
                        () => _horariosService.alterar(widget.quadraId, horario.id, status: 'bloqueado'),
                        'Horário bloqueado.',
                      );
                    case 'desbloquear':
                      _executar(
                        horario,
                        () => _horariosService.alterar(widget.quadraId, horario.id, status: 'disponivel'),
                        'Horário liberado para reservas.',
                      );
                    case 'preco':
                      _alterarPreco(horario);
                    case 'remover':
                      _remover(horario);
                  }
                },
                itemBuilder: (_) => [
                  if (horario.disponivel)
                    const PopupMenuItem(value: 'bloquear', child: Text('Bloquear'))
                  else
                    const PopupMenuItem(value: 'desbloquear', child: Text('Desbloquear')),
                  const PopupMenuItem(value: 'preco', child: Text('Alterar preço')),
                  const PopupMenuItem(value: 'remover', child: Text('Remover')),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------- geração de horários

class _PedidoGeracao {
  final DateTime inicio;
  final DateTime fim;
  final Set<int> dias;
  final int abertura;
  final int fechamento;
  final double? preco;

  const _PedidoGeracao({
    required this.inicio,
    required this.fim,
    required this.dias,
    required this.abertura,
    required this.fechamento,
    required this.preco,
  });
}

/// Formulário de geração (contrato 7.8): período de até 92 dias a partir de
/// hoje, dias da semana, abertura, fechamento e preço opcional.
class _DialogoGerarHorarios extends StatefulWidget {
  final double? precoQuadra;

  const _DialogoGerarHorarios({required this.precoQuadra});

  @override
  State<_DialogoGerarHorarios> createState() => _DialogoGerarHorariosState();
}

class _DialogoGerarHorariosState extends State<_DialogoGerarHorarios> {
  static const _diasMaximos = 92;

  late DateTimeRange _periodo;
  final Set<int> _dias = {1, 2, 3, 4, 5, 6, 7};
  TimeOfDay _abertura = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _fechamento = const TimeOfDay(hour: 22, minute: 0);
  final _preco = TextEditingController();
  final _chave = GlobalKey<FormState>();
  String? _erro;

  @override
  void initState() {
    super.initState();
    final hoje = _soData(DateTime.now());
    _periodo = DateTimeRange(start: hoje, end: _maisDias(hoje, 13));
  }

  @override
  void dispose() {
    _preco.dispose();
    super.dispose();
  }

  int _minutos(TimeOfDay hora) => hora.hour * 60 + hora.minute;

  String _hhmm(TimeOfDay hora) =>
      '${hora.hour.toString().padLeft(2, '0')}:${hora.minute.toString().padLeft(2, '0')}';

  Future<void> _escolherPeriodo() async {
    final hoje = _soData(DateTime.now());
    final escolhido = await showDateRangePicker(
      context: context,
      firstDate: hoje,
      lastDate: _maisDias(hoje, 365),
      initialDateRange: _periodo,
      helpText: 'Período (até $_diasMaximos dias)',
    );
    if (escolhido != null) setState(() => _periodo = escolhido);
  }

  Future<void> _escolherHora(bool abertura) async {
    final escolhida = await showTimePicker(
      context: context,
      initialTime: abertura ? _abertura : _fechamento,
      builder: (contexto, filho) => MediaQuery(
        data: MediaQuery.of(contexto).copyWith(alwaysUse24HourFormat: true),
        child: filho!,
      ),
    );
    if (escolhida == null) return;
    setState(() {
      if (abertura) {
        _abertura = escolhida;
      } else {
        _fechamento = escolhida;
      }
    });
  }

  void _confirmar() {
    setState(() => _erro = null);
    if (!(_chave.currentState?.validate() ?? false)) return;
    final dias = _periodo.end.difference(_periodo.start).inDays + 1;
    if (dias > _diasMaximos) {
      setState(() => _erro = 'O período pode ter no máximo $_diasMaximos dias.');
      return;
    }
    if (_dias.isEmpty) {
      setState(() => _erro = 'Escolha pelo menos um dia da semana.');
      return;
    }
    if (_minutos(_fechamento) - _minutos(_abertura) < 60) {
      setState(() => _erro = 'O fechamento precisa ser pelo menos 1 hora depois da abertura.');
      return;
    }
    final precoTexto = _preco.text.trim();
    Navigator.pop(
      context,
      _PedidoGeracao(
        inicio: _periodo.start,
        fim: _periodo.end,
        dias: Set.of(_dias),
        abertura: _minutos(_abertura),
        fechamento: _minutos(_fechamento),
        preco: precoTexto.isEmpty ? null : lerPreco(precoTexto),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final quantidade = (_minutos(_fechamento) - _minutos(_abertura)) ~/ 60;
    return AlertDialog(
      title: const Text('Gerar horários'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _chave,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Período'),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: _escolherPeriodo,
                  icon: const Icon(Icons.date_range_outlined),
                  label: Text('${_dataCurta(_periodo.start)}/${_periodo.start.year} a '
                      '${_dataCurta(_periodo.end)}/${_periodo.end.year}'),
                ),
                const SizedBox(height: 16),
                const Text('Dias da semana'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var dia = 1; dia <= 7; dia++)
                      FilterChip(
                        label: Text(_diasCurtos[dia - 1]),
                        selected: _dias.contains(dia),
                        onSelected: (marcado) => setState(() {
                          if (marcado) {
                            _dias.add(dia);
                          } else {
                            _dias.remove(dia);
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _escolherHora(true),
                        icon: const Icon(Icons.wb_twilight),
                        label: Text('Abre às ${_hhmm(_abertura)}'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _escolherHora(false),
                        icon: const Icon(Icons.nights_stay_outlined),
                        label: Text('Fecha às ${_hhmm(_fechamento)}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  quantidade > 0
                      ? '$quantidade horário(s) de 1 hora por dia. Uma sobra menor que 1 hora é descartada.'
                      : 'Escolha um fechamento depois da abertura.',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _preco,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Preço por hora (opcional)',
                    helperText: widget.precoQuadra == null
                        ? 'Vazio usa o preço da quadra.'
                        : 'Vazio usa o preço da quadra (${formatarReais(widget.precoQuadra!)}).',
                    border: const OutlineInputBorder(),
                  ),
                  validator: (valor) => (valor ?? '').trim().isEmpty ? null : validarPreco(valor),
                ),
                if (_erro != null) ...[
                  const SizedBox(height: 10),
                  Text(_erro!, style: const TextStyle(color: AppTheme.vermelhoErro)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR')),
        ElevatedButton(onPressed: _confirmar, child: const Text('GERAR')),
      ],
    );
  }
}
