import 'package:cota_certa/funcionalidades/rateio/telas/tela_g05_meu_premio.dart';
import 'package:cota_certa/funcionalidades/resultado/telas/tela_g01_contagem.dart';
import 'package:cota_certa/nucleo/componentes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

// PGX-430: aberta por link direto (sem página anterior), a tela profunda oferece voltar à tela-mãe.
Future<GoRouter> _abrirDireto(WidgetTester t, String rota, Widget tela) async {
  final router = GoRouter(
    initialLocation: rota,
    routes: [
      GoRoute(path: '/bolao/:id', builder: (_, _) => const Scaffold(body: Text('tela-mae'))),
      GoRoute(path: rota, builder: (_, _) => tela),
    ],
  );
  await t.pumpWidget(ProviderScope(child: MaterialApp.router(routerConfig: router)));
  await t.pump();
  return router;
}

void main() {
  testWidgets('sem página anterior, VoltarOuIr leva ao destino', (t) async {
    final router = GoRouter(
      initialLocation: '/filha',
      routes: [
        GoRoute(path: '/mae', builder: (_, _) => const Text('mae')),
        GoRoute(
          path: '/filha',
          builder: (_, _) => Scaffold(appBar: AppBar(leading: const VoltarOuIr('/mae'))),
        ),
      ],
    );
    await t.pumpWidget(MaterialApp.router(routerConfig: router));
    await t.tap(find.byTooltip('Voltar'));
    await t.pumpAndSettle();
    expect(find.text('mae'), findsOneWidget);
  });

  for (final (rota, tela) in [
    ('/bolao/b1/contagem', const TelaG01Contagem(bolaoId: 'b1')),
    ('/bolao/b1/meu-premio', const TelaG05MeuPremio(bolaoId: 'b1')),
  ]) {
    testWidgets('$rota aberta direto tem botão de voltar para o bolão', (t) async {
      final router = await _abrirDireto(t, rota, tela);
      expect(find.byTooltip('Voltar'), findsOneWidget);
      await t.tap(find.byTooltip('Voltar'));
      await t.pump();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/bolao/b1');
    });
  }
}
