// Apoio dos testes de tela: sessão, conta e repositórios falsos; monta o app real com overrides.
import 'package:cota_certa/app.dart';
import 'package:cota_certa/funcionalidades/auth/dados/captcha.dart';
import 'package:cota_certa/funcionalidades/auth/estado/sessao.dart';
import 'package:cota_certa/funcionalidades/conta/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/conta/estado/minha_conta.dart';
import 'package:cota_certa/rotas.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_falsos.dart';

Session sessaoDeTeste() => Session(
      accessToken: 'token-de-teste',
      tokenType: 'bearer',
      user: const User(
        id: '00000000-0000-0000-0000-000000000002',
        appMetadata: {},
        userMetadata: {},
        aud: 'authenticated',
        createdAt: '2026-12-01T00:00:00Z',
      ),
    );

/// Sessão fixa (sem Supabase). [sessao] nula = sem login.
class SessaoFixa extends SessaoNotifier {
  SessaoFixa(this.inicial);
  final Session? inicial;
  @override
  Session? build() => inicial;
  void trocar(Session? s) => state = s;
}

MinhaConta contaDeTeste({
  String? nome = 'Bruno Lima',
  String? nomeCurto = 'Bruno L.',
  int revisao = 3,
  bool aceitesPendentes = false,
  bool jaAceitou = true,
  String status = 'ativo',
  PedidoResumo? pedido,
}) =>
    MinhaConta(
      perfilId: '00000000-0000-0000-0000-0000000000b1',
      nome: nome,
      nomeCurto: nomeCurto,
      telefoneE164: '+5569999990002',
      revisao: revisao,
      status: status,
      aceitesPendentes: aceitesPendentes,
      jaAceitou: jaAceitou,
      pedidoPrivacidade: pedido,
    );

/// Overrides de sessão e conta. Sem [conta] e com sessão, a conta fica carregando para sempre.
List<Override> overridesDeConta({Session? sessao, MinhaConta? conta}) => [
      sessaoProvider.overrideWith(() => SessaoFixa(sessao)),
      minhaContaProvider.overrideWith((ref) async {
        if (ref.watch(sessaoProvider) == null) return null;
        return conta;
      }),
    ];

/// Monta o app real (tema, rotas, redirecionamento) e devolve o container.
/// [preferencias] simula o SharedPreferences (padrão: onboarding já visto); [captcha] padrão é um
/// falso que resolve sozinho (o Turnstile real precisa de WebView).
Future<ProviderContainer> montarApp(
  WidgetTester t, {
  List<Override> overrides = const [],
  String? local,
  Map<String, Object> preferencias = const {'onboarding_visto': true},
  Captcha? captcha,
}) async {
  SharedPreferences.setMockInitialValues(preferencias);
  final c = ProviderContainer(
    overrides: [captchaProvider.overrideWithValue(captcha ?? CaptchaFalso(resolveCom: 'tok')), ...overrides],
    retry: (_, _) => null,
  );
  addTearDown(c.dispose);
  await t.pumpWidget(UncontrolledProviderScope(container: c, child: const AppCotaCerta()));
  if (local != null) {
    c.read(rotasProvider).go(local);
  }
  await t.pump();
  await t.pump();
  return c;
}

String rotaAtual(ProviderContainer c) =>
    c.read(rotasProvider).routerDelegate.currentConfiguration.uri.toString();
