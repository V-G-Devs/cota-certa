import 'package:cota_certa/app.dart';
import 'package:cota_certa/nucleo/tela_sem_configuracao.dart';
import 'package:cota_certa/rotas.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'apoio/app_teste.dart';

void main() {
  testWidgets('A01 mostra marca, slogan e concurso', (tester) async {
    await tester.pumpWidget(ProviderScope(overrides: overridesDeConta(), child: const AppCotaCerta()));
    await tester.pumpAndSettle();
    expect(find.text('Cota Certa'), findsOneWidget);
    expect(find.text('Bolão entre amigos, tudo certinho.'), findsOneWidget);
    expect(find.text('Mega da Virada 2026'), findsOneWidget);
  });
  testWidgets('rota desconhecida mostra página não encontrada', (tester) async {
    final container = ProviderContainer(overrides: overridesDeConta());
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AppCotaCerta()),
    );
    container.read(rotasProvider).go('/nao-existe');
    await tester.pumpAndSettle();
    expect(find.text('Página não encontrada'), findsOneWidget);
    await tester.tap(find.text('Voltar ao início'));
    await tester.pumpAndSettle();
    expect(find.text('Cota Certa'), findsOneWidget);
  });
  testWidgets('build sem configuração explica o que falta', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: TelaSemConfiguracao()));
    expect(find.text('Configuração ausente'), findsOneWidget);
    expect(find.textContaining('SUPABASE_URL'), findsOneWidget);
  });
}
