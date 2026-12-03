import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'apoio_pagamentos.dart';

void main() {
  testWidgets('D06 sem contagem de 24h e com aviso do recebedor D-13.28', (t) async {
    final repo = RepoFalso();
    await abrirPagamentos(
      t,
      rota: '/bolao/b1/alerta-chave?versaoId=v2&antes=(11)%20*****-4321&agora=c***@email.com&recebedor=Carlos%20A.%20Silva&bolao=Bol%C3%A3o%20da%20Firma&org=Carlos',
      repo: repo,
    );
    await t.pumpAndSettle();

    expect(find.text('A chave Pix mudou'), findsOneWidget);
    expect(find.textContaining('Pagamentos voltam'), findsNothing);
    expect(find.text('Confira no seu banco se o nome do recebedor é este antes de confirmar'), findsOneWidget);
    expect(find.text('Confirmar com o organizador no WhatsApp'), findsOneWidget);
    expect(find.text('Está tudo certo'), findsOneWidget);
    expect(find.text('Algo estranho? Denunciar'), findsOneWidget);

    await t.tap(find.text('Está tudo certo'));
    await t.pumpAndSettle();
    expect(repo.chamadas, contains('confirmarAviso:b1:v2'));
  });

  testWidgets('trocar chave depois do fechamento mostra bloqueio', (t) async {
    final repo = RepoFalso(
      erroAlterar: const ErroApp('chave_pix_bloqueada_apos_fechamento', 'A chave não pode mais ser trocada.'),
    );
    await abrirPagamentos(t, rota: '/bolao/b1/chave-pix', repo: repo);
    await t.pumpAndSettle();

    expect(
      find.text('Todos os participantes serão avisados agora com o alerta de troca de chave.'),
      findsOneWidget,
    );

    await t.enterText(find.byKey(const Key('campo_chave')), 'carlos@email.com');
    await t.enterText(find.byKey(const Key('campo_confirmar_chave')), 'carlos@email.com');
    await t.enterText(find.byKey(const Key('campo_nome_recebedor')), 'Carlos A. Silva');
    await t.enterText(find.byKey(const Key('campo_motivo')), 'Troquei de banco');
    await t.tap(find.text('Confirmar troca de chave'));
    await t.pumpAndSettle();

    expect(find.textContaining('A chave não pode mais ser trocada'), findsOneWidget);
  });

  testWidgets('D05 alterna a lista de pagos sem nova chamada de rede', (t) async {
    final repo = RepoFalso();
    await abrirPagamentos(t, rota: '/bolao/b1/cobrar', repo: repo);
    await t.pumpAndSettle();

    expect(find.text('Por padrão ninguém é exposto'), findsOneWidget);
    // Ambas versões carregadas na abertura
    expect(repo.chamadas.where((c) => c.startsWith('lembrete:')).length, 2);

    // Simula queda de rede depois de carregar
    repo.erroLembrete = const ErroApp('sem_conexao', 'Sem conexão.');
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();

    // Alterna para versão com pagos sem chamar rede novamente
    expect(find.textContaining('Já pagaram: Ana (2), Bruno (1).'), findsOneWidget);
    expect(repo.chamadas.where((c) => c.startsWith('lembrete:')).length, 2);
  });
}
