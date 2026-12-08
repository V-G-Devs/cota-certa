import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import 'rateio_repositorio.dart';

class ProgressoRepasses {
  const ProgressoRepasses({
    required this.pagos,
    required this.total,
    required this.valorPagoCt,
    required this.valorTotalCt,
  });

  final int pagos;
  final int total;
  final int valorPagoCt;
  final int valorTotalCt;

  // PGX-425: arredonda (3 de 7 = 43%), em vez de truncar.
  int get percentual => total <= 0 ? 0 : (pagos * 100 / total).round();

  factory ProgressoRepasses.fromJson(Map<String, dynamic> json) {
    return ProgressoRepasses(
      pagos: (json['pagos'] as num).toInt(),
      total: (json['total'] as num).toInt(),
      valorPagoCt: (json['valor_pago_ct'] as num).toInt(),
      valorTotalCt: (json['valor_total_ct'] as num).toInt(),
    );
  }
}

class ChavePixPremio {
  const ChavePixPremio({required this.tipo, required this.valor});

  final String tipo;
  final String valor;

  factory ChavePixPremio.fromJson(Map<String, dynamic> json) {
    return ChavePixPremio(
      tipo: json['tipo'] as String,
      valor: json['valor'] as String,
    );
  }
}

class ItemRepasse {
  const ItemRepasse({
    required this.premioParticipanteId,
    required this.nomeCurto,
    required this.telefone,
    required this.cotas,
    required this.valorCt,
    required this.estado,
    required this.chave,
    required this.semChave,
    required this.enviadoEm,
    required this.recebidoEm,
    required this.atrasado,
    required this.contestacaoMotivo,
  });

  final String premioParticipanteId;
  final String nomeCurto;
  final String? telefone;
  final int cotas;
  final int valorCt;
  final String estado;
  final ChavePixPremio? chave;
  final bool semChave;
  final DateTime? enviadoEm;
  final DateTime? recebidoEm;
  final bool atrasado;
  final String? contestacaoMotivo;

  factory ItemRepasse.fromJson(Map<String, dynamic> json) {
    final chaveRaw = json['chave'];
    return ItemRepasse(
      premioParticipanteId: json['premio_participante_id'] as String,
      nomeCurto: json['nome_curto'] as String,
      telefone: json['telefone'] as String?,
      cotas: (json['cotas'] as num).toInt(),
      valorCt: (json['valor_ct'] as num).toInt(),
      estado: json['estado'] as String,
      chave: chaveRaw is Map<String, dynamic>
          ? ChavePixPremio.fromJson(chaveRaw)
          : null,
      semChave: (json['sem_chave'] as bool?) ?? (chaveRaw == null),
      enviadoEm: json['enviado_em'] != null
          ? DateTime.parse(json['enviado_em'] as String)
          : null,
      recebidoEm: json['recebido_em'] != null
          ? DateTime.parse(json['recebido_em'] as String)
          : null,
      atrasado: (json['atrasado'] as bool?) ?? false,
      contestacaoMotivo: json['contestacao_motivo'] as String?,
    );
  }
}

class Repasses {
  const Repasses({
    required this.progresso,
    required this.itens,
    this.diasParaAtraso = 5,
  });

  final ProgressoRepasses progresso;
  final List<ItemRepasse> itens;
  final int diasParaAtraso;

  factory Repasses.fromJson(Map<String, dynamic> json) {
    final itensRaw = json['itens'] as List<dynamic>? ?? const [];
    return Repasses(
      diasParaAtraso: (json['dias_para_atraso'] as num?)?.toInt() ?? 5,
      progresso: ProgressoRepasses.fromJson(
        json['progresso'] as Map<String, dynamic>,
      ),
      itens: itensRaw
          .map((e) => ItemRepasse.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class RepassesRepositorio {
  RepassesRepositorio(this._chamarRpc);

  RepassesRepositorio.falso()
    : _chamarRpc = ((_, _) async => throw UnimplementedError());

  final ChamadorRpcRateio _chamarRpc;

  Future<Repasses> ler(String bolaoId) async {
    return _executar(() async {
      final resp = await _chamarRpc('ler_repasses', {
        'p_bolao_id': bolaoId,
      }).timeout(const Duration(seconds: 15));
      return Repasses.fromJson(resp as Map<String, dynamic>);
    });
  }

  Future<void> declarar(
    String premioId,
    String comprovanteId,
    String chave,
  ) async {
    return _executar(() async {
      await _chamarRpc('declarar_repasse', {
        'p_premio_participante_id': premioId,
        'p_comprovante_id': comprovanteId,
        'p_chave': chave,
      }).timeout(const Duration(seconds: 15));
    });
  }

  Future<String> salvarChave(String bolaoId, String tipo, String chave) async {
    return _executar(() async {
      final resp = await _chamarRpc('salvar_chave_premio', {
        'p_bolao_id': bolaoId,
        'p_tipo': tipo,
        'p_chave': chave,
      }).timeout(const Duration(seconds: 15));
      final mapa = resp as Map<String, dynamic>;
      return (mapa['chave_mascara'] as String?) ?? '';
    });
  }

  Future<void> confirmarRecebimento(String premioId) async {
    return _executar(() async {
      await _chamarRpc('confirmar_recebimento', {
        'p_premio_participante_id': premioId,
      }).timeout(const Duration(seconds: 15));
    });
  }

  Future<void> contestar(String premioId, String motivo) async {
    return _executar(() async {
      await _chamarRpc('contestar_repasse', {
        'p_premio_participante_id': premioId,
        'p_motivo': motivo,
      }).timeout(const Duration(seconds: 15));
    });
  }

  Future<T> _executar<T>(Future<T> Function() fn) async {
    try {
      return await fn();
    } on PostgrestException catch (e) {
      throw erroDePostgrest(e);
    } on http.ClientException {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    } on TimeoutException {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    } on ErroApp {
      rethrow;
    } catch (_) {
      throw ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado'));
    }
  }
}
