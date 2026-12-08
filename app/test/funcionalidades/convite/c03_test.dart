// C03 reservar: aceites, limite, retorno do login com a mesma chave, erros e sucesso.
import 'package:cota_certa/funcionalidades/avisos/navegador/instalacao_web.dart';
import 'package:cota_certa/funcionalidades/convite/dados/convite_repositorio.dart';
import 'package:cota_certa/funcionalidades/convite/estado/reserva_pendente_provider.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/relogio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';
import '../avisos/convite_tela_inicial_test.dart';
import 'apoio_convite.dart';

const _rota = '/b/FIRMA7KQ2/reservar';

Future<ProviderContainer> abrirReserva(
  WidgetTester t,
  ConviteFalso repo, {
  bool logado = true,
  InstalacaoWeb? instalacao,
  List<Override> extras = const [],
}) async {
  t.view.physicalSize = const Size(1080, 2600);
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  final c = await montarApp(
    t,
    overrides: [
      ...overridesDeConta(sessao: logado ? sessaoDeTeste() : null, conta: logado ? contaDeTeste() : null),
      conviteRepositorioProvider.overrideWithValue(repo),
      agoraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 26, 13)),
      instalacaoWebProvider.overrideWithValue(instalacao ?? InstalacaoFalsa()),
      ...extras,
    ],
    local: _rota,
  );
  await t.pumpAndSettle();
  return c;
}

Future<void> preencher(WidgetTester t, {bool dezoito = true, bool aceite = true, String nome = 'Bruno Lima'}) async {
  await t.enterText(find.byKey(const Key('c03-nome')), nome);
  if (dezoito) await t.tap(find.byKey(const Key('c03-18')));
  if (aceite) await t.tap(find.byKey(const Key('c03-aceite')));
  await t.pump();
}

Future<void> reservar(WidgetTester t) async {
  await t.ensureVisible(find.text('Reservar e ver o Pix'));
  await t.tap(find.text('Reservar e ver o Pix'));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('C03: sem os dois aceites não reserva', (t) async {
    final repo = ConviteFalso(resumo: resumoAberto());
    await abrirReserva(t, repo);
    await preencher(t, aceite: false);
    await reservar(t);
    expect(find.text('Marque os dois aceites para continuar.'), findsOneWidget);
    expect(repo.chamadas.where((c) => c.startsWith('reservar')), isEmpty);
  });

  testWidgets('C03: 2 cotas mostram R\$ 50,00', (t) async {
    await abrirReserva(t, ConviteFalso(resumo: resumoAberto()));
    expect(find.text('Total: R\$ 25,00'), findsOneWidget);
    await t.tap(find.byKey(const Key('c03-mais')));
    await t.pump();
    expect(find.text('Total: R\$ 50,00'), findsOneWidget);
    expect(find.textContaining('Sua reserva vale até 28/12 10:00'), findsOneWidget);
    expect(find.text('Cota · reservada — NÃO VÁLIDO ATÉ O PAGAMENTO'), findsOneWidget);
    expect(find.text('Celular: +5569999990002'), findsOneWidget);
  });

  testWidgets('C03: o seletor para no máximo (já tenho 3 de 4)', (t) async {
    await abrirReserva(
      t,
      ConviteFalso(resumo: resumoAberto(minha: {'papel': 'participante', 'cotas': 3, 'fila': null, 'reaceite_pendente': false})),
    );
    final mais = find.byKey(const Key('c03-mais'));
    expect(t.widget<IconButton>(mais).onPressed, isNull);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('C03: sem sessão guarda o pedido e vai para /entrar com volta', (t) async {
    final repo = ConviteFalso(resumo: resumoAberto());
    final c = await abrirReserva(t, repo, logado: false);
    expect(find.text('Celular: +5569999990002'), findsNothing);
    await preencher(t);
    await reservar(t);
    expect(rotaAtual(c), '/entrar?redirectTo=%2Fb%2FFIRMA7KQ2%2Freservar');
    final pendente = c.read(reservaPendenteProvider);
    expect(pendente?.codigo, 'FIRMA7KQ2');
    expect(pendente?.nome, 'Bruno Lima');
    expect(repo.chamadas.where((c) => c.startsWith('reservar')), isEmpty);
  });

  testWidgets('C03: ao voltar logado envia uma vez com a mesma chave', (t) async {
    final repo = ConviteFalso(resumo: resumoAberto());
    const pedido = PedidoReserva(
      codigo: 'FIRMA7KQ2',
      quantidade: 2,
      nome: 'Bruno Lima',
      declarou18: true,
      versaoCombinados: 1,
      chave: 'chave-da-tela',
    );
    final c = await abrirReserva(t, repo, extras: [
      reservaPendenteProvider.overrideWith(() => ReservaPendenteNotifier(inicial: pedido)),
    ]);
    expect(repo.chamadas.where((x) => x.startsWith('reservar')), ['reservar:2:chave-da-tela']);
    expect(c.read(reservaPendenteProvider), isNull);
    expect(find.text('Cotas reservadas'), findsOneWidget);
    expect(find.textContaining('reservadas — NÃO VÁLIDO'), findsOneWidget); // PGX-433
    await t.pump(const Duration(seconds: 31));
    await t.pumpAndSettle();
    expect(repo.chamadas.where((x) => x.startsWith('reservar')), hasLength(1));
  });

  testWidgets('C03: toque duplo reaproveita a chave da tela', (t) async {
    final repo = ConviteFalso(resumo: resumoAberto(), erroReserva: erroSemConexao);
    await abrirReserva(t, repo);
    await preencher(t);
    await reservar(t);
    expect(find.text('Sem conexão. Confira a internet e tente de novo.'), findsOneWidget);
    expect(find.byKey(const Key('c03-nome')), findsOneWidget, reason: 'sem conexão mantém o formulário');
    repo.erroReserva = null;
    await reservar(t);
    final chaves = repo.pedidos.map((p) => p.chave).toSet();
    expect(repo.pedidos, hasLength(2));
    expect(chaves, hasLength(1));
  });

  testWidgets('C03: cotas_esgotadas oferece a lista de espera', (t) async {
    final repo = ConviteFalso(resumo: resumoAberto(), erroReserva: const ErroApp('cotas_esgotadas', 'As cotas acabaram agora.'));
    final c = await abrirReserva(t, repo);
    await preencher(t);
    await reservar(t);
    expect(find.text('As cotas acabaram agora.'), findsOneWidget);
    await t.tap(find.text('Entrar na lista de espera'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/b/FIRMA7KQ2');
  });

  testWidgets('C03: limite_por_pessoa diz quantas ainda cabem', (t) async {
    final repo = ConviteFalso(
      resumo: resumoAberto(),
      erroReserva: const ErroApp('limite_por_pessoa', 'Você já chegou ao máximo de cotas por pessoa.', detalhe: '1'),
    );
    await abrirReserva(t, repo);
    await preencher(t);
    await reservar(t);
    expect(find.text('Você ainda pode reservar 1 cota(s).'), findsOneWidget);
  });

  testWidgets('C03: link ler abre os combinados', (t) async {
    await abrirReserva(t, ConviteFalso(resumo: resumoAberto()));
    await t.tap(find.byKey(const Key('c03-ler-combinados')));
    await t.pumpAndSettle();
    expect(find.text('Combinados do bolão'), findsOneWidget);
    expect(find.text('O organizador não cobra taxa.'), findsOneWidget);
  });

  testWidgets('C03: oferta da fila usa aceitarOferta e limita à quantidade ofertada', (t) async {
    final repo = ConviteFalso(
      resumo: resumoAberto(
        disponiveis: 0,
        minha: {
          'papel': 'participante',
          'cotas': 0,
          'fila': {'id': 'f7', 'motivo': 'lotacao', 'estado': 'ofertada', 'posicao': null, 'quantidade': 2, 'oferta_ate': '2026-12-26T19:00:00+00:00'},
          'reaceite_pendente': false,
        },
      ),
    );
    await abrirReserva(t, repo);
    expect(find.textContaining('Vaga da lista de espera'), findsOneWidget);
    await t.tap(find.byKey(const Key('c03-mais')));
    await t.tap(find.byKey(const Key('c03-mais')));
    await t.pump();
    expect(find.text('Total: R\$ 50,00'), findsOneWidget);
    await preencher(t);
    await reservar(t);
    expect(repo.chamadas.where((x) => x.startsWith('aceitarOferta')), ['aceitarOferta:f7:2']);
  });

  testWidgets('C03: oferta da fila leva a versão dos combinados e o "dividida com" (PGX-399)', (t) async {
    final repo = ConviteFalso(
      resumo: resumoAberto(
        disponiveis: 0,
        minha: {
          'papel': 'participante',
          'cotas': 0,
          'fila': {'id': 'f7', 'motivo': 'lotacao', 'estado': 'ofertada', 'posicao': null, 'quantidade': 1, 'oferta_ate': '2026-12-26T19:00:00+00:00'},
          'reaceite_pendente': false,
        },
      ),
    );
    await abrirReserva(t, repo);
    await t.ensureVisible(find.byKey(const Key('c03-dividida')));
    await t.tap(find.byKey(const Key('c03-dividida')));
    await t.pump();
    await t.enterText(find.byKey(const Key('c03-parceiro')), 'Mari');
    await preencher(t);
    await reservar(t);
    final p = repo.pedidos.single;
    expect(p.filaId, 'f7');
    expect(p.versaoCombinados, 1);
    expect(p.divididaCom, 'Mari');
  });

  testWidgets('C03: sucesso mostra o convite para a tela inicial no iPhone', (t) async {
    final c = await abrirReserva(t, ConviteFalso(resumo: resumoAberto()), instalacao: InstalacaoFalsa(ehIos: true));
    await preencher(t);
    await reservar(t);
    expect(find.text('Cotas reservadas'), findsOneWidget);
    expect(find.text('Cota 1'), findsOneWidget);
    expect(find.textContaining('Adicionar à Tela de Início'), findsOneWidget);
    await t.tap(find.text('Ver o Pix'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/bolao/b1/pix/r1');
  });

  testWidgets('C03: bolão fechado não deixa reservar', (t) async {
    await abrirReserva(t, ConviteFalso(resumo: resumoNaoAberto('fechado')));
    expect(find.text('Reservar e ver o Pix'), findsNothing);
    expect(find.text('Este bolão não está aceitando reservas.'), findsOneWidget);
  });

  testWidgets('PGX-427: as caixas de marcação ficam todas do mesmo lado', (t) async {
    await abrirReserva(t, ConviteFalso(resumo: resumoAberto()));
    double x(String chave) => t.getRect(find.descendant(of: find.byKey(Key(chave)), matching: find.byType(Checkbox), matchRoot: true)).left;
    expect(x('c03-18'), x('c03-aceite'));
    if (find.byKey(const Key('c03-dividida')).evaluate().isNotEmpty) expect(x('c03-dividida'), x('c03-aceite'));
  });
}
