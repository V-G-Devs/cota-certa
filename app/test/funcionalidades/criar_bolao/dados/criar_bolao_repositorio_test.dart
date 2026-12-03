// Repositório da criação: parâmetros das RPCs/Edges e tradução de erros.
import 'package:cota_certa/funcionalidades/criar_bolao/dados/criar_bolao_repositorio.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../apoio.dart';

void main() {
  late List<(String, Map<String, dynamic>)> rpcs;
  late List<(String, Map<String, dynamic>)> edges;
  late Object? Function(String) respostaRpc;
  late Object? Function(String) respostaEdge;

  CriarBolaoRepositorio repo() => CriarBolaoRepositorio(
        rpc: (nome, p) async {
          rpcs.add((nome, p));
          final r = respostaRpc(nome);
          if (r is Exception) throw r;
          return r;
        },
        funcao: (nome, corpo) async {
          edges.add((nome, corpo));
          final r = respostaEdge(nome);
          if (r is Exception) throw r;
          return r;
        },
      );

  setUp(() {
    rpcs = [];
    edges = [];
    respostaRpc = (_) => null;
    respostaEdge = (_) => null;
  });

  test('criar manda nome, concurso, cor e chave de idempotência', () async {
    respostaRpc = (_) => {'bolao_id': 'b1', 'codigo': 'FIRMA7KQ2'};
    final r = await repo().criar(nome: 'Bolão da Firma 2026', concursoId: 'c1', cor: 'floresta', chave: 'chave-12345');
    expect(r.bolaoId, 'b1');
    expect(r.codigo, 'FIRMA7KQ2');
    expect(rpcs.single.$1, 'criar_bolao');
    expect(rpcs.single.$2, {
      'p_nome': 'Bolão da Firma 2026',
      'p_concurso_id': 'c1',
      'p_cor': 'floresta',
      'p_chave_idempotencia': 'chave-12345',
    });
  });

  test('ler converte a projeção com regras e combinados', () async {
    respostaRpc = (_) => rascunhoJson(combinados: ['Item 1', 'Item 2']);
    final r = await repo().ler('b1');
    expect(rpcs.single.$1, 'ler_rascunho');
    expect(rpcs.single.$2, {'p_bolao_id': 'b1'});
    expect(r.cotaCt, 2500);
    expect(r.totalCotas, 40);
    expect(r.regras.precoBaseCt, 600);
    expect(r.regras.selo, const Duration(hours: 4));
    expect(r.regras.fechamentoMaximo, DateTime.utc(2026, 12, 30, 23));
    expect(r.combinados, ['Item 1', 'Item 2']);
    expect(r.chavePix, isNull);
  });

  test('editar manda só os campos pedidos', () async {
    respostaRpc = (_) => rascunhoJson(cotaCt: 1000);
    final r = await repo().editar('b1', {'cota_ct': 1000});
    expect(rpcs.single.$1, 'editar_rascunho');
    expect(rpcs.single.$2, {'p_bolao_id': 'b1', 'p_campos': {'cota_ct': 1000}});
    expect(r.cotaCt, 1000);
  });

  test('erro P0001 vira ErroApp com a mensagem do catálogo', () async {
    respostaRpc = (_) => const PostgrestException(message: 'fechamento_apos_maximo', code: 'P0001');
    await expectLater(
      repo().editar('b1', {'fecha_em': 'x'}),
      throwsA(isA<ErroApp>().having((e) => e.mensagem, 'mensagem', 'O fechamento passou do horário máximo.')),
    );
  });

  test('falha de rede vira sem_conexao', () async {
    respostaRpc = (_) => Exception('socket');
    await expectLater(repo().ler('b1'), throwsA(isA<ErroApp>().having((e) => e.codigo, 'codigo', 'sem_conexao')));
  });

  test('simular chama a Edge com ocupação e formato', () async {
    respostaEdge = (_) => {
          'arrecadacaoCt': 100000,
          'jogos': 166,
          'porTamanho': {'6': 166},
          'custoCt': 99600,
          'sobraCt': 400,
          'suficiente': true,
        };
    final s = await repo().simular('b1', formato: 'equilibrado');
    expect(edges.single.$1, 'simular_jogos');
    expect(edges.single.$2, {'bolao_id': 'b1', 'ocupacao_pct': 100, 'formato': 'equilibrado'});
    expect(s.jogos, 166);
    expect(s.porTamanho, {6: 166});
  });

  test('erro da Edge com código vira ErroApp', () async {
    respostaEdge = (_) => const FunctionException(status: 403, details: {'erro': 'sem_permissao'});
    await expectLater(
      repo().gerarPixTeste('b1'),
      throwsA(isA<ErroApp>().having((e) => e.codigo, 'codigo', 'sem_permissao')),
    );
  });

  test('publicar devolve código, compromisso e link do convite', () async {
    respostaRpc = (_) => {'estado': 'aberto', 'codigo': 'FIRMA7KQ2', 'compromisso_hex': 'ab' * 32};
    final p = await repo().publicar('b1', chave: 'publicar-123');
    expect(rpcs.single.$1, 'publicar_bolao');
    expect(rpcs.single.$2, {'p_bolao_id': 'b1', 'p_chave_idempotencia': 'publicar-123'});
    expect(p.codigo, 'FIRMA7KQ2');
    expect(p.urlConvite, 'https://cotacerta.app/b/FIRMA7KQ2');
  });

  test('Pix de teste: copia e cola, nome e máscara', () async {
    respostaEdge = (_) => {
          'copia_e_cola': '000201...',
          'valor_ct': 1,
          'nome_recebedor': 'Carlos A. Silva',
          'mascara': '***.982.247-**',
        };
    final p = await repo().gerarPixTeste('b1');
    expect(edges.single.$1, 'gerar_pix_teste');
    expect(edges.single.$2, {'bolao_id': 'b1'});
    expect(p.nomeRecebedor, 'Carlos A. Silva');
    expect(p.copiaECola, '000201...');
  });

  test('concursos disponíveis', () async {
    respostaRpc = (_) => [
          {
            'id': 'c1',
            'numero': 3100,
            'nome': 'Mega da Virada 2026',
            'modalidade': 'mega',
            'sorteio_previsto_em': '2026-12-31T23:00:00+00:00',
            'fechamento_padrao': '2026-12-30T18:00:00-03:00',
            'fechamento_maximo': '2026-12-30T20:00:00-03:00',
          },
        ];
    final cs = await repo().concursos();
    expect(rpcs.single.$1, 'listar_concursos_disponiveis');
    expect(cs.single.nome, 'Mega da Virada 2026');
    expect(cs.single.fechamentoPadrao, DateTime.utc(2026, 12, 30, 21));
  });
}
