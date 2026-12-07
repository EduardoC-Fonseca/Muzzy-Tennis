import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/models/quadra.dart';
import 'package:muzzi_tennis/models/tipo_superficie.dart';

/// Valor em reais: "R$ 80" ou "R$ 82,50".
String formatarReais(double valor) {
  final inteiro = valor == valor.roundToDouble();
  final texto = valor.toStringAsFixed(inteiro ? 0 : 2).replaceAll('.', ',');
  return 'R\$ $texto';
}

/// Cor da etiqueta de cada tipo de piso.
Color corSuperficie(TipoSuperficie? tipo) {
  switch (tipo) {
    case TipoSuperficie.saibro:
      return const Color(0xFFD9773B);
    case TipoSuperficie.rapida:
      return const Color(0xFF4A90D9);
    case TipoSuperficie.grama:
      return AppTheme.verdeMuzziTennis;
    case TipoSuperficie.sintetico:
      return const Color(0xFF9B7BD4);
    case null:
      return AppTheme.textoCinza;
  }
}

/// Etiqueta com o tipo de piso, usada no card e na página da quadra.
class EtiquetaSuperficie extends StatelessWidget {
  final TipoSuperficie? tipo;

  const EtiquetaSuperficie({super.key, required this.tipo});

  @override
  Widget build(BuildContext context) {
    final cor = corSuperficie(tipo);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.fundoPreto.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cor),
      ),
      child: Text(
        (tipo?.descricao ?? 'Piso não informado').toUpperCase(),
        style: GoogleFonts.barlowCondensed(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
          color: cor,
        ),
      ),
    );
  }
}

/// Imagem da quadra ou, sem foto, um fundo com o ícone de tênis.
class ImagemQuadra extends StatelessWidget {
  final String? url;
  final double altura;

  const ImagemQuadra({super.key, required this.url, required this.altura});

  Widget _semFoto() {
    return Container(
      height: altura,
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2F4A1E), AppTheme.superficiePreta],
        ),
      ),
      child: Icon(
        Icons.sports_tennis,
        size: altura * 0.35,
        color: AppTheme.verdeMuzziTennis.withValues(alpha: 0.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (url == null) return _semFoto();
    return Image.network(
      url!,
      height: altura,
      width: double.infinity,
      fit: BoxFit.cover,
      // Fotos de outros sites (como as de exemplo) podem não liberar CORS; aí o
      // Flutter Web mostra a imagem com um <img> comum em vez de falhar.
      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      loadingBuilder: (context, child, progresso) => progresso == null ? child : _semFoto(),
      errorBuilder: (context, error, stackTrace) => _semFoto(),
    );
  }
}

/// Card da listagem de quadras, no estilo do protótipo: foto com o tipo de piso e
/// o preço, nome, localização, limite de jogadores e se é coberta.
class QuadraCard extends StatefulWidget {
  final QuadraResumo quadra;
  final VoidCallback onTap;

  const QuadraCard({super.key, required this.quadra, required this.onTap});

  @override
  State<QuadraCard> createState() => _QuadraCardState();
}

class _QuadraCardState extends State<QuadraCard> {
  bool _emFoco = false;

  @override
  Widget build(BuildContext context) {
    final quadra = widget.quadra;
    final estiloInfo = GoogleFonts.barlow(fontSize: 14, color: AppTheme.textoCinza);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _emFoco = true),
      onExit: (_) => setState(() => _emFoco = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppTheme.superficiePreta,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _emFoco ? AppTheme.verdeMuzziTennis : AppTheme.bordaPreta,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ImagemQuadra(url: quadra.fotoPrincipal, altura: 190),
                  Positioned(
                    top: 12,
                    left: 12,
                    child: EtiquetaSuperficie(tipo: quadra.superficie),
                  ),
                  Positioned(
                    right: 12,
                    bottom: 10,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: formatarReais(quadra.precoHora),
                            style: GoogleFonts.barlowCondensed(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textoBranco,
                            ),
                          ),
                          TextSpan(
                            text: '/h',
                            style: GoogleFonts.barlow(
                              fontSize: 14,
                              color: AppTheme.textoCinza,
                            ),
                          ),
                        ],
                      ),
                      style: const TextStyle(
                        shadows: [Shadow(blurRadius: 8, color: Colors.black)],
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      quadra.nome,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.barlowCondensed(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        color: _emFoco ? AppTheme.verdeMuzziTennis : AppTheme.textoBranco,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.place_outlined, size: 16, color: AppTheme.textoCinza),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            quadra.localizacao,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: estiloInfo,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.person_outline, size: 16, color: AppTheme.textoCinza),
                        const SizedBox(width: 4),
                        Text('Até ${quadra.limiteJogadores} jogadores', style: estiloInfo),
                        const Spacer(),
                        Icon(
                          quadra.coberta ? Icons.roofing : Icons.wb_sunny_outlined,
                          size: 16,
                          color: AppTheme.textoCinza,
                        ),
                        const SizedBox(width: 4),
                        Text(quadra.coberta ? 'Coberta' : 'Descoberta', style: estiloInfo),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
