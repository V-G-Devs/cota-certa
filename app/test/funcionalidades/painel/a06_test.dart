// A06 painel do organizador (Resumo), co-organizador só leitura, vazio, erro e repositório.
import 'package:cota_certa/funcionalidades/fechamento/dados/devolucoes_repositorio.dart';
import 'package:cota_certa/funcionalidades/fechamento/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/fechamento/estado/fechamento_providers.dart';
import 'package:cota_certa/funcionalidades/painel/dados/painel_repositorio.dart';
import 'package:cota_certa/funcionalidades/painel/estado/painel_providers.dart';
import 'package:cota_certa/nucleo/componentes.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/relogio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../apoio/app_teste.dart';

Map<String, dynamic> painelJson({
  String papel = 'organizador',
  String estado = 'aberto',
  int pagas = 0,
  int reservadas = 0,
  int livres = 40,
  int totalPagoCt = 0,
  List<Map<String, dynamic>> pendencias = const [],
}) =>
    {
      'bolao': {
        'id': 'b1',
        'nome': 'Bolão da Firma 2026',
        'cor': 'floresta',
        'estado': estado,
        'codigo': 'FIRMA7KQ2',
        'cota_ct': 2500,
        'total_cotas': 40,
        'max_por_pessoa': 4,
        'fecha_em': '2026-12-30T21:00:00+00:00',
        'conciliacao_ate': '2026-12-30T23:00:00+00:00',
        'selo_limite_em': '2026-12-31T01:00:00+00:00',
        'exige_aprovacao': false,
        'formato': 'so6',
        'modo_numeros': 'sugestoes',
        'compromisso_hex': 'ab' * 32,
        'concurso_nome': 'Mega da Virada 2026',
        'sorteio_previsto_em': '2027-01-01T02:00:00+00:00',
      },
      'papel': papel,
      'contagens': {'livres': livres, 'reservadas': reservadas, 'pagas': pagas, 'total_pago_ct': totalPagoCt},
      'etapas': [
        {'chave': 'aberto', 'rotulo': 'Aberto', 'quando': null, 'situacao': 'atual'},
        {'chave': 'fechamento', 'rotulo': 'Fechamento', 'quando': '2026-12-30T21:00:00+00:00', 'situacao': 'futura'},
        {'chave': 'conciliacao', 'rotulo': 'Confirmar pagos (2h)', 'quando': '2026-12-30T23:00:00+00:00', 'situacao': 'futura'},
        {'chave': 'selo', 'rotulo': 'Selo', 'quando': '2026-12-31T01:00:00+00:00', 'situacao': 'futura'},
        {'chave': 'registro', 'rotulo': 'Registro', 'quando': '2026-12-31T20:00:00+00:00', 'situacao': 'futura'},
        {'chave': 'fotos', 'rotulo': 'Fotos até o sorteio', 'quando': '2027-01-01T02:00:00+00:00', 'situacao': 'futura'},
        {'chave': 'sorteio', 'rotulo': 'Sorteio', 'quando': '2027-01-01T02:00:00+00:00', 'situacao': 'futura'},
      ],
      'pendencias': pendencias,
      'coorganizador': null,
    };

class PainelFalso implements PainelRepositorio {
  PainelFalso(this.resposta);
  Object resposta; // Map (json) ou erro
  int chamadas = 0;
  @override
  Future<PainelBolao> painel(String bolaoId) async {
    chamadas++;
    final r = resposta;
    if (r is Map<String, dynamic>) return PainelBolao.deJson(r);
    throw r;
  }
}

class _DevolucoesFalsas implements DevolucoesRepositorio {
  _DevolucoesFalsas([this.lista = const []]);
  final List<Devolucao> lista;
  @override
  Future<List<Devolucao>> ler(String bolaoId) async => lista;
  @override
  Future<void> registrar(String ajusteId, int valorCt, String chave) async {}
}

Devolucao _devolucao(int devidoCt, int devolvidoCt) => Devolucao(
  ajusteId: 'a$devidoCt',
  titularNomeCurto: 'Ana',
  tipo: 'sobra',
  valorDevidoCt: devidoCt,
  valorDevolvidoCt: devolvidoCt,
  estado: devolvidoCt >= devidoCt ? 'devolvida' : 'pendente',
);

Future<ProviderContainer> _abrir(WidgetTester t, PainelFalso repo, {List<Devolucao> devolucoes = const []}) async {
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  final c = await montarApp(
    t,
    overrides: [
      ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
      painelRepositorioProvider.overrideWithValue(repo),
      devolucoesRepositorioProvider.overrideWithValue(_DevolucoesFalsas(devolucoes)),
      agoraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 26, 13)),
    ],
    local: '/bolao/b1',
  );
  await t.pumpAndSettle();
  return c;
}

void main() {
  testWidgets('A06: mostra 0 pagas, 0 reservadas, 40 livres e etapa Aberto atual', (t) async {
    await _abrir(t, PainelFalso(painelJson()));
    expect(find.text('Bolão da Firma 2026'), findsOneWidget);
    expect(find.textContaining('FIRMA7KQ2'), findsOneWidget);
    expect(find.text('Resumo'), findsOneWidget);
    expect(find.text('0 pagas'), findsOneWidget);
    expect(find.text('0 reservadas'), findsOneWidget);
    expect(find.text('40 livres'), findsOneWidget);
    expect(find.text('R\$ 0,00'), findsOneWidget);
    expect(find.textContaining('direto na sua conta'), findsOneWidget);
    expect(find.text('Nenhuma cota reservada ainda'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Aberto, agora')), findsOneWidget);
    expect(find.text('Fechamento'), findsOneWidget);
    expect(find.text('30/12 18:00'), findsWidgets);
    expect(find.text('Enviar convite no WhatsApp'), findsOneWidget);
    expect(find.byKey(const Key('menu-bolao')), findsOneWidget);
  });

  testWidgets('PGX-459: etapa feita sem data não deixa vírgula dupla no rótulo', (t) async {
    final json = painelJson();
    (json['etapas'] as List)[0] = {'chave': 'aberto', 'rotulo': 'Aberto', 'quando': null, 'situacao': 'feita'};
    await _abrir(t, PainelFalso(json));
    expect(find.bySemanticsLabel('Aberto, feita'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(', ,')), findsNothing);
  });

  testWidgets('A06: com pagamentos, sem o vazio e com o total pago', (t) async {
    await _abrir(t, PainelFalso(painelJson(pagas: 22, reservadas: 6, livres: 12, totalPagoCt: 55000)));
    expect(find.text('22 pagas'), findsOneWidget);
    expect(find.text('R\$ 550,00'), findsOneWidget);
    expect(find.text('Nenhuma cota reservada ainda'), findsNothing);
  });

  testWidgets('A06: pendências do servidor aparecem', (t) async {
    await _abrir(
      t,
      PainelFalso(painelJson(pendencias: [
        {'titulo': 'Confirmar 3 pagamentos informados', 'detalhe': 'Confira no extrato'},
      ])),
    );
    expect(find.text('Confirmar 3 pagamentos informados'), findsOneWidget);
  });

  testWidgets('A06: co-organizador não vê Enviar convite nem menu de gestão', (t) async {
    await _abrir(t, PainelFalso(painelJson(papel: 'coorganizador')));
    expect(find.text('Você co-organiza · código FIRMA7KQ2'), findsOneWidget);
    expect(find.text('Enviar convite no WhatsApp'), findsNothing);
    expect(find.byKey(const Key('menu-bolao')), findsNothing);
    expect(find.text('40 livres'), findsOneWidget);
  });

  testWidgets('A06: erro com Tentar novamente recarrega', (t) async {
    final repo = PainelFalso(ErroApp('sem_permissao', mensagemDoCodigo('sem_permissao')));
    await _abrir(t, repo);
    expect(find.text('Você não tem permissão para fazer isso.'), findsOneWidget);
    repo.resposta = painelJson();
    await t.tap(find.text('Tentar novamente'));
    await t.pumpAndSettle();
    expect(find.text('40 livres'), findsOneWidget);
  });

  testWidgets('PGX-472: o erro do painel fica centralizado, sem a faixa esticada até o rodapé', (t) async {
    await _abrir(t, PainelFalso(ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'))));
    final msg = find.text(mensagemDoCodigo('sem_conexao'));
    expect(msg, findsOneWidget);
    expect(find.byType(FaixaAviso), findsNothing);
    expect(find.byType(EstadoErro), findsOneWidget);
    final alturaTela = t.view.physicalSize.height / t.view.devicePixelRatio;
    final bloco = find.descendant(of: find.byType(EstadoErro), matching: find.byType(Column)).first;
    expect(t.getSize(bloco).height, lessThan(alturaTela / 2));
    expect(t.getCenter(msg).dy, greaterThan(alturaTela * .3));
    expect(t.getCenter(find.text('Tentar novamente')).dy, greaterThan(t.getCenter(msg).dy));
  });

  testWidgets('A06: recarrega a cada 30 s enquanto aberto', (t) async {
    final repo = PainelFalso(painelJson());
    await _abrir(t, repo);
    final antes = repo.chamadas;
    await t.pump(const Duration(seconds: 31));
    await t.pumpAndSettle();
    expect(repo.chamadas, greaterThan(antes));
  });

  testWidgets('A06 registrado: leva às fotos e à lista selada (PGX-449)', (t) async {
    await _abrir(t, PainelFalso(painelJson(estado: 'registrado', pagas: 10)));
    expect(find.text('Fotos dos volantes'), findsOneWidget);
    expect(find.text('Lista de jogos selada'), findsOneWidget);
  });

  testWidgets('A06 cancelado: faixa de cancelado, atalho para devoluções e sem convite (PGX-451)', (t) async {
    await _abrir(t, PainelFalso(painelJson(estado: 'cancelado', pagas: 1)));
    expect(find.text('Bolão cancelado'), findsOneWidget);
    expect(find.text('Ver devoluções'), findsOneWidget);
    expect(find.text('Enviar convite no WhatsApp'), findsNothing);
  });

  testWidgets('A06 menu: Pessoas, Cobrar e Trocar chave Pix; o voltar retorna ao painel (PGX-462, PGX-439)', (t) async {
    await _abrir(t, PainelFalso(painelJson()));
    await t.tap(find.byKey(const Key('menu-bolao')));
    await t.pumpAndSettle();
    expect(find.text('Pessoas e pagamentos'), findsOneWidget);
    expect(find.text('Cobrar no grupo'), findsOneWidget);
    expect(find.text('Trocar chave Pix'), findsOneWidget);

    await t.tap(find.text('Pessoas e pagamentos'));
    await t.pumpAndSettle();
    expect(find.text('Resumo'), findsNothing);

    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Resumo'), findsOneWidget);
  });

  testWidgets('PGX-452: cartão Devoluções pendentes com o saldo leva à X15', (t) async {
    final c = await _abrir(
      t,
      PainelFalso(painelJson(estado: 'registrado', pagas: 10)),
      devolucoes: [_devolucao(600, 0), _devolucao(2500, 2500)],
    );
    final cartao = find.text('Devoluções pendentes: R\$ 6,00');
    await t.scrollUntilVisible(cartao, 200, scrollable: find.byType(Scrollable).first);
    await t.tap(cartao);
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/bolao/b1/devolucoes');
  });

  testWidgets('PGX-452: sem saldo a devolver, sem cartão', (t) async {
    await _abrir(t, PainelFalso(painelJson(estado: 'registrado', pagas: 10)), devolucoes: [_devolucao(2500, 2500)]);
    expect(find.textContaining('Devoluções pendentes'), findsNothing);
  });

  testWidgets('PGX-453: convite só enquanto o bolão aceita reservas, com plural certo', (t) async {
    await _abrir(t, PainelFalso(painelJson(estado: 'registrado', pagas: 39, livres: 1)));
    expect(find.text('Enviar convite no WhatsApp'), findsNothing);
    expect(find.textContaining('ainda livre'), findsNothing);
  });

  testWidgets('PGX-453: aberto com 1 cota livre diz "1 cota ainda livre"', (t) async {
    await _abrir(t, PainelFalso(painelJson(pagas: 39, livres: 1)));
    await t.scrollUntilVisible(find.text('1 cota ainda livre'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('1 cota ainda livre'), findsOneWidget);
  });

  test('repositório: ler_painel com o id e erro P0001 traduzido', () async {
    final chamadas = <(String, Map<String, dynamic>)>[];
    final ok = PainelRepositorio((nome, p) async {
      chamadas.add((nome, p));
      return painelJson();
    });
    final p = await ok.painel('b1');
    expect(chamadas.single.$1, 'ler_painel');
    expect(chamadas.single.$2, {'p_bolao_id': 'b1'});
    expect(p.livres, 40);
    expect(p.etapas.first.situacao, 'atual');
    expect(p.etapas[1].quando, DateTime.utc(2026, 12, 30, 21));

    final ruim = PainelRepositorio(
      (_, _) async => throw const PostgrestException(message: 'sem_permissao', code: 'P0001'),
    );
    await expectLater(ruim.painel('b1'), throwsA(isA<ErroApp>().having((e) => e.codigo, 'codigo', 'sem_permissao')));
  });

  test('PGX-458: conexão reaproveitada que caiu é repetida uma vez antes de dizer "Sem conexão"', () async {
    var n = 0;
    final repo = PainelRepositorio((_, _) async {
      n++;
      if (n == 1) throw http.ClientException('Connection closed before full header was received');
      return painelJson();
    });
    final p = await repo.painel('b1');
    expect(n, 2);
    expect(p.livres, 40);

    final semRede = PainelRepositorio((_, _) async => throw http.ClientException('Failed host lookup'));
    await expectLater(semRede.painel('b1'), throwsA(isA<ErroApp>().having((e) => e.codigo, 'codigo', 'sem_conexao')));
  });

  test('PGX-458: erro que não é de rede não vira "Sem conexão"', () async {
    final repo = PainelRepositorio((_, _) async => {'bolao': 'formato inesperado'});
    await expectLater(repo.painel('b1'), throwsA(isA<ErroApp>().having((e) => e.codigo, 'codigo', 'erro_inesperado')));
    final auth = PainelRepositorio((_, _) async => throw const AuthException('JWT expired'));
    await expectLater(auth.painel('b1'), throwsA(isA<ErroApp>().having((e) => e.codigo, 'codigo', 'erro_inesperado')));
  });
}
