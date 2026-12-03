import 'package:cota_certa/funcionalidades/pagamentos/telas/tela_pessoas.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'apoio_pagamentos.dart';

Map<String, dynamic> pessoasOrganizador({List<String> informados = const ['r1', 'r2']}) => {
      'visao': 'organizador',
      'resumo': {
        'cotas_pagas': 2,
        'total_cotas': 10,
        'valor_pago_ct': 5000,
        'informados': informados.length,
      },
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
    await abrirPagamentos(t, rota: '/bolao/b1/pessoas', repo: RepoFalso(pessoas: pessoasMembro()));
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
}
