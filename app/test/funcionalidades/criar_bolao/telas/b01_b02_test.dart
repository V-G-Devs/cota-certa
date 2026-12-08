// B01 (nome, concurso, cor) e B02 (cotas e simulação local).
import 'package:cota_certa/funcionalidades/criar_bolao/estado/criar_bolao_provider.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../apoio/app_teste.dart';
import '../apoio.dart';

FilledButton _botao(WidgetTester t, String chave) => t.widget<FilledButton>(find.byKey(Key(chave)));

void main() {
  group('B01', () {
    testWidgets('Continuar só habilita com 3 letras', (t) async {
      await abrirAssistente(t, rota: '/bolao/novo/nome', repo: RepoFalso());
      expect(find.text('Passo 1 de 4'), findsOneWidget);
      await t.enterText(find.byKey(const Key('b01-nome')), 'Ab');
      await t.pump();
      expect(_botao(t, 'b01-continuar').onPressed, isNull);
      await t.enterText(find.byKey(const Key('b01-nome')), 'Bolão da Firma 2026');
      await t.pump();
      expect(_botao(t, 'b01-continuar').onPressed, isNotNull);
    });

    testWidgets('mostra o concurso, as 4 cores e não oferece repetir bolão', (t) async {
      await abrirAssistente(t, rota: '/bolao/novo/nome', repo: RepoFalso());
      expect(find.text('Mega da Virada 2026'), findsOneWidget);
      for (final cor in ['Floresta', 'Esmeralda', 'Ouro', 'Menta']) {
        expect(find.text(cor), findsOneWidget, reason: cor);
      }
      expect(find.textContaining('Repetir'), findsNothing);
    });

    testWidgets('primeiro Continuar chama criar e abre B02 com o rascunho', (t) async {
      final repo = RepoFalso(criarDevolve: (bolaoId: 'b1', codigo: 'FIRMA7KQ2'));
      final c = await abrirAssistente(t, rota: '/bolao/novo/nome', repo: repo);
      await t.enterText(find.byKey(const Key('b01-nome')), 'Bolão da Firma 2026');
      await t.pump();
      await t.tap(find.byKey(const Key('b01-continuar')));
      await t.pumpAndSettle();
      expect(repo.chamadas, ['criar']);
      expect(repo.chavesCriar.single.length, greaterThanOrEqualTo(8));
      expect(find.text('Passo 2 de 4'), findsOneWidget);
      expect(rotaAtual(c), '/bolao/novo/cotas?rascunho=b1');
    });

    testWidgets('voltando com rascunho, Continuar edita em vez de criar', (t) async {
      final repo = RepoFalso();
      await abrirAssistente(t, rota: '/bolao/novo/nome?rascunho=b1', repo: repo);
      expect(find.widgetWithText(TextField, 'Bolão da Firma 2026'), findsOneWidget);
      await t.enterText(find.byKey(const Key('b01-nome')), 'Bolão da Firma');
      await t.tap(find.byKey(const Key('b01-continuar')));
      await t.pumpAndSettle();
      expect(repo.chamadas, ['editar']);
      expect(repo.camposEditados.single, {'nome': 'Bolão da Firma', 'cor': 'floresta'});
    });

    testWidgets('sem conexão: mostra o erro e mantém o nome', (t) async {
      final repo = RepoFalso(editarLanca: (_) => ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao')));
      final c = await abrirAssistente(t, rota: '/bolao/novo/nome?rascunho=b1', repo: repo);
      await t.enterText(find.byKey(const Key('b01-nome')), 'Bolão novo');
      await t.tap(find.byKey(const Key('b01-continuar')));
      await t.pumpAndSettle();
      expect(find.text(mensagemDoCodigo('sem_conexao')), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Bolão novo'), findsOneWidget);
      expect(rotaAtual(c), '/bolao/novo/nome?rascunho=b1');
    });
  });

  group('B02', () {
    testWidgets('padrão mostra 166 jogos e sobra de R\$ 4,00', (t) async {
      await abrirAssistente(t, rota: '/bolao/novo/cotas?rascunho=b1', repo: RepoFalso());
      expect(find.text('Passo 2 de 4'), findsOneWidget);
      expect(find.textContaining('166 jogos'), findsOneWidget);
      expect(find.textContaining('R\$ 4,00'), findsOneWidget);
      expect(find.text('Jogos com mais dezenas não aumentam a chance por real'), findsOneWidget);
    });

    testWidgets('R\$ 1,00 x 5 cotas bloqueia Continuar', (t) async {
      await abrirAssistente(t, rota: '/bolao/novo/cotas?rascunho=b1', repo: RepoFalso());
      await t.enterText(find.byKey(const Key('b02-valor-livre')), '1,00');
      await t.pump();
      await t.enterText(find.byKey(const Key('b02-cotas')), '5');
      await t.pump();
      expect(_botao(t, 'b02-continuar').onPressed, isNull);
      expect(find.text(mensagemDoCodigo('arrecadacao_insuficiente')), findsOneWidget);
    });

    testWidgets('PGX-468: quantidade acima do máximo trava no máximo e avisa', (t) async {
      await abrirAssistente(t, rota: '/bolao/novo/cotas?rascunho=b1', repo: RepoFalso());
      await t.enterText(find.byKey(const Key('b02-cotas')), '99990');
      await t.pump();
      expect(t.widget<TextField>(find.byKey(const Key('b02-cotas'))).controller!.text, '100');
      expect(find.text('O máximo é 100 cotas.'), findsOneWidget);
    });

    testWidgets('PGX-468: valor da cota acima do teto bloqueia Continuar', (t) async {
      await abrirAssistente(t, rota: '/bolao/novo/cotas?rascunho=b1', repo: RepoFalso());
      await t.enterText(find.byKey(const Key('b02-valor-livre')), '9.999.999,99');
      await t.pump();
      expect(_botao(t, 'b02-continuar').onPressed, isNull);
      expect(find.text('A cota pode ser de até R\$ 1.000,00.'), findsOneWidget);
    });

    testWidgets('PGX-468: pelos jogos com número absurdo bloqueia Continuar', (t) async {
      await abrirAssistente(t, rota: '/bolao/novo/cotas?rascunho=b1', repo: RepoFalso());
      await t.tap(find.text('Pelos jogos'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('b02-jogos-alvo')), '166666666');
      await t.pump();
      expect(_botao(t, 'b02-continuar').onPressed, isNull);
      expect(find.text('A cota pode ser de até R\$ 1.000,00.'), findsOneWidget);
    });

    testWidgets('chip R\$ 10 muda a simulação na hora', (t) async {
      await abrirAssistente(t, rota: '/bolao/novo/cotas?rascunho=b1', repo: RepoFalso());
      await t.tap(find.text('R\$ 10'));
      await t.pump();
      // 1000 x 40 = 40000 → 66 jogos de R$ 6,00, sobra R$ 4,00
      expect(find.textContaining('66 jogos'), findsOneWidget);
      expect(find.textContaining('R\$ 400,00'), findsOneWidget);
    });

    testWidgets('aba Pelos jogos calcula a cota', (t) async {
      await abrirAssistente(t, rota: '/bolao/novo/cotas?rascunho=b1', repo: RepoFalso());
      await t.tap(find.text('Pelos jogos'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('b02-jogos-alvo')), '100');
      await t.pump();
      // 100 x 600 / 40 = 1500
      expect(find.textContaining('R\$ 15,00'), findsWidgets);
    });

    testWidgets('Continuar salva cota, cotas e máximo e abre o passo 3', (t) async {
      final repo = RepoFalso();
      final c = await abrirAssistente(t, rota: '/bolao/novo/cotas?rascunho=b1', repo: repo);
      await t.tap(find.byKey(const Key('b02-cotas-mais')));
      await t.pump();
      await t.ensureVisible(find.byKey(const Key('b02-continuar')));
      await t.tap(find.byKey(const Key('b02-continuar')));
      await t.pumpAndSettle();
      expect(repo.camposEditados.single, {'cota_ct': 2500, 'total_cotas': 41, 'max_por_pessoa': 4});
      expect(rotaAtual(c), '/bolao/novo/pagamento?rascunho=b1');
    });

    testWidgets('erro ao salvar mantém os valores', (t) async {
      final repo = RepoFalso(editarLanca: (_) => ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao')));
      final c = await abrirAssistente(t, rota: '/bolao/novo/cotas?rascunho=b1', repo: repo);
      await t.tap(find.text('R\$ 50'));
      await t.pump();
      await t.ensureVisible(find.byKey(const Key('b02-continuar')));
      await t.tap(find.byKey(const Key('b02-continuar')));
      await t.pumpAndSettle();
      expect(find.text(mensagemDoCodigo('sem_conexao')), findsOneWidget);
      expect(rotaAtual(c), '/bolao/novo/cotas?rascunho=b1');
      expect(find.textContaining('R\$ 2.000,00'), findsWidgets); // 5000 x 40
    });

    testWidgets('rascunho que não carrega mostra erro com Tentar novamente', (t) async {
      await abrirAssistente(t, rota: '/bolao/novo/cotas?rascunho=b1', repo: _RepoQueFalha());
      expect(find.text(mensagemDoCodigo('sem_conexao')), findsOneWidget);
      expect(find.text('Tentar novamente'), findsOneWidget);
    });
  });
  group('rotas', () {
    testWidgets('cotas sem rascunho volta ao passo 1', (t) async {
      final c = await abrirAssistente(t, rota: '/bolao/novo/cotas', repo: RepoFalso());
      expect(rotaAtual(c), '/bolao/novo/nome');
      expect(find.text('Passo 1 de 4'), findsOneWidget);
    });

    testWidgets('sem login, o assistente pede para entrar e volta depois', (t) async {
      final c = await montarApp(
        t,
        overrides: [...overridesDeConta(), criarBolaoRepositorioProvider.overrideWithValue(RepoFalso())],
        local: '/bolao/novo/nome',
      );
      await t.pumpAndSettle();
      expect(rotaAtual(c), '/entrar?redirectTo=%2Fbolao%2Fnovo%2Fnome');
    });

    testWidgets('voltar do passo 2 abre o passo 1 com o rascunho', (t) async {
      final c = await abrirAssistente(t, rota: '/bolao/novo/cotas?rascunho=b1', repo: RepoFalso());
      await t.tap(find.byTooltip('Voltar'));
      await t.pumpAndSettle();
      expect(rotaAtual(c), '/bolao/novo/nome?rascunho=b1');
    });
  });
}

class _RepoQueFalha extends RepoFalso {
  @override
  Future<Never> ler(String bolaoId) async => throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
}
