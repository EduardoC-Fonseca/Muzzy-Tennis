import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muzzi_tennis/main.dart';

void main() {
  testWidgets('Pagina inicial exibe a busca de quadras', (tester) async {
    await tester.binding.setSurfaceSize(
      const Size(1440, 900),
    );
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MuzziTennisApp());

    expect(
      find.text('PLATAFORMA DE RESERVA DE QUADRAS'),
      findsOneWidget,
    );

    expect(
      find.text('BUSCAR QUADRAS'),
      findsOneWidget,
    );
  });
}
