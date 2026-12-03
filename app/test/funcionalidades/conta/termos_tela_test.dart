// X03 Termos, privacidade e 18+: primeiro acesso, nova versão, versão que muda e modo leitura.
import 'package:cota_certa/funcionalidades/auth/estado/sessao.dart';
import 'package:cota_certa/funcionalidades/conta/estado/minha_conta.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../apoio/app_teste.dart';
import '../../apoio/auth_falsos.dart';

/// Conta real (minhaContaProvider) lida da [ContaFalsa], com sessão fixa.
Future<ProviderContainer> _abrir(
  WidgetTester t,
  ContaFalsa banco, {
  String local = '/conta/termos?redirectTo=%2Fbolao%2Fabc',
}) async {
  final c = await montarApp(
    t,
    overrides: [
      sessaoProvider.overrideWith(() => SessaoFixa(sessaoDeTeste())),
      contaRepositorioProvider.overrideWithValue(banco.repositorio),
    ],
    local: local,
  );
  await t.pumpAndSettle();
  return c;
}

Future<void> _tocar(WidgetTester t, String texto) async {
  await t.ensureVisible(find.text(texto));
  await t.pump();
  await t.tap(find.text(texto));
}

FilledButton _aceitar(WidgetTester t) => t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Aceitar e continuar'));

void main() {
  testWidgets('X03 primeiro acesso: pede nome, 18+ e aceite; envia as versões vigentes', (t) async {
    final banco = ContaFalsa();
    banco.nome = null;
    final c = await _abrir(t, banco);
    expect(find.text('Termos e privacidade'), findsOneWidget);
    expect(find.text('O Cota Certa é só para maiores de 18 anos.'), findsOneWidget);
    expect(find.text('Agora não'), findsNothing);
    expect(find.textContaining('Termos de uso · versão 1'), findsOneWidget);
    expect(find.textContaining('Política de privacidade · versão 1'), findsOneWidget);
    await t.enterText(find.byKey(const Key('campo-nome')), 'Bruno Lima');
    await _tocar(t, 'Tenho 18 anos ou mais');
    await _tocar(t, 'Li e aceito os Termos de uso e a Política de privacidade');
    await t.pump();
    await _tocar(t, 'Aceitar e continuar');
    await t.pumpAndSettle();
    expect(banco.chamadasDe('atualizar_perfil').single, {'p_nome': 'Bruno Lima', 'p_nome_curto': null, 'p_revisao': 3});
    expect(banco.chamadasDe('registrar_aceites_conta').single, {
      'p_versoes': {'politica_privacidade': 1, 'termos_uso': 1},
      'p_declarou_18': true,
    });
    expect(rotaAtual(c), '/bolao/abc');
  });

  testWidgets('X03 sem 18+ não deixa continuar; nome curto demais também não', (t) async {
    await _abrir(t, ContaFalsa(nome: null));
    await _tocar(t, 'Li e aceito os Termos de uso e a Política de privacidade');
    await t.enterText(find.byKey(const Key('campo-nome')), 'Bruno Lima');
    await t.pump();
    expect(_aceitar(t).onPressed, isNull);
    await _tocar(t, 'Tenho 18 anos ou mais');
    await t.enterText(find.byKey(const Key('campo-nome')), 'Bo');
    await t.pump();
    expect(_aceitar(t).onPressed, isNull);
    await t.enterText(find.byKey(const Key('campo-nome')), 'Bob');
    await t.pump();
    expect(_aceitar(t).onPressed, isNotNull);
  });

  testWidgets('X03 com nome já salvo não pede o nome', (t) async {
    final banco = ContaFalsa();
    await _abrir(t, banco);
    expect(find.byKey(const Key('campo-nome')), findsNothing);
    await _tocar(t, 'Tenho 18 anos ou mais');
    await _tocar(t, 'Li e aceito os Termos de uso e a Política de privacidade');
    await t.pump();
    await _tocar(t, 'Aceitar e continuar');
    await t.pumpAndSettle();
    expect(banco.chamadasDe('atualizar_perfil'), isEmpty);
  });

  testWidgets('X03 versão mudou durante a leitura: recarrega e avisa', (t) async {
    final banco = ContaFalsa();
    final c = await _abrir(t, banco);
    banco.erros['registrar_aceites_conta'] = const PostgrestException(message: 'versao_desatualizada', code: 'P0001');
    banco.versaoTermos = 2;
    await _tocar(t, 'Tenho 18 anos ou mais');
    await _tocar(t, 'Li e aceito os Termos de uso e a Política de privacidade');
    await t.pump();
    await _tocar(t, 'Aceitar e continuar');
    await t.pumpAndSettle();
    expect(find.text('Os termos mudaram. Leia a versão nova.'), findsOneWidget);
    expect(find.textContaining('versão 2'), findsOneWidget);
    expect(_aceitar(t).onPressed, isNull, reason: 'precisa marcar o aceite de novo para a versão nova');
    expect(rotaAtual(c), startsWith('/conta/termos'));
  });

  testWidgets('X03 nova versão para quem já aceitou mostra "Agora não" e volta ao destino', (t) async {
    final c = await _abrir(t, ContaFalsa(jaAceitou: true));
    await _tocar(t, 'Agora não');
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/bolao/abc');
  });

  testWidgets('X03 destino externo no redirectTo vira /inicio', (t) async {
    final c = await _abrir(
      t,
      ContaFalsa(),
      local: '/conta/termos?redirectTo=https%3A%2F%2Fgolpe.com',
    );
    await _tocar(t, 'Tenho 18 anos ou mais');
    await _tocar(t, 'Li e aceito os Termos de uso e a Política de privacidade');
    await t.pump();
    await _tocar(t, 'Aceitar e continuar');
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/inicio');
  });

  testWidgets('X03: destino que devolve para a X03 não deixa a tela presa em "salvando"', (t) async {
    final banco = ContaFalsa()..aceiteAparece = false;
    final c = await _abrir(t, banco, local: '/conta/termos?redirectTo=%2Finicio');
    await _tocar(t, 'Tenho 18 anos ou mais');
    await _tocar(t, 'Li e aceito os Termos de uso e a Política de privacidade');
    await t.pump();
    await _tocar(t, 'Aceitar e continuar');
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/conta/termos?redirectTo=%2Finicio');
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('X03 modo leitura mostra textos e datas de aceite, sem caixas', (t) async {
    await _abrir(
      t,
      ContaFalsa(aceitoEm: '2026-12-26T13:00:00Z', jaAceitou: true, aceitesPendentes: false),
      local: '/conta/termos?modo=leitura',
    );
    expect(find.text('Tenho 18 anos ou mais'), findsNothing);
    expect(find.text('Aceitar e continuar'), findsNothing);
    expect(find.textContaining('Aceito em 26/12 10:00'), findsNWidgets(2));
    expect(find.text('Texto dos termos v1.'), findsOneWidget);
  });

  testWidgets('X03: falha ao carregar os documentos mostra "Tentar de novo"', (t) async {
    final banco = ContaFalsa()..erros['ler_documentos_vigentes'] = Exception('rede');
    await _abrir(t, banco);
    expect(find.text('Tentar de novo'), findsOneWidget);
    await t.tap(find.text('Tentar de novo'));
    await t.pumpAndSettle();
    expect(find.textContaining('Termos de uso · versão 1'), findsOneWidget);
  });

  testWidgets('tela estreita (320 px) sem estouro', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await _abrir(t, ContaFalsa(nome: null, jaAceitou: true));
    expect(t.takeException(), isNull);
  });

  test('mensagem de versão desatualizada vem do catálogo', () {
    expect(mensagemDoCodigo('versao_desatualizada'), 'Os termos mudaram. Leia a versão nova.');
  });
}
