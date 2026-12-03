// A01 Splash: marca, slogan, edição e para onde vai depois da animação.
import 'package:cota_certa/funcionalidades/auth/estado/onboarding.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../apoio/app_teste.dart';

void main() {
  test('destino inicial', () {
    expect(destinoInicial(logado: true, onboardingVisto: false), '/inicio');
    expect(destinoInicial(logado: true, onboardingVisto: true), '/inicio');
    expect(destinoInicial(logado: false, onboardingVisto: true), '/entrar');
    expect(destinoInicial(logado: false, onboardingVisto: false), '/onboarding');
  });

  testWidgets('A01 mostra marca, slogan e edição com os textos do canvas', (t) async {
    await montarApp(t, overrides: overridesDeConta());
    expect(find.text('Cota Certa', findRichText: true), findsOneWidget);
    expect(find.text('Bolão entre amigos, tudo certinho.'), findsOneWidget);
    expect(find.text('MEGA DA VIRADA 2026'), findsOneWidget);
    expect(find.bySemanticsLabel('Cota Certa'), findsWidgets);
  });

  testWidgets('sem login e onboarding visto: vai para /entrar ao fim da animação', (t) async {
    final c = await montarApp(t, overrides: overridesDeConta());
    expect(rotaAtual(c), '/');
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(rotaAtual(c), '/entrar');
  });

  testWidgets('primeira vez: vai para /onboarding', (t) async {
    final c = await montarApp(t, overrides: overridesDeConta(), preferencias: const {});
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(rotaAtual(c), '/onboarding');
  });

  testWidgets('logado: vai para /inicio', (t) async {
    final c = await montarApp(
      t,
      overrides: overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
    );
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(rotaAtual(c), '/inicio');
  });

  testWidgets('toque pula a animação e avança', (t) async {
    final c = await montarApp(t, overrides: overridesDeConta());
    await t.pump(const Duration(milliseconds: 200));
    expect(rotaAtual(c), '/');
    await t.tap(find.byKey(const Key('splash-avancar')));
    await t.pump();
    await t.pump();
    expect(rotaAtual(c), '/entrar');
  });

  testWidgets('sem animações (acessibilidade) avança sem esperar', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final c = await montarApp(t, overrides: overridesDeConta());
    await t.pump();
    await t.pump();
    expect(rotaAtual(c), '/entrar');
  });

  testWidgets('tela estreita (320 px) sem estouro', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await montarApp(t, overrides: overridesDeConta());
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
    await t.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('falha ao ler as preferências não prende na A01', (t) async {
    final c = await montarApp(
      t,
      overrides: [
        ...overridesDeConta(),
        onboardingVistoProvider.overrideWith(OnboardingComFalha.new),
      ],
    );
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(rotaAtual(c), '/onboarding');
    expect(await SharedPreferences.getInstance(), isNotNull);
  });
}

class OnboardingComFalha extends OnboardingVisto {
  @override
  Future<bool> build() async => throw Exception('armazenamento indisponível');
}
