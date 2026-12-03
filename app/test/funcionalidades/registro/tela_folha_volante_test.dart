import 'package:cota_certa/funcionalidades/registro/dados/folha_cache_local.dart';
import 'package:cota_certa/funcionalidades/registro/telas/dialogo_valor_pago.dart';
import 'package:cota_certa/funcionalidades/registro/telas/tela_folha_volante.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

void main() {
  const tela = TelaFolhaVolante(bolaoId: 'bolao');

  testWidgets('mostra jogo 5 no volante 2, marca e avança para o jogo 6', (
    tester,
  ) async {
    final repo = RegistroFalso(folhaDeTeste());
    await tester.pumpWidget(appRegistroTeste(tela, repo));
    await tester.pumpAndSettle();
    expect(find.text('Registrados 4 de 150'), findsOneWidget);
    expect(find.text('Volante 2'), findsOneWidget);
    expect(find.text('JOGO 05'), findsOneWidget);
    await tester.tap(find.text('Marquei no volante'));
    await tester.pumpAndSettle();
    expect(repo.marcadas.map((m) => (m.$1, m.$2)), [('jogo5', 2)]);
    expect(find.text('JOGO 06'), findsOneWidget);
    expect(find.text('Registrados 5 de 150'), findsOneWidget);
  });

  testWidgets(
    'co-organizador vê a folha e o atalho de fotos, sem ações de edição',
    (tester) async {
      await tester.pumpWidget(
        appRegistroTeste(tela, RegistroFalso(folhaDeTeste(podeEditar: false))),
      );
      await tester.pumpAndSettle();
      expect(find.text('JOGO 05'), findsOneWidget);
      expect(find.text('Marquei no volante'), findsNothing);
      expect(find.text('Alguns jogos não foram registrados'), findsNothing);
      expect(find.text('Ir para fotos dos bilhetes'), findsOneWidget);
    },
  );

  testWidgets('offline com cache mostra a folha e a condição de envio', (
    tester,
  ) async {
    final memoria = MemoriaRegistro();
    final folha = folhaDeTeste();
    await FolhaCacheLocal(memoria).guardar(folha);
    await tester.pumpWidget(
      appRegistroTeste(
        tela,
        RegistroFalso(folha)..online = false,
        memoria: memoria,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Registrados 4 de 150'), findsOneWidget);
    expect(
      find.text(
        'Sem conexão. As marcações serão enviadas quando a rede voltar.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('valor pago mostra as ordens do detail de registro incompleto', (
    tester,
  ) async {
    final folha = folhaDeTeste(registrados: 149);
    final repo = RegistroFalso(folha)
      ..erroAoConcluir = const ErroApp(
        'registro_incompleto',
        'Faltam jogos',
        detalhe: '[150]',
      );
    await tester.pumpWidget(
      appRegistroTeste(DialogoValorPago(folha: folha), repo),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Concluir registro'));
    await tester.pumpAndSettle();
    expect(find.text('Faltam os jogos 150'), findsOneWidget);
    expect(find.text('Alguns jogos não foram registrados'), findsOneWidget);
  });
}
