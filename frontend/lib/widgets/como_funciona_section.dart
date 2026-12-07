
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';

class ComoFuncionaSection extends StatelessWidget {
  const ComoFuncionaSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: const Color(0xFF151618),
      padding: const EdgeInsets.symmetric(
        horizontal: 24,
        vertical: 80,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1150),
          child: Column(
            children: [
              Text(
                'COMO FUNCIONA',
                style: GoogleFonts.barlowCondensed(
                  color: AppTheme.verdeMuzziTennis,
                  fontSize: 60,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                ),
              ),

              const SizedBox(height: 8),
              Text(
                'RESERVE EM 3 PASSOS',
                textAlign: TextAlign.center,
                style: GoogleFonts.barlowCondensed(
                  color: AppTheme.textoBranco,
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                ),
              ),

              const SizedBox(height: 48),
              LayoutBuilder(
                builder: (context, constraints) {
                  final desktop = constraints.maxWidth >= 850;

                  const passos = [
                    _PassoCard(
                      numero: 'PASSO 1',
                      icone: Icons.search,
                      titulo: 'ENCONTRE SUA QUADRA',
                      descricao:
                          'Busque por cidade e tipo de superfície. '
                          'Encontre a quadra ideal para sua partida.',
                    ),
                    _PassoCard(
                      numero: 'PASSO 2',
                      icone: Icons.calendar_month_outlined,
                      titulo: 'ESCOLHA DATA E HORÁRIO',
                      descricao:
                          'Consulte os horários disponíveis e escolha '
                          'a melhor opção para sua agenda.',
                    ),
                    _PassoCard(
                      numero: 'PASSO 3',
                      icone: Icons.check,
                      titulo: 'CONFIRME E JOGUE',
                      descricao:
                          'Finalize sua reserva e acompanhe a confirmação. '
                          'Prepare sua raquete e aproveite a partida.',
                    ),
                  ];

                  if (!desktop) {
                    return Column(
                      children: [
                        passos[0],
                        const SizedBox(height: 20),
                        passos[1],
                        const SizedBox(height: 20),
                        passos[2],
                      ],
                    );
                  }

                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: passos[0]),
                        const SizedBox(width: 28),
                        Expanded(child: passos[1]),
                        const SizedBox(width: 28),
                        Expanded(child: passos[2]),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PassoCard extends StatelessWidget {
  final String numero;
  final IconData icone;
  final String titulo;
  final String descricao;

  const _PassoCard({
    required this.numero,
    required this.icone,
    required this.titulo,
    required this.descricao,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppTheme.superficiePreta,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppTheme.bordaPreta,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: AppTheme.verdeMuzziTennis.withValues(
                    alpha: 0.10,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.verdeMuzziTennis.withValues(
                      alpha: 0.20,
                    ),
                  ),
                ),
                child: Icon(
                  icone,
                  color: AppTheme.verdeMuzziTennis,
                  size: 25,
                ),
              ),

              const SizedBox(width: 14),
              Transform.translate(
                offset: const Offset(0, -3),
                child: Text(
                  numero,
                  style: GoogleFonts.barlowCondensed(
                    color: AppTheme.verdeMuzziTennis.withValues(
                      alpha: 0.25,
                    ),
                    fontSize: 42,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),
          Text(
            titulo,
            style: GoogleFonts.barlowCondensed(
              color: AppTheme.textoBranco,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 14),
          Text(
            descricao,
            style: GoogleFonts.barlow(
              color: AppTheme.textoCinza,
              fontSize: 14,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}
