import 'package:cota_certa/inicializacao.dart' as ini;
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/tela_sem_configuracao.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cota_certa/rotas.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'apoio/app_teste.dart';

void main() {
  testWidgets('app abre na A01 com marca, slogan e concurso', (tester) async {
    final c = await montarApp(tester, overrides: overridesDeConta());
    expect(rotaAtual(c), '/');
    expect(find.text('Cota Certa', findRichText: true), findsOneWidget);
    expect(find.text('Bolão entre amigos, tudo certinho.'), findsOneWidget);
    expect(find.text('MEGA DA VIRADA 2026'), findsOneWidget);
  });
  testWidgets('rota desconhecida mostra página não encontrada', (tester) async {
    final c = await montarApp(tester, overrides: overridesDeConta());
    c.read(rotasProvider).go('/nao-existe');
    await tester.pumpAndSettle();
    expect(find.text('Página não encontrada'), findsOneWidget);
    await tester.tap(find.text('Voltar ao início'));
    await tester.pump();
    await tester.pump();
    expect(rotaAtual(c), '/');
    expect(find.text('Bolão entre amigos, tudo certinho.'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });
  testWidgets('build sem configuração explica o que falta', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: TelaSemConfiguracao()));
    expect(find.text('Configuração ausente'), findsOneWidget);
    expect(find.textContaining('SUPABASE_URL'), findsOneWidget);
  });

  test('PGX-465: a raiz do app usa a política de retry', () async {
    final raiz = await ini.montarApp(url: 'https://x.supabase.co', chave: 'k', inicializar: (_, _) async {});
    expect((raiz as ProviderScope).retry, politicaDeRetry);
  });
}
