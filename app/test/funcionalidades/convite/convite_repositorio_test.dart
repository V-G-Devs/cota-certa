// ConviteRepositorio: status da Edge obter_convite e parâmetros das RPCs de reserva e fila.
import 'package:cota_certa/funcionalidades/convite/dados/convite_repositorio.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'apoio_convite.dart';

void main() {
  ConviteRepositorio repo({
    RespostaEdge Function(String codigo)? edge,
    Future<dynamic> Function(String nome, Map<String, dynamic> p)? rpc,
    List<String>? log,
  }) =>
      ConviteRepositorio(
        obterBruto: (codigo) async {
          log?.add('edge:$codigo');
          return edge!(codigo);
        },
        rpc: (nome, p) async {
          log?.add('$nome:$p');
          return rpc!(nome, p);
        },
      );

  test('200 vira resumo com contagens e minha situação', () async {
    final r = await repo(edge: (_) => (200, resumoAbertoJson(reservadas: 3, minha: {
          'papel': 'participante',
          'cotas': 1,
          'reserva_ativa_id': null,
          'fila': {'id': 'f1', 'motivo': 'lotacao', 'estado': 'ofertada', 'posicao': null, 'quantidade': 2, 'oferta_ate': '2026-12-26T19:00:00+00:00'},
          'aceite_versao': 1,
          'reaceite_pendente': false,
        }))).obter('FIRMA7KQ2');
    expect(r.situacao, SituacaoConvite.ok);
    expect(r.bolao!.cotaCt, 2500);
    expect(r.contagens!.reservadas, 3);
    expect(r.minhaSituacao!.fila!.estado, 'ofertada');
    expect(r.minhaSituacao!.fila!.quantidade, 2);
    expect(r.combinados!.itens, hasLength(2));
  });

  test('404 e 410 viram inexistente e revogado; 429 vira erro de muitas tentativas', () async {
    expect((await repo(edge: (_) => (404, {'erro': 'convite_inexistente'})).obter('X1X1')).situacao, SituacaoConvite.inexistente);
    expect((await repo(edge: (_) => (410, {'erro': 'convite_revogado'})).obter('X1X1')).situacao, SituacaoConvite.revogado);
    await expectLater(
      repo(edge: (_) => (429, {'erro': 'muitas_tentativas'})).obter('X1X1'),
      throwsA(isA<ErroApp>().having((e) => e.mensagem, 'mensagem', 'Muitas tentativas. Espere alguns minutos.')),
    );
  });

  test('falha de rede vira sem_conexao', () async {
    final r = ConviteRepositorio(obterBruto: (_) async => throw Exception('offline'), rpc: (_, _) async => null);
    await expectLater(r.obter('X1X1'), throwsA(isA<ErroApp>().having((e) => e.codigo, 'codigo', 'sem_conexao')));
  });

  test('reservar manda os parâmetros da RPC e lê a reserva', () async {
    final log = <String>[];
    final r = await repo(
      log: log,
      rpc: (_, _) async => {
        'reserva_id': 'r1',
        'bolao_id': 'b1',
        'numeros': [3, 4],
        'expira_em': '2026-12-28T13:00:00+00:00',
        'total_ct': 5000,
      },
    ).reservar(const PedidoReserva(
      codigo: 'FIRMA7KQ2',
      quantidade: 2,
      nome: 'Bruno Lima',
      divididaCom: 'Mari',
      declarou18: true,
      versaoCombinados: 1,
      chave: 'k-1',
    ));
    expect(r.numeros, [3, 4]);
    expect(r.totalCt, 5000);
    expect(log.single, startsWith('reservar_cotas:'));
    for (final p in ['p_codigo: FIRMA7KQ2', 'p_quantidade: 2', 'p_nome: Bruno Lima', 'p_dividida_com: Mari',
        'p_declarou_18: true', 'p_versao_combinados: 1', 'p_chave_idempotencia: k-1']) {
      expect(log.single, contains(p));
    }
  });

  test('aceitar oferta manda a versão dos combinados e o "dividida com" (PGX-399)', () async {
    final log = <String>[];
    await repo(
      log: log,
      rpc: (_, _) async => {
        'reserva_id': 'r2',
        'bolao_id': 'b1',
        'numeros': [7],
        'expira_em': '2026-12-28T13:00:00+00:00',
        'total_ct': 2500,
      },
    ).aceitarOferta(const PedidoReserva(
      codigo: 'FIRMA7KQ2',
      quantidade: 1,
      nome: 'Bruno Lima',
      divididaCom: 'Mari',
      declarou18: true,
      versaoCombinados: 2,
      chave: 'k-2',
      filaId: 'f7',
    ));
    expect(log.single, startsWith('aceitar_oferta_vaga:'));
    for (final p in ['p_fila_id: f7', 'p_quantidade: 1', 'p_versao_combinados: 2', 'p_dividida_com: Mari',
        'p_chave_idempotencia: k-2']) {
      expect(log.single, contains(p));
    }
  });

  test('minha situação lê entrada_liberada do servidor (PGX-399)', () async {
    Future<bool?> liberada(Object? valor) async => (await repo(edge: (_) => (200, resumoAbertoJson(minha: {
          'papel': 'participante',
          'cotas': 0,
          'fila': null,
          'entrada_liberada': ?valor,
          'reaceite_pendente': false,
        }))).obter('FIRMA7KQ2')).minhaSituacao?.entradaLiberada;
    expect(await liberada(true), isTrue);
    expect(await liberada(false), isFalse);
    expect(await liberada(null), isFalse, reason: 'sem o campo, não libera');
  });

  test('erro da RPC chega traduzido com o detalhe', () async {
    final r = repo(rpc: (_, _) async => throw const PostgrestException(message: 'limite_por_pessoa', code: 'P0001', details: '1'));
    await expectLater(
      r.reservar(const PedidoReserva(codigo: 'X1X1', quantidade: 3, nome: 'Ana', declarou18: true, versaoCombinados: 1, chave: 'k')),
      throwsA(isA<ErroApp>()
          .having((e) => e.codigo, 'codigo', 'limite_por_pessoa')
          .having((e) => e.detalhe, 'detalhe', '1')),
    );
  });

  test('entrar na fila devolve posição', () async {
    final f = await repo(rpc: (_, _) async => {'fila_id': 'f9', 'motivo': 'lotacao', 'posicao': 3}).entrarFila(
      const PedidoFila(codigo: 'X1X1', quantidade: 1, nome: 'Ana', declarou18: true, versaoCombinados: 1),
    );
    expect(f.posicao, 3);
    expect(f.motivo, 'lotacao');
  });
}
