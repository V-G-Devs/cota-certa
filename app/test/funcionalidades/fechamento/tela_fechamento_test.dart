import 'package:cota_certa/funcionalidades/fechamento/dados/fechamento_repositorio.dart';
import 'package:cota_certa/funcionalidades/fechamento/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/fechamento/estado/fechamento_providers.dart';
import 'package:cota_certa/funcionalidades/fechamento/telas/tela_fechamento.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

// 2026-12-30 18:00 / 20:00 / 22:00 BRT em UTC.
final _fechaEm = DateTime.utc(2026, 12, 30, 21, 0);
final _conciliacaoAte = DateTime.utc(2026, 12, 30, 23, 0);
final _seloLimiteEm = DateTime.utc(2026, 12, 31, 1, 0);

Fechamento fechamentoRevisao150({
  FaseFechamento fase = FaseFechamento.revisao,
  String formato = 'so6',
  int versao = 3,
  int cotasPagas = 36,
  int totalPagoCt = 90000,
  int jogos = 150,
  int custoCt = 90000,
  int sobraCt = 0,
  List<PreviaJogo>? previa,
  String modoNumeros = 'sugestoes',
  List<List<int>>? jogosManuais,
}) =>
    Fechamento(
      estado: fase == FaseFechamento.selado
          ? 'montado'
          : fase == FaseFechamento.cancelado
          ? 'cancelado'
          : 'fechado',
      fase: fase,
      fechaEm: _fechaEm,
      conciliacaoAte: _conciliacaoAte,
      seloLimiteEm: _seloLimiteEm,
      compromissoSementeHex: '8c7873f3',
      formato: formato,
      cotasPagas: cotasPagas,
      totalPagoCt: totalPagoCt,
      cotasFora: 4,
      ehOrganizador: true,
      modoNumeros: modoNumeros,
      jogosManuais: jogosManuais,
      lista: jogos == 0 && fase == FaseFechamento.semJogos
          ? ListaCandidata(
              id: 'lista-0',
              versao: versao,
              base: 'final',
              jogos: 0,
              custoCt: 0,
              sobraCt: totalPagoCt,
              dezenasSugeridasUsadas: 0,
              previa: const [],
            )
          : ListaCandidata(
              id: 'lista-$versao',
              versao: versao,
              base: fase == FaseFechamento.conciliando ? 'provisoria' : 'final',
              jogos: jogos,
              custoCt: custoCt,
              sobraCt: sobraCt,
              dezenasSugeridasUsadas: 12,
              previa: previa ??
                  const [
                    PreviaJogo(ordem: 1, dezenas: [6, 10, 17, 23, 41, 58]),
                    PreviaJogo(ordem: 2, dezenas: [3, 10, 17, 29, 44, 51]),
                    PreviaJogo(ordem: 3, dezenas: [9, 20, 22, 31, 44, 57]),
                  ],
            ),
    );

class RepoFechamentoFalso implements FechamentoRepositorio {
  RepoFechamentoFalso({
    required this.respostasLer,
    this.erroSelar,
    this.resultadoSelo,
  });

  final List<Fechamento> respostasLer;
  Object? erroSelar;
  ResultadoSelo? resultadoSelo;

  int chamadasLer = 0;
  int chamadasSelar = 0;
  List<List<int>>? jogosManuaisSalvos;
  Object? erroSalvarJogos;
  String? ultimaListaSelada;

  @override
  Future<Fechamento> ler(String bolaoId) async {
    final idx = chamadasLer < respostasLer.length ? chamadasLer : respostasLer.length - 1;
    chamadasLer++;
    return respostasLer[idx];
  }

  @override
  Future<ResultadoSelo> selar(String bolaoId, String listaId) async {
    chamadasSelar++;
    ultimaListaSelada = listaId;
    if (erroSelar != null) {
      final erro = erroSelar!;
      erroSelar = null;
      throw erro;
    }
    return resultadoSelo ??
        ResultadoSelo(
          listaId: listaId,
          hash: 'c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541',
          codigoPublico: 'C028-3EBE',
          seladaEm: DateTime.utc(2026, 12, 30, 23, 4),
          origem: 'manual',
        );
  }

  @override
  Future<void> fechar(String bolaoId) async {}

  @override
  Future<void> salvarJogosManuais(String bolaoId, List<List<int>> jogos) async {
    jogosManuaisSalvos = jogos;
    if (erroSalvarJogos != null) throw erroSalvarJogos!;
  }

  @override
  Future<void> cancelar(String bolaoId, String motivo, String chave) async {}

  @override
  Future<ListaSelada> lerListaSelada(String bolaoId) async {
    throw UnimplementedError();
  }
}

Widget _appComRouter({
  required RepoFechamentoFalso repo,
  bool conectado = true,
  String initialLocation = '/bolao/b1/fechamento',
}) {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/bolao/:id/fechamento',
        builder: (_, st) => TelaFechamento(bolaoId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/selado',
        builder: (_, st) => Scaffold(body: Text('DESTINO_SELADO_${st.pathParameters['id']}')),
      ),
      GoRoute(
        path: '/bolao/:id/cancelar',
        builder: (_, st) => Scaffold(body: Text('DESTINO_CANCELAR_${st.pathParameters['id']}')),
      ),
      GoRoute(
        path: '/bolao/:id',
        builder: (_, _) => const Scaffold(body: Text('PAINEL')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      fechamentoRepositorioProvider.overrideWithValue(repo),
      fechamentoConectadoProvider.overrideWithValue(conectado),
    ],
    child: MaterialApp.router(theme: temaCotaCerta(), routerConfig: router),
  );
}

void main() {
  group('TelaFechamento (E02)', () {
    testWidgets('revisão mostra base, formato e selo automático (D-13.16)', (t) async {
      final repo = RepoFechamentoFalso(respostasLer: [fechamentoRevisao150()]);
      await t.pumpWidget(_appComRouter(repo: repo));
      await t.pumpAndSettle();

      expect(find.text('36 cotas · R\$ 900,00'), findsOneWidget);
      expect(find.text('150 jogos de 6 dezenas · R\$ 900,00 · sobra R\$ 0,00'), findsOneWidget);
      expect(find.text('Selo automático às 22:00'), findsOneWidget);
      expect(find.text('... e mais 147 jogos'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Selar lista e avisar o grupo'), findsOneWidget);
      expect(find.text('Equilibrado'), findsNothing);
    });

    testWidgets('durante as 2 h é prévia e o selo fica desabilitado', (t) async {
      final repo = RepoFechamentoFalso(
        respostasLer: [fechamentoRevisao150(fase: FaseFechamento.conciliando)],
      );
      await t.pumpWidget(_appComRouter(repo: repo));
      await t.pumpAndSettle();

      expect(find.text('Prévia — ainda pode mudar até 20:00'), findsOneWidget);
      final botao = t.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Selar lista e avisar o grupo'),
      );
      expect(botao.onPressed, isNull);
    });

    testWidgets('zero jogos só oferece cancelar (D-13.3)', (t) async {
      final repo = RepoFechamentoFalso(
        respostasLer: [
          fechamentoRevisao150(
            fase: FaseFechamento.semJogos,
            cotasPagas: 1,
            totalPagoCt: 500,
            jogos: 0,
            custoCt: 0,
            sobraCt: 500,
          ),
        ],
      );
      await t.pumpWidget(_appComRouter(repo: repo));
      await t.pumpAndSettle();

      expect(find.text('Selar lista e avisar o grupo'), findsNothing);
      expect(find.text('Cancelar bolão'), findsOneWidget);
    });

    testWidgets('candidata desatualizada recarrega a lista', (t) async {
      final repo = RepoFechamentoFalso(
        respostasLer: [
          fechamentoRevisao150(versao: 3),
          fechamentoRevisao150(versao: 4, jogos: 155),
        ],
        erroSelar: ErroApp('candidata_desatualizada', mensagemDoCodigo('candidata_desatualizada')),
      );
      await t.pumpWidget(_appComRouter(repo: repo));
      await t.pumpAndSettle();

      await t.tap(find.widgetWithText(FilledButton, 'Selar lista e avisar o grupo'));
      await t.pumpAndSettle();

      expect(find.text('Os jogos mudaram. Mostramos a versão nova.'), findsOneWidget);
      expect(repo.chamadasLer, greaterThanOrEqualTo(2));
      expect(find.text('... e mais 152 jogos'), findsOneWidget);
    });

    testWidgets('selo com sucesso navega para /bolao/b1/selado', (t) async {
      final repo = RepoFechamentoFalso(respostasLer: [fechamentoRevisao150()]);
      await t.pumpWidget(_appComRouter(repo: repo));
      await t.pumpAndSettle();

      await t.tap(find.widgetWithText(FilledButton, 'Selar lista e avisar o grupo'));
      await t.pumpAndSettle();

      expect(repo.chamadasSelar, 1);
      expect(repo.ultimaListaSelada, 'lista-3');
      expect(find.text('DESTINO_SELADO_b1'), findsOneWidget);
    });

    testWidgets('depois do corte, com a lista final ainda montando, explica e não sela a provisória', (t) async {
      final provisoria = fechamentoRevisao150(fase: FaseFechamento.conciliando);
      final revisaoSemFinal = Fechamento(
        estado: 'fechado',
        fase: FaseFechamento.revisao,
        fechaEm: provisoria.fechaEm,
        conciliacaoAte: provisoria.conciliacaoAte,
        seloLimiteEm: provisoria.seloLimiteEm,
        compromissoSementeHex: provisoria.compromissoSementeHex,
        formato: provisoria.formato,
        cotasPagas: 37,
        totalPagoCt: 92500,
        cotasFora: 3,
        ehOrganizador: true,
        lista: provisoria.lista,
      );
      final repo = RepoFechamentoFalso(respostasLer: [revisaoSemFinal]);
      await t.pumpWidget(_appComRouter(repo: repo));
      await t.pumpAndSettle();

      expect(
        find.text('Montando os jogos finais com os pagamentos confirmados. Aguarde alguns segundos.'),
        findsOneWidget,
      );
      expect(find.textContaining('150 jogos'), findsNothing);
      final botao = t.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Selar lista e avisar o grupo'),
      );
      expect(botao.onPressed, isNull);
    });

    testWidgets('formato equilibrado mostra texto educativo e sem conexão bloqueia selo', (t) async {
      final repo = RepoFechamentoFalso(
        respostasLer: [fechamentoRevisao150(formato: 'equilibrado', jogos: 96)],
      );
      await t.pumpWidget(_appComRouter(repo: repo, conectado: false));
      await t.pumpAndSettle();

      expect(find.text('A chance de sena por real é a mesma em qualquer formato.'), findsOneWidget);
      expect(find.text('Selar exige conexão'), findsOneWidget);
      final botao = t.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Selar lista e avisar o grupo'),
      );
      expect(botao.onPressed, isNull);
    });
  
    testWidgets('modo Eu escolho: organizador informa os jogos na aba Manual (D-13.1)', (t) async {
      final repo = RepoFechamentoFalso(
        respostasLer: [
          fechamentoRevisao150(modoNumeros: 'manual', jogosManuais: const [[1, 2, 3, 4, 5, 60]]),
        ],
      );
      await t.pumpWidget(_appComRouter(repo: repo));
      await t.pumpAndSettle();

      expect(find.text('Manual'), findsOneWidget);
      final campo = find.byKey(const Key('campo_jogos_manuais'));
      expect(t.widget<TextField>(campo).controller!.text, '01 02 03 04 05 60');

      await t.enterText(campo, '1 2 3 4 5 6\n7, 8, 9, 10, 11, 12, 13\n');
      await t.ensureVisible(find.widgetWithText(FilledButton, 'Salvar jogos'));
      await t.tap(find.widgetWithText(FilledButton, 'Salvar jogos'));
      await t.pumpAndSettle();

      expect(repo.jogosManuaisSalvos, [
        [1, 2, 3, 4, 5, 6],
        [7, 8, 9, 10, 11, 12, 13],
      ]);
      expect(find.text('Jogos salvos. A lista será montada de novo.'), findsOneWidget);
    });

    testWidgets('aba Manual não aparece fora do modo Eu escolho', (t) async {
      final repo = RepoFechamentoFalso(respostasLer: [fechamentoRevisao150()]);
      await t.pumpWidget(_appComRouter(repo: repo));
      await t.pumpAndSettle();

      expect(find.text('Manual'), findsNothing);
      expect(find.byKey(const Key('campo_jogos_manuais')), findsNothing);
    });

    testWidgets('aba Manual explica linha inválida e erro do servidor', (t) async {
      final repo = RepoFechamentoFalso(
        respostasLer: [fechamentoRevisao150(modoNumeros: 'manual', jogosManuais: const [])],
      )..erroSalvarJogos = ErroApp('jogos_repetidos', mensagemDoCodigo('jogos_repetidos'));
      await t.pumpWidget(_appComRouter(repo: repo));
      await t.pumpAndSettle();

      final campo = find.byKey(const Key('campo_jogos_manuais'));
      await t.enterText(campo, '1 2 3 x 5 6');
      await t.ensureVisible(find.widgetWithText(FilledButton, 'Salvar jogos'));
      await t.tap(find.widgetWithText(FilledButton, 'Salvar jogos'));
      await t.pumpAndSettle();
      expect(find.text('Jogo 1: use só números de 01 a 60.'), findsOneWidget);
      expect(repo.jogosManuaisSalvos, isNull);

      await t.enterText(campo, '1 2 3 4 5 6\n1 2 3 4 5 6');
      await t.tap(find.widgetWithText(FilledButton, 'Salvar jogos'));
      await t.pumpAndSettle();
      expect(find.text(mensagemDoCodigo('jogos_repetidos')), findsOneWidget);
    });
});
}
