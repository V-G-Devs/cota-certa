// A03 Entrar com celular: validação, captcha, envio, limite e erros.
import 'package:cota_certa/funcionalidades/auth/dados/erros_auth.dart';
import 'package:cota_certa/funcionalidades/auth/estado/sessao.dart';
import 'package:cota_certa/funcionalidades/conta/estado/minha_conta.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../apoio/app_teste.dart';
import '../../apoio/auth_falsos.dart';

Future<(ProviderContainer, RepoAuthFalso, CaptchaFalso)> _abrir(
  WidgetTester t, {
  RepoAuthFalso? repo,
  CaptchaFalso? captcha,
  String local = '/entrar',
  bool whatsapp = false,
}) async {
  final r = repo ?? RepoAuthFalso();
  final cap = captcha ?? CaptchaFalso(resolveCom: 'tok');
  final c = await montarApp(
    t,
    overrides: [
      ...overridesDeConta(),
      autenticacaoRepositorioProvider.overrideWithValue(r),
      contaRepositorioProvider.overrideWithValue(contaRepositorioFalso(whatsapp: whatsapp)),
    ],
    local: local,
    captcha: cap,
  );
  await t.pumpAndSettle();
  return (c, r, cap);
}

FilledButton _botao(WidgetTester t) => t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Receber código'));

void main() {
  testWidgets('PGX-440: tela pequena, fonte grande e teclado aberto ainda chegam a "Receber código" rolando', (t) async {
    t.view.physicalSize = const Size(720, 1280);
    t.view.devicePixelRatio = 2;
    t.view.viewInsets = const FakeViewPadding(bottom: 640);
    t.view.padding = const FakeViewPadding(top: 48, bottom: 96);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await _abrir(t);
    await t.scrollUntilVisible(find.text('Receber código'), 100, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Receber código'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('A03 mostra os textos do canvas', (t) async {
    await _abrir(t);
    expect(find.text('Entrar com seu celular'), findsOneWidget);
    expect(find.text('Sem senha para lembrar. Vamos mandar um código por SMS.'), findsOneWidget);
    expect(find.text('Número do celular'), findsOneWidget);
    expect(find.text('+55'), findsOneWidget);
    expect(find.text('Só para maiores de 18 anos.'), findsOneWidget);
    expect(find.byKey(const Key('captcha')), findsOneWidget);
  });

  testWidgets('A03: botão só habilita com telefone válido e captcha resolvido', (t) async {
    final cap = CaptchaFalso();
    await _abrir(t, captcha: cap);
    await t.enterText(find.byKey(const Key('campo-celular')), '69 99999-0002');
    await t.pump();
    expect(_botao(t).onPressed, isNull);
    cap.resolver('tok');
    await t.pump();
    expect(_botao(t).onPressed, isNotNull);
    await t.enterText(find.byKey(const Key('campo-celular')), '69 89999-0002');
    await t.pump();
    expect(_botao(t).onPressed, isNull);
    expect(find.text('Confira o número com DDD.'), findsOneWidget);
  });

  testWidgets('A03: envia E.164 com o token, reinicia o captcha e vai para o código', (t) async {
    final (c, repo, cap) = await _abrir(t, local: '/entrar?redirectTo=%2Fbolao%2Fabc');
    await t.enterText(find.byKey(const Key('campo-celular')), '(69) 99999-0002');
    await t.pump();
    await t.tap(find.text('Receber código'));
    await t.pumpAndSettle();
    expect(repo.enviados.single, ('+5569999990002', 'tok', OtpChannel.sms));
    expect(cap.reinicios, 1);
    expect(rotaAtual(c), '/entrar/codigo');
    final fluxo = c.read(fluxoLoginProvider)!;
    expect(fluxo.telefoneE164, '+5569999990002');
    expect(fluxo.redirectTo, '/bolao/abc');
    expect(fluxo.canal, OtpChannel.sms, reason: 'com a flag desligada o código vai só por SMS');
    // PGX-439: o voltar do Android em Código volta para Entrar em vez de fechar o app.
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/entrar?redirectTo=%2Fbolao%2Fabc');
  });

  testWidgets('D-19: com a flag ligada o código vai primeiro pelo WhatsApp', (t) async {
    final (c, repo, _) = await _abrir(t, whatsapp: true);
    expect(find.text('Sem senha para lembrar. Vamos mandar um código pelo WhatsApp.'), findsOneWidget);
    await t.enterText(find.byKey(const Key('campo-celular')), '(69) 99999-0002');
    await t.pump();
    await t.tap(find.text('Receber código'));
    await t.pumpAndSettle();
    expect(repo.enviados.single, ('+5569999990002', 'tok', OtpChannel.whatsapp));
    expect(c.read(fluxoLoginProvider)!.canal, OtpChannel.whatsapp);
  });

  testWidgets('A03: limite de envio mostra contagem regressiva e bloqueia o botão', (t) async {
    final (_, _, cap) = await _abrir(t, repo: RepoAuthFalso(erroNoEnvio: ErroLimiteEnvio(42)));
    await t.enterText(find.byKey(const Key('campo-celular')), '69999990002');
    await t.pump();
    await t.tap(find.text('Receber código'));
    await t.pump();
    expect(find.text('Tente de novo em 0:42'), findsOneWidget);
    expect(_botao(t).onPressed, isNull);
    expect(cap.reinicios, 1);
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Tente de novo em 0:40'), findsOneWidget);
    await t.pump(const Duration(seconds: 41));
    expect(find.textContaining('Tente de novo em'), findsNothing);
  });

  testWidgets('A03: captcha recusado mostra a mensagem e pede o captcha de novo', (t) async {
    final cap = CaptchaFalso(resolveCom: 'tok');
    await _abrir(t, captcha: cap, repo: RepoAuthFalso(erroNoEnvio: ErroApp('captcha_recusado', mensagemDoCodigo('captcha_recusado'))));
    await t.enterText(find.byKey(const Key('campo-celular')), '69999990002');
    await t.pump();
    await t.tap(find.text('Receber código'));
    await t.pump();
    expect(find.text('Confirme que você não é um robô e tente de novo.'), findsOneWidget);
    expect(cap.reinicios, 1);
    expect(_botao(t).onPressed, isNull, reason: 'token de uso único: precisa resolver de novo');
  });

  testWidgets('A03: sem rede mostra a mensagem própria', (t) async {
    await _abrir(t, repo: RepoAuthFalso(erroNoEnvio: ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'))));
    await t.enterText(find.byKey(const Key('campo-celular')), '69999990002');
    await t.pump();
    await t.tap(find.text('Receber código'));
    await t.pump();
    expect(find.text('Sem internet. Conecte-se para receber o código.'), findsOneWidget);
  });

  testWidgets('A03: falha do SMS mostra a mensagem do catálogo', (t) async {
    await _abrir(t, repo: RepoAuthFalso(erroNoEnvio: ErroApp('falha_envio_sms', mensagemDoCodigo('falha_envio_sms'))));
    await t.enterText(find.byKey(const Key('campo-celular')), '69999990002');
    await t.pump();
    await t.tap(find.text('Receber código'));
    await t.pump();
    expect(find.text('Não conseguimos enviar o SMS. Tente de novo em instantes.'), findsOneWidget);
  });

  testWidgets('A03: "Termos de uso" abre o texto vigente', (t) async {
    await _abrir(t);
    await t.tap(find.text('Termos de uso'));
    await t.pumpAndSettle();
    expect(find.text('Texto dos termos.'), findsOneWidget);
  });

  testWidgets('tela estreita (320 px) sem estouro', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await _abrir(t);
    expect(t.takeException(), isNull);
  });
}
