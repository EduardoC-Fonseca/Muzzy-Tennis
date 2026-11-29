import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';

class SobreNosSection extends StatelessWidget {
  const SobreNosSection({super.key});

  @override
  Widget build(BuildContext context) {
    const integrantes = [
      'Davi Abner Almeida Santiago',
      'Eduardo Christianini Fonseca Junior',
      'Emerson Caetano Ataide',
      'Hálisson Silveira Piovezana',
      'Maria Clara Barbosa Fernandes',
    ];

    return Container(
      width: double.infinity,
      color: const Color(0xFF151618),
      padding: const EdgeInsets.symmetric(
        horizontal: 32,
        vertical: 56,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'MUZZI TECH',
                style: GoogleFonts.barlowCondensed(
                  color: AppTheme.verdeMuzziTennis,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 3,
                ),
              ),

              const SizedBox(height: 8),
              Text(
                'SOBRE NÓS',
                style: GoogleFonts.barlowCondensed(
                  color: AppTheme.textoBranco,
                  fontSize: 56,
                  fontWeight: FontWeight.w900,
                ),
              ),

              const SizedBox(height: 20),
              Text(
                'CONECTANDO PESSOAS ATRAVÉS DO TÊNIS.',
                style: GoogleFonts.barlowCondensed(
                  color: AppTheme.verdeMuzziTennis,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),

              const SizedBox(height: 24),
              Text(
                'Somos a Muzzi Tech, equipe responsável pelo '
                'desenvolvimento do Muzzi Tennis, um projeto '
                'acadêmico criado com o objetivo de simplificar '
                'a busca e a reserva de quadras de tênis.',
                style: GoogleFonts.barlow(
                  color: AppTheme.textoBranco,
                  fontSize: 16,
                  height: 1.7,
                ),
              ),

              const SizedBox(height: 16),
              Text(
                'Nossa proposta é aproximar jogadores e '
                'proprietários em uma única plataforma. '
                'Queremos tornar mais fácil encontrar quadras, '
                'consultar horários disponíveis e organizar '
                'reservas, começando pela cidade de João Monlevade.',
                style: GoogleFonts.barlow(
                  color: AppTheme.textoCinza,
                  fontSize: 15,
                  height: 1.7,
                ),
              ),

              const SizedBox(height: 36),
              Divider(color: AppTheme.bordaPreta),
              const SizedBox(height: 28),
              Text(
                'QUEM FAZ ACONTECER',
                style: GoogleFonts.barlowCondensed(
                  color: AppTheme.textoBranco,
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                ),
              ),

              const SizedBox(height: 8),
              Text(
                'Conheça os integrantes da equipe Muzzi Tech.',
                style: GoogleFonts.barlow(
                  color: AppTheme.textoCinza,
                  fontSize: 14,
                ),
              ),

              const SizedBox(height: 24),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final integrante in integrantes)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.superficiePreta,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppTheme.bordaPreta,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.person_outline_rounded,
                            color: AppTheme.verdeMuzziTennis,
                            size: 20,
                          ),

                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              integrante,
                              style: GoogleFonts.barlow(
                                color: AppTheme.textoBranco,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),

              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: Text(
                  'MUZZI TENNIS — UM PROJETO MUZZI TECH.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.barlowCondensed(
                    color: AppTheme.verdeMuzziTennis,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}