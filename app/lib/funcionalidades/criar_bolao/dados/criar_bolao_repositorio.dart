import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/supabase.dart';
import '../../conta/dados/conta_repositorio.dart' show RpcBruta;
import '../../convite/textos_convite.dart';
import 'modelos.dart';

/// Chamada crua de Edge Function (`functions.invoke`), injetável para teste.
typedef FuncaoBruta = Future<dynamic> Function(String nome, Map<String, dynamic> corpo);

Map<String, dynamic> _mapa(Object? v) => Map<String, dynamic>.from(v as Map);

/// Criação e publicação do bolão (F04). Erros saem como [ErroApp] já traduzido.
class CriarBolaoRepositorio {
  CriarBolaoRepositorio({required this._rpc, required this._funcao});
  final RpcBruta _rpc;
  final FuncaoBruta _funcao;

  Future<dynamic> _chamar(String nome, Map<String, dynamic> params) async {
    try {
      return await _rpc(nome, params);
    } on PostgrestException catch (e) {
      throw erroDePostgrest(e);
    } on ErroApp {
      rethrow;
    } catch (_) {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
  }

  /// As Edges respondem `{ "erro": "<codigo>" }` com status 4xx/5xx.
  Future<dynamic> _edge(String nome, Map<String, dynamic> corpo) async {
    try {
      return await _funcao(nome, corpo);
    } on FunctionException catch (e) {
      final detalhes = e.details;
      final codigo = detalhes is Map && detalhes['erro'] is String ? detalhes['erro'] as String : 'erro_inesperado';
      throw ErroApp(codigo, mensagemDoCodigo(codigo));
    } on ErroApp {
      rethrow;
    } catch (_) {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
  }

  Future<List<ConcursoDisponivel>> concursos() async => [
        for (final c in (await _chamar('listar_concursos_disponiveis', const {}) as List))
          ConcursoDisponivel.deJson(_mapa(c)),
      ];

  /// [chave] de idempotência: a mesma em todas as tentativas do mesmo pedido.
  Future<({String bolaoId, String codigo})> criar({
    required String nome,
    required String concursoId,
    required String cor,
    required String chave,
  }) async {
    final r = _mapa(await _chamar('criar_bolao', {
      'p_nome': nome,
      'p_concurso_id': concursoId,
      'p_cor': cor,
      'p_chave_idempotencia': chave,
    }));
    return (bolaoId: r['bolao_id'] as String, codigo: r['codigo'] as String);
  }

  Future<RascunhoBolao> ler(String bolaoId) async =>
      RascunhoBolao.deJson(_mapa(await _chamar('ler_rascunho', {'p_bolao_id': bolaoId})));

  Future<RascunhoBolao> editar(String bolaoId, Map<String, Object?> campos) async => RascunhoBolao.deJson(
        _mapa(await _chamar('editar_rascunho', {'p_bolao_id': bolaoId, 'p_campos': campos})),
      );

  /// Simulação pela Edge `simular_jogos` (todos os formatos). [formato] nulo = o do rascunho.
  Future<ResumoSimulacao> simular(String bolaoId, {int ocupacaoPct = 100, String? formato}) async =>
      ResumoSimulacao.deJson(_mapa(await _edge('simular_jogos', {
        'bolao_id': bolaoId,
        'ocupacao_pct': ocupacaoPct,
        'formato': ?formato,
      })));

  Future<BolaoPublicado> publicar(String bolaoId, {required String chave}) async {
    final r = _mapa(await _chamar('publicar_bolao', {'p_bolao_id': bolaoId, 'p_chave_idempotencia': chave}));
    final codigo = r['codigo'] as String;
    return BolaoPublicado(
      codigo: codigo,
      compromissoHex: r['compromisso_hex'] as String,
      urlConvite: linkConvite(codigo),
    );
  }

  Future<PixTeste> gerarPixTeste(String bolaoId) async {
    final r = _mapa(await _edge('gerar_pix_teste', {'bolao_id': bolaoId}));
    return PixTeste(
      copiaECola: r['copia_e_cola'] as String,
      nomeRecebedor: r['nome_recebedor'] as String,
      mascara: r['mascara'] as String,
    );
  }
}

final criarBolaoRepositorioProvider = Provider<CriarBolaoRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  return CriarBolaoRepositorio(
    rpc: (nome, params) => cliente.rpc(nome, params: params),
    funcao: (nome, corpo) async => (await cliente.functions.invoke(nome, body: corpo)).data,
  );
});
