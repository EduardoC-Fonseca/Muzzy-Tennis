
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/widgets/search_bar.dart';

class HeroSection extends StatelessWidget {
  const HeroSection({super.key});

  Widget _conteudoPrincipal({required double tamanhoTitulo}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PLATAFORMA DE RESERVA DE QUADRAS',
          style: GoogleFonts.barlowCondensed(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: 2,
            color: AppTheme.verdeMuzziTennis,
          ),
        ),

        const SizedBox(height: 24),
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'JOGUE ONDE\n'),
              TextSpan(
                text: 'QUISER,\n',
                style: TextStyle(
                  color: AppTheme.verdeMuzziTennis,
                ),
              ),
              const TextSpan(text: 'QUANDO QUISER.'),
            ],
          ),
          style: GoogleFonts.barlowCondensed(
            fontSize: tamanhoTitulo,
            fontWeight: FontWeight.w900,
            color: AppTheme.textoBranco,
            height: 0.95,
          ),
        ),

        const SizedBox(height: 24),
        Text(
          'Encontre a quadra perfeita para sua próxima partida\n'
          'Explore espaços disponíveis, escolha o melhor horário\n'
          'e reserve de forma simples e rápida.',
          style: GoogleFonts.barlow(
            fontSize: 18,
            fontWeight: FontWeight.w400,
            color: AppTheme.textoCinza,
            height: 1.6,
          ),
        ),
        const SizedBox(height: 30),
        const SearchBarMuzziTennis(),
      ],
    );
  }

  Widget _imagemHero() {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        return LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          stops: const [0.0, 0.28, 0.55, 1.0],
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: 0.70),
            Colors.black,
            Colors.black,
          ],
        ).createShader(bounds);
      },
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) {
          return const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.12, 0.75, 1.0],
            colors: [
              Colors.transparent,
              Colors.black,
              Colors.black,
              Colors.transparent,
            ],
          ).createShader(bounds);
        },
        child: Image.asset(
          'lib/assets/muzzi_imagem.jpg',
          width: double.infinity,
          height: double.infinity,
          fit: BoxFit.cover,
          alignment: Alignment.center,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 1250;

        if (!desktop) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: 48,
              vertical: 50,
            ),
            child: _conteudoPrincipal(
              tamanhoTitulo: constraints.maxWidth < 600 ? 52 : 80,
            ),
          );
        }

        return SizedBox(
          width: double.infinity,
          height: 690,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                top: 0,
                right: 0,
                bottom: 0,
                width: constraints.maxWidth * 0.75,
                child: _imagemHero(),
              ),
              Positioned(
                top: 50,
                left: 48,
                child: SizedBox(
                  width: 720,
                  child: _conteudoPrincipal(
                    tamanhoTitulo: 80,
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