// F06–F08 (revisão): uma chave de idempotência por ação, reenviada quando a pessoa repete a ação
// depois de uma falha de rede; nunca uma chave nova a cada toque (mesmo padrão do 929a8cc).
import 'package:cota_certa/funcionalidades/pagamentos/estado/pagamentos_providers.dart';
import 'package:cota_certa/funcionalidades/pagamentos/telas/dialogo_transferir_cota.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'apoio_pagamentos.dart';
import 'tela_pessoas_test.dart' show pessoasOrganizador;

void _mesmaChave(RepoFalso repo, String acao) {
  final chaves = repo.chavesPorAcao[acao]!;
  expect(chaves, hasLength(2));
  expect(chaves[1], chaves[0], reason: 'o servidor deduplica pela chave');
}

void main() {
  testWidgets('pessoas: repetir a conciliação depois de falha de rede reenvia a mesma chave', (t) async {
    final repo = RepoFalso(pessoas: pessoasOrganizador(informados: ['r1']))..falhasPorAcao['conciliar'] = 1;
    await abrirPagamentos(t, rota: '/bolao/b1/pessoas', repo: repo);
    await t.pumpAndSettle();

    await t.tap(find.text('Confirmar').first);
    await t.pumpAndSettle();
    expect(find.text('Sem conexão.'), findsOneWidget);
    await t.tap(find.text('Confirmar').first);
    await t.pumpAndSettle();

    _mesmaChave(repo, 'conciliar');
  });

  testWidgets('transferir cota: repetir depois de falha de rede reenvia a mesma chave', (t) async {
    final repo = RepoFalso()..falhasPorAcao['transferir'] = 1;
    await t.pumpWidget(
      ProviderScope(
        overrides: [pagamentosRepositorioProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog<bool>(
                  context: context,
                  builder: (_) => const DialogoTransferirCota(
                    cotas: [CotaOpcao(id: 'c_5', numero: 5)],
                    participantes: [ParticipanteOpcao(id: 'part_0', nomeCurto: 'Ana')],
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

    await t.tap(find.text('Confirmar transferência'));
    await t.pumpAndSettle();
    expect(find.text('Sem conexão.'), findsOneWidget);
    await t.tap(find.text('Confirmar transferência'));
    await t.pumpAndSettle();

    _mesmaChave(repo, 'transferir');
    expect(find.byType(DialogoTransferirCota), findsNothing);
  });

  testWidgets('trocar chave Pix: repetir depois de falha de rede reenvia a mesma chave', (t) async {
    final repo = RepoFalso()..falhasPorAcao['alterarRecebedor'] = 1;
    await abrirPagamentos(t, rota: '/bolao/b1/chave-pix', repo: repo);
    await t.pumpAndSettle();

    await t.enterText(find.byKey(const Key('campo_chave')), 'carlos@email.com');
    await t.enterText(find.byKey(const Key('campo_confirmar_chave')), 'carlos@email.com');
    await t.enterText(find.byKey(const Key('campo_nome_recebedor')), 'Carlos A. Silva');
    await t.enterText(find.byKey(const Key('campo_motivo')), 'Troquei de banco');
    await t.tap(find.text('Confirmar troca de chave'));
    await t.pumpAndSettle();
    expect(find.text('Sem conexão.'), findsOneWidget);
    await t.tap(find.text('Confirmar troca de chave'));
    await t.pumpAndSettle();

    _mesmaChave(repo, 'alterarRecebedor');
  });

  testWidgets('desistir da reserva: repetir depois de falha de rede reenvia a mesma chave', (t) async {
    final repo = RepoFalso()..falhasPorAcao['desistir'] = 1;
    await abrirPagamentos(t, rota: '/bolao/b1/pix/r1', repo: repo);
    await t.pumpAndSettle();

    for (var i = 0; i < 2; i++) {
      await t.tap(find.byType(PopupMenuButton<String>));
      await t.pumpAndSettle();
      await t.tap(find.text('Desistir da reserva').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Confirmar desistência'));
      await t.pumpAndSettle();
    }

    _mesmaChave(repo, 'desistir');
  });
}
