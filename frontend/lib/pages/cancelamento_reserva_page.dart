import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/models/reserva.dart';
import 'package:muzzi_tennis/services/reservas_service.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';
import 'package:muzzi_tennis/widgets/reserva_detalhes_card.dart';
import 'package:muzzi_tennis/widgets/warning_app_snackbar.dart';

/// Tela de cancelamento, aberta pelo link do e-mail (`/#/cancelar-reserva?codigo=`):
/// carrega a reserva pelo [codigo].
class CancelamentoReservaPage extends StatefulWidget {
  final String codigo;
  final ReservasService? service;

  const CancelamentoReservaPage({
    super.key,
    required this.codigo,
    this.service,
  });

  @override
  State<CancelamentoReservaPage> createState() =>
      _CancelamentoReservaPageState();
}

class _CancelamentoReservaPageState extends State<CancelamentoReservaPage> {
  late final ReservasService _service = widget.service ?? ReservasService();
  final _motivoController = TextEditingController();

  Reserva? _reserva;
  String? _erroCarga;
  bool _cancelando = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _motivoController.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final reserva = await _service.consultar(widget.codigo);
      if (mounted) setState(() => _reserva = reserva);
    } on ReservaApiException catch (erro) {
      if (!mounted) return;
      setState(() {
        _erroCarga = erro.statusCode == 404
            ? 'Link inválido ou reserva não encontrada.'
            : erro.mensagem;
      });
    }
  }

  void _irParaInicio() {
    Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
  }

  Future<void> _cancelar() async {
    final reserva = _reserva!;
    if (_cancelando) return;
    setState(() => _cancelando = true);
    try {
      final resultado = await _service.cancelar(
        reserva.codigo,
        motivo: _motivoController.text,
      );
      if (!mounted) return;
      AppSnackBar.sucesso(
        context,
        mensagemCancelamentoSucesso(resultado.valorEstorno),
      );
      _irParaInicio();
    } on ReservaApiException catch (erro) {
      if (!mounted) return;
      setState(() => _cancelando = false);
      AppSnackBar.erro(context, erro.mensagem);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reserva = _reserva;
    final motivoBloqueio = reserva?.motivoNaoCancelavel();

    return Scaffold(
      backgroundColor: AppTheme.fundoPreto,
      body: Column(
        children: [
          const AppNavebar(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: _conteudo(reserva, motivoBloqueio),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _conteudo(Reserva? reserva, String? motivoBloqueio) {
    if (_erroCarga != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _titulo('RESERVA NÃO ENCONTRADA'),
          const SizedBox(height: 12),
          Text(_erroCarga!, style: _textoCorpo),
          const SizedBox(height: 24),
          _botaoInicio(),
        ],
      );
    }
    if (reserva == null) {
      return const Padding(
        padding: EdgeInsets.only(top: 80),
        child: Center(
          child: CircularProgressIndicator(color: AppTheme.verdeMuzziTennis),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _titulo('CANCELAR RESERVA'),
        const SizedBox(height: 16),
        ReservaDetalhesCard(reserva: reserva),
        const SizedBox(height: 16),
        if (motivoBloqueio != null) ...[
          Text(mensagemNaoCancelavel(motivoBloqueio), style: _textoCorpo),
          const SizedBox(height: 24),
          _botaoInicio(),
        ] else ...[
          Text(
            'Cancelamentos com pelo menos 24 horas de antecedência têm estorno '
            'de 100% do valor pago. Reservas ainda não pagas são canceladas '
            'sem cobrança.',
            style: _textoCorpo,
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('cancelamento-motivo'),
            controller: _motivoController,
            maxLength: 300,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Motivo do cancelamento (opcional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 12,
            runSpacing: 12,
            children: [
              OutlinedButton(
                onPressed: _cancelando ? null : () => Navigator.of(context).maybePop(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.textoBranco,
                  side: const BorderSide(color: AppTheme.textoCinza),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 16),
                ),
                child: const Text('VOLTAR'),
              ),
              ElevatedButton.icon(
                onPressed: _cancelando ? null : _cancelar,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.vermelhoErro,
                  foregroundColor: AppTheme.textoBranco,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 16),
                ),
                icon: _cancelando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.textoBranco,
                        ),
                      )
                    : const SizedBox.shrink(),
                label: const Text('CONFIRMAR CANCELAMENTO'),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _botaoInicio() => ElevatedButton(
        onPressed: _irParaInicio,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.verdeMuzziTennis,
          foregroundColor: AppTheme.fundoPreto,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        ),
        child: const Text('IR PARA O INÍCIO'),
      );

  Widget _titulo(String texto) => Text(
        texto,
        style: GoogleFonts.barlowCondensed(
          fontSize: 32,
          fontWeight: FontWeight.w900,
          color: AppTheme.textoBranco,
        ),
      );

  TextStyle get _textoCorpo =>
      GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoCinza);
}
