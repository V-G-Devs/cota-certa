import 'package:cota_certa/funcionalidades/inicio/estado/meus_boloes.dart';
import 'package:cota_certa/funcionalidades/numeros/dados/numeros_repositorio.dart';
import 'package:cota_certa/funcionalidades/numeros/estado/numeros_providers.dart';
import 'package:cota_certa/funcionalidades/numeros/telas/tela_sugerir.dart';
import 'package:cota_certa/funcionalidades/pagamentos/estado/pagamentos_providers.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../apoio/app_teste.dart';

// 2026-12-30 18:00 BRT = 2026-12-30 21:00 UTC.
final _prazo = DateTime.utc(2026, 12, 30, 21, 0);

ResumoSugestoes resumoAberto({
  int pessoas = 18,
  int totalDezenas = 108,
  String modo = 'sugestoes',
  List<int>? minhas,
  bool surpresinha = false,
  bool possoSugerir = true,
  List<({int dezena, int votos})>? ranking,
  DateTime? prazo,
}) =>
    ResumoSugestoes(
      pessoas: pessoas,
      totalDezenas: totalDezenas,
      podeAlterarAte: prazo ?? _prazo,
      modo: modo,
      minhas: minhas,
      surpresinha: surpresinha,
      possoSugerir: possoSugerir,
      ranking: ranking,
    );

class RepoNumerosFalso implements NumerosRepositorio {
  RepoNumerosFalso({
    required this.resumo,
    this.erroSalvar,
    this.erroSurpresinha,
    this.erroLer,
  });

  ResumoSugestoes resumo;
  Object? erroSalvar;
  Object? erroSurpresinha;
  Object? erroLer;

  List<int>? salvas;
  int chamadasSurpresinha = 0;

  @override
  Future<ResumoSugestoes> lerResumo(String bolaoId) async {
    if (erroLer != null) throw erroLer!;
    return resumo;
  }

  @override
  Future<ResumoSugestoes> salvar(String bolaoId, List<int> dezenas) async {
    if (erroSalvar != null) throw erroSalvar!;
    salvas = List<int>.from(dezenas);
    resumo = resumoAberto(
      pessoas: resumo.pessoas + (resumo.minhas == null ? 1 : 0),
      totalDezenas: resumo.totalDezenas - (resumo.minhas?.length ?? 0) + dezenas.length,
      minhas: salvas,
      surpresinha: false,
    );
    return resumo;
  }

  @override
  Future<ResumoSugestoes> deixarNoSurpresinha(String bolaoId) async {
    if (erroSurpresinha != null) throw erroSurpresinha!;
    chamadasSurpresinha++;
    resumo = resumoAberto(
      pessoas: resumo.pessoas,
      totalDezenas: resumo.totalDezenas,
      minhas: null,
      surpresinha: true,
    );
    return resumo;
  }
}

BolaoResumo _meuBolao(String papel) => BolaoResumo(
  bolaoId: 'b1',
  nome: 'Bolão da Firma',
  estado: 'aberto',
  papel: papel,
  concursoNome: 'Mega da Virada 2026',
  sorteioPrevistoEm: DateTime.utc(2026, 12, 31),
);

Future<ProviderContainer> _abrirSugerir(
  WidgetTester t, {
  required RepoNumerosFalso repo,
  String rota = '/bolao/b1/sugerir',
  List<dynamic> extras = const [],
}) async {
  t.view.physicalSize = const Size(1080, 3200);
  t.view.devicePixelRatio = 2.0;
  addTearDown(t.view.reset);
  final c = await montarApp(
    t,
    local: rota,
    overrides: [
      ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
      numerosRepositorioProvider.overrideWithValue(repo),
      ...extras,
    ],
  );
  await t.pumpAndSettle();
  return c;
}

void main() {
  group('TelaSugerir (E01)', () {
    testWidgets('bloqueia a sétima dezena e respeita acessibilidade e área de toque >= 44px', (t) async {
      await _abrirSugerir(t, repo: RepoNumerosFalso(resumo: resumoAberto()));

      expect(find.byType(TelaSugerir), findsOneWidget);
      expect(
        find.text('Sugira até 6 dezenas. Ninguém vê as dos outros antes do fechamento.'),
        findsOneWidget,
      );
      expect(find.text('18 pessoas já sugeriram · 108 dezenas'), findsOneWidget);
      expect(find.text('Dá para trocar até 30/12 às 18:00'), findsOneWidget);

      // botão salvar desabilitado com 0 selecionadas
      final botaoSalvar = t.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Salvar minhas dezenas'),
      );
      expect(botaoSalvar.onPressed, isNull);

      for (final d in ['01', '02', '03', '04', '05', '06']) {
        await t.tap(find.text(d));
        await t.pump();
      }
      await t.tap(find.text('07'));
      await t.pump();

      expect(find.text('Já tem 6 dezenas escolhidas'), findsOneWidget);
      expect(find.text('6 de 6'), findsOneWidget);

      // rótulo de acessibilidade e área >= 44 px
      expect(find.bySemanticsLabel('Dezena 06, selecionada'), findsOneWidget);
      expect(find.bySemanticsLabel('Dezena 07'), findsOneWidget);
      final tamanhoBola = t.getSize(find.bySemanticsLabel('Dezena 07'));
      expect(tamanhoBola.width, greaterThanOrEqualTo(44));
      expect(tamanhoBola.height, greaterThanOrEqualTo(44));
    });

    testWidgets('salvar envia as dezenas ordenadas e mostra o prazo', (t) async {
      final repo = RepoNumerosFalso(resumo: resumoAberto());
      await _abrirSugerir(t, repo: repo);

      await t.tap(find.text('03'));
      await t.tap(find.text('01'));
      await t.tap(find.text('02'));
      await t.pump();
      expect(find.text('3 de 6'), findsOneWidget);

      await t.tap(find.widgetWithText(FilledButton, 'Salvar minhas dezenas'));
      await t.pumpAndSettle();

      expect(repo.salvas, [1, 2, 3]);
      expect(find.text('Dezenas salvas. Dá para trocar até 30/12 às 18:00'), findsOneWidget);
    });

    testWidgets('surpresinha chama deixarNoSurpresinha e limpa seleção', (t) async {
      final repo = RepoNumerosFalso(resumo: resumoAberto(minhas: [10, 20]));
      await _abrirSugerir(t, repo: repo);
      expect(find.text('2 de 6'), findsOneWidget);

      await t.tap(find.widgetWithText(OutlinedButton, 'Deixar no surpresinha'));
      await t.pumpAndSettle();

      expect(repo.chamadasSurpresinha, 1);
      expect(find.text('0 de 6'), findsOneWidget);
    });

    testWidgets('cota não paga mostra a mensagem do código', (t) async {
      final repo = RepoNumerosFalso(
        resumo: resumoAberto(),
        erroSalvar: erroDePostgrest(const PostgrestException(message: 'cota_nao_paga', code: 'P0001')),
      );
      await _abrirSugerir(t, repo: repo);

      await t.tap(find.text('10'));
      await t.pump();
      await t.tap(find.widgetWithText(FilledButton, 'Salvar minhas dezenas'));
      await t.pumpAndSettle();

      expect(find.text('Pague sua cota primeiro para sugerir números'), findsOneWidget);
    });

    testWidgets('sem conexão mantém a seleção e pede conexão para salvar', (t) async {
      final repo = RepoNumerosFalso(
        resumo: resumoAberto(),
        erroSalvar: ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao')),
      );
      await _abrirSugerir(t, repo: repo);

      await t.tap(find.text('05'));
      await t.tap(find.text('12'));
      await t.pump();
      await t.tap(find.widgetWithText(FilledButton, 'Salvar minhas dezenas'));
      await t.pumpAndSettle();

      expect(find.text('2 de 6'), findsOneWidget);
      expect(find.textContaining('conexão'), findsOneWidget);
    });

    testWidgets('depois do fechamento mostra grade só leitura e ranking sem nomes', (t) async {
      final repo = RepoNumerosFalso(
        resumo: resumoAberto(
          minhas: [10, 17],
          possoSugerir: false,
          ranking: const [(dezena: 10, votos: 4), (dezena: 17, votos: 3), (dezena: 4, votos: 1)],
        ),
      );
      await _abrirSugerir(t, repo: repo);

      expect(find.text('Ranking do grupo'), findsOneWidget);
      expect(find.text('10 · 4 votos'), findsOneWidget);
      expect(find.text('17 · 3 votos'), findsOneWidget);
      expect(find.text('04 · 1 voto'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Salvar minhas dezenas'), findsNothing);

      // grade só leitura: tocar em 01 não altera seleção
      await t.tap(find.text('01'));
      await t.pump();
      expect(find.bySemanticsLabel('Dezena 10, selecionada'), findsOneWidget);
      expect(find.bySemanticsLabel('Dezena 01, selecionada'), findsNothing);
    });

    testWidgets('RF2: prazo vencido antes do cron mostra que o bolão fechou, não pede pagamento', (t) async {
      // Pago, já sugeriu, fecha_em passou mas o estado ainda é aberto (sem ranking): posso_sugerir = false.
      final repo = RepoNumerosFalso(
        resumo: resumoAberto(
          minhas: [10, 17],
          possoSugerir: false,
          prazo: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
        ),
      );
      await _abrirSugerir(t, repo: repo);

      expect(find.text('O bolão já fechou'), findsOneWidget);
      expect(find.text('Pague sua cota primeiro para sugerir números'), findsNothing);
    });

    testWidgets('sem cota paga e dentro do prazo pede o pagamento', (t) async {
      final repo = RepoNumerosFalso(
        resumo: resumoAberto(
          possoSugerir: false,
          prazo: DateTime.now().toUtc().add(const Duration(days: 1)),
        ),
      );
      await _abrirSugerir(t, repo: repo);

      expect(find.text('Pague sua cota primeiro para sugerir números'), findsOneWidget);
    });

    testWidgets('modo sem sugestões informa que números não vêm de sugestões', (t) async {
      final repo = RepoNumerosFalso(
        resumo: resumoAberto(modo: 'surpresinha', possoSugerir: false),
      );
      await _abrirSugerir(t, repo: repo);

      expect(find.text('Neste bolão os números não vêm de sugestões'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Salvar minhas dezenas'), findsNothing);
    });
  });

  group('PGX-466', () {
    testWidgets('sem a cota paga a grade fica bloqueada, com um aviso e atalho para pagar', (t) async {
      final repo = RepoNumerosFalso(
        resumo: resumoAberto(possoSugerir: false, prazo: DateTime.now().toUtc().add(const Duration(days: 1))),
      );
      final c = await _abrirSugerir(
        t,
        repo: repo,
        extras: [minhaReservaPendenteProvider.overrideWith((ref, id) async => 'r1')],
      );

      await t.tap(find.text('10'));
      await t.pump();
      expect(find.bySemanticsLabel('Dezena 10, selecionada'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Salvar minhas dezenas'), findsNothing);
      expect(find.text('Pague sua cota primeiro para sugerir números'), findsOneWidget);

      await t.tap(find.text('Pagar minha cota'));
      await t.pumpAndSettle();
      expect(rotaAtual(c), '/bolao/b1/pix/r1');
    });

    testWidgets('Voltar do participante leva à transparência', (t) async {
      final c = await _abrirSugerir(
        t,
        repo: RepoNumerosFalso(resumo: resumoAberto()),
        extras: [meusBoloesProvider.overrideWith((_) async => [_meuBolao('participante')])],
      );
      await t.tap(find.byTooltip('Voltar'));
      await t.pumpAndSettle();
      expect(rotaAtual(c), '/bolao/b1/transparencia');
    });

    testWidgets('Voltar do organizador leva ao painel', (t) async {
      final c = await _abrirSugerir(
        t,
        repo: RepoNumerosFalso(resumo: resumoAberto()),
        extras: [meusBoloesProvider.overrideWith((_) async => [_meuBolao('organizador')])],
      );
      await t.tap(find.byTooltip('Voltar'));
      await t.pumpAndSettle();
      expect(rotaAtual(c), '/bolao/b1');
    });
  });

  group('NumerosRepositorio', () {
    test('lerResumo, salvar e deixarNoSurpresinha chamam RPCs esperadas', () async {
      final chamadas = <(String, Map<String, dynamic>)>[];
      final repo = NumerosRepositorio((nome, params) async {
        chamadas.add((nome, params));
        if (nome == 'ler_resumo_sugestoes') {
          return {
            'pessoas_que_sugeriram': 4,
            'total_dezenas': 21,
            'pode_alterar_ate': '2026-12-30T21:00:00Z',
            'modo': 'sugestoes',
            'minha': {
              'dezenas': [6, 10],
              'surpresinha': false,
              'atualizada_em': '2026-12-20T12:00:00Z',
            },
            'posso_sugerir': true,
          };
        }
        return {'dezenas': [6, 10], 'surpresinha': false};
      });

      final r = await repo.salvar('b1', [6, 10]);
      expect(r.pessoas, 4);
      expect(r.minhas, [6, 10]);
      expect(chamadas[0].$1, 'salvar_sugestao');
      expect(chamadas[0].$2, {'p_bolao_id': 'b1', 'p_dezenas': [6, 10], 'p_surpresinha': false});
      expect(chamadas[1].$1, 'ler_resumo_sugestoes');

      await repo.deixarNoSurpresinha('b1');
      expect(chamadas[2].$1, 'salvar_sugestao');
      expect(chamadas[2].$2, {'p_bolao_id': 'b1', 'p_dezenas': null, 'p_surpresinha': true});
    });

    test('traduz erros P0001 da F07 e falha de rede', () async {
      final repo = NumerosRepositorio(
        (_, _) async => throw const PostgrestException(message: 'sugestoes_encerradas', code: 'P0001'),
      );
      await expectLater(
        () => repo.salvar('b1', [1]),
        throwsA(
          isA<ErroApp>()
              .having((e) => e.codigo, 'codigo', 'sugestoes_encerradas')
              .having((e) => e.mensagem, 'mensagem', 'O bolão já fechou'),
        ),
      );

      final repoOffline = NumerosRepositorio((_, _) async => throw Exception('offline'));
      await expectLater(
        () => repoOffline.lerResumo('b1'),
        throwsA(isA<ErroApp>().having((e) => e.codigo, 'codigo', 'sem_conexao')),
      );
    });
  });
}
