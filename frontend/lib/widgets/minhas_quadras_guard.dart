
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/pages/minhas_quadras_page.dart';
import 'package:muzzi_tennis/services/auth_session.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';

class MinhasQuadrasRouteGuard extends StatelessWidget {
  const MinhasQuadrasRouteGuard({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthSession.instance,
      builder: (context, child) {
        final sessao = AuthSession.instance;
        if (sessao.ehDonoQuadra) {
          return const MinhasQuadrasPage();
        }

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
                          'ACESSO NEGADO',
                          style: GoogleFonts.barlowCondensed(
                            fontSize: 42,
                            fontWeight: FontWeight.w900,
                            color: AppTheme.textoBranco,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Esta área é exclusiva para proprietários de quadras.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.barlow(
                            fontSize: 16,
                            color: AppTheme.textoCinza,
                          ),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton(
                          onPressed: () {
                            Navigator.pushNamedAndRemoveUntil(
                              context,
                              '/',
                              (route) => false,
                            );
                          },
                          child: const Text('VOLTAR AO INÍCIO'),
                        ),
                      ],
                    ),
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