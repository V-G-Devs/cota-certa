import 'package:cota_certa/funcionalidades/registro/telas/tela_folha_digitacao.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

void main() {
  testWidgets('copia as seis dezenas e permite desfazer a marcação', (
    tester,
  ) async {
    final repo = RegistroFalso(folhaDeTeste());
    String? copiado;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copiado = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(
      appRegistroTeste(const TelaFolhaDigitacao(bolaoId: 'bolao'), repo),
    );
    await tester.pumpAndSettle();
    expect(find.text('Jogo 05 de 150'), findsOneWidget);
    await tester.tap(find.text('Copiar números'));
    await tester.pumpAndSettle();
    expect(copiado, '04 10 17 29 44 55');
    await tester.tap(find.text('Registrei este jogo'));
    await tester.pumpAndSettle();
    expect(find.text('Jogo 5 registrado'), findsOneWidget);
    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();
    expect(repo.correcoes, [('jogo5', null)]);
  });
}
