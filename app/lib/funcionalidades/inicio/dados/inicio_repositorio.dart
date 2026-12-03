import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/supabase.dart';
import '../../conta/dados/conta_repositorio.dart' show RpcBruta;

DateTime? _data(Object? v) => v == null ? null : DateTime.parse(v as String).toUtc();

/// Item de `listar_meus_boloes` (F03.5). Contagens e passo do rascunho chegam na F04.7.
class BolaoResumo {
  final String bolaoId;
  final String nome;
  final String? cor;
  final String estado;
  final String papel;
  final String concursoNome;
  final DateTime? fechaEm;
  final DateTime sorteioPrevistoEm;
  final int? totalCotas;
  final int? cotasPagas;
  final int? cotasReservadas;
  final String? passoRascunho;
  const BolaoResumo({
    required this.bolaoId,
    required this.nome,
    this.cor,
    required this.estado,
    required this.papel,
    required this.concursoNome,
    this.fechaEm,
    required this.sorteioPrevistoEm,
    this.totalCotas,
    this.cotasPagas,
    this.cotasReservadas,
    this.passoRascunho,
  });

  factory BolaoResumo.deJson(Map<String, dynamic> j) {
    final contagens = j['contagens'] as Map?;
    return BolaoResumo(
      bolaoId: j['bolao_id'] as String,
      nome: j['nome'] as String,
      cor: j['cor'] as String?,
      estado: j['estado'] as String,
      papel: j['papel'] as String,
      concursoNome: j['concurso_nome'] as String,
      fechaEm: _data(j['fecha_em']),
      sorteioPrevistoEm: _data(j['sorteio_previsto_em'])!,
      totalCotas: (j['total_cotas'] as num?)?.toInt(),
      cotasPagas: (contagens?['pagas'] as num?)?.toInt(),
      cotasReservadas: (contagens?['reservadas'] as num?)?.toInt(),
      passoRascunho: j['passo_rascunho'] as String?,
    );
  }

  bool get ativo => !const {'rascunho', 'encerrado', 'cancelado'}.contains(estado);
}

class InicioRepositorio {
  InicioRepositorio(this._rpc);
  final RpcBruta _rpc;

  Future<List<BolaoResumo>> listarMeusBoloes() async {
    final dynamic r;
    try {
      r = await _rpc('listar_meus_boloes', const {});
    } on PostgrestException catch (e) {
      throw erroDePostgrest(e);
    } catch (_) {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
    return [
      for (final i in ((r as Map)['itens'] as List? ?? const []))
        BolaoResumo.deJson(Map<String, dynamic>.from(i as Map)),
    ];
  }
}

final inicioRepositorioProvider = Provider<InicioRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  return InicioRepositorio((nome, params) => cliente.rpc(nome, params: params));
});
