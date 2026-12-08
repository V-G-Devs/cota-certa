// B03 (chave, prazo, Pix de teste), B05 (combinados e publicar) e B06 (compartilhar).
import 'package:cota_certa/funcionalidades/criar_bolao/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/inicio/dados/inicio_repositorio.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/rotas.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../apoio/app_teste.dart';
import '../apoio.dart';
import '../../inicio/inicio_tela_test.dart' show RepoInicioFalso;

const _chave = {'tipo': 'cpf', 'mascara': '***.982.247-**', 'nome_recebedor': 'Carlos A. Silva'};
const _combinados = [
  'O prêmio é dividido por cota paga.',
  'Prêmio pequeno também é dividido.',
  'Centavos pelo maior resto, desempate pelo número da cota.',
  'Desistência com devolução até o fechamento.',
  'Só entra no jogo a cota com pagamento confirmado até 2 h depois do fechamento.',
  'O app monta os jogos no fechamento. Se o organizador não selar até 30/12 22:00, o app sela sozinho.',
  'O prêmio vale só para os jogos registrados.',
  'As regras travam no primeiro pagamento confirmado.',
  'O organizador não cobra taxa.',
  'O Cota Certa não recebe dinheiro nem registra apostas. O pagamento é direto ao organizador.',
];

Future<void> _tocar(WidgetTester t, String chave) async {
  await t.ensureVisible(find.byKey(Key(chave)));
  await t.tap(find.byKey(Key(chave)));
  await t.pumpAndSettle();
}

void main() {
  group('B03', () {
    testWidgets('mostra o aviso do dinheiro, o modo Simples e o selo calculado', (t) async {
      await abrirAssistente(t, rota: '/bolao/novo/pagamento?rascunho=b1', repo: RepoFalso());
      expect(find.text('Passo 3 de 4'), findsOneWidget);
      expect(find.textContaining('O dinheiro vai direto para você por Pix. O Cota Certa não toca no dinheiro.'),
          findsOneWidget);
      expect(find.text('Padrão para a Virada, sem taxa'), findsOneWidget);
      expect(find.textContaining('Automático'), findsNothing);
      expect(find.textContaining('A chave fica travada no bolão'), findsOneWidget);
      expect(
        find.text('Depois do fechamento você tem 2h para marcar quem pagou. O que não estiver confirmado fica de fora.'),
        findsOneWidget,
      );
      expect(find.text('Selo automático às 22:00'), findsOneWidget);
    });

    testWidgets('salva chave, nome e fechamento e abre o passo 4', (t) async {
      final repo = RepoFalso();
      final c = await abrirAssistente(t, rota: '/bolao/novo/pagamento?rascunho=b1', repo: repo);
      await t.enterText(find.byKey(const Key('b03-chave')), '529.982.247-25');
      await t.enterText(find.byKey(const Key('b03-nome-recebedor')), 'Carlos A. Silva');
      await t.pump();
      await _tocar(t, 'b03-continuar');
      expect(repo.camposEditados.single, {
        'modo_pix': 'simples',
        'fecha_em': '2026-12-30T21:00:00.000Z',
        'chave_pix_tipo': 'cpf',
        'chave_pix': '529.982.247-25',
        'nome_recebedor': 'Carlos A. Silva',
      });
      expect(rotaAtual(c), '/bolao/novo/combinados?rascunho=b1');
    });

    testWidgets('fechamento 20:01 mostra erro do servidor e não avança', (t) async {
      final repo = RepoFalso(
        rascunho: rascunhoDeTeste(chavePix: _chave),
        editarLanca: (campos) => campos['fecha_em'] == '2026-12-30T23:01:00.000Z'
            ? ErroApp('fechamento_apos_maximo', mensagemDoCodigo('fechamento_apos_maximo'))
            : null,
      );
      final c = await abrirAssistente(t, rota: '/bolao/novo/pagamento?rascunho=b1', repo: repo);
      await t.enterText(find.byKey(const Key('b03-fechamento-hora')), '20:01');
      await t.pump();
      expect(find.text('Selo automático às 00:01'), findsOneWidget);
      await _tocar(t, 'b03-continuar');
      expect(find.text('O fechamento passou do horário máximo.'), findsOneWidget);
      expect(rotaAtual(c), '/bolao/novo/pagamento?rascunho=b1');
    });

    testWidgets('hora inválida bloqueia Continuar', (t) async {
      await abrirAssistente(
        t,
        rota: '/bolao/novo/pagamento?rascunho=b1',
        repo: RepoFalso(rascunho: rascunhoDeTeste(chavePix: _chave)),
      );
      await t.enterText(find.byKey(const Key('b03-fechamento-hora')), '25:00');
      await t.pump();
      expect(t.widget<FilledButton>(find.byKey(const Key('b03-continuar'))).onPressed, isNull);
    });

    testWidgets('chave inválida: mensagem do servidor', (t) async {
      final repo = RepoFalso(
        editarLanca: (campos) => campos.containsKey('chave_pix')
            ? ErroApp('chave_pix_invalida', mensagemDoCodigo('chave_pix_invalida'))
            : null,
      );
      await abrirAssistente(t, rota: '/bolao/novo/pagamento?rascunho=b1', repo: repo);
      await t.enterText(find.byKey(const Key('b03-chave')), '111.111.111-11');
      await t.enterText(find.byKey(const Key('b03-nome-recebedor')), 'Carlos A. Silva');
      await t.pump();
      await _tocar(t, 'b03-continuar');
      expect(find.text('Chave Pix inválida para o tipo escolhido.'), findsOneWidget);
    });

    testWidgets('Pix de teste mostra o nome e o aviso do banco', (t) async {
      final repo = RepoFalso(rascunho: rascunhoDeTeste(chavePix: _chave));
      await abrirAssistente(t, rota: '/bolao/novo/pagamento?rascunho=b1', repo: repo);
      expect(find.textContaining('***.982.247-**'), findsOneWidget);
      await _tocar(t, 'b03-pix-teste');
      expect(repo.chamadas, ['gerarPixTeste']);
      expect(
        find.text('Pague R\$ 0,01 para você mesmo e confira no seu banco se o nome do recebedor é Carlos A. Silva.'),
        findsOneWidget,
      );
      expect(find.text('Copiar'), findsOneWidget);
    });

    testWidgets('Pix de teste com chave nova salva antes de gerar', (t) async {
      final repo = RepoFalso();
      await abrirAssistente(t, rota: '/bolao/novo/pagamento?rascunho=b1', repo: repo);
      await t.enterText(find.byKey(const Key('b03-chave')), '529.982.247-25');
      await t.enterText(find.byKey(const Key('b03-nome-recebedor')), 'Carlos A. Silva');
      await t.pump();
      await _tocar(t, 'b03-pix-teste');
      expect(repo.chamadas, ['editar', 'gerarPixTeste']);
    });
  });

  group('B05', () {
    RepoFalso repoB05({Object? publicarLanca}) => RepoFalso(
          rascunho: rascunhoDeTeste(chavePix: _chave, combinados: _combinados),
          publicarLanca: publicarLanca,
          simulacao: (f) => ResumoSimulacao(
            arrecadacaoCt: 100000,
            jogos: f == 'so6' ? 166 : 40,
            porTamanho: f == 'so6' ? const {6: 166} : const {6: 30, 7: 10},
            custoCt: 99600,
            sobraCt: 400,
            suficiente: true,
          ),
        );

    testWidgets('mostra os 10 combinados do servidor e o aviso do formato', (t) async {
      await abrirAssistente(t, rota: '/bolao/novo/combinados?rascunho=b1', repo: repoB05());
      expect(find.text('Passo 4 de 4'), findsOneWidget);
      for (final item in _combinados) {
        expect(find.text(item), findsOneWidget, reason: item);
      }
      expect(find.text('O formato escolhido aqui não muda depois.'), findsOneWidget);
      expect(find.textContaining('166 jogos'), findsOneWidget);
    });

    testWidgets('trocar o formato simula pela Edge', (t) async {
      final repo = repoB05();
      await abrirAssistente(t, rota: '/bolao/novo/combinados?rascunho=b1', repo: repo);
      await t.ensureVisible(find.text('Equilibrado'));
      await t.tap(find.text('Equilibrado'));
      await t.pumpAndSettle();
      expect(repo.formatosSimulados.last, 'equilibrado');
      expect(find.textContaining('40 jogos'), findsOneWidget);
    });

    testWidgets('publicar navega para B06 com o código', (t) async {
      final repo = repoB05();
      final c = await abrirAssistente(t, rota: '/bolao/novo/combinados?rascunho=b1', repo: repo);
      await _tocar(t, 'b05-publicar');
      expect(repo.chamadas, ['editar', 'publicar']);
      expect(repo.camposEditados.single, {'modo_numeros': 'sugestoes', 'formato': 'so6'});
      expect(rotaAtual(c), '/bolao/b1/publicado');
      expect(find.text('FIRMA7KQ2'), findsOneWidget);
      expect(find.text('Bolão publicado!'), findsOneWidget);
      expect(find.text('Agora é só chamar a galera.'), findsOneWidget);
    });

    testWidgets('depois de publicar, a A05 relê a lista (bug do roteiro no navegador)', (t) async {
      final inicio = RepoInicioFalso([
        <BolaoResumo>[],
        [
          BolaoResumo(
            bolaoId: 'b1',
            nome: 'Bolão da Firma 2026',
            estado: 'aberto',
            papel: 'organizador',
            concursoNome: 'Mega da Virada 2026',
            sorteioPrevistoEm: DateTime.utc(2027, 1, 1, 14),
            totalCotas: 40,
            cotasPagas: 0,
          ),
        ],
      ]);
      final c = await abrirAssistente(
        t,
        rota: '/inicio',
        repo: repoB05(),
        overrides: [inicioRepositorioProvider.overrideWithValue(inicio)],
      );
      expect(find.text('Você ainda não está em nenhum bolão'), findsOneWidget);
      c.read(rotasProvider).go('/bolao/novo/combinados?rascunho=b1');
      await t.pumpAndSettle();
      await _tocar(t, 'b05-publicar');
      c.read(rotasProvider).go('/inicio');
      await t.pumpAndSettle();
      expect(find.text('Bolão da Firma 2026'), findsWidgets);
    });

    testWidgets('repetir Publicar depois de a rede cair no meio chega ao B06', (t) async {
      // 1ª tentativa: o servidor publicou, mas a resposta se perdeu. Na 2ª, o rascunho já está aberto
      // (editar recusa com estado_invalido) e publicar com a mesma chave devolve o resultado guardado.
      var tentativas = 0;
      final repo = RepoFalso(
        rascunho: rascunhoDeTeste(chavePix: _chave, combinados: _combinados),
        editarLanca: (_) => tentativas > 0 ? ErroApp('estado_invalido', mensagemDoCodigo('estado_invalido')) : null,
        publicarLanca: () => tentativas++ == 0 ? ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao')) : null,
      );
      final c = await abrirAssistente(t, rota: '/bolao/novo/combinados?rascunho=b1', repo: repo);
      await _tocar(t, 'b05-publicar');
      expect(find.text('Conecte-se à internet para publicar seu bolão'), findsOneWidget);
      await _tocar(t, 'b05-publicar');
      expect(rotaAtual(c), '/bolao/b1/publicado');
    });

    testWidgets('sem os combinados carregados, Publicar fica bloqueado', (t) async {
      await abrirAssistente(
        t,
        rota: '/bolao/novo/combinados?rascunho=b1',
        repo: RepoFalso(rascunho: rascunhoDeTeste(chavePix: _chave)),
      );
      expect(find.text('Tentar novamente'), findsOneWidget);
      expect(t.widget<FilledButton>(find.byKey(const Key('b05-publicar'))).onPressed, isNull);
    });

    testWidgets('B05 mostra os combinados do prazo salvo no B03', (t) async {
      final repo = RepoFalso(
        rascunho: rascunhoDeTeste(chavePix: _chave, combinados: const ['Selo até 30/12 22:00.']),
      );
      final c = await abrirAssistente(t, rota: '/bolao/novo/pagamento?rascunho=b1', repo: repo);
      // o servidor recalcula o item do selo com o fechamento novo
      repo.rascunho = rascunhoDeTeste(chavePix: _chave, combinados: const ['Selo até 31/12 00:00.']);
      await t.enterText(find.byKey(const Key('b03-fechamento-hora')), '20:00');
      await t.pump();
      await _tocar(t, 'b03-continuar');
      expect(rotaAtual(c), '/bolao/novo/combinados?rascunho=b1');
      expect(find.text('Selo até 31/12 00:00.'), findsOneWidget);
      expect(find.text('Selo até 30/12 22:00.'), findsNothing);
    });

    testWidgets('erro de rede mantém a escolha de formato', (t) async {
      final repo = repoB05(publicarLanca: ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao')));
      final c = await abrirAssistente(t, rota: '/bolao/novo/combinados?rascunho=b1', repo: repo);
      await t.ensureVisible(find.text('Equilibrado'));
      await t.tap(find.text('Equilibrado'));
      await t.pumpAndSettle();
      await _tocar(t, 'b05-publicar');
      expect(find.text('Conecte-se à internet para publicar seu bolão'), findsOneWidget);
      expect(rotaAtual(c), '/bolao/novo/combinados?rascunho=b1');
      final seletor = t.widget<SegmentedButton<String>>(find.byKey(const Key('b05-formato')));
      expect(seletor.selected, {'equilibrado'});
    });
  });

  group('B06', () {
    testWidgets('prévia do convite, código e ações', (t) async {
      final repo = RepoFalso(rascunho: rascunhoDeTeste(chavePix: _chave));
      await abrirAssistente(t, rota: '/bolao/b1/publicado', repo: repo);
      expect(find.text('Bolão publicado!'), findsOneWidget);
      expect(find.text('0 de 40 cotas'), findsOneWidget);
      expect(find.text('https://cotacerta.app/b/FIRMA7KQ2'), findsOneWidget);
      expect(find.text('FIRMA7KQ2'), findsOneWidget);
      expect(find.text('Enviar no WhatsApp'), findsOneWidget);
      expect(find.text('Mostrar QR para imprimir'), findsOneWidget);
      expect(find.textContaining('Só convide quem você conhece'), findsOneWidget);
    });

    testWidgets('Ir para o painel abre /bolao/:id', (t) async {
      final c = await abrirAssistente(t, rota: '/bolao/b1/publicado', repo: RepoFalso());
      await _tocar(t, 'b06-painel');
      expect(rotaAtual(c), '/bolao/b1');
    });

    testWidgets('PGX-471: sem rede, B06 tem barra com voltar e "Ir para o painel"', (t) async {
      final repo = RepoFalso()..lerLanca = ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
      final c = await abrirAssistente(t, rota: '/bolao/b1/publicado', repo: repo);
      expect(find.text(mensagemDoCodigo('sem_conexao')), findsOneWidget);
      expect(find.byTooltip('Voltar'), findsOneWidget);
      await t.tap(find.text('Ir para o painel'));
      await t.pumpAndSettle();
      expect(rotaAtual(c), '/bolao/b1');
    });
  });
}
