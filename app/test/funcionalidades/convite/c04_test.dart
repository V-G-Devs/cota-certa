// C04: bolão lotado (lista de espera) ou com aprovação (pedido). Mostrado por C02 no lugar do convite.
import 'package:cota_certa/funcionalidades/convite/dados/convite_repositorio.dart';
import 'package:cota_certa/funcionalidades/convite/estado/reserva_pendente_provider.dart';
import 'package:cota_certa/nucleo/relogio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';
import 'apoio_convite.dart';

Future<ProviderContainer> abrir(WidgetTester t, ConviteFalso repo, {bool logado = true}) async {
  t.view.physicalSize = const Size(1080, 2600);
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  final c = await montarApp(
    t,
    overrides: [
      ...overridesDeConta(sessao: logado ? sessaoDeTeste() : null, conta: logado ? contaDeTeste() : null),
      conviteRepositorioProvider.overrideWithValue(repo),
      agoraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 26, 13)),
    ],
    local: '/b/FIRMA7KQ2',
  );
  await t.pumpAndSettle();
  return c;
}

Map<String, dynamic> minha({int cotas = 0, Map<String, dynamic>? fila, bool liberada = false}) =>
    {'papel': 'participante', 'cotas': cotas, 'fila': fila, 'entrada_liberada': liberada, 'reaceite_pendente': false};

Future<void> preencher(WidgetTester t) async {
  await t.enterText(find.byKey(const Key('c04-nome')), 'Ana Paula');
  await t.tap(find.byKey(const Key('c04-18')));
  await t.tap(find.byKey(const Key('c04-aceite')));
  await t.pump();
}

Future<void> tocar(WidgetTester t, String texto) async {
  await t.ensureVisible(find.text(texto));
  await t.tap(find.text(texto));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('lotado: entrar na fila mostra a posição', (t) async {
    final repo = ConviteFalso(
      resumo: resumoAberto(reservadas: 40),
      fila: const EntradaFila(filaId: 'f3', motivo: 'lotacao', posicao: 3),
    );
    await abrir(t, repo);
    expect(find.text('Bolão lotado (40 de 40)'), findsOneWidget);
    expect(find.text('Quero participar'), findsNothing);
    await preencher(t);
    await tocar(t, 'Entrar na lista de espera');
    expect(repo.chamadas, contains('entrarFila:1'));
    expect(find.text('Você é o 3º da fila — avisaremos se liberar vaga'), findsOneWidget);
  });

  testWidgets('lotado: sem os aceites não entra na fila', (t) async {
    final repo = ConviteFalso(resumo: resumoAberto(reservadas: 40));
    await abrir(t, repo);
    await tocar(t, 'Entrar na lista de espera');
    expect(find.text('Marque os dois aceites para continuar.'), findsOneWidget);
    expect(repo.chamadas.where((c) => c.startsWith('entrarFila')), isEmpty);
  });

  testWidgets('aprovação: pedido enviado ao organizador', (t) async {
    final repo = ConviteFalso(
      resumo: resumoAberto(reservadas: 2, exigeAprovacao: true),
      fila: const EntradaFila(filaId: 'f4', motivo: 'aprovacao'),
    );
    await abrir(t, repo);
    expect(find.text('Pede aprovação'), findsOneWidget);
    expect(find.text('O organizador vai ver só seu nome e celular para aprovar.'), findsOneWidget);
    await preencher(t);
    await tocar(t, 'Pedir para participar');
    expect(find.text('Pedido enviado ao Carlos A.'), findsOneWidget);
  });

  testWidgets('PGX-467: lotado com aprovação avisa que lotou e explica a fila depois da aprovação', (t) async {
    final repo = ConviteFalso(
      resumo: resumoAberto(reservadas: 40, exigeAprovacao: true),
      fila: const EntradaFila(filaId: 'f5', motivo: 'aprovacao'),
    );
    await abrir(t, repo);
    expect(find.text('Bolão lotado (40 de 40)'), findsOneWidget);
    expect(find.text('Pede aprovação'), findsNothing);
    expect(
      find.text(
        'Todas as cotas estão reservadas e este bolão pede aprovação. Peça para participar: '
        'se o organizador aprovar, você entra na fila de espera.',
      ),
      findsOneWidget,
    );
    await preencher(t);
    await tocar(t, 'Pedir para participar');
    expect(find.text('Pedido enviado ao Carlos A.'), findsOneWidget);
  });

  testWidgets('aprovação: pedido aberto mostra que está aguardando', (t) async {
    await abrir(
      t,
      ConviteFalso(
        resumo: resumoAberto(
          exigeAprovacao: true,
          minha: minha(fila: {'id': 'f4', 'motivo': 'aprovacao', 'estado': 'aguardando', 'posicao': null, 'quantidade': 1, 'oferta_ate': null}),
        ),
      ),
    );
    expect(find.text('Pedido enviado ao Carlos A.'), findsOneWidget);
    expect(find.text('Pedir para participar'), findsNothing);
  });

  testWidgets('aprovação: recusado', (t) async {
    await abrir(
      t,
      ConviteFalso(
        resumo: resumoAberto(
          exigeAprovacao: true,
          minha: minha(fila: {'id': 'f4', 'motivo': 'aprovacao', 'estado': 'recusada', 'posicao': null, 'quantidade': 1, 'oferta_ate': null}),
        ),
      ),
    );
    expect(find.text('O organizador recusou o pedido.'), findsOneWidget);
    expect(find.text('Pedir para participar'), findsNothing);
  });

  testWidgets('aprovação concedida volta ao convite normal', (t) async {
    await abrir(
      t,
      ConviteFalso(
        resumo: resumoAberto(
          exigeAprovacao: true,
          minha: minha(
            fila: {'id': 'f4', 'motivo': 'aprovacao', 'estado': 'aprovada', 'posicao': null, 'quantidade': 1, 'oferta_ate': null},
            liberada: true,
          ),
        ),
      ),
    );
    expect(find.text('Quero participar'), findsOneWidget);
  });

  testWidgets('aprovada que entrou na fila por lotação recebe a oferta e reserva (PGX-399)', (t) async {
    final c = await abrir(
      t,
      ConviteFalso(
        resumo: resumoAberto(
          reservadas: 38,
          disponiveis: 0,
          exigeAprovacao: true,
          minha: minha(
            fila: {'id': 'f5', 'motivo': 'lotacao', 'estado': 'ofertada', 'posicao': null, 'quantidade': 1, 'oferta_ate': '2026-12-26T19:00:00+00:00'},
            liberada: true,
          ),
        ),
      ),
    );
    expect(find.text('Pede aprovação'), findsNothing);
    expect(find.textContaining('Abriu vaga para você'), findsOneWidget);
    await tocar(t, 'Reservar agora');
    expect(rotaAtual(c), '/b/FIRMA7KQ2/reservar');
  });

  testWidgets('quem já reservou antes da aprovação ser ligada volta ao convite normal (PGX-399)', (t) async {
    await abrir(
      t,
      ConviteFalso(resumo: resumoAberto(reservadas: 2, exigeAprovacao: true, minha: minha(liberada: true))),
    );
    expect(find.text('Quero participar'), findsOneWidget);
    expect(find.text('Pede aprovação'), findsNothing);
  });

  testWidgets('já na fila mostra a posição atual', (t) async {
    await abrir(
      t,
      ConviteFalso(
        resumo: resumoAberto(
          reservadas: 40,
          minha: minha(fila: {'id': 'f2', 'motivo': 'lotacao', 'estado': 'aguardando', 'posicao': 2, 'quantidade': 1, 'oferta_ate': null}),
        ),
      ),
    );
    expect(find.text('Você é o 2º da fila — avisaremos se liberar vaga'), findsOneWidget);
  });

  testWidgets('oferta ativa leva a reservar', (t) async {
    final c = await abrir(
      t,
      ConviteFalso(
        resumo: resumoAberto(
          reservadas: 38,
          disponiveis: 0,
          minha: minha(fila: {'id': 'f2', 'motivo': 'lotacao', 'estado': 'ofertada', 'posicao': null, 'quantidade': 2, 'oferta_ate': '2026-12-26T19:00:00+00:00'}),
        ),
      ),
    );
    expect(find.textContaining('Abriu vaga para você'), findsOneWidget);
    await tocar(t, 'Reservar agora');
    expect(rotaAtual(c), '/b/FIRMA7KQ2/reservar');
  });

  testWidgets('sem sessão guarda o pedido da fila e passa pelo login', (t) async {
    final repo = ConviteFalso(resumo: resumoAberto(reservadas: 40));
    final c = await abrir(t, repo, logado: false);
    await preencher(t);
    await tocar(t, 'Entrar na lista de espera');
    expect(rotaAtual(c), '/entrar?redirectTo=%2Fb%2FFIRMA7KQ2');
    expect(c.read(filaPendenteProvider)?.nome, 'Ana Paula');
    expect(repo.chamadas.where((x) => x.startsWith('entrarFila')), isEmpty);
  });

  testWidgets('PGX-427: as caixas de marcação ficam do mesmo lado', (t) async {
    await abrir(t, ConviteFalso(resumo: resumoAberto(reservadas: 40)));
    double x(String chave) => t.getRect(find.descendant(of: find.byKey(Key(chave)), matching: find.byType(Checkbox), matchRoot: true)).left;
    expect(x('c04-18'), x('c04-aceite'));
  });
}
