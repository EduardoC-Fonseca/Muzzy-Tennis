import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';

const _rotulosNota = ['Péssima', 'Ruim', 'Regular', 'Boa', 'Excelente'];

/// Escolha da nota de 1 a 5 estrelas (contrato 6.20: só nota inteira). Ao passar
/// o mouse, mostra a nota que será escolhida.
class SeletorEstrelas extends StatefulWidget {
  final int nota;
  final ValueChanged<int>? onChanged;
  final double tamanho;

  const SeletorEstrelas({
    super.key,
    required this.nota,
    this.onChanged,
    this.tamanho = 40,
  });

  @override
  State<SeletorEstrelas> createState() => _SeletorEstrelasState();
}

class _SeletorEstrelasState extends State<SeletorEstrelas> {
  int? _emFoco;

  @override
  Widget build(BuildContext context) {
    final ativa = widget.onChanged != null;
    final exibida = _emFoco ?? widget.nota;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var estrela = 1; estrela <= 5; estrela++)
              MouseRegion(
                cursor: ativa ? SystemMouseCursors.click : MouseCursor.defer,
                onEnter: ativa ? (_) => setState(() => _emFoco = estrela) : null,
                onExit: ativa ? (_) => setState(() => _emFoco = null) : null,
                child: GestureDetector(
                  onTap: ativa ? () => widget.onChanged!(estrela) : null,
                  child: Semantics(
                    button: ativa,
                    label: '$estrela de 5 estrelas',
                    selected: widget.nota == estrela,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Icon(
                        estrela <= exibida ? Icons.star_rounded : Icons.star_outline_rounded,
                        size: widget.tamanho,
                        color: AppTheme.verdeMuzziTennis,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (exibida > 0)
          Text(
            _rotulosNota[exibida - 1],
            style: GoogleFonts.barlowCondensed(
              fontSize: widget.tamanho * 0.55,
              fontWeight: FontWeight.w700,
              color: AppTheme.textoBranco,
            ),
          ),
      ],
    );
  }
}
