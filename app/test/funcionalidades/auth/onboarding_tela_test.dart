// A02 Onboarding: três slides, Pular / Continuar / Começar e a marca de "visto".
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../apoio/app_teste.dart';

void main() {
  testWidgets('A02 "Pular" grava onboarding_visto e abre /entrar', (t) async {
    final c = await montarApp(t, overrides: overridesDeConta(), preferencias: const {}, local: '/onboarding');
    await t.pumpAndSettle();
    expect(find.text('Organize o bolão da galera'), findsOneWidget);
    expect(find.text('1 de 3'), findsOneWidget);
    await t.tap(find.text('Pular'));
    await t.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getBool('onboarding_visto'), isTrue);
    expect(rotaAtual(c), '/entrar');
  });

  testWidgets('"Continuar" passa os slides e o último mostra "Começar"', (t) async {
    final c = await montarApp(t, overrides: overridesDeConta(), preferencias: const {}, local: '/onboarding');
    await t.pumpAndSettle();
    expect(find.text('Começar'), findsNothing);
    await t.tap(find.text('Continuar'));
    await t.pumpAndSettle();
    expect(find.text('O dinheiro vai direto para quem organiza'), findsOneWidget);
    expect(find.text('O pagamento vai direto para o organizador. O Cota Certa não recebe nem guarda dinheiro.'),
        findsOneWidget);
    await t.tap(find.text('Continuar'));
    await t.pumpAndSettle();
    expect(find.text('Tudo selado e conferido'), findsOneWidget);
    expect(find.text('3 de 3'), findsOneWidget);
    expect(find.text('Continuar'), findsNothing);
    await t.tap(find.text('Começar'));
    await t.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getBool('onboarding_visto'), isTrue);
    expect(rotaAtual(c), '/entrar');
  });

  testWidgets('pontos levam direto ao passo', (t) async {
    await montarApp(t, overrides: overridesDeConta(), preferencias: const {}, local: '/onboarding');
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Passo 3'));
    await t.pumpAndSettle();
    expect(find.text('Tudo selado e conferido'), findsOneWidget);
  });

  testWidgets('ilustração das fotos não fixa data nem hora (D-15, D-18)', (t) async {
    await montarApp(t, overrides: overridesDeConta(), preferencias: const {}, local: '/onboarding');
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Passo 3'));
    await t.pumpAndSettle();
    expect(find.text('Foto · antes do sorteio'), findsOneWidget);
    expect(find.textContaining('31/12'), findsNothing);
  });

  testWidgets('tela estreita (320 px) sem estouro', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await montarApp(t, overrides: overridesDeConta(), preferencias: const {}, local: '/onboarding');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Pular'), findsOneWidget);
  });
}
