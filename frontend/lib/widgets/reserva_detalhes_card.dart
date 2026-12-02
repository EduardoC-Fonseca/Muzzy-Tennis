import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/models/reserva.dart';

/// Detalhes da reserva: usado no modal da consulta e na tela de cancelamento aberta
/// pelo link do e-mail.
class ReservaDetalhesCard extends StatelessWidget {
  final Reserva reserva;

  const ReservaDetalhesCard({super.key, required this.reserva});

  Color _corStatus(StatusReserva status) {
    switch (status) {
      case StatusReserva.confirmada:
        return AppTheme.verdeMuzziTennis;
      case StatusReserva.aguardandoPagamento:
        return AppTheme.amareloAviso;
      case StatusReserva.cancelada:
      case StatusReserva.expirada:
        return AppTheme.vermelhoErro;
      case StatusReserva.concluida:
        return AppTheme.textoCinza;
    }
  }

  @override
  Widget build(BuildContext context) {
    final corStatus = _corStatus(reserva.status);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.superficiePreta,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.bordaPreta),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                reserva.codigo,
                style: GoogleFonts.barlowCondensed(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                  color: AppTheme.textoBranco,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: corStatus),
                  color: corStatus.withValues(alpha: 0.12),
                ),
                child: Text(
                  reserva.status.rotulo,
                  style: GoogleFonts.barlow(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: corStatus,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            reserva.quadraNome,
            style: GoogleFonts.barlow(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppTheme.textoBranco,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            reserva.quadraEndereco,
            style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.textoCinza),
          ),
          const SizedBox(height: 16),
          _Linha(
            icone: Icons.calendar_today_outlined,
            texto: formatarData(reserva.data),
          ),
          _Linha(
            icone: Icons.schedule,
            texto: '${reserva.horaInicio} – ${reserva.horaFim}',
          ),
          _Linha(
            icone: Icons.people_outline,
            texto: '${reserva.quantidadeJogadores} '
                '${reserva.quantidadeJogadores == 1 ? 'jogador' : 'jogadores'}',
          ),
          _Linha(
            icone: Icons.payments_outlined,
            texto: formatarReais(reserva.valorTotal),
          ),
          _Linha(
            icone: Icons.person_outline,
            texto: reserva.clienteNome,
          ),
        ],
      ),
    );
  }
}

class _Linha extends StatelessWidget {
  final IconData icone;
  final String texto;

  const _Linha({required this.icone, required this.texto});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icone, size: 18, color: AppTheme.textoCinza),
          const SizedBox(width: 10),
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
