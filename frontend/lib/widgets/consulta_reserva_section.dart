import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/services/reservas_service.dart';
import 'package:muzzi_tennis/widgets/reserva_detalhes_dialog.dart';

/// Seção da página inicial em que o cliente consulta a reserva pelo código e vê os
/// detalhes em um modal. O cancelamento não é feito por aqui.
class ConsultaReservaSection extends StatefulWidget {
  final ReservasService? service;

  const ConsultaReservaSection({super.key, this.service});

  @override
  State<ConsultaReservaSection> createState() => _ConsultaReservaSectionState();
}

class _ConsultaReservaSectionState extends State<ConsultaReservaSection> {
  final _formKey = GlobalKey<FormState>();
  final _codigoController = TextEditingController();
  late final ReservasService _service = widget.service ?? ReservasService();

  bool _consultando = false;
  String? _erro;

  @override
  void dispose() {
    _codigoController.dispose();
    super.dispose();
  }

  Future<void> _consultar() async {
    if (_consultando) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _consultando = true;
      _erro = null;
    });

    try {
      final reserva = await _service.consultar(_codigoController.text);
      if (!mounted) return;
      setState(() => _consultando = false);
      await ReservaDetalhesDialog.mostrar(context, reserva);
    } on ReservaApiException catch (erro) {
      if (!mounted) return;
      setState(() {
        _erro = erro.statusCode == 404
            ? 'Reserva não encontrada. Confira o código informado.'
            : erro.mensagem;
      });
    } finally {
      if (mounted && _consultando) {
        setState(() => _consultando = false);
      }
    }
  }

  InputDecoration _decoracao(String rotulo, String dica, IconData icone) {
    return InputDecoration(
      labelText: rotulo,
      hintText: dica,
      prefixIcon: Icon(icone),
      border: const OutlineInputBorder(),
      counterText: '',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 48),
      color: AppTheme.fundoPreto,
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'JÁ TEM UMA RESERVA?',
                  style: GoogleFonts.barlowCondensed(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                    color: AppTheme.verdeMuzziTennis,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'CONSULTAR RESERVA',
                  style: GoogleFonts.barlowCondensed(
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.textoBranco,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Informe o código recebido por e-mail ao reservar para ver os '
                  'detalhes ou cancelar.',
                  style: GoogleFonts.barlow(
                    fontSize: 16,
                    color: AppTheme.textoCinza,
                  ),
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  crossAxisAlignment: WrapCrossAlignment.start,
                  children: [
                    SizedBox(
                      width: 260,
                      child: TextFormField(
                        key: const Key('consulta-codigo'),
                        controller: _codigoController,
                        textCapitalization: TextCapitalization.characters,
                        maxLength: 20,
                        decoration: _decoracao(
                          'Código da reserva',
                          'MZ-XXXXXXXX',
                          Icons.confirmation_number_outlined,
                        ),
                        validator: (valor) => (valor ?? '').trim().isEmpty
                            ? 'Informe o código da reserva.'
                            : null,
                        onFieldSubmitted: (_) => _consultar(),
                      ),
                    ),
                    SizedBox(
                      height: 56,
                      child: ElevatedButton.icon(
                        onPressed: _consultando ? null : _consultar,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.verdeMuzziTennis,
                          foregroundColor: AppTheme.fundoPreto,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          textStyle: GoogleFonts.barlowCondensed(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                          ),
                        ),
                        icon: _consultando
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.fundoPreto,
                                ),
                              )
                            : const Icon(Icons.search),
                        label: const Text('CONSULTAR'),
                      ),
                    ),
                  ],
                ),
                if (_erro != null) ...[
                  const SizedBox(height: 16),
                  _Aviso(texto: _erro!, cor: AppTheme.vermelhoErro),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Aviso extends StatelessWidget {
  final String texto;
  final Color cor;

  const _Aviso({required this.texto, required this.cor});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cor),
        color: cor.withValues(alpha: 0.08),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: cor),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              texto,
              style: GoogleFonts.barlow(
                fontSize: 15,
                color: AppTheme.textoBranco,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
