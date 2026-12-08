import 'dart:math';

import 'package:cota_certa/funcionalidades/pagamentos/telas/tela_pessoas.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'apoio_pagamentos.dart';

Map<String, dynamic> pessoasOrganizador({List<String> informados = const ['r1', 'r2']}) => {
  'visao': 'organizador',
  'resumo': {'cotas_pagas': 2, 'total_cotas': 10, 'valor_pago_ct': 5000, 'informados': informados.length},
  'pessoas': [
    for (var i = 0; i < informados.length; i++)
      {
        'participante_id': 'part_$i',
        'reserva_id': informados[i],
        'nome_curto': i == 0 ? 'Ana' : 'Bruno',
        'telefone': '+551198765000$i',
        'cotas': [i + 1],
        'cota_ids': ['c_$i'],
        'eh_organizador': false,
        'valor_ct': 2500,
        'txid': 'FIRMA26C0${i + 1}',
        'estado_exibicao': 'informado',
        'meio': 'pix_chave',
        'expira_em': '2026-12-30T21:00:00Z',
        'possivel_chave_antiga': i == 0,
        'mascara_chave_antiga': i == 0 ? '(11) *****-4321' : null,
        'ajuste_pendente_id': null,
      },
    {
      'participante_id': 'part_pago',
      'reserva_id': 'r_pago',
      'nome_curto': 'Carla',
      'telefone': '+5511987650099',
      'cotas': [5, 6],
      'cota_ids': ['c_5', 'c_6'],
      'eh_organizador': false,
      'valor_ct': 5000,
      'txid': 'FIRMA26C05',
      'estado_exibicao': 'pago',
      'meio': 'pix_chave',
      'expira_em': '2026-12-30T21:00:00Z',
      'possivel_chave_antiga': false,
      'mascara_chave_antiga': null,
      'ajuste_pendente_id': 'aj_1',
    },
  ],
};

Map<String, dynamic> pessoasMembro() => {
  'visao': 'membro',
  'resumo': {'cotas_pagas': 3, 'total_cotas': 10},
  'pagos': [
    {'nome_curto': 'Ana', 'cotas_pagas': 2},
    {'nome_curto': 'Bruno', 'cotas_pagas': 1},
  ],
};

void main() {
  testWidgets('organizador confirma em lote dois informados', (t) async {
    final repo = RepoFalso(pessoas: pessoasOrganizador(informados: ['r1', 'r2']));
    await abrirPagamentos(t, rota: '/bolao/b1/pessoas', repo: repo);
    await t.pumpAndSettle();

    expect(find.byType(TelaPessoas), findsOneWidget);
    await t.tap(find.text('Informados'));
    await t.pumpAndSettle();

    await t.tap(find.byKey(const Key('selecionar_r1')));
    await t.tap(find.byKey(const Key('selecionar_r2')));
    await t.pumpAndSettle();

    await t.tap(find.text('Confirmar selecionados'));
    await t.pumpAndSettle();

    expect(repo.ultimoLote.map((i) => i['decisao']).toList(), ['confirmar', 'confirmar']);
    expect(repo.ultimoLote.map((i) => i['reserva_id']).toList(), ['r1', 'r2']);
  });

  testWidgets('membro vê só nome curto e quantidade', (t) async {
    await abrirPagamentos(
      t,
      rota: '/bolao/b1/pessoas',
      repo: RepoFalso(pessoas: pessoasMembro()),
    );
    await t.pumpAndSettle();

    expect(find.text('Ana · 2 cotas'), findsOneWidget);
    expect(find.text('Bruno · 1 cota'), findsOneWidget);
    expect(find.textContaining('+55'), findsNothing);
    expect(find.text('Confirmar'), findsNothing);
  });

  testWidgets('item com erro mostra a mensagem traduzida do código', (t) async {
    final repo = RepoFalso(
      pessoas: pessoasOrganizador(informados: ['r1']),
      resultadoConciliar: {
        'itens': [
          {'reserva_id': 'r1', 'ok': false, 'erro': 'pagamento_ja_confirmado'},
        ],
      },
    );
    await abrirPagamentos(t, rota: '/bolao/b1/pessoas', repo: repo);
    await t.pumpAndSettle();

    await t.tap(find.text('Confirmar').first);
    await t.pumpAndSettle();

    expect(find.text(mensagemDoCodigo('pagamento_ja_confirmado')), findsOneWidget);
  });

  testWidgets('transferir cota pede confirmação com o texto da D-13.30', (t) async {
    final repo = RepoFalso(pessoas: pessoasOrganizador(informados: ['r1']));
    await abrirPagamentos(t, rota: '/bolao/b1/pessoas', repo: repo);
    await t.pumpAndSettle();

    await t.tap(find.text('Pagos'));
    await t.pumpAndSettle();

    await t.tap(find.text('Transferir cota').first);
    await t.pumpAndSettle();

    expect(
      find.text(
        'O acerto de dinheiro entre vocês é fora do app. O prêmio vai para quem for o titular no momento do sorteio.',
      ),
      findsOneWidget,
    );
  });

  Future<void> abrirDivergente(WidgetTester t, RepoFalso repo) async {
    await abrirPagamentos(t, rota: '/bolao/b1/pessoas', repo: repo);
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Marcar divergente').first);
    await t.tap(find.text('Marcar divergente').first);
    await t.pumpAndSettle();
  }

  testWidgets('divergente em reais fecha o diálogo sem tela vermelha e envia centavos (PGX-460)', (t) async {
    final repo = RepoFalso(pessoas: pessoasOrganizador(informados: ['r1']));
    await abrirDivergente(t, repo);

    expect(find.text('Valor recebido (R\$)'), findsOneWidget);
    await t.enterText(find.byKey(const Key('divergente_valor')), '20,50');
    await t.enterText(find.byKey(const Key('divergente_nota')), 'faltou');
    await t.tap(find.text('Confirmar').last);
    await t.pumpAndSettle();

    expect(t.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(repo.ultimoLote.single, {
      'reserva_id': 'r1',
      'decisao': 'divergente',
      'valor_recebido_ct': 2050,
      'nota': 'faltou',
    });
  });

  for (final invalido in ['', 'abc', '-5', '0']) {
    testWidgets('divergente com valor "$invalido" mostra erro e não envia (PGX-460)', (t) async {
      final repo = RepoFalso(pessoas: pessoasOrganizador(informados: ['r1']));
      await abrirDivergente(t, repo);

      await t.enterText(find.byKey(const Key('divergente_valor')), invalido);
      await t.tap(find.text('Confirmar').last);
      await t.pumpAndSettle();

      expect(find.text('Informe o valor recebido em reais.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(repo.ultimoLote, isEmpty);
    });
  }

  testWidgets('PGX-472: celular com máscara, selo Informado legível e desistente sem "Cotas:" vazio', (t) async {
    final dados = pessoasOrganizador(informados: ['r1']);
    (dados['pessoas'] as List).add({
      ...(dados['pessoas'] as List).last as Map<String, dynamic>,
      'participante_id': 'part_des',
      'reserva_id': 'r_des',
      'nome_curto': 'Duda',
      'cotas': <int>[],
      'cota_ids': <String>[],
      'txid': null,
      'estado_exibicao': 'desistente',
    });
    await abrirPagamentos(t, rota: '/bolao/b1/pessoas', repo: RepoFalso(pessoas: dados));
    await t.pumpAndSettle();

    expect(find.text('(11) 98765-0000'), findsOneWidget);
    expect(find.textContaining('+5511'), findsNothing);

    final selo = t.widget<Text>(find.text('Informado').last);
    final fundo = Color.alphaBlend(CoresCotaCerta.ouro.withValues(alpha: .15), CoresCotaCerta.papel);
    final (a, b) = (selo.style!.color!.computeLuminance(), fundo.computeLuminance());
    final contraste = (max(a, b) + .05) / (min(a, b) + .05);
    expect(contraste, greaterThanOrEqualTo(4.5));

    await t.scrollUntilVisible(find.text('Duda'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Cotas: '), findsNothing);
  });
}
