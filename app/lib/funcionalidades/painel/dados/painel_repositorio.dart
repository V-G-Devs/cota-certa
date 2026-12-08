import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/supabase.dart';
import '../../conta/dados/conta_repositorio.dart' show RpcBruta;

DateTime? _data(Object? v) => v == null ? null : DateTime.parse(v as String).toUtc();
int _int(Object? v) => (v as num?)?.toInt() ?? 0;

/// Etapa da linha do tempo do painel (`ler_painel.etapas`).
class EtapaPainel {
  final String chave;
  final String rotulo;
  final DateTime? quando;

  /// `feita`, `atual` ou `futura`.
  final String situacao;
  const EtapaPainel({required this.chave, required this.rotulo, this.quando, required this.situacao});
}

/// Pendência que o servidor pede ao organizador. As fases seguintes preenchem
/// `interno.pendencias_painel`; título, detalhe e a rota que resolve (quando houver).
class PendenciaPainel {
  final String titulo;
  final String? detalhe;
  final String? rota;
  const PendenciaPainel({required this.titulo, this.detalhe, this.rota});
}

/// Resultado de `ler_painel` (F04.7). Dinheiro em centavos inteiros.
class PainelBolao {
  final String id;
  final String nome;
  final String estado;
  final String? codigo;
  final int cotaCt;
  final int totalCotas;
  final int maxPorPessoa;
  final DateTime fechaEm;
  final DateTime? conciliacaoAte;
  final String concursoNome;
  final DateTime sorteioPrevistoEm;
  final String? compromissoHex;
  final bool exigeAprovacao;

  /// `organizador` ou `coorganizador` (D-13.7: co-organizador só vê).
  final String papel;
  final int pagas;
  final int reservadas;
  final int livres;
  final int totalPagoCt;
  final List<EtapaPainel> etapas;
  final List<PendenciaPainel> pendencias;
  final String? coorganizadorNomeCurto;

  const PainelBolao({
    required this.id,
    required this.nome,
    required this.estado,
    this.codigo,
    required this.cotaCt,
    required this.totalCotas,
    required this.maxPorPessoa,
    required this.fechaEm,
    this.conciliacaoAte,
    required this.concursoNome,
    required this.sorteioPrevistoEm,
    this.compromissoHex,
    this.exigeAprovacao = false,
    required this.papel,
    required this.pagas,
    required this.reservadas,
    required this.livres,
    required this.totalPagoCt,
    required this.etapas,
    required this.pendencias,
    this.coorganizadorNomeCurto,
  });

  bool get organizador => papel == 'organizador';

  factory PainelBolao.deJson(Map<String, dynamic> j) {
    final b = Map<String, dynamic>.from(j['bolao'] as Map);
    final c = Map<String, dynamic>.from((j['contagens'] as Map?) ?? const {});
    final coorg = j['coorganizador'] as Map?;
    return PainelBolao(
      id: b['id'] as String,
      nome: b['nome'] as String,
      estado: b['estado'] as String,
      codigo: b['codigo'] as String?,
      cotaCt: _int(b['cota_ct']),
      totalCotas: _int(b['total_cotas']),
      maxPorPessoa: _int(b['max_por_pessoa']),
      fechaEm: _data(b['fecha_em'])!,
      conciliacaoAte: _data(b['conciliacao_ate']),
      concursoNome: b['concurso_nome'] as String,
      sorteioPrevistoEm: _data(b['sorteio_previsto_em'])!,
      compromissoHex: b['compromisso_hex'] as String?,
      exigeAprovacao: b['exige_aprovacao'] == true,
      papel: j['papel'] as String,
      pagas: _int(c['pagas']),
      reservadas: _int(c['reservadas']),
      livres: _int(c['livres']),
      totalPagoCt: _int(c['total_pago_ct']),
      etapas: [
        for (final e in (j['etapas'] as List? ?? const []))
          EtapaPainel(
            chave: (e as Map)['chave'] as String,
            rotulo: e['rotulo'] as String,
            quando: _data(e['quando']),
            situacao: e['situacao'] as String,
          ),
      ],
      pendencias: [
        for (final p in (j['pendencias'] as List? ?? const []))
          if ((p as Map)['titulo'] is String)
            PendenciaPainel(titulo: p['titulo'] as String, detalhe: p['detalhe'] as String?, rota: p['rota'] as String?),
      ],
      coorganizadorNomeCurto: coorg?['nome_curto'] as String?,
    );
  }
}

class PainelRepositorio {
  PainelRepositorio(this._rpc);
  final RpcBruta _rpc;

  /// PGX-458: antes, qualquer falha virava "Sem conexão". Agora só erro de rede vira; a conexão
  /// reaproveitada que caiu (comum logo depois de outra tela usar o cliente) é repetida uma vez; e
  /// o erro original vai para o log.
  Future<PainelBolao> painel(String bolaoId) async {
    for (var tentativa = 1; ; tentativa++) {
      try {
        final r = await _rpc('ler_painel', {'p_bolao_id': bolaoId}).timeout(const Duration(seconds: 15));
        return PainelBolao.deJson(Map<String, dynamic>.from(r as Map));
      } on PostgrestException catch (e) {
        throw erroDePostgrest(e);
      } on ErroApp {
        rethrow;
      } catch (e, pilha) {
        final deRede = e is http.ClientException || e is TimeoutException;
        developer.log('ler_painel falhou (tentativa $tentativa)', name: 'painel', error: e, stackTrace: pilha);
        if (deRede && tentativa < 2) continue;
        throw deRede
            ? ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'))
            : ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado'));
      }
    }
  }
}

final painelRepositorioProvider = Provider<PainelRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  return PainelRepositorio((nome, params) => cliente.rpc(nome, params: params));
});
