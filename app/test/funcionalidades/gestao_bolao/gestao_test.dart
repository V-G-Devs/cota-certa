// Telas mínimas do organizador (F05.12): pedidos, cadastro manual, co-organizador, aceite e menu do A06.
import 'dart:async';

import 'package:cota_certa/funcionalidades/convite/dados/modelos_convite.dart';
import 'package:cota_certa/funcionalidades/convite/textos_convite.dart';
import 'package:cota_certa/funcionalidades/gestao_bolao/dados/gestao_repositorio.dart';
import 'package:cota_certa/funcionalidades/painel/estado/painel_providers.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/relogio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../apoio/app_teste.dart';
import '../painel/a06_test.dart' show PainelFalso, painelJson;

class GestaoFalsa implements GestaoRepositorio {
  GestaoFalsa({List<PedidoEntrada>? pedidos, this.erroPedidos}) : lista = pedidos ?? [];
  List<PedidoEntrada> lista;
  Object? erroPedidos;
  /// Quando definido, as escritas esperam este Future (a resposta "demora" até o teste soltar).
  Future<void>? segurar;
  final chamadas = <String>[];

  @override
  Future<List<PedidoEntrada>> pedidos(String bolaoId) async {
    chamadas.add('pedidos');
    if (erroPedidos != null) throw erroPedidos!;
    return List.of(lista);
  }

  final motivos = <String?>[];

  @override
  Future<void> decidir(String filaId, {required bool aprovar, String? motivo}) async {
    chamadas.add('decidir:$aprovar');
    if (!aprovar) motivos.add(motivo);
    if (segurar != null) await segurar;
    lista = lista.where((p) => p.filaId != filaId).toList();
  }

  @override
  Future<void> configurarAprovacao(String bolaoId, bool exige) async {
    chamadas.add('configurar:$exige');
    if (segurar != null) await segurar;
    if (!exige) lista = [];
  }

  @override
  Future<String> novoCodigo(String bolaoId) async {
    chamadas.add('novoCodigo');
    if (segurar != null) await segurar;
    return 'FIRMANOVO';
  }

  @override
  Future<ReservaFeita> cadastrarManual({
    required String bolaoId,
    required String nome,
    required int quantidade,
    required bool declarou18,
    required String chave,
  }) async {
    chamadas.add('manual:$nome:$quantidade:$declarou18');
    if (segurar != null) await segurar;
    return ReservaFeita(
      reservaId: 'r9',
      bolaoId: bolaoId,
      numeros: [for (var i = 1; i <= quantidade; i++) i],
      expiraEm: DateTime.utc(2026, 12, 28, 13),
      totalCt: 2500 * quantidade,
    );
  }

  @override
  Future<({String token, DateTime expiraEm})> convidarCoorganizador(String bolaoId) async {
    chamadas.add('convidar');
    if (segurar != null) await segurar;
    return (token: 'ABCDEFGHJKLMNPQR', expiraEm: DateTime.utc(2027, 1, 2, 13));
  }

  @override
  Future<String> aceitarCoorganizacao(String token) async {
    chamadas.add('aceitar:$token');
    return 'b1';
  }

  @override
  Future<void> removerCoorganizador(String bolaoId) async {
    chamadas.add('remover');
    if (segurar != null) await segurar;
  }
}

PedidoEntrada pedidoDani() => PedidoEntrada(
      filaId: 'f1',
      nome: 'Dani Souza',
      telefone: '+5569999990009',
      quantidade: 2,
      pedidoEm: DateTime.utc(2026, 12, 26, 12),
    );

Future<ProviderContainer> abrir(
  WidgetTester t,
  String rota, {
  GestaoFalsa? gestao,
  Map<String, dynamic>? painel,
  List<String>? compartilhados,
}) async {
  t.view.physicalSize = const Size(1080, 2600);
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  final c = await montarApp(
    t,
    overrides: [
      ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
      gestaoRepositorioProvider.overrideWithValue(gestao ?? GestaoFalsa()),
      painelRepositorioProvider.overrideWithValue(PainelFalso(painel ?? painelJson())),
      agoraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 26, 13)),
      compartilharWhatsAppProvider.overrideWithValue((texto) async => compartilhados?.add(texto)),
    ],
    local: rota,
  );
  await t.pumpAndSettle();
  return c;
}

void main() {
  testWidgets('pedidos: organizador vê nome, celular e quantidade; aprovar chama decidir e some da lista', (t) async {
    final g = GestaoFalsa(pedidos: [pedidoDani()]);
    await abrir(t, '/bolao/b1/pedidos', gestao: g);
    expect(find.text('Dani Souza'), findsOneWidget);
    expect(find.textContaining('(69) 99999-0009'), findsOneWidget); // PGX-472: com máscara
    expect(find.textContaining('2 cotas'), findsOneWidget);
    await t.tap(find.text('Aprovar'));
    await t.pumpAndSettle();
    expect(g.chamadas, contains('decidir:true'));
    expect(find.text('Dani Souza'), findsNothing);
    expect(find.text('Nenhum pedido esperando.'), findsOneWidget);
  });

  testWidgets('pedidos: recusar pede confirmação, aceita motivo e chama decidir false (PGX-471)', (t) async {
    final g = GestaoFalsa(pedidos: [pedidoDani()]);
    await abrir(t, '/bolao/b1/pedidos', gestao: g);
    await t.tap(find.text('Recusar'));
    await t.pumpAndSettle();
    expect(g.chamadas, isNot(contains('decidir:false')));
    expect(find.text('Recusar o pedido de Dani Souza?'), findsOneWidget);
    await t.tap(find.text('Voltar'));
    await t.pumpAndSettle();
    expect(g.chamadas, isNot(contains('decidir:false')));
    expect(find.text('Dani Souza'), findsOneWidget);

    await t.tap(find.text('Recusar'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('motivo-recusa')), 'Grupo só da firma');
    await t.tap(find.text('Recusar pedido'));
    await t.pumpAndSettle();
    expect(g.chamadas, contains('decidir:false'));
    expect(g.motivos.single, 'Grupo só da firma');
  });

  testWidgets('pedidos: interruptor liga a aprovação', (t) async {
    final g = GestaoFalsa();
    await abrir(t, '/bolao/b1/pedidos', gestao: g);
    await t.tap(find.byKey(const Key('pedidos-exige')));
    await t.pumpAndSettle();
    expect(g.chamadas, contains('configurar:true'));
  });

  testWidgets('pedidos: erro com Tentar novamente', (t) async {
    final g = GestaoFalsa(erroPedidos: const ErroApp('sem_conexao', 'Sem conexão. Confira a internet e tente de novo.'));
    await abrir(t, '/bolao/b1/pedidos', gestao: g);
    expect(find.text('Sem conexão. Confira a internet e tente de novo.'), findsOneWidget);
    g
      ..erroPedidos = null
      ..lista = [pedidoDani()];
    await t.tap(find.text('Tentar novamente'));
    await t.pumpAndSettle();
    expect(find.text('Dani Souza'), findsOneWidget);
  });

  testWidgets('cadastro manual exige nome e 18+', (t) async {
    final g = GestaoFalsa();
    await abrir(t, '/bolao/b1/pessoas/manual', gestao: g);
    expect(find.text('Sem celular verificado. Você entrega o bilhete para ela.'), findsOneWidget);
    final botao = find.widgetWithText(FilledButton, 'Cadastrar e reservar');
    expect(t.widget<FilledButton>(botao).onPressed, isNull);
    await t.enterText(find.byKey(const Key('manual-nome')), 'Dona Cida Ramos');
    await t.pump();
    expect(t.widget<FilledButton>(botao).onPressed, isNull, reason: 'sem 18+');
    await t.tap(find.byKey(const Key('manual-18')));
    await t.pump();
    await t.tap(find.byKey(const Key('manual-mais')));
    await t.pump();
    await t.tap(botao);
    await t.pumpAndSettle();
    expect(g.chamadas, contains('manual:Dona Cida Ramos:2:true'));
    expect(find.text('Cotas 1, 2 reservadas para Dona Cida Ramos'), findsOneWidget);
  });

  // PGX-399: sair da tela antes de a resposta chegar não pode lançar erro (ref usado depois do dispose).
  Future<void> sairAntesDaResposta(WidgetTester t, GestaoFalsa g, Completer<void> resposta) async {
    await t.tap(find.byTooltip('Voltar'));
    await t.pumpAndSettle();
    resposta.complete();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  testWidgets('pedidos: sair antes da resposta de Aprovar não lança erro', (t) async {
    final resposta = Completer<void>();
    final g = GestaoFalsa(pedidos: [pedidoDani()])..segurar = resposta.future;
    await abrir(t, '/bolao/b1/pedidos', gestao: g);
    await t.tap(find.text('Aprovar'));
    await t.pump();
    await sairAntesDaResposta(t, g, resposta);
    expect(g.chamadas, contains('decidir:true'));
  });

  testWidgets('pedidos: sair antes da resposta do interruptor não lança erro', (t) async {
    final resposta = Completer<void>();
    final g = GestaoFalsa()..segurar = resposta.future;
    await abrir(t, '/bolao/b1/pedidos', gestao: g);
    await t.tap(find.byType(Switch));
    await t.pump();
    await sairAntesDaResposta(t, g, resposta);
    expect(g.chamadas, contains('configurar:true'));
  });

  testWidgets('cadastro manual: sair antes da resposta não lança erro', (t) async {
    final resposta = Completer<void>();
    final g = GestaoFalsa()..segurar = resposta.future;
    await abrir(t, '/bolao/b1/pessoas/manual', gestao: g);
    await t.enterText(find.byKey(const Key('manual-nome')), 'Dona Cida Ramos');
    await t.tap(find.byKey(const Key('manual-18')));
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Cadastrar e reservar'));
    await t.pump();
    await sairAntesDaResposta(t, g, resposta);
    expect(g.chamadas, contains('manual:Dona Cida Ramos:1:true'));
  });

  testWidgets('co-organizador: sair antes da resposta de Remover não lança erro', (t) async {
    final resposta = Completer<void>();
    final g = GestaoFalsa()..segurar = resposta.future;
    final painel = painelJson()..['coorganizador'] = {'nome_curto': 'Gil T.'};
    await abrir(t, '/bolao/b1/co-organizador', gestao: g, painel: painel);
    await t.tap(find.text('Remover'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Remover'));
    await t.pump();
    await sairAntesDaResposta(t, g, resposta);
    expect(g.chamadas, contains('remover'));
  });

  testWidgets('co-organizador: sair antes da resposta de Convidar não lança erro', (t) async {
    final resposta = Completer<void>();
    final g = GestaoFalsa()..segurar = resposta.future;
    await abrir(t, '/bolao/b1/co-organizador', gestao: g, compartilhados: []);
    await t.tap(find.text('Convidar pelo WhatsApp'));
    await t.pump();
    await sairAntesDaResposta(t, g, resposta);
    expect(g.chamadas, contains('convidar'));
  });

  testWidgets('co-organizador: convidar abre o WhatsApp com o link', (t) async {
    final enviados = <String>[];
    final g = GestaoFalsa();
    await abrir(t, '/bolao/b1/co-organizador', gestao: g, compartilhados: enviados);
    expect(find.textContaining('Não pode'), findsOneWidget);
    await t.tap(find.text('Convidar pelo WhatsApp'));
    await t.pumpAndSettle();
    expect(g.chamadas, contains('convidar'));
    expect(enviados.single, contains('/co-organizador/ABCDEFGHJKLMNPQR'));
    expect(enviados.single, startsWith('Oi, quer ser co-organizador do Bolão da Firma 2026 no Cota Certa?'));
  });

  testWidgets('co-organizador atual pode ser removido', (t) async {
    final g = GestaoFalsa();
    final painel = painelJson()..['coorganizador'] = {'nome_curto': 'Gil T.'};
    await abrir(t, '/bolao/b1/co-organizador', gestao: g, painel: painel);
    expect(find.text('Gil T.'), findsOneWidget);
    await t.tap(find.text('Remover'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Remover'));
    await t.pumpAndSettle();
    expect(g.chamadas, contains('remover'));
  });

  testWidgets('aceite do convite de co-organização leva ao painel', (t) async {
    final g = GestaoFalsa();
    final c = await abrir(t, '/co-organizador/abcdefghjklmnpqr', gestao: g);
    await t.tap(find.text('Aceitar'));
    await t.pumpAndSettle();
    expect(g.chamadas, contains('aceitar:ABCDEFGHJKLMNPQR'));
    expect(rotaAtual(c), '/bolao/b1');
  });

  testWidgets('aceite sem login passa pelo login e volta', (t) async {
    final c = await montarApp(t, overrides: overridesDeConta(), local: '/co-organizador/ABCDEFGHJKLMNPQR');
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/entrar?redirectTo=%2Fco-organizador%2FABCDEFGHJKLMNPQR');
  });

  testWidgets('menu do A06: organizador vê os itens de gestão', (t) async {
    await abrir(t, '/bolao/b1');
    await t.tap(find.byKey(const Key('menu-bolao')));
    await t.pumpAndSettle();
    for (final item in ['Aprovar pedidos', 'Cadastrar participante', 'Co-organizador', 'Novo código de convite']) {
      expect(find.text(item), findsOneWidget, reason: item);
    }
  });

  testWidgets('menu do A06: co-organizador não vê itens de gestão', (t) async {
    await abrir(t, '/bolao/b1', painel: painelJson(papel: 'coorganizador'));
    expect(find.byKey(const Key('menu-bolao')), findsNothing);
    expect(find.text('Aprovar pedidos'), findsNothing);
  });

  testWidgets('novo código pede confirmação', (t) async {
    final g = GestaoFalsa();
    await abrir(t, '/bolao/b1', gestao: g);
    await t.tap(find.byKey(const Key('menu-bolao')));
    await t.pumpAndSettle();
    await t.tap(find.text('Novo código de convite'));
    await t.pumpAndSettle();
    expect(find.text('O link antigo para de funcionar. Quem já reservou continua no bolão.'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Gerar código novo'));
    await t.pumpAndSettle();
    expect(g.chamadas, contains('novoCodigo'));
    expect(find.text('Código novo: FIRMANOVO'), findsOneWidget);
  });

  testWidgets('novo código: sair do painel antes da resposta não lança erro (PGX-399)', (t) async {
    final resposta = Completer<void>();
    final g = GestaoFalsa()..segurar = resposta.future;
    await abrir(t, '/bolao/b1', gestao: g);
    await t.tap(find.byKey(const Key('menu-bolao')));
    await t.pumpAndSettle();
    await t.tap(find.text('Novo código de convite'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Gerar código novo'));
    await t.pump();
    await sairAntesDaResposta(t, g, resposta);
    expect(g.chamadas, contains('novoCodigo'));
  });

  testWidgets('pedidos: desligar a aprovação recarrega a lista (PGX-399)', (t) async {
    final g = GestaoFalsa(pedidos: [pedidoDani()]);
    final painel = painelJson();
    (painel['bolao'] as Map<String, dynamic>)['exige_aprovacao'] = true;
    await abrir(t, '/bolao/b1/pedidos', gestao: g, painel: painel);
    expect(find.text('Dani Souza'), findsOneWidget);
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(g.chamadas, contains('configurar:false'));
    expect(find.text('Dani Souza'), findsNothing, reason: 'o servidor aprovou o pedido; a lista não pode ficar velha');
  });

  testWidgets('pendência do painel leva à rota', (t) async {
    final c = await abrir(t, '/bolao/b1', painel: painelJson(pendencias: [
      {'tipo': 'pedidos_entrada', 'quantidade': 1, 'rota': '/bolao/b1/pedidos', 'titulo': 'Pedidos de entrada', 'detalhe': '1 pessoa esperando sua aprovação'},
    ]));
    await t.ensureVisible(find.text('Pedidos de entrada'));
    await t.tap(find.text('Pedidos de entrada'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/bolao/b1/pedidos');
  });

  test('repositório: listar pedidos lê o JSON da RPC', () async {
    final log = <String>[];
    final r = GestaoRepositorio((nome, p) async {
      log.add('$nome:$p');
      return [
        {'fila_id': 'f1', 'nome': 'Dani Souza', 'telefone': '+5569999990009', 'quantidade': 2, 'pedido_em': '2026-12-26T12:00:00+00:00'},
      ];
    });
    final l = await r.pedidos('b1');
    expect(l.single.nome, 'Dani Souza');
    expect(log.single, 'listar_pedidos_entrada:{p_bolao_id: b1}');
  });

  test('repositório: erro da RPC sai traduzido', () async {
    final r = GestaoRepositorio((_, _) async => throw const PostgrestException(message: 'pedido_ja_decidido', code: 'P0001'));
    await expectLater(r.decidir('f1', aprovar: true), throwsA(isA<ErroApp>().having((e) => e.mensagem, 'mensagem', 'Este pedido já foi decidido.')));
  });
}
