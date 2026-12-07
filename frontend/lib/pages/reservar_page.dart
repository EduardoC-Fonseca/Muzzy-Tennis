import 'dart:async';

import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/core/validadores_cliente.dart';
import 'package:muzzi_tennis/models/quadra.dart';
import 'package:muzzi_tennis/models/reserva.dart';
import 'package:muzzi_tennis/services/reservas_service.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';
import 'package:muzzi_tennis/widgets/quadra_card.dart' show EtiquetaSuperficie;
import 'package:muzzi_tennis/widgets/warning_app_snackbar.dart';

/// Argumentos da rota `/reservar`: a quadra e o horário escolhidos na página
/// da quadra.
class ArgumentosReserva {
  final QuadraDetalhe quadra;
  final HorarioQuadra horario;

  const ArgumentosReserva({required this.quadra, required this.horario});
}

enum _Etapa { dados, pagamento, confirmada, expirada, horarioIndisponivel }

const _diasSemana = ['Segunda', 'Terça', 'Quarta', 'Quinta', 'Sexta', 'Sábado', 'Domingo'];

/// Reserva e pagamento (tarefas 28, 57 e 58; contrato 6.12, 6.13, 7.9, 7.10 e 7.11).
/// 1. Dados do cliente → `POST /reservas` (o horário fica preso até `expira_em`).
/// 2. Pagamento simulado (Pix, crédito ou débito) → `POST /reservas/{codigo}/pagamento`.
/// 3. Reserva confirmada.
/// Ao sair, devolve `true` para a página da quadra recarregar os horários.
class ReservarPage extends StatefulWidget {
  final ArgumentosReserva? argumentos;
  final ReservasService? service;

  const ReservarPage({super.key, required this.argumentos, this.service});

  @override
  State<ReservarPage> createState() => _ReservarPageState();
}

class _ReservarPageState extends State<ReservarPage> {
  late final ReservasService _service = widget.service ?? ReservasService();
  final _formKey = GlobalKey<FormState>();
  final _nomeController = TextEditingController();
  final _emailController = TextEditingController();
  final _telefoneController = TextEditingController();
  final _observacoesController = TextEditingController();

  _Etapa _etapa = _Etapa.dados;
  int _jogadores = 2;
  bool _enviando = false;
  String? _erroGeral;
  Map<String, String> _errosCampo = const {};

  Reserva? _reserva;
  MetodoPagamento _metodo = MetodoPagamento.pix;
  bool _simularRecusa = false;
  String? _erroPagamento;
  ResultadoPagamento? _pagamento;

  Timer? _relogio;
  Duration _restante = Duration.zero;

  @override
  void initState() {
    super.initState();
    final limite = widget.argumentos?.quadra.limiteJogadores ?? 1;
    _jogadores = limite >= 2 ? 2 : 1;
  }

  @override
  void dispose() {
    _relogio?.cancel();
    _nomeController.dispose();
    _emailController.dispose();
    _telefoneController.dispose();
    _observacoesController.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- ações

  Future<void> _criarReserva() async {
    final argumentos = widget.argumentos!;
    setState(() {
      _erroGeral = null;
      _errosCampo = const {};
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _enviando = true);
    try {
      final reserva = await _service.criar(NovaReserva(
        quadraId: argumentos.quadra.id,
        horarioId: argumentos.horario.id,
        quantidadeJogadores: _jogadores,
        nome: _nomeController.text,
        email: _emailController.text,
        telefone: _telefoneController.text,
        observacoes: _observacoesController.text,
      ));
      if (!mounted) return;
      setState(() {
        _reserva = reserva;
        _etapa = _Etapa.pagamento;
      });
      _iniciarRelogio();
    } on ReservaApiException catch (erro) {
      if (!mounted) return;
      setState(() => _tratarErroCriacao(erro));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  void _tratarErroCriacao(ReservaApiException erro) {
    switch (erro.code) {
      case 'VALIDACAO':
        _errosCampo = erro.erros;
        _erroGeral = erro.erros.isEmpty ? erro.mensagem : 'Corrija os campos destacados.';
      case 'LIMITE_JOGADORES_EXCEDIDO':
        final limite = erro.dados['limite_jogadores'];
        _errosCampo = {
          'quantidade_jogadores': limite is int ? 'Máximo de $limite jogadores nesta quadra.' : erro.mensagem,
        };
      case 'HORARIO_INDISPONIVEL':
      case 'HORARIO_PASSADO':
      case 'HORARIO_NAO_ENCONTRADO':
        _erroGeral = erro.mensagem;
        _etapa = _Etapa.horarioIndisponivel;
      default:
        _erroGeral = erro.mensagem;
    }
  }

  void _iniciarRelogio() {
    _relogio?.cancel();
    _atualizarRestante();
    _relogio = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(_atualizarRestante);
    });
  }

  void _atualizarRestante() {
    final prazo = _reserva?.expiraEm;
    if (prazo == null) return;
    final restante = prazo.difference(DateTime.now());
    _restante = restante.isNegative ? Duration.zero : restante;
    if (_restante == Duration.zero && _etapa == _Etapa.pagamento && !_enviando) {
      _relogio?.cancel();
      _etapa = _Etapa.expirada;
    }
  }

  Future<void> _pagar() async {
    final reserva = _reserva;
    if (reserva == null || _enviando) return;
    setState(() {
      _enviando = true;
      _erroPagamento = null;
    });
    try {
      final resultado = await _service.pagar(
        reserva.codigo,
        metodo: _metodo,
        simularRecusa: _simularRecusa,
      );
      if (!mounted) return;
      _relogio?.cancel();
      setState(() {
        _pagamento = resultado;
        _reserva = resultado.reserva;
        _etapa = _Etapa.confirmada;
      });
    } on ReservaApiException catch (erro) {
      if (!mounted) return;
      setState(() {
        switch (erro.code) {
          case 'RESERVA_EXPIRADA':
            _relogio?.cancel();
            _etapa = _Etapa.expirada;
          case 'RESERVA_JA_CONFIRMADA':
            _relogio?.cancel();
            _etapa = _Etapa.confirmada;
          default:
            final motivo = erro.dados['motivo'];
            _erroPagamento = motivo is String ? '${erro.mensagem}\n$motivo' : erro.mensagem;
        }
      });
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  void _copiarCodigo(String codigo) {
    Clipboard.setData(ClipboardData(text: codigo));
    AppSnackBar.sucesso(context, 'Código $codigo copiado.');
  }

  void _voltarParaQuadra() => Navigator.of(context).pop(true);

  void _irParaInicio() => Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);

  // ------------------------------------------------------------- telas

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
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: widget.argumentos == null ? _semHorario() : _conteudo(widget.argumentos!),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _semHorario() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _titulo('RESERVAR'),
        const SizedBox(height: 12),
        Text(
          'Escolha uma quadra e um horário livre para fazer a reserva.',
          style: _textoCorpo,
        ),
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pushReplacementNamed('/quadras'),
          style: _estiloBotaoPrincipal,
          child: const Text('VER QUADRAS'),
        ),
      ],
    );
  }

  Widget _conteudo(ArgumentosReserva argumentos) {
    final List<Widget> etapa;
    switch (_etapa) {
      case _Etapa.dados:
        etapa = [_formulario(argumentos)];
      case _Etapa.pagamento:
        etapa = [_telaPagamento()];
      case _Etapa.confirmada:
        etapa = [_telaConfirmada()];
      case _Etapa.expirada:
        etapa = [
          _aviso(
            Icons.timer_off_outlined,
            'O prazo para pagar terminou',
            'A reserva expirou e o horário foi liberado. Nada foi cobrado. Escolha um '
                'horário de novo para reservar.',
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: _voltarParaQuadra,
            style: _estiloBotaoPrincipal,
            child: const Text('ESCOLHER OUTRO HORÁRIO'),
          ),
        ];
      case _Etapa.horarioIndisponivel:
        etapa = [
          _aviso(
            Icons.event_busy_outlined,
            'Este horário não está mais disponível',
            _erroGeral ?? 'Outro cliente reservou antes ou o horário já começou.',
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: _voltarParaQuadra,
            style: _estiloBotaoPrincipal,
            child: const Text('ESCOLHER OUTRO HORÁRIO'),
          ),
        ];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_etapa == _Etapa.dados)
          TextButton.icon(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('Voltar para a quadra'),
          ),
        _titulo('RESERVAR QUADRA'),
        const SizedBox(height: 12),
        _indicadorEtapas(),
        const SizedBox(height: 20),
        _resumoHorario(argumentos),
        const SizedBox(height: 20),
        ...etapa,
      ],
    );
  }

  Widget _indicadorEtapas() {
    final atual = switch (_etapa) {
      _Etapa.dados || _Etapa.horarioIndisponivel => 0,
      _Etapa.pagamento || _Etapa.expirada => 1,
      _Etapa.confirmada => 2,
    };
    const nomes = ['Seus dados', 'Pagamento', 'Confirmada'];
    return Row(
      children: [
        for (var i = 0; i < nomes.length; i++) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: i <= atual ? AppTheme.verdeMuzziTennis : AppTheme.bordaPreta,
              ),
            ),
          CircleAvatar(
            radius: 14,
            backgroundColor: i <= atual ? AppTheme.verdeMuzziTennis : AppTheme.bordaPreta,
            child: i < atual
                ? const Icon(Icons.check, size: 16, color: AppTheme.fundoPreto)
                : Text(
                    '${i + 1}',
                    style: GoogleFonts.barlowCondensed(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: i <= atual ? AppTheme.fundoPreto : AppTheme.textoCinza,
                    ),
                  ),
          ),
          const SizedBox(width: 6),
          Text(
            nomes[i],
            style: GoogleFonts.barlow(
              fontSize: 14,
              fontWeight: i == atual ? FontWeight.w600 : FontWeight.w400,
              color: i <= atual ? AppTheme.textoBranco : AppTheme.textoCinza,
            ),
          ),
        ],
      ],
    );
  }

  Widget _resumoHorario(ArgumentosReserva argumentos) {
    final quadra = argumentos.quadra;
    final horario = argumentos.horario;
    final dia = horario.data;
    return _Painel(
      child: Wrap(
        spacing: 24,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                quadra.nome,
                style: GoogleFonts.barlowCondensed(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textoBranco,
                ),
              ),
              Text('${quadra.bairro} · ${quadra.cidade}/${quadra.estado}', style: _textoCorpo),
              const SizedBox(height: 6),
              EtiquetaSuperficie(tipo: quadra.superficie),
            ],
          ),
          _info(Icons.event_outlined, '${_diasSemana[dia.weekday - 1]}, ${formatarData(dia)}'),
          _info(Icons.schedule, '${horario.horaInicio} – ${horario.horaFim}'),
          _info(Icons.payments_outlined, formatarReais(horario.precoEfetivo)),
        ],
      ),
    );
  }

  Widget _info(IconData icone, String texto) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icone, size: 18, color: AppTheme.verdeMuzziTennis),
        const SizedBox(width: 6),
        Text(texto, style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoBranco)),
      ],
    );
  }

  // ------------------------------------------------------ etapa 1: dados

  Widget _formulario(ArgumentosReserva argumentos) {
    final limite = argumentos.quadra.limiteJogadores;
    return _Painel(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Seus dados', style: _textoTitulo),
            const SizedBox(height: 4),
            Text(
              'Não precisa criar conta: o código da reserva vai para o seu e-mail.',
              style: _textoCorpo,
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<int>(
              initialValue: _jogadores,
              decoration: _decoracao('Quantidade de jogadores', Icons.group_outlined).copyWith(
                helperText: 'Esta quadra permite até $limite jogadores.',
              ),
              items: [
                for (var n = 1; n <= limite; n++)
                  DropdownMenuItem(value: n, child: Text(n == 1 ? '1 jogador' : '$n jogadores')),
              ],
              onChanged: _enviando ? null : (valor) => setState(() => _jogadores = valor ?? 1),
            ),
            if (_errosCampo['quantidade_jogadores'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 12),
                child: Text(
                  _errosCampo['quantidade_jogadores']!,
                  style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.vermelhoErro),
                ),
              ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nomeController,
              enabled: !_enviando,
              maxLength: limiteNome,
              textCapitalization: TextCapitalization.words,
              decoration: _decoracao('Nome completo', Icons.person_outline).copyWith(counterText: ''),
              forceErrorText: _errosCampo['nome'],
              validator: validarNome,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _emailController,
              enabled: !_enviando,
              keyboardType: TextInputType.emailAddress,
              decoration: _decoracao('E-mail', Icons.email_outlined).copyWith(
                helperText: 'Você recebe aqui o código e a confirmação.',
              ),
              forceErrorText: _errosCampo['email'],
              validator: validarEmail,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _telefoneController,
              enabled: !_enviando,
              keyboardType: TextInputType.phone,
              inputFormatters: [TelefoneInputFormatter()],
              decoration: _decoracao('Telefone (opcional)', Icons.phone_outlined).copyWith(
                hintText: '(31) 99999-9999',
              ),
              forceErrorText: _errosCampo['telefone'],
              validator: validarTelefoneOpcional,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _observacoesController,
              enabled: !_enviando,
              maxLength: limiteObservacoes,
              maxLines: 3,
              decoration: _decoracao('Observações (opcional)', Icons.notes_outlined).copyWith(
                hintText: 'Ex.: vamos precisar de bolas extras',
                alignLabelWithHint: true,
              ),
              forceErrorText: _errosCampo['observacoes'],
            ),
            if (_erroGeral != null) ...[
              const SizedBox(height: 8),
              Text(_erroGeral!, style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.vermelhoErro)),
            ],
            const SizedBox(height: 16),
            Text(
              'O horário fica reservado para você por 60 minutos enquanto o pagamento não '
              'é feito. Depois disso, ele volta a ficar livre.',
              style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.textoCinza, height: 1.4),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _enviando ? null : _criarReserva,
                style: _estiloBotaoPrincipal,
                child: _enviando
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: AppTheme.fundoPreto),
                      )
                    : const Text('CONTINUAR PARA O PAGAMENTO'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------- etapa 2: pagamento

  Widget _telaPagamento() {
    final reserva = _reserva!;
    final minutos = _restante.inMinutes.toString().padLeft(2, '0');
    final segundos = (_restante.inSeconds % 60).toString().padLeft(2, '0');
    final urgente = _restante.inMinutes < 5;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cartaoCodigo(reserva.codigo, 'Reserva criada! Guarde este código:'),
        const SizedBox(height: 16),
        _Painel(
          child: Row(
            children: [
              Icon(Icons.timer_outlined, color: urgente ? AppTheme.vermelhoErro : AppTheme.amareloAviso),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Pague em até $minutos:$segundos para confirmar. Depois disso, a reserva '
                  'expira e o horário volta a ficar livre.',
                  style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoBranco, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _Painel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Forma de pagamento', style: _textoTitulo),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final metodo in MetodoPagamento.values)
                    _OpcaoPagamento(
                      metodo: metodo,
                      selecionado: metodo == _metodo,
                      onTap: _enviando ? null : () => setState(() => _metodo = metodo),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Pagamento simulado para o projeto: nenhum dado de cartão é pedido nem guardado.',
                style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.textoCinza),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _simularRecusa,
                onChanged: _enviando ? null : (valor) => setState(() => _simularRecusa = valor),
                activeThumbColor: AppTheme.vermelhoErro,
                title: Text(
                  'Simular pagamento recusado',
                  style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoBranco),
                ),
                subtitle: Text(
                  'Para demonstrar o caso de teste CT13.',
                  style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.textoCinza),
                ),
              ),
              if (_erroPagamento != null) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.vermelhoErro.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.vermelhoErro),
                  ),
                  child: Text(
                    _erroPagamento!,
                    style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.textoBranco, height: 1.4),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _enviando ? null : _pagar,
                  style: _estiloBotaoPrincipal,
                  child: _enviando
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: AppTheme.fundoPreto),
                        )
                      : Text(
                          _erroPagamento == null
                              ? 'PAGAR ${formatarReais(reserva.valorTotal)}'
                              : 'TENTAR DE NOVO · ${formatarReais(reserva.valorTotal)}',
                        ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------- etapa 3: confirmada

  Widget _telaConfirmada() {
    final reserva = _reserva!;
    final pagamento = _pagamento;
    final limiteCancelamento = reserva.inicio.subtract(
      const Duration(hours: antecedenciaCancelamentoHoras),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Painel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: AppTheme.verdeMuzziTennis, size: 32),
                  const SizedBox(width: 10),
                  Text('Reserva confirmada!', style: _textoTitulo.copyWith(fontSize: 28)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Enviamos a confirmação para ${reserva.clienteEmail}. Bom jogo!',
                style: _textoCorpo,
              ),
              if (pagamento != null) ...[
                const SizedBox(height: 16),
                _info(
                  Icons.receipt_long_outlined,
                  '${formatarReais(pagamento.valor)} pagos com '
                  '${pagamento.metodo?.rotulo.toLowerCase() ?? 'o método escolhido'}',
                ),
                const SizedBox(height: 6),
                Text('Transação ${pagamento.codigoTransacao}', style: _textoCorpo),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _cartaoCodigo(reserva.codigo, 'Código da reserva:'),
        const SizedBox(height: 16),
        _aviso(
          Icons.info_outline,
          'Precisa cancelar?',
          'Cancele até ${formatarDataHora(limiteCancelamento)} (24 horas antes) e receba 100% '
              'do valor de volta. Use o link do e-mail ou a consulta de reserva na página '
              'inicial.',
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ElevatedButton(
              onPressed: _irParaInicio,
              style: _estiloBotaoPrincipal,
              child: const Text('IR PARA O INÍCIO'),
            ),
            OutlinedButton(
              onPressed: _voltarParaQuadra,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.textoBranco,
                side: const BorderSide(color: AppTheme.verdeMuzziTennis),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              ),
              child: const Text('VOLTAR PARA A QUADRA'),
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------ peças

  Widget _cartaoCodigo(String codigo, String rotulo) {
    return _Painel(
      destaque: true,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(rotulo, style: _textoCorpo),
                const SizedBox(height: 4),
                SelectableText(
                  codigo,
                  style: GoogleFonts.barlowCondensed(
                    fontSize: 36,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 3,
                    color: AppTheme.verdeMuzziTennis,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copiar código',
            onPressed: () => _copiarCodigo(codigo),
            icon: const Icon(Icons.copy_rounded, color: AppTheme.textoBranco),
          ),
        ],
      ),
    );
  }

  Widget _aviso(IconData icone, String titulo, String texto) {
    return _Painel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, color: AppTheme.amareloAviso),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: _textoTitulo.copyWith(fontSize: 20)),
                const SizedBox(height: 4),
                Text(texto, style: _textoCorpo),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _titulo(String texto) => Text(
        texto,
        style: GoogleFonts.barlowCondensed(
          fontSize: 36,
          fontWeight: FontWeight.w900,
          color: AppTheme.textoBranco,
        ),
      );

  InputDecoration _decoracao(String rotulo, IconData icone) => InputDecoration(
        labelText: rotulo,
        prefixIcon: Icon(icone),
        border: const OutlineInputBorder(),
      );

  ButtonStyle get _estiloBotaoPrincipal => ElevatedButton.styleFrom(
        backgroundColor: AppTheme.verdeMuzziTennis,
        foregroundColor: AppTheme.fundoPreto,
        disabledBackgroundColor: AppTheme.bordaPreta,
        disabledForegroundColor: AppTheme.textoCinza,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        textStyle: GoogleFonts.barlowCondensed(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 1),
      );

  TextStyle get _textoCorpo => GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoCinza, height: 1.4);

  TextStyle get _textoTitulo => GoogleFonts.barlowCondensed(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: AppTheme.textoBranco,
      );
}

class _OpcaoPagamento extends StatelessWidget {
  final MetodoPagamento metodo;
  final bool selecionado;
  final VoidCallback? onTap;

  const _OpcaoPagamento({required this.metodo, required this.selecionado, required this.onTap});

  IconData get _icone => switch (metodo) {
        MetodoPagamento.pix => Icons.qr_code_2_rounded,
        MetodoPagamento.cartaoCredito => Icons.credit_card_rounded,
        MetodoPagamento.cartaoDebito => Icons.payment_rounded,
      };

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 190,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: selecionado ? AppTheme.verdeMuzziTennis.withValues(alpha: 0.12) : AppTheme.fundoPreto,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selecionado ? AppTheme.verdeMuzziTennis : AppTheme.bordaPreta,
            width: selecionado ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(_icone, color: selecionado ? AppTheme.verdeMuzziTennis : AppTheme.textoBranco),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                metodo.rotulo,
                style: GoogleFonts.barlow(
                  fontSize: 15,
                  fontWeight: selecionado ? FontWeight.w600 : FontWeight.w400,
                  color: AppTheme.textoBranco,
                ),
              ),
            ),
            if (selecionado) const Icon(Icons.check_circle, size: 18, color: AppTheme.verdeMuzziTennis),
          ],
        ),
      ),
    );
  }
}

class _Painel extends StatelessWidget {
  final Widget child;
  final bool destaque;

  const _Painel({required this.child, this.destaque = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.superficiePreta,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: destaque ? AppTheme.verdeMuzziTennis : AppTheme.bordaPreta,
          width: destaque ? 2 : 1,
        ),
      ),
      child: child,
    );
  }
}
