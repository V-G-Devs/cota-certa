import 'package:cota_certa/funcionalidades/registro/estado/registro_providers.dart';
import 'package:cota_certa/funcionalidades/registro/telas/tela_nao_registrados.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'apoio.dart';

Widget appDeclaracao(RegistroFalso repo) {
  final rotas = GoRouter(
    initialLocation: '/bolao/bolao/registro/nao-registrados',
    routes: [
      GoRoute(
        path: '/bolao/bolao/registro/nao-registrados',
        builder: (_, _) => const TelaNaoRegistrados(bolaoId: 'bolao'),
      ),
      GoRoute(
        path: '/bolao/bolao/registro/volante',
        builder: (_, _) => const Scaffold(body: Text('E04 Volante')),
      ),
      GoRoute(
        path: '/bolao/bolao/devolucoes',
        builder: (_, _) => const Scaffold(body: Text('X15 Devoluções')),
      ),
    ],
  );
  addTearDown(rotas.dispose);
  return ProviderScope(
    overrides: [
      registroRepositorioProvider.overrideWithValue(repo),
      armazenamentoRegistroProvider.overrideWithValue(MemoriaRegistro()),
      registroConexaoProvider.overrideWithValue(const Stream.empty()),
    ],
    child: MaterialApp.router(routerConfig: rotas),
  );
}

void main() {
  testWidgets('prevê 36 devoluções e exige motivo para declarar jogo 150', (
    tester,
  ) async {
    final repo = RegistroFalso(folhaDeTeste(registrados: 149));
    await tester.pumpWidget(appDeclaracao(repo));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jogo 150'));
    await tester.pumpAndSettle();

    expect(find.text('R\$ 6,00', skipOffstage: false), findsOneWidget);
    expect(
      find.text('Cota 01 — R\$ 0,17', skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.text('Cota 36 — R\$ 0,16', skipOffstage: false),
      findsOneWidget,
    );
    final confirmar = find.widgetWithText(FilledButton, 'Confirmar declaração');
    expect(tester.widget<FilledButton>(confirmar).onPressed, isNull);

    final motivo = find.widgetWithText(TextField, 'Motivo');
    await tester.ensureVisible(motivo);
    await tester.enterText(motivo, 'Lotérica fechou');
    await tester.pumpAndSettle();
    await tester.ensureVisible(confirmar);
    await tester.tap(confirmar);
    await tester.pumpAndSettle();
    final conclusao = repo.conclusoes.single;
    expect(
      (conclusao.$1, conclusao.$2, conclusao.$4),
      ('bolao', 89400, 'Lotérica fechou'),
    );
    expect(conclusao.$3, ['jogo150']);
    expect(find.text('X15 Devoluções'), findsOneWidget);
  });

  testWidgets('rota direta do co-organizador volta para E04', (tester) async {
    final repo = RegistroFalso(
      folhaDeTeste(podeEditar: false, registrados: 149),
    );
    await tester.pumpWidget(appDeclaracao(repo));
    await tester.pumpAndSettle();
    expect(find.text('E04 Volante'), findsOneWidget);
    expect(find.text('Confirmar declaração'), findsNothing);
    expect(repo.conclusoes, isEmpty);
  });
}
