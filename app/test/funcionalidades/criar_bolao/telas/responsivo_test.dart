// PGX-470: assistente de criar bolão em paisagem, tela pequena e fonte grande.
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../apoio.dart';

void _tela(WidgetTester t, Size fisico, {double fonte = 1.5, double teclado = 0}) {
  t.platformDispatcher.textScaleFactorTestValue = fonte;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  t.view.physicalSize = fisico;
  t.view.devicePixelRatio = 2;
  if (teclado > 0) t.view.viewInsets = FakeViewPadding(bottom: teclado);
  addTearDown(t.view.reset);
}

void main() {
  testWidgets('paisagem com fonte 1.5 e teclado: sem overflow e o campo continua alcançável', (t) async {
    await abrirAssistente(t, rota: '/bolao/novo/cotas?rascunho=b1', repo: RepoFalso());
    _tela(t, const Size(1280, 720), teclado: 470);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.ensureVisible(find.byKey(const Key('b02-cotas')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('b02-cotas')).hitTestable(), findsOneWidget);
  });

  testWidgets('B02 em 720x1280 com fonte 1.5: "cada" e "Limite justo" não quebram letra a letra', (t) async {
    await abrirAssistente(t, rota: '/bolao/novo/cotas?rascunho=b1', repo: RepoFalso());
    _tela(t, const Size(720, 1280));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(t.getSize(find.text('R\$ 25,00 cada')).height, lessThanOrEqualTo(80));
    expect(t.getSize(find.text('Limite justo para todos')).height, lessThanOrEqualTo(80));
  });

  testWidgets('B03: rótulo curto e o "como aparece no banco" como ajuda', (t) async {
    await abrirAssistente(t, rota: '/bolao/novo/pagamento?rascunho=b1', repo: RepoFalso());
    expect(find.text('Nome de quem recebe'), findsOneWidget);
    expect(find.text('Como aparece no banco'), findsOneWidget);
  });

  testWidgets('B02: aviso de arrecadação insuficiente aparece junto do Continuar, sem rolar', (t) async {
    await abrirAssistente(t, rota: '/bolao/novo/cotas?rascunho=b1', repo: RepoFalso());
    await t.enterText(find.byKey(const Key('b02-valor-livre')), '1,00');
    await t.pump();
    await t.enterText(find.byKey(const Key('b02-cotas')), '5');
    await t.pump();
    final aviso = find.text(mensagemDoCodigo('arrecadacao_insuficiente'));
    expect(aviso.hitTestable(), findsOneWidget);
    expect(t.getRect(aviso).bottom, lessThanOrEqualTo(t.getRect(find.byKey(const Key('b02-continuar'))).top));
  });
}
