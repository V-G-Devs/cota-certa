// A04 Código: confirmação, destino depois do login, reenvio, WhatsApp e erros.
import 'package:cota_certa/funcionalidades/auth/dados/erros_auth.dart';
import 'package:cota_certa/funcionalidades/auth/estado/sessao.dart';
import 'package:cota_certa/funcionalidades/conta/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/conta/estado/minha_conta.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/rotas.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../apoio/app_teste.dart';
import '../../apoio/auth_falsos.dart';

Future<(ProviderContainer, RepoAuthFalso)> _abrir(
  WidgetTester t, {
  RepoAuthFalso? repo,
  MinhaConta? conta,
  bool whatsapp = false,
  FluxoLogin? fluxo = const FluxoLogin(telefoneE164: '+5569999990002', redirectTo: '/bolao/abc'),
  CaptchaFalso? captcha,
}) async {
  final r = repo ?? RepoAuthFalso();
  final c = await montarApp(
    t,
    overrides: [
      ...overridesDeConta(conta: conta ?? contaDeTeste()),
      autenticacaoRepositorioProvider.overrideWithValue(r),
      contaRepositorioProvider.overrideWithValue(contaRepositorioFalso(whatsapp: whatsapp)),
    ],
    captcha: captcha ?? CaptchaFalso(resolveCom: 'tok2'),
  );
  if (fluxo != null) c.read(fluxoLoginProvider.notifier).iniciar(fluxo);
  c.read(rotasProvider).go('/entrar/codigo');
  await t.pumpAndSettle();
  return (c, r);
}

void main() {
  testWidgets('PGX-414: o leitor de tela acha o campo do código, sem as caixas soltas', (t) async {
    final semantica = t.ensureSemantics();
    await _abrir(t);
    expect(
      find.semantics.byPredicate((n) => n.label == 'Código de 6 dígitos' && n.flagsCollection.isTextField),
      findsOne,
    );
    await t.enterText(find.byKey(const Key('campo-codigo')), '12');
    await t.pump();
    expect(find.semantics.byLabel('1'), findsNothing, reason: 'as caixas desenhadas não viram textos soltos');
    semantica.dispose();
  });

  testWidgets('A04 mostra o número, "Trocar número" e o aviso de segurança', (t) async {
    await _abrir(t);
    expect(find.text('Digite o código'), findsOneWidget);
    expect(find.textContaining('(69) 99999-0002', findRichText: true), findsOneWidget);
    expect(find.text('Trocar número'), findsOneWidget);
    expect(find.text('Ninguém do Cota Certa pede este código, nem o organizador.'), findsOneWidget);
  });

  testWidgets('A04: 6º dígito confirma; aceite pendente leva a X03 preservando o destino', (t) async {
    final (c, repo) = await _abrir(t, conta: contaDeTeste(aceitesPendentes: true, jaAceitou: false));
    await t.enterText(find.byKey(const Key('campo-codigo')), '123456');
    await t.pumpAndSettle();
    expect(repo.confirmados.single, ('+5569999990002', '123456'));
    expect(rotaAtual(c), '/conta/termos?redirectTo=%2Fbolao%2Fabc');
    expect(c.read(fluxoLoginProvider), isNull);
  });

  testWidgets('A04: aceite pendente não barra quem veio pedir a exclusão (L-63)', (t) async {
    final (c, _) = await _abrir(
      t,
      conta: contaDeTeste(aceitesPendentes: true, jaAceitou: false),
      fluxo: const FluxoLogin(telefoneE164: '+5569999990002', redirectTo: '/privacidade/excluir-conta'),
    );
    await t.enterText(find.byKey(const Key('campo-codigo')), '123456');
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/privacidade/excluir-conta', reason: 'sem declarar 18+ nem aceitar termos');
  });

  testWidgets('A04: aceite em dia vai direto ao destino seguro', (t) async {
    final (c, _) = await _abrir(t);
    await t.enterText(find.byKey(const Key('campo-codigo')), '123456');
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/bolao/abc');
  });

  testWidgets('A04: destino externo vira /inicio', (t) async {
    final (c, _) = await _abrir(t, fluxo: const FluxoLogin(telefoneE164: '+5569999990002', redirectTo: '//golpe.com'));
    await t.enterText(find.byKey(const Key('campo-codigo')), '123456');
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/inicio');
  });

  testWidgets('A04: código errado limpa as caixas e mostra a mensagem', (t) async {
    final repo = RepoAuthFalso(
      erroNaConfirmacao: traduzirErroAuth(const AuthException('x', code: 'otp_expired')),
      atrasoNaConfirmacao: const Duration(milliseconds: 300),
    );
    final (c, _) = await _abrir(t, repo: repo);
    await t.enterText(find.byKey(const Key('campo-codigo')), '654321');
    await t.pumpAndSettle();
    expect(find.text('Código errado ou vencido. Confira ou peça outro.'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const Key('campo-codigo'))).controller!.text, isEmpty);
    expect(rotaAtual(c), '/entrar/codigo');
    // PGX-418: o foco volta ao campo para a pessoa digitar de novo sem tocar na tela.
    expect(t.widget<TextField>(find.byKey(const Key('campo-codigo'))).focusNode!.hasFocus, isTrue);
  });

  testWidgets('A04: sem rede mantém os dígitos e oferece "Tentar novamente"', (t) async {
    final repo = RepoAuthFalso(erroNaConfirmacao: ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao')));
    await _abrir(t, repo: repo);
    await t.enterText(find.byKey(const Key('campo-codigo')), '123456');
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byKey(const Key('campo-codigo'))).controller!.text, '123456');
    repo.erroNaConfirmacao = null;
    await t.tap(find.text('Tentar novamente'));
    await t.pumpAndSettle();
    expect(repo.confirmados, hasLength(2));
  });

  testWidgets('A04: reenviar só depois de 60 s, com captcha novo', (t) async {
    final cap = CaptchaFalso(resolveCom: 'tok2');
    final (_, repo) = await _abrir(t, captcha: cap);
    TextButton reenviar() => t.widget<TextButton>(find.widgetWithText(TextButton, 'Reenviar código'));
    expect(reenviar().onPressed, isNull);
    expect(find.text('Reenviar em 1:00'), findsOneWidget);
    await t.pump(const Duration(seconds: 60));
    expect(reenviar().onPressed, isNotNull);
    await t.tap(find.text('Reenviar código'));
    await t.pumpAndSettle();
    expect(repo.enviados.single, ('+5569999990002', 'tok2', OtpChannel.sms));
    expect(reenviar().onPressed, isNull, reason: 'conta de novo após reenviar');
    // PGX-444: o captcha do modal já foi descartado; cada modal monta um novo.
    expect(cap.reinicios, 0);
  });

  testWidgets('A04 sem fluxo de login volta para /entrar', (t) async {
    final (c, _) = await _abrir(t, fluxo: null);
    expect(rotaAtual(c), '/entrar');
  });

  testWidgets('A04: "Receber pelo WhatsApp" some com a flag desligada', (t) async {
    await _abrir(t);
    expect(find.text('Receber pelo WhatsApp'), findsNothing);
  });

  testWidgets('A04: "Receber pelo WhatsApp" com a flag ligada reenvia pelo canal whatsapp', (t) async {
    final (_, repo) = await _abrir(t, whatsapp: true);
    expect(find.text('Receber pelo WhatsApp'), findsOneWidget);
    await t.tap(find.text('Receber pelo WhatsApp'));
    await t.pumpAndSettle();
    expect(repo.enviados.single.$3, OtpChannel.whatsapp);
  });

  testWidgets('D-19: código enviado pelo WhatsApp oferece "Receber por SMS" como reserva', (t) async {
    final (_, repo) = await _abrir(
      t,
      whatsapp: true,
      fluxo: const FluxoLogin(telefoneE164: '+5569999990002', canal: OtpChannel.whatsapp),
    );
    expect(find.textContaining('pelo WhatsApp', findRichText: true), findsWidgets);
    expect(find.text('Receber pelo WhatsApp'), findsNothing);
    await t.tap(find.text('Receber por SMS'));
    await t.pumpAndSettle();
    expect(repo.enviados.single.$3, OtpChannel.sms);
    expect(find.text('Código enviado por SMS.'), findsOneWidget);
  });

  testWidgets('D-19: "Reenviar código" usa o mesmo canal do primeiro envio', (t) async {
    final (_, repo) = await _abrir(
      t,
      whatsapp: true,
      fluxo: const FluxoLogin(telefoneE164: '+5569999990002', canal: OtpChannel.whatsapp),
    );
    await t.pump(const Duration(seconds: 60));
    await t.tap(find.text('Reenviar código'));
    await t.pumpAndSettle();
    expect(repo.enviados.single.$3, OtpChannel.whatsapp);
  });

  testWidgets('A04: "Trocar número" volta para A03 e limpa o fluxo', (t) async {
    final (c, _) = await _abrir(t);
    await t.tap(find.text('Trocar número'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), startsWith('/entrar'));
    expect(rotaAtual(c), isNot(startsWith('/entrar/codigo')));
  });

  testWidgets('tela estreita (320 px) sem estouro', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await _abrir(t, whatsapp: true);
    expect(t.takeException(), isNull);
  });

  testWidgets('PGX-423: em 1440 px as caixas do código não esticam', (t) async {
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await _abrir(t);
    expect(t.getRect(find.byKey(const Key('campo-codigo'))).width, lessThanOrEqualTo(640));
  });

  testWidgets('PGX-441: reautenticação confirmada fica registrada; login comum não', (t) async {
    final (c, _) = await _abrir(
      t,
      fluxo: const FluxoLogin(telefoneE164: '+5569999990002', redirectTo: '/privacidade/excluir-conta', reautenticar: true),
    );
    await t.enterText(find.byKey(const Key('campo-codigo')), '123456');
    await t.pumpAndSettle();
    expect(c.read(reautenticacoesProvider), 1);
  });

  testWidgets('PGX-441: login comum não conta como reautenticação', (t) async {
    final (c, _) = await _abrir(t);
    await t.enterText(find.byKey(const Key('campo-codigo')), '123456');
    await t.pumpAndSettle();
    expect(c.read(reautenticacoesProvider), 0);
  });
}
