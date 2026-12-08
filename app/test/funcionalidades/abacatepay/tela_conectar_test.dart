// B04: conectar o AbacatePay (beta, F16.10).
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';
import '../criar_bolao/apoio.dart' show abrirAssistente, RepoFalso;
import 'apoio.dart';

const _rota = '/config/abacatepay';

Future<void> _preencher(WidgetTester t, {bool declarar = true}) async {
  await t.enterText(find.byKey(const Key('b04-chave')), 'abc_dev_chave_do_organizador');
  if (declarar) await t.tap(find.byKey(const Key('b04-declaracao')));
  await t.pumpAndSettle();
}

FilledButton _botao(WidgetTester t) => t.widget<FilledButton>(find.byKey(const Key('b04-conectar')));

void main() {
  testWidgets('B04 mostra o beta, os passos e nunca afirma que a chave não tem saque', (t) async {
    await abrirAssistente(t, rota: _rota, repo: RepoFalso(), overrides: overridesAbacatePay(AbacatePayFalso()));
    expect(find.text('Beta'), findsOneWidget);
    expect(find.textContaining('1. Crie a conta com seu CPF.'), findsOneWidget);
    expect(find.text('Esta chave não tem permissão de saque nem de envio de Pix'), findsOneWidget);
    expect(find.textContaining('Sem permissão de saque'), findsNothing);
  });

  testWidgets('B04 exige a declaração antes de conectar', (t) async {
    await abrirAssistente(t, rota: _rota, repo: RepoFalso(), overrides: overridesAbacatePay(AbacatePayFalso()));
    await _preencher(t, declarar: false);
    expect(_botao(t).onPressed, isNull);
    await t.tap(find.byKey(const Key('b04-declaracao')));
    await t.pumpAndSettle();
    expect(_botao(t).onPressed, isNotNull);
  });

  testWidgets('campo da chave é mascarado e limpo depois do envio', (t) async {
    final repo = AbacatePayFalso();
    await abrirAssistente(t, rota: _rota, repo: RepoFalso(), overrides: overridesAbacatePay(repo));
    expect(t.widget<TextField>(find.byKey(const Key('b04-chave'))).obscureText, isTrue);
    await _preencher(t);
    await t.tap(find.byKey(const Key('b04-conectar')));
    await t.pumpAndSettle();
    expect(repo.conectados.single, {'chave': 'abc_dev_chave_do_organizador', 'taxa': 'organizador'});
    expect(find.text('abc_dev_chave_do_organizador'), findsNothing);
  });

  testWidgets('B04 mostra o Pix de teste e depois Conexão ok', (t) async {
    final repo = AbacatePayFalso();
    await abrirAssistente(t, rota: _rota, repo: RepoFalso(), overrides: overridesAbacatePay(repo));
    await _preencher(t);
    await t.tap(find.byKey(const Key('b04-conectar')));
    await t.pumpAndSettle();
    expect(find.text('Testando conexão… Pague o Pix de teste de R\$ 1,00 para você mesmo.'), findsOneWidget);
    expect(find.text('00020126PIXTESTE'), findsOneWidget);
    repo.statusVerificar = 'ativa';
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(repo.verificacoes, greaterThanOrEqualTo(1));
    expect(find.text('Conexão ok'), findsOneWidget);
  });

  testWidgets('sem o beta a rota volta para o início', (t) async {
    final c = await abrirAssistente(
      t,
      rota: _rota,
      repo: RepoFalso(),
      overrides: overridesAbacatePay(AbacatePayFalso(beta: false)),
    );
    expect(rotaAtual(c), isNot(_rota));
  });

  testWidgets('PGX-443: sem rede ao abrir mostra o erro e Tentar de novo', (t) async {
    final repo = AbacatePayFalso()..erroNaConexao = ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    await abrirAssistente(t, rota: _rota, repo: RepoFalso(), overrides: overridesAbacatePay(repo));
    expect(find.text(mensagemDoCodigo('sem_conexao')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    repo.erroNaConexao = null;
    await t.tap(find.text('Tentar de novo'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('b04-chave')), findsOneWidget);
  });

  testWidgets('PGX-446: fonte 1.5 em 360 px, título e selo Beta sem estouro', (t) async {
    await abrirAssistente(t, rota: _rota, repo: RepoFalso(), overrides: overridesAbacatePay(AbacatePayFalso()));
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    t.view.physicalSize = const Size(720, 1280);
    t.view.devicePixelRatio = 2;
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Beta'), findsOneWidget);
  });
}
