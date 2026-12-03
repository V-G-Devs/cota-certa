import 'package:cota_certa/funcionalidades/registro/telas/tela_folha_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

void main() {
  testWidgets('E06 orienta baixar antes de sair e oferece nova tentativa', (
    tester,
  ) async {
    await tester.pumpWidget(
      appRegistroTeste(
        const TelaFolhaPdf(bolaoId: 'bolao'),
        RegistroFalso(folhaDeTeste(podeEditar: false)),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Baixe antes de sair de casa. O arquivo abre sem internet.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Baixar PDF'));
    await tester.pumpAndSettle();
    expect(find.text('Tentar de novo'), findsOneWidget);
    expect(find.text('Voltar ao volante'), findsOneWidget);
  });
}
