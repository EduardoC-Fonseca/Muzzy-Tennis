
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/pages/admin_page.dart';
import 'package:muzzi_tennis/services/auth_session.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';

class AdminRouteGuard extends StatelessWidget {
  const AdminRouteGuard({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthSession.instance,
      builder: (context, child) {
        final sessao = AuthSession.instance;

        if (sessao.ehAdministrador) {
          return const AdminPage();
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
                          textAlign: TextAlign.center,
                          style: GoogleFonts.barlowCondensed(
                            fontSize: 42,
                            fontWeight: FontWeight.w900,
                            color: AppTheme.textoBranco,
                          ),
                        ),

                        const SizedBox(height: 12),
                        Text(
                          'Você não possui permissão para acessar esta página.',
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
                              sessao.autenticado ? '/' : '/login',
                              (route) => false,
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.verdeMuzziTennis,
                            foregroundColor: AppTheme.fundoPreto,
                          ),
                          child: Text(
                            sessao.autenticado ? 'VOLTAR AO INÍCIO' : 'FAZER LOGIN',
                            style: GoogleFonts.barlowCondensed(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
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
      },
    );
  }
}