import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/models/quadra.dart';
import 'package:muzzi_tennis/models/tipo_superficie.dart';

class SearchBarMuzziTennis extends StatefulWidget {
  const SearchBarMuzziTennis({super.key});

  @override
  State<SearchBarMuzziTennis> createState() => _BarraPesquisaState();
}

class _BarraPesquisaState extends State<SearchBarMuzziTennis> {
  String cidade = '';
  TipoSuperficie? superficieSelecionada;

  /// Abre a tela de quadras já filtrada pela cidade e pelo tipo de piso.
  void _buscarQuadras() {
    Navigator.pushNamed(
      context,
      '/quadras',
      arguments: FiltroQuadras(cidade: cidade, superficie: superficieSelecionada),
    );
  }

  String normalizarCidade(String texto) {
    return texto
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[áàâãä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[íìîï]'), 'i')
        .replaceAll(RegExp(r'[óòôõö]'), 'o')
        .replaceAll(RegExp(r'[úùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 350,
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            border: Border.all(color: AppTheme.textoCinza),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(5),
              bottomLeft: Radius.circular(5),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.map),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  onSubmitted: (_) => _buscarQuadras(),
                  onChanged: (valor) {
                    setState(() {
                      cidade = valor;
                    });
                  },
                  decoration: const InputDecoration.collapsed(
                    hintText: 'Cidade (ex.: João Monlevade)',
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          width: 250,
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            border: Border(
              top: BorderSide(color: AppTheme.textoCinza),
              right: BorderSide(color: AppTheme.textoCinza),
              bottom: BorderSide(color: AppTheme.textoCinza),
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<TipoSuperficie>(
              value: superficieSelecionada,
              isExpanded: true,
              hint: const Text('Qualquer tipo'),
              items: [
                const DropdownMenuItem<TipoSuperficie>(
                  value: null,
                  child: Text('Qualquer tipo'),
                ),
                ...TipoSuperficie.values.map((tipo) {
                  return DropdownMenuItem<TipoSuperficie>(
                    value: tipo,
                    child: Text(tipo.descricao),
                  );
                }),
              ],
              onChanged: (valor) {
                setState(() {
                  superficieSelecionada = valor;
                });
              },
            ),
          ),
        ),
        SizedBox(
          height: 50,
          child: ElevatedButton.icon(
            onPressed: _buscarQuadras,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.verdeMuzziTennis,
              foregroundColor: AppTheme.fundoPreto,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 15),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.only(
                  topRight: Radius.circular(5),
                  bottomRight: Radius.circular(5),
                ),
              ),
              textStyle: GoogleFonts.barlowCondensed(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
            icon: const Icon(Icons.search),
            label: const Text('BUSCAR QUADRAS'),
          ),
        ),
      ],
    );
  }
}
