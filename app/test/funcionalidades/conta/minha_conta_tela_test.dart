// X01 Minha conta: dados, editar nome com revisão, conflito, links, pedido ativo e sair.
import 'dart:io';

import 'package:cota_certa/funcionalidades/auth/estado/sessao.dart';
import 'package:cota_certa/funcionalidades/conta/estado/minha_conta.dart';
import 'package:cota_certa/rotas.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../apoio/app_teste.dart';
import '../../apoio/auth_falsos.dart';

Future<(ProviderContainer, ContaFalsa, RepoAuthFalso)> _abrir(WidgetTester t, {ContaFalsa? banco}) async {
  final b = banco ?? ContaFalsa(jaAceitou: true, aceitesPendentes: false);
  final auth = RepoAuthFalso();
  final c = await montarApp(
    t,
    overrides: [
      sessaoProvider.overrideWith(() => SessaoFixa(sessaoDeTeste())),
      contaRepositorioProvider.overrideWithValue(b.repositorio),
      autenticacaoRepositorioProvider.overrideWithValue(auth),
    ],
    local: '/perfil',
  );
  await t.pumpAndSettle();
  return (c, b, auth);
}

Future<void> _tocar(WidgetTester t, String texto) async {
  await t.ensureVisible(find.text(texto).last);
  await t.pump();
  await t.tap(find.text(texto).last);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('X01 mostra os dados da conta', (t) async {
    await _abrir(t);
    expect(find.text('Minha conta'), findsWidgets);
    expect(find.text('Bruno Lima'), findsOneWidget);
    expect(find.text('Bruno L.'), findsOneWidget);
    expect(find.text('(69) 99999-0002'), findsOneWidget);
    expect(find.text('Seu celular é a sua identidade no Cota Certa.'), findsOneWidget);
  });

  testWidgets('X01 edita o nome com a revisão lida', (t) async {
    final (_, banco, _) = await _abrir(t);
    await _tocar(t, 'Editar nome');
    await t.enterText(find.byKey(const Key('campo-nome')), 'Bruno Lima Souza');
    await _tocar(t, 'Salvar');
    expect(banco.chamadasDe('atualizar_perfil').single, {
      'p_nome': 'Bruno Lima Souza',
      'p_nome_curto': 'Bruno L.',
      'p_revisao': 3,
    });
    expect(find.text('Bruno Lima Souza'), findsOneWidget);
  });

  testWidgets('X01 conflito de revisão recarrega e avisa', (t) async {
    final banco = ContaFalsa(jaAceitou: true, aceitesPendentes: false);
    final (_, _, _) = await _abrir(t, banco: banco);
    banco.erros['atualizar_perfil'] = const PostgrestException(message: 'revisao_conflito', code: 'P0001');
    await _tocar(t, 'Editar nome');
    await t.enterText(find.byKey(const Key('campo-nome')), 'Bruno Lima Souza');
    await _tocar(t, 'Salvar');
    expect(find.text('Seus dados mudaram em outro aparelho. Confira e salve de novo.'), findsOneWidget);
    expect(banco.chamadasDe('ler_minha_conta').length, greaterThanOrEqualTo(2), reason: 'recarregou a conta');
  });

  testWidgets('X01 nome inválido não envia', (t) async {
    final (_, banco, _) = await _abrir(t);
    await _tocar(t, 'Editar nome');
    await t.enterText(find.byKey(const Key('campo-nome')), 'Bo');
    await t.pump();
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Salvar')).onPressed, isNull);
    expect(banco.chamadasDe('atualizar_perfil'), isEmpty);
  });

  testWidgets('X01 sair confirma, limpa e vai para /entrar mesmo sem rede', (t) async {
    final (c, _, auth) = await _abrir(t);
    auth.erroAoSair = const SocketException('sem rede');
    await _tocar(t, 'Sair');
    expect(find.text('Sair da conta neste aparelho?'), findsOneWidget);
    await _tocar(t, 'Sair da conta');
    expect(auth.saidas, 1);
    expect(c.read(sessaoProvider), isNull);
    expect(rotaAtual(c), '/entrar');
  });

  testWidgets('X01 cancelar a saída mantém a conta', (t) async {
    final (c, _, auth) = await _abrir(t);
    await _tocar(t, 'Sair');
    await _tocar(t, 'Cancelar');
    expect(auth.saidas, 0);
    expect(rotaAtual(c), '/perfil');
  });

  testWidgets('X01 links: termos em leitura, excluir conta e suporte', (t) async {
    final (c, _, _) = await _abrir(t);
    await _tocar(t, 'Trocar telefone ou exportar meus dados');
    expect(find.textContaining('Peça pelo suporte:'), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    await _tocar(t, 'Excluir conta');
    expect(rotaAtual(c), '/privacidade/excluir-conta');
    c.read(rotasProvider).go('/perfil');
    await t.pumpAndSettle();
    await _tocar(t, 'Termos e privacidade');
    expect(rotaAtual(c), '/conta/termos?modo=leitura');
  });

  testWidgets('PGX-439: voltar do Android em Termos e em Excluir conta volta ao Perfil', (t) async {
    final (c, _, _) = await _abrir(t);
    await _tocar(t, 'Termos e privacidade');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/perfil');
    await _tocar(t, 'Excluir conta');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/perfil');
  });

  testWidgets('PGX-439: voltar do Android numa aba que não é Bolões vai para Bolões', (t) async {
    final (c, _, _) = await _abrir(t);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/inicio');
  });

  testWidgets('X01 com pedido de exclusão ativo mostra a faixa com o protocolo', (t) async {
    final banco = ContaFalsa(jaAceitou: true, aceitesPendentes: false)
      ..pedido = {'protocolo': 'PRV-7K2M-9QXA', 'estado': 'solicitado', 'prazo_em': '2027-01-25T13:00:00Z'};
    await _abrir(t, banco: banco);
    expect(find.textContaining('Exclusão pedida · protocolo PRV-7K2M-9QXA'), findsOneWidget);
  });

  testWidgets('tela estreita (320 px) sem estouro', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await _abrir(t);
    expect(t.takeException(), isNull);
  });

  testWidgets('PGX-445: Editar nome em paisagem com teclado aberto rola sem estourar', (t) async {
    final (_, banco, _) = await _abrir(t);
    await _tocar(t, 'Editar nome');
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 2;
    t.view.viewInsets = const FakeViewPadding(bottom: 500);
    addTearDown(t.view.reset);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull, reason: 'sem BOTTOM OVERFLOWED');
    await t.enterText(find.byKey(const Key('campo-nome')), 'Bruno Lima Souza');
    final salvar = find.widgetWithText(FilledButton, 'Salvar');
    await t.ensureVisible(salvar);
    await t.pumpAndSettle();
    await t.tap(salvar);
    await t.pumpAndSettle();
    expect(banco.chamadasDe('atualizar_perfil'), hasLength(1));
  });
}
