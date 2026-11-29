import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';

class MinhasQuadrasPage extends StatelessWidget {
  const MinhasQuadrasPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const AppNavebar(),
          Expanded(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 48,
                  vertical: 48,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: double.infinity,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ÁREA DO PROPRIETÁRIO',
                          style: GoogleFonts.barlowCondensed(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2,
                            color: AppTheme.verdeMuzziTennis,
                          ),
                        ),

                        const SizedBox(height: 12),
                        Text(
                          'MINHAS QUADRAS',
                          style: GoogleFonts.barlowCondensed(
                            fontSize: 56,
                            fontWeight: FontWeight.w900,
                            color: AppTheme.textoBranco,
                          ),
                        ),

                        const SizedBox(height: 12),
                        Text(
                          'Acompanhe as quadras cadastradas '
                          'e gerencie seus espaços.',
                          style: GoogleFonts.barlow(
                            fontSize: 16,
                            color: AppTheme.textoCinza,
                          ),
                        ),

                        const SizedBox(height: 48),

                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 64,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.superficiePreta,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppTheme.bordaPreta,
                            ),
                          ),
                          child: Column(
                            children: [
                              Icon(
                                Icons.sports_tennis_rounded,
                                size: 52,
                                color: AppTheme.verdeMuzziTennis,
                              ),

                              const SizedBox(height: 20),
                              Text(
                                'GERENCIAMENTO DE QUADRAS',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.barlowCondensed(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textoBranco,
                                ),
                              ),

                              const SizedBox(height: 12),
                              Text(
                                'Em breve, você poderá visualizar '
                                'suas quadras e acompanhar '
                                'a situação de cada uma neste espaço.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.barlow(
                                  fontSize: 15,
                                  height: 1.6,
                                  color: AppTheme.textoCinza,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}