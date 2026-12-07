import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/widgets/app_footer.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';
import 'package:muzzi_tennis/widgets/como_funciona_section.dart';
import 'package:muzzi_tennis/widgets/consulta_reserva_section.dart';
import 'package:muzzi_tennis/widgets/hero_section.dart';
import 'package:muzzi_tennis/widgets/sobre_nos_section.dart';

class InicioPage extends StatelessWidget {
  const InicioPage({super.key});

  void _mostrarComoFunciona(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.75),
      builder: (contextoDialogo) {
        return Dialog(
          backgroundColor: const Color(0xFF151618),
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 1000,
              maxHeight:
                  MediaQuery.sizeOf(contextoDialogo).height * 0.85,
            ),
            child: Stack(
              children: [
                const SingleChildScrollView(
                  child: ComoFuncionaSection(),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: IconButton(
                    tooltip: 'Fechar',
                    onPressed: () {
                      Navigator.of(contextoDialogo).pop();
                    },
                    icon: const Icon(Icons.close_rounded),
                    color: AppTheme.textoBranco,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _mostrarSobreNos(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.75),
      builder: (contextoDialogo) {
        return Dialog(
          backgroundColor: const Color(0xFF151618),
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 950,
              maxHeight:
                  MediaQuery.sizeOf(contextoDialogo).height * 0.85,
            ),
            child: Stack(
              children: [
                const SingleChildScrollView(
                  child: SobreNosSection(),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: IconButton(
                    tooltip: 'Fechar',
                    onPressed: () =>
                        Navigator.of(contextoDialogo).pop(),
                    icon: const Icon(Icons.close_rounded),
                    color: AppTheme.textoBranco,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const AppNavebar(),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final alturaMinima = constraints.maxWidth >= 1250 ? 690.0 : 620.0;
                final alturaHero = constraints.maxHeight > alturaMinima ? constraints.maxHeight : alturaMinima;
                return SingleChildScrollView(
                  child: Column(
                    children: [
                      SizedBox(
                        height: alturaHero,
                        child: const HeroSection(),
                      ),
                      const ConsultaReservaSection(),
                    ],
                  ),
                );
              },
            ),
          ),
          AppFooter(
            onSobreNos: () => _mostrarSobreNos(context),
            onComoFunciona: () => _mostrarComoFunciona(context),
          ),
        ],
      ),
    );
  }
}
