// A05 Início: saudação, destaque, lista com papel, vazio, erro, banner de termos e navegação.
import 'package:cota_certa/funcionalidades/inicio/dados/inicio_repositorio.dart';
import 'package:cota_certa/funcionalidades/inicio/estado/meus_boloes.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/relogio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';

class RepoInicioFalso implements InicioRepositorio {
  RepoInicioFalso(this.respostas);
  final List<Object> respostas; // List<BolaoResumo> ou erro, em ordem
  int chamadas = 0;
  @override
  Future<List<BolaoResumo>> listarMeusBoloes() async {
    final r = respostas[chamadas.clamp(0, respostas.length - 1)];
    chamadas++;
    if (r is List<BolaoResumo>) return r;
    throw r;
  }
}

final _sorteio = DateTime.utc(2027, 1, 1, 14);
final _firma = BolaoResumo(
  bolaoId: 'b1',
  nome: 'Bolão da Firma 2026',
  estado: 'aberto',
  papel: 'organizador',
  concursoNome: 'Mega da Virada 2026',
  fechaEm: DateTime.utc(2026, 12, 30, 21), // 30/12 18:00 em Brasília
  sorteioPrevistoEm: _sorteio,
  totalCotas: 40,
);
final _rh = BolaoResumo(
  bolaoId: 'b2',
  nome: 'Bolão do RH',
  estado: 'fechado',
  papel: 'participante',
  concursoNome: 'Mega da Virada 2026',
  sorteioPrevistoEm: _sorteio,
);
final _rascunho = BolaoResumo(
  bolaoId: 'b3',
  nome: 'Bolão da Família',
  estado: 'rascunho',
  papel: 'organizador',
  concursoNome: 'Mega da Virada 2026',
  sorteioPrevistoEm: _sorteio,
);

Future<(ProviderContainer, RepoInicioFalso)> _abrir(
  WidgetTester t,
  List<Object> respostas, {
  bool aceitesPendentes = false,
  String nome = 'Bruno Lima',
}) async {
  final repo = RepoInicioFalso(respostas);
  final c = await montarApp(
    t,
    overrides: [
      ...overridesDeConta(
        sessao: sessaoDeTeste(),
        conta: contaDeTeste(aceitesPendentes: aceitesPendentes, nome: nome, nomeCurto: nome),
      ),
      inicioRepositorioProvider.overrideWithValue(repo),
      agoraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 26, 13)), // 26/12 10:00 -03
    ],
    local: '/inicio',
  );
  await t.pumpAndSettle();
  return (c, repo);
}

void main() {
  testWidgets('A05 lista bolões com papel e saudação', (t) async {
    await _abrir(t, [
      [_firma, _rh],
    ]);
    expect(find.text('Oi, Bruno'), findsOneWidget);
    expect(find.text('Bolão da Firma 2026'), findsWidgets);
    expect(find.text('Você organiza'), findsOneWidget);
    expect(find.text('Você participa'), findsOneWidget);
    expect(find.text('Fecha em 4 dias', findRichText: true), findsOneWidget);
    expect(find.textContaining('Fecha 30/12 às 18:00'), findsOneWidget);
    expect(find.textContaining('Sorteio 01/01 às 11:00'), findsOneWidget);
    expect(find.text('Seus bolões'), findsOneWidget);
    expect(find.text('Fechado'), findsOneWidget);
  });

  testWidgets('A05 vazio mostra as duas ações', (t) async {
    final (c, _) = await _abrir(t, [<BolaoResumo>[]]);
    expect(find.text('Você ainda não está em nenhum bolão'), findsOneWidget);
    expect(find.text('Entrar com código'), findsWidgets);
    await t.tap(find.text('Criar meu primeiro bolão'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/bolao/novo/nome');
  });

  testWidgets('A05 erro permite tentar de novo', (t) async {
    final (_, repo) = await _abrir(t, [
      ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado')),
      <BolaoResumo>[],
    ]);
    expect(find.text('Algo deu errado. Tente de novo.'), findsOneWidget);
    await t.tap(find.text('Tentar novamente'));
    await t.pumpAndSettle();
    expect(repo.chamadas, 2);
    expect(find.text('Você ainda não está em nenhum bolão'), findsOneWidget);
  });

  testWidgets('PGX-447: sem rede ao atualizar, a lista e as ações continuam com a faixa de erro', (t) async {
    final (_, repo) = await _abrir(t, [
      [_firma],
      ErroApp('sem_conexao', 'Sem conexão. Confira a internet e tente de novo.'),
    ]);
    expect(find.text(_firma.nome), findsWidgets);
    await t.fling(find.byType(SingleChildScrollView), const Offset(0, 400), 1000);
    await t.pumpAndSettle();
    expect(repo.chamadas, 2);
    expect(find.text('Sem conexão. Confira a internet e tente de novo.'), findsOneWidget);
    expect(find.text(_firma.nome), findsWidgets);
    expect(find.text('Criar bolão'), findsOneWidget);
    expect(find.text('Entrar com código'), findsOneWidget);
  });

  testWidgets('PGX-447: sem rede desde a abertura, ainda dá para criar ou entrar com código', (t) async {
    await _abrir(t, [ErroApp('sem_conexao', 'Sem conexão. Confira a internet e tente de novo.')]);
    expect(find.text('Sem conexão. Confira a internet e tente de novo.'), findsOneWidget);
    expect(find.text('Criar bolão'), findsOneWidget);
    expect(find.text('Entrar com código'), findsOneWidget);
  });

  testWidgets('A05 mostra o banner de termos atualizados e leva à X03', (t) async {
    final (c, _) = await _abrir(t, [
      [_firma],
    ], aceitesPendentes: true);
    expect(find.text('Os termos foram atualizados. Revise para reservar ou publicar.'), findsOneWidget);
    await t.tap(find.text('Revisar'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/conta/termos?redirectTo=%2Finicio');
  });

  testWidgets('A05 toques: organiza abre o bolão; rascunho retoma a criação', (t) async {
    final (c, _) = await _abrir(t, [
      [_firma, _rascunho],
    ]);
    await t.tap(find.text('Bolão da Família'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/bolao/novo/nome?rascunho=b3');
  });

  testWidgets('A05 destaque leva ao bolão', (t) async {
    final (c, _) = await _abrir(t, [
      [_firma],
    ]);
    await t.tap(find.byKey(const Key('destaque')));
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/bolao/b1');
  });

  testWidgets('A05 puxar para atualizar chama de novo', (t) async {
    final (_, repo) = await _abrir(t, [
      [_firma, _rh],
    ]);
    await t.fling(find.text('Seus bolões'), const Offset(0, 400), 1000);
    await t.pumpAndSettle();
    expect(repo.chamadas, 2);
  });

  testWidgets('barra inferior: Bolões e Perfil; Perfil abre /perfil', (t) async {
    final (c, _) = await _abrir(t, [
      [_firma],
    ]);
    expect(find.text('Bolões'), findsOneWidget);
    await t.tap(find.text('Perfil'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/perfil');
  });

  testWidgets('tela estreita (320 px) sem estouro', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await _abrir(t, [
      [_firma, _rh, _rascunho],
    ]);
    expect(t.takeException(), isNull);
  });

  testWidgets('PGX-446: fonte 1.5 em 360 px, a saudação fica numa linha só', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    t.view.physicalSize = const Size(720, 1280);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await _abrir(t, [
      [_firma],
    ], nome: 'Organizadora Fernandes');
    expect(t.takeException(), isNull);
    final saudacao = find.text('Oi, Organizadora');
    expect(saudacao, findsOneWidget);
    // Uma linha de 30 x 1.5 x 1.05 ≈ 47 px; quebrado no meio da palavra passava de 90.
    expect(t.getSize(saudacao).height, lessThan(60));
  });

  test('dias até fechar contados no fuso de Brasília', () {
    final agora = DateTime.utc(2026, 12, 26, 13);
    expect(textoFechamento(DateTime.utc(2026, 12, 30, 21), agora), 'Fecha em 4 dias');
    expect(textoFechamento(DateTime.utc(2026, 12, 27, 2, 30), agora), 'Fecha hoje'); // 26/12 23:30 -03
    expect(textoFechamento(DateTime.utc(2026, 12, 26, 20), agora), 'Fecha hoje');
    expect(textoFechamento(DateTime.utc(2026, 12, 27, 13), agora), 'Fecha amanhã');
    expect(textoFechamento(DateTime.utc(2026, 12, 26, 12), agora), 'Fechamento passou');
  });
}
