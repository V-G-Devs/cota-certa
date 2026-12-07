// F16.11: D04 no modo automático — faixa, recebido pelo AbacatePay menos taxas e alerta de webhook.
import 'package:cota_certa/funcionalidades/pagamentos/dados/modelos.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio_pagamentos.dart';
import 'tela_pessoas_test.dart' show pessoasOrganizador;

Future<RepoFalso> _abrir(WidgetTester t, ResumoAbacatePay resumo) async {
  final repo = RepoFalso(pessoas: pessoasOrganizador(), resumoAbacatePay: resumo);
  await abrirPagamentos(t, rota: '/bolao/b1/pessoas', repo: repo);
  await t.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('D04 soma confirmados menos taxas', (t) async {
    // 31 cotas de R$ 25 = R$ 775,00; taxas 31 x 80 = R$ 24,80.
    await _abrir(t, const ResumoAbacatePay(modoPix: 'automatico', recebidoCt: 77500, taxasCt: 2480));
    expect(find.text('Pagamentos confirmados automaticamente pelo seu AbacatePay'), findsOneWidget);
    expect(find.text('Recebido pelo AbacatePay: R\$ 775,00 − taxas R\$ 24,80'), findsOneWidget);
    expect(find.textContaining('Webhook sem resposta'), findsNothing);
  });

  testWidgets('D04 alerta webhook sem resposta', (t) async {
    await _abrir(
      t,
      const ResumoAbacatePay(modoPix: 'automatico', recebidoCt: 2500, taxasCt: 80, webhookSemRespostaMin: 22),
    );
    expect(find.text('Webhook sem resposta há 22 min'), findsOneWidget);
  });

  testWidgets('D04 no modo simples não mostra nada do AbacatePay', (t) async {
    await _abrir(t, const ResumoAbacatePay(modoPix: 'simples', recebidoCt: 0, taxasCt: 0));
    expect(find.textContaining('AbacatePay'), findsNothing);
  });
}
