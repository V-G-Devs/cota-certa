import 'package:cota_certa/funcionalidades/fechamento/dados/fechamento_repositorio.dart';
import 'package:cota_certa/funcionalidades/fechamento/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/fechamento/estado/fechamento_providers.dart';
import 'package:cota_certa/funcionalidades/fechamento/telas/tela_cancelar_bolao.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _RepoCancelarFalso extends FechamentoRepositorio {
  _RepoCancelarFalso({
    required this.ehOrganizador,
    this.erroCancelar,
    this.estado = 'fechado',
  }) : super((_, _) async => <String, dynamic>{});

  final bool ehOrganizador;
  final String estado;
  Object? erroCancelar;
  String? motivoEnviado;
  final List<String> chaves = [];
  int falhasDeRede = 0;

  @override
  Future<Fechamento> ler(String bolaoId) async => Fechamento(
    estado: estado,
    fase: FaseFechamento.revisao,
    fechaEm: DateTime.utc(2026, 12, 30, 21, 0),
    conciliacaoAte: DateTime.utc(2026, 12, 30, 23, 0),
    seloLimiteEm: DateTime.utc(2026, 12, 31, 1, 0),
    formato: 'so6',
    cotasPagas: 3,
    totalPagoCt: 7500,
    cotasFora: 0,
    ehOrganizador: ehOrganizador,
  );

  @override
  Future<void> cancelar(String bolaoId, String motivo, String chave) async {
    motivoEnviado = motivo;
    chaves.add(chave);
    if (falhasDeRede > 0) {
      falhasDeRede--;
      throw const ErroApp('sem_conexao', 'Sem conexão.');
    }
    if (erroCancelar != null) throw erroCancelar!;
  }
}

Widget _appCancelar(_RepoCancelarFalso repo, {String inicio = '/bolao/b1/cancelar', void Function(GoRouter)? aoCriar}) {
  final router = GoRouter(
    initialLocation: inicio,
    routes: [
      GoRoute(
        path: '/bolao/:id/cancelar',
        builder: (_, st) => TelaCancelarBolao(bolaoId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/devolucoes',
        builder: (_, st) => Scaffold(body: Text('X15_DEVOLUCOES_${st.pathParameters['id']}')),
      ),
      GoRoute(
        path: '/bolao/:id',
        builder: (_, st) => Scaffold(body: Text('PAINEL_${st.pathParameters['id']}')),
      ),
    ],
  );
  aoCriar?.call(router);
  return ProviderScope(
    overrides: [
      fechamentoRepositorioProvider.overrideWithValue(repo),
      fechamentoConectadoProvider.overrideWithValue(true),
    ],
    child: MaterialApp.router(theme: temaCotaCerta(), routerConfig: router),
  );
}

void main() {
  group('TelaCancelarBolao', () {
    testWidgets('motivo vazio mantém botão desabilitado; confirmação dupla vai para X15', (t) async {
      final repo = _RepoCancelarFalso(ehOrganizador: true);
      await t.pumpWidget(_appCancelar(repo));
      await t.pumpAndSettle();

      expect(
        find.text('Todos serão avisados. As devoluções você faz pelo seu banco e registra no app.'),
        findsOneWidget,
      );

      final botaoDesab = t.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Cancelar bolão'),
      );
      expect(botaoDesab.onPressed, isNull);

      await t.enterText(find.byType(TextField), 'Grupo desistiu do bolão');
      await t.pump();

      await t.tap(find.widgetWithText(FilledButton, 'Cancelar bolão'));
      await t.pumpAndSettle();

      // Confirmação dupla
      expect(find.text('Confirmar cancelamento'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Confirmar cancelamento'));
      await t.pumpAndSettle();

      expect(repo.motivoEnviado, 'Grupo desistiu do bolão');
      expect(find.text('X15_DEVOLUCOES_b1'), findsOneWidget);
    });

    testWidgets('erro cancelamento_com_aposta_registrada mostra mensagem traduzida', (t) async {
      final repo = _RepoCancelarFalso(
        ehOrganizador: true,
        erroCancelar: ErroApp(
          'cancelamento_com_aposta_registrada',
          mensagemDoCodigo('cancelamento_com_aposta_registrada'),
        ),
      );
      await t.pumpWidget(_appCancelar(repo));
      await t.pumpAndSettle();

      await t.enterText(find.byType(TextField), 'Mudou de ideia');
      await t.pump();
      await t.tap(find.widgetWithText(FilledButton, 'Cancelar bolão'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Confirmar cancelamento'));
      await t.pumpAndSettle();

      expect(find.text(mensagemDoCodigo('cancelamento_com_aposta_registrada')), findsOneWidget);
    });

    testWidgets('PGX-457: bolão já registrado avisa ao abrir e não mostra o formulário', (t) async {
      final repo = _RepoCancelarFalso(ehOrganizador: true, estado: 'registrado');
      await t.pumpWidget(_appCancelar(repo));
      await t.pumpAndSettle();
      expect(find.textContaining('não pode mais ser cancelado'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Cancelar bolão'), findsNothing);
      expect(find.text('Voltar ao painel'), findsOneWidget);
    });

    testWidgets('não organizador é redirecionado para /bolao/:id', (t) async {
      final repo = _RepoCancelarFalso(ehOrganizador: false);
      await t.pumpWidget(_appCancelar(repo));
      await t.pumpAndSettle();

      expect(find.text('PAINEL_b1'), findsOneWidget);
    });
  
    testWidgets('repetir o cancelamento depois de falha de rede reenvia a mesma chave', (t) async {
      final repo = _RepoCancelarFalso(ehOrganizador: true)..falhasDeRede = 1;
      await t.pumpWidget(_appCancelar(repo));
      await t.pumpAndSettle();

      await t.enterText(find.byType(TextField), 'Grupo desistiu do bolão');
      await t.pump();
      for (var i = 0; i < 2; i++) {
        await t.tap(find.widgetWithText(FilledButton, 'Cancelar bolão'));
        await t.pumpAndSettle();
        await t.tap(find.widgetWithText(FilledButton, 'Confirmar cancelamento'));
        await t.pumpAndSettle();
      }

      expect(repo.chaves, hasLength(2));
      expect(repo.chaves[1], repo.chaves[0], reason: 'o servidor deduplica pela chave');
      expect(find.text('X15_DEVOLUCOES_b1'), findsOneWidget);
    });

    testWidgets('PGX-439: depois de cancelar, o voltar do Android em Devoluções volta ao painel', (t) async {
      final repo = _RepoCancelarFalso(ehOrganizador: true);
      late GoRouter router;
      await t.pumpWidget(_appCancelar(repo, inicio: '/bolao/b1', aoCriar: (r) => router = r));
      await t.pumpAndSettle();
      router.push('/bolao/b1/cancelar');
      await t.pumpAndSettle();

      await t.enterText(find.byType(TextField), 'Grupo desistiu do bolão');
      await t.pump();
      await t.tap(find.widgetWithText(FilledButton, 'Cancelar bolão'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Confirmar cancelamento'));
      await t.pumpAndSettle();
      expect(find.text('X15_DEVOLUCOES_b1'), findsOneWidget);

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('PAINEL_b1'), findsOneWidget);
    });
});
}
