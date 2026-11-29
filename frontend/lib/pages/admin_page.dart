
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';

class AdminPage extends StatelessWidget {
  const AdminPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const AppNavebar(),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'PAINEL ADMINISTRATIVO',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.barlowCondensed(
                        fontSize: 42,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.textoBranco,
                      ),
                    ),

                    const SizedBox(height: 12),
                    Text(
                      'Gerencie os usuários e as operações do Muzzi Tennis.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.barlow(
                        fontSize: 16,
                        color: AppTheme.textoCinza,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
