import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import '../../conta/dados/conta_repositorio.dart' show RpcBruta;

/// Resumo agregado de sugestões e ranking retornado por `ler_resumo_sugestoes` (F07.3).
class ResumoSugestoes {
  final int pessoas;
  final int totalDezenas;
  final DateTime podeAlterarAte;
  final String modo;
  final List<int>? minhas;
  final bool surpresinha;
  final DateTime? atualizadaEm;
  final bool possoSugerir;
  final List<({int dezena, int votos})>? ranking;

  const ResumoSugestoes({
    required this.pessoas,
    required this.totalDezenas,
    required this.podeAlterarAte,
    this.modo = 'sugestoes',
    this.minhas,
    this.surpresinha = false,
    this.atualizadaEm,
    required this.possoSugerir,
    this.ranking,
  });

  factory ResumoSugestoes.fromJson(Map<String, dynamic> j) {
    final minha = j['minha'] is Map ? Map<String, dynamic>.from(j['minha'] as Map) : null;
    final rawRanking = j['ranking'] as List?;
    return ResumoSugestoes(
      pessoas: (j['pessoas_que_sugeriram'] as num).toInt(),
      totalDezenas: (j['total_dezenas'] as num).toInt(),
      podeAlterarAte: DateTime.parse(j['pode_alterar_ate'] as String),
      modo: (j['modo'] as String?) ?? 'sugestoes',
      minhas: minha != null && minha['dezenas'] != null
          ? [for (final d in minha['dezenas'] as List) (d as num).toInt()]
          : null,
      surpresinha: (minha?['surpresinha'] as bool?) ?? false,
      atualizadaEm: minha?['atualizada_em'] != null
          ? DateTime.parse(minha!['atualizada_em'] as String)
          : null,
      possoSugerir: (j['posso_sugerir'] as bool?) ?? false,
      ranking: rawRanking == null
          ? null
          : [
              for (final item in rawRanking)
                (
                  dezena: ((item as Map)['dezena'] as num).toInt(),
                  votos: (item['votos'] as num).toInt(),
                ),
            ],
    );
  }
}

/// Repositório de sugestões e ranking da fase F07.
class NumerosRepositorio {
  NumerosRepositorio(this._rpc);

  final RpcBruta _rpc;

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

  Future<ResumoSugestoes> lerResumo(String bolaoId) async {
    final r = await _chamar('ler_resumo_sugestoes', {'p_bolao_id': bolaoId});
    return ResumoSugestoes.fromJson(Map<String, dynamic>.from(r as Map));
  }

  Future<ResumoSugestoes> salvar(String bolaoId, List<int> dezenas) async {
    await _chamar('salvar_sugestao', {
      'p_bolao_id': bolaoId,
      'p_dezenas': dezenas,
      'p_surpresinha': false,
    });
    return lerResumo(bolaoId);
  }

  Future<ResumoSugestoes> deixarNoSurpresinha(String bolaoId) async {
    await _chamar('salvar_sugestao', {
      'p_bolao_id': bolaoId,
      'p_dezenas': null,
      'p_surpresinha': true,
    });
    return lerResumo(bolaoId);
  }
}
