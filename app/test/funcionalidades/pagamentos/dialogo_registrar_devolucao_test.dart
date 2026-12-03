import 'package:cota_certa/funcionalidades/pagamentos/estado/pagamentos_providers.dart';
import 'package:cota_certa/funcionalidades/pagamentos/telas/dialogo_registrar_devolucao.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'apoio_pagamentos.dart';

Future<void> abrirDialogo(WidgetTester t, RepoFalso repo) async {
  await t.pumpWidget(
    ProviderScope(
      overrides: [pagamentosRepositorioProvider.overrideWithValue(repo)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<bool>(
                context: context,
                builder: (_) => const DialogoRegistrarDevolucao(
                  ajusteId: 'a1',
                  nomeCurto: 'Ana',
                  valorSugeridoCt: 5000,
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('abrir'));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('repetir a devolução depois de falha de rede reenvia a mesma chave', (t) async {
    final repo = RepoFalso()..falhasDevolucao = 1;
    await abrirDialogo(t, repo);

    await t.tap(find.widgetWithText(FilledButton, 'Registrar devolução'));
    await t.pumpAndSettle();
    expect(find.text('Sem conexão.'), findsOneWidget);

    await t.tap(find.widgetWithText(FilledButton, 'Registrar devolução'));
    await t.pumpAndSettle();

    expect(repo.chavesDevolucao, hasLength(2));
    expect(repo.chavesDevolucao[1], repo.chavesDevolucao[0], reason: 'o servidor deduplica pela chave');
    expect(find.byType(DialogoRegistrarDevolucao), findsNothing);
  });

  testWidgets('mudar o valor depois da falha gera chave nova (outra ação)', (t) async {
    final repo = RepoFalso()..falhasDevolucao = 1;
    await abrirDialogo(t, repo);

    await t.tap(find.widgetWithText(FilledButton, 'Registrar devolução'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '30,00');
    await t.tap(find.widgetWithText(FilledButton, 'Registrar devolução'));
    await t.pumpAndSettle();

    expect(repo.chamadas, ['devolver:a1:5000', 'devolver:a1:3000']);
    expect(repo.chavesDevolucao[1], isNot(repo.chavesDevolucao[0]));
  });
}
