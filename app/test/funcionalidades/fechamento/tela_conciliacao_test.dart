import 'package:cota_certa/funcionalidades/fechamento/dados/fechamento_repositorio.dart';
import 'package:cota_certa/funcionalidades/fechamento/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/fechamento/estado/fechamento_providers.dart';
import 'package:cota_certa/funcionalidades/fechamento/telas/tela_conciliacao.dart';
import 'package:cota_certa/funcionalidades/pagamentos/dados/pagamentos_repositorio.dart';
import 'package:cota_certa/funcionalidades/pagamentos/estado/pagamentos_providers.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

// 2026-12-30 18:00 / 18:40 / 20:00 / 22:00 BRT em UTC.
final _fechaEm = DateTime.utc(2026, 12, 30, 21, 0);
final _agora1840 = DateTime.utc(2026, 12, 30, 21, 40);
final _conciliacaoAte = DateTime.utc(2026, 12, 30, 23, 0);
final _seloLimiteEm = DateTime.utc(2026, 12, 31, 1, 0);

class _RepoFechamentoX14 extends FechamentoRepositorio {
  _RepoFechamentoX14(this.fechamento) : super((_, _) async => <String, dynamic>{});

  final Fechamento fechamento;

  @override
  Future<Fechamento> ler(String bolaoId) async => fechamento;
}

class _RepoPagamentosFalso extends PagamentosRepositorio {
  _RepoPagamentosFalso() : super((_, _) async => <String, dynamic>{}, (_, _) async => <String, dynamic>{});

  final List<List<Map<String, dynamic>>> chamadasConciliar = [];
  final List<String> chaves = [];
  int falhasDeRede = 0;

  @override
  Future<Map<String, dynamic>> conciliar(
    String bolaoId,
    List<Map<String, dynamic>> itens,
    String chave,
  ) async {
    chamadasConciliar.add(itens);
    chaves.add(chave);
    if (falhasDeRede > 0) {
      falhasDeRede--;
      throw const ErroApp('sem_conexao', 'Sem conexão.');
    }
    return {
      'itens': itens.map((i) => {'ok': true, 'estado': 'confirmado'}).toList(),
    };
  }
}

Widget _appX14({
  required Fechamento fechamento,
  required _RepoPagamentosFalso repoPag,
}) {
  final router = GoRouter(
    initialLocation: '/bolao/b1/conciliacao',
    routes: [
      GoRoute(
        path: '/bolao/:id/conciliacao',
        builder: (_, st) => TelaConciliacao(bolaoId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/fechamento',
        builder: (_, _) => const Scaffold(body: Text('TELA_E02')),
      ),
      GoRoute(
        path: '/bolao/:id/cancelar',
        builder: (_, _) => const Scaffold(body: Text('TELA_CANCELAR')),
      ),
      GoRoute(
        path: '/bolao/:id/pessoas',
        builder: (_, _) => const Scaffold(body: Text('TELA_PESSOAS')),
      ),
      GoRoute(
        path: '/bolao/:id',
        builder: (_, _) => const Scaffold(body: Text('PAINEL')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      fechamentoRepositorioProvider.overrideWithValue(_RepoFechamentoX14(fechamento)),
      pagamentosRepositorioProvider.overrideWithValue(repoPag),
      fechamentoConectadoProvider.overrideWithValue(true),
    ],
    child: MaterialApp.router(theme: temaCotaCerta(), routerConfig: router),
  );
}

Fechamento _semVerificacoes(FaseFechamento fase, int informados) => Fechamento(
  estado: fase == FaseFechamento.aberto ? 'aberto' : 'fechado',
  fase: fase,
  fechaEm: _fechaEm,
  conciliacaoAte: _conciliacaoAte,
  seloLimiteEm: _seloLimiteEm,
  agoraServidor: DateTime.utc(2026, 12, 29, 12),
  formato: 'so6',
  cotasPagas: 3,
  totalPagoCt: 7500,
  cotasFora: 0,
  ehOrganizador: true,
  pendentesConfirmacao: informados,
  verificacoesPendentes: const [],
);

void main() {
  group('PGX-454: pagamentos informados antes do corte', () {
    testWidgets('bolão aberto não diz prazo encerrado e leva aos informados em Pessoas', (t) async {
      await t.pumpWidget(_appX14(fechamento: _semVerificacoes(FaseFechamento.aberto, 3), repoPag: _RepoPagamentosFalso()));
      await t.pumpAndSettle();

      expect(find.textContaining('Prazo de confirmação encerrado'), findsNothing);
      expect(find.text('Nenhum pagamento pendente agora.'), findsNothing);
      expect(find.text('3 pagamentos informados aguardando confirmação'), findsOneWidget);
      await t.tap(find.text('Confirmar em Pessoas e pagamentos'));
      await t.pumpAndSettle();
      expect(find.text('TELA_PESSOAS'), findsOneWidget);
    });

    testWidgets('na conciliação, 1 informado aparece no singular', (t) async {
      await t.pumpWidget(_appX14(fechamento: _semVerificacoes(FaseFechamento.conciliando, 1), repoPag: _RepoPagamentosFalso()));
      await t.pumpAndSettle();
      expect(find.text('1 pagamento informado aguardando confirmação'), findsOneWidget);
      expect(find.text('Nenhum pagamento pendente agora.'), findsNothing);
    });

    testWidgets('sem informados, mantém o vazio', (t) async {
      await t.pumpWidget(_appX14(fechamento: _semVerificacoes(FaseFechamento.aberto, 0), repoPag: _RepoPagamentosFalso()));
      await t.pumpAndSettle();
      expect(find.text('Nenhum pagamento pendente agora.'), findsOneWidget);
      expect(find.textContaining('Prazo de confirmação encerrado'), findsNothing);
    });
  });

  group('TelaConciliacao (X14)', () {
    testWidgets('às 18:40 com corte 20:00 mostra conta regressiva, chave antiga e confirma', (t) async {
      final repoPag = _RepoPagamentosFalso();
      final fechamento = Fechamento(
        estado: 'fechado',
        fase: FaseFechamento.conciliando,
        fechaEm: _fechaEm,
        conciliacaoAte: _conciliacaoAte,
        seloLimiteEm: _seloLimiteEm,
        agoraServidor: _agora1840,
        formato: 'so6',
        cotasPagas: 34,
        totalPagoCt: 85000,
        cotasFora: 2,
        ehOrganizador: true,
        pendentesConfirmacao: 1,
        verificacoesPendentes: const [
          VerificacaoPendente(
            pagamentoId: 'p1',
            reservaId: 'r1',
            nomeCurto: 'Ana Silva',
            valorCt: 2500,
            chaveAntigaMascara: '••••4321',
            estado: 'informado',
          ),
        ],
      );

      await t.pumpWidget(_appX14(fechamento: fechamento, repoPag: repoPag));
      await t.pumpAndSettle();

      expect(find.text('Faltam 1h20 para confirmar'), findsOneWidget);
      expect(
        find.text(
          'Quem não for confirmado até 20:00 fica de fora; se pagou, você devolve pelo seu banco e registra no app',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('chave antiga (••••4321)'), findsOneWidget);

      await t.tap(find.widgetWithText(FilledButton, 'Confirmar'));
      await t.pumpAndSettle();

      expect(repoPag.chamadasConciliar.length, 1);
      expect(repoPag.chamadasConciliar.first.first['decisao'], 'confirmar');
      expect(repoPag.chamadasConciliar.first.first['pagamento_id'], 'p1');
    });

    testWidgets('em fase revisao mostra Pendências de verificação e Achei o Pix envia achei_pix', (t) async {
      final repoPag = _RepoPagamentosFalso();
      final fechamento = Fechamento(
        estado: 'fechado',
        fase: FaseFechamento.revisao,
        fechaEm: _fechaEm,
        conciliacaoAte: _conciliacaoAte,
        seloLimiteEm: _seloLimiteEm,
        agoraServidor: DateTime.utc(2026, 12, 30, 23, 15),
        formato: 'so6',
        cotasPagas: 36,
        totalPagoCt: 90000,
        cotasFora: 2,
        ehOrganizador: true,
        verificacoesPendentes: const [
          VerificacaoPendente(
            pagamentoId: 'p1',
            reservaId: 'r1',
            nomeCurto: 'Bruno Souza',
            valorCt: 2500,
          ),
          VerificacaoPendente(
            pagamentoId: 'p2',
            reservaId: 'r2',
            nomeCurto: 'Caio Lima',
            valorCt: 2500,
          ),
        ],
      );

      await t.pumpWidget(_appX14(fechamento: fechamento, repoPag: repoPag));
      await t.pumpAndSettle();

      expect(find.text('Pendências de verificação'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Achei o Pix').first);
      await t.pumpAndSettle();

      expect(repoPag.chamadasConciliar.length, 1);
      expect(repoPag.chamadasConciliar.first.first['decisao'], 'achei_pix');
      expect(repoPag.chamadasConciliar.first.first['pagamento_id'], 'p1');
      expect(find.text('Pix registrado para devolução. Acompanhe em Devoluções.'), findsOneWidget);
      expect(find.textContaining('X15'), findsNothing);
    });

    testWidgets('co-organizador vê aviso de que só o organizador confirma pagamentos', (t) async {
      final repoPag = _RepoPagamentosFalso();
      final fechamento = Fechamento(
        estado: 'fechado',
        fase: FaseFechamento.conciliando,
        fechaEm: _fechaEm,
        conciliacaoAte: _conciliacaoAte,
        seloLimiteEm: _seloLimiteEm,
        agoraServidor: _agora1840,
        formato: 'so6',
        cotasPagas: 34,
        totalPagoCt: 85000,
        cotasFora: 2,
        ehOrganizador: false,
      );

      await t.pumpWidget(_appX14(fechamento: fechamento, repoPag: repoPag));
      await t.pumpAndSettle();

      expect(find.text('Só o organizador confirma pagamentos'), findsOneWidget);
      expect(find.text('Confirmar'), findsNothing);
    });
  
    testWidgets('repetir Confirmar depois de falha de rede reenvia a mesma chave', (t) async {
      final repoPag = _RepoPagamentosFalso()..falhasDeRede = 1;
      final fechamento = Fechamento(
        estado: 'fechado',
        fase: FaseFechamento.conciliando,
        fechaEm: _fechaEm,
        conciliacaoAte: _conciliacaoAte,
        seloLimiteEm: _seloLimiteEm,
        agoraServidor: _agora1840,
        formato: 'so6',
        cotasPagas: 34,
        totalPagoCt: 85000,
        cotasFora: 2,
        ehOrganizador: true,
        pendentesConfirmacao: 2,
        verificacoesPendentes: const [
          VerificacaoPendente(pagamentoId: 'p1', reservaId: 'r1', nomeCurto: 'Ana Silva', valorCt: 2500, estado: 'informado'),
          VerificacaoPendente(pagamentoId: 'p2', reservaId: 'r2', nomeCurto: 'Bruno Souza', valorCt: 2500, estado: 'informado'),
        ],
      );
      await t.pumpWidget(_appX14(fechamento: fechamento, repoPag: repoPag));
      await t.pumpAndSettle();

      await t.tap(find.widgetWithText(FilledButton, 'Confirmar').first);
      await t.pumpAndSettle();
      expect(find.text('Sem conexão.'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Confirmar').first);
      await t.pumpAndSettle();
      await t.ensureVisible(find.widgetWithText(FilledButton, 'Confirmar').last);
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Confirmar').last);
      await t.pumpAndSettle();

      expect(repoPag.chaves, hasLength(3));
      expect(repoPag.chaves[1], repoPag.chaves[0], reason: 'o servidor deduplica pela chave');
      expect(repoPag.chaves[2], isNot(repoPag.chaves[0]), reason: 'outro pagamento é outra ação');
    });
});
}
