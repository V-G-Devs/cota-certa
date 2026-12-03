// Modal "Entrar com código" e normalização do código do convite.
import 'package:cota_certa/funcionalidades/inicio/telas/entrar_com_codigo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';

void main() {
  test('código do convite normalizado', () {
    expect(normalizarCodigoConvite(' firma26 '), 'FIRMA26');
    expect(normalizarCodigoConvite('fir ma26'), 'FIRMA26');
    expect(normalizarCodigoConvite('ab'), isNull);
    expect(normalizarCodigoConvite('abc'), isNull);
    expect(normalizarCodigoConvite('abcd'), 'ABCD');
    expect(normalizarCodigoConvite('A' * 12), 'A' * 12);
    expect(normalizarCodigoConvite('A' * 13), isNull);
    expect(normalizarCodigoConvite('FIRMA-26'), isNull);
    expect(normalizarCodigoConvite('../x'), isNull);
    expect(normalizarCodigoConvite('ÇÃO1'), isNull);
  });

  testWidgets('modal valida e navega para /b/<CODIGO>', (t) async {
    final c = await montarApp(t, overrides: overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()), local: '/inicio');
    await t.pumpAndSettle();
    mostrarEntrarComCodigo(t.element(find.byType(Scaffold).first));
    await t.pumpAndSettle();
    expect(find.text('Entrar com código'), findsWidgets);
    final entrar = find.widgetWithText(FilledButton, 'Entrar');
    await t.enterText(find.byKey(const Key('campo-codigo-convite')), 'ab');
    await t.pump();
    expect(t.widget<FilledButton>(entrar).onPressed, isNull);
    await t.enterText(find.byKey(const Key('campo-codigo-convite')), ' firma26 ');
    await t.pump();
    await t.tap(entrar);
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/b/FIRMA26');
  });
}
