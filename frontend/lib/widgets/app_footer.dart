import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';

class AppFooter extends StatelessWidget {
  final VoidCallback? onComoFunciona;
  final VoidCallback? onSobreNos;

    const AppFooter({
      super.key,
      this.onComoFunciona,
      this.onSobreNos,
    });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppTheme.superficiePreta,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final desktop = constraints.maxWidth >= 900;
          final logo = Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'MUZZI ',
                  style: GoogleFonts.barlowCondensed(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.textoBranco,
                  ),
                ),
                TextSpan(
                  text: 'TENNIS',
                  style: GoogleFonts.barlowCondensed(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.verdeMuzziTennis,
                  ),
                ),
              ],
            ),
          );
          final direitosAutorais = Text(
            '© 2026 Muzzi Tennis. Todos os direitos reservados.',
            textAlign: TextAlign.center,
            style: GoogleFonts.barlow(
              fontSize: 14,
              color: AppTheme.textoCinza,
            ),
          );
          final links = Wrap(
            spacing: 24,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              TextButton(
                onPressed: onSobreNos,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: AppTheme.textoCinza,
                ),
                child: Text(
                  'Sobre nós',
                  style: GoogleFonts.barlow(
                    color: AppTheme.textoCinza,
                    fontSize: 14,
                  ),
                ),
              ),
              TextButton(
                onPressed: onComoFunciona,
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.textoCinza,
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  overlayColor: Colors.transparent,
                ),
                child: Text(
                  'Como funciona',
                  style: GoogleFonts.barlow(
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          );
          if (!desktop) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  logo,
                  const SizedBox(height: 12),
                  direitosAutorais,
                  const SizedBox(height: 12),
                  links,
                ],
              ),
            );
          }
          return SizedBox(
            height: 64,
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: logo,
                  ),
                ),
                Expanded(
                  child: Center(
                    child: direitosAutorais,
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: links,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}