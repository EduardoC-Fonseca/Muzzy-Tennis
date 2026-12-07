import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/models/reserva.dart';
import 'package:muzzi_tennis/widgets/reserva_detalhes_card.dart';

class ReservaDetalhesDialog {
  static Future<void> mostrar(BuildContext context, Reserva reserva, {bool exibirContatoCliente = false, String? telefoneCliente}) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.75),
      builder: (contextoDialogo) {
        return Dialog(
          backgroundColor: const Color(0xFF151618),
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'DETALHES DA RESERVA',
                          style: GoogleFonts.barlowCondensed(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                            color: AppTheme.textoBranco,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Fechar',
                        onPressed: () => Navigator.of(contextoDialogo).pop(),
                        icon: const Icon(Icons.close_rounded),
                        color: AppTheme.textoBranco,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ReservaDetalhesCard(reserva: reserva),
                  if (exibirContatoCliente) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppTheme.superficiePreta,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.bordaPreta),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'DADOS DO CLIENTE',
                            style: GoogleFonts.barlowCondensed(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.verdeMuzziTennis,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'E-mail: ${reserva.clienteEmail}',
                            style: GoogleFonts.barlow(
                              fontSize: 15,
                              color: AppTheme.textoBranco,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Telefone: ${telefoneCliente == null || telefoneCliente.trim().isEmpty ? 'Não informado' : telefoneCliente}',
                            style: GoogleFonts.barlow(
                              fontSize: 15,
                              color: AppTheme.textoBranco,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      if (reserva.avaliacaoPermitida)
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.of(contextoDialogo).pop();
                            Navigator.of(context).pushNamed(
                              '/avaliar-reserva?codigo=${Uri.encodeQueryComponent(reserva.codigo)}',
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.verdeMuzziTennis,
                            foregroundColor: AppTheme.fundoPreto,
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                          ),
                          icon: const Icon(Icons.star_rounded, size: 18),
                          label: const Text('AVALIAR QUADRA'),
                        ),
                      OutlinedButton(
                        onPressed: () => Navigator.of(contextoDialogo).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.textoBranco,
                          side: const BorderSide(color: AppTheme.textoCinza),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 16),
                        ),
                        child: const Text('FECHAR'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
