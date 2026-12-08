import 'dart:typed_data';

import 'package:cota_certa/funcionalidades/registro/dados/registro_repositorio.dart';
import 'package:cota_certa/funcionalidades/registro/estado/registro_providers.dart';
import 'package:cota_certa/funcionalidades/registro/telas/tela_folha_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

class _RegistroComPdf extends RegistroFalso {
  _RegistroComPdf() : super(folhaDeTeste(podeEditar: false));

  @override
  Future<ArquivoFolhaPdf> baixarPdf(String bolaoId) async =>
      ArquivoFolhaPdf('folha-$bolaoId.pdf', Uint8List.fromList([0x25, 0x50, 0x44, 0x46]));
}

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

  testWidgets('PGX-448: o PDF baixado vai para o salvador da plataforma, sem erro', (tester) async {
    final salvos = <ArquivoFolhaPdf>[];
    await tester.pumpWidget(
      appRegistroTeste(
        const TelaFolhaPdf(bolaoId: 'bolao'),
        _RegistroComPdf(),
        extras: [salvarPdfProvider.overrideWithValue((a) async => salvos.add(a))],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Baixar PDF'));
    await tester.pumpAndSettle();
    expect(salvos.single.nome, 'folha-bolao.pdf');
    expect(find.text('Tentar de novo'), findsNothing);
  });
}
