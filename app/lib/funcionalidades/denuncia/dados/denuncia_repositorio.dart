import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/supabase.dart';
import '../../conta/dados/conta_repositorio.dart' show RpcBruta;

/// Tipos aceitos pelo membro em `abrir_ocorrencia` (F15.3 / F15.4).
const List<({String codigo, String rotulo})> tiposDenuncia = [
  (codigo: 'denuncia_troca_pix', rotulo: 'Troca de chave Pix'),
  (codigo: 'denuncia_organizador', rotulo: 'Organizador'),
  (codigo: 'denuncia_pagamento', rotulo: 'Pagamento'),
  (codigo: 'denuncia_premio', rotulo: 'Prêmio'),
  (codigo: 'denuncia_outro', rotulo: 'Outro'),
];

String rotuloTipoDenuncia(String tipo) {
  for (final item in tiposDenuncia) {
    if (item.codigo == tipo) return item.rotulo;
  }
  return 'Outro';
}

String estadoPublicoDenuncia(String estado) => switch (estado) {
  'recebida' => 'Recebida',
  'em_triagem' || 'em_analise' => 'Em análise',
  'encerrada' || 'arquivada' => 'Concluída',
  _ => estado,
};

/// Protocolo visível apenas para o denunciante (F15.3 / F15.4).
class ProtocoloDenuncia {
  final String protocolo;
  final String tipo;
  final String estadoPublico;
  final DateTime criadaEm;

  const ProtocoloDenuncia({
    required this.protocolo,
    required this.tipo,
    required this.estadoPublico,
    required this.criadaEm,
  });

  factory ProtocoloDenuncia.fromJson(
    Map<String, dynamic> j, {
    String? tipoPadrao,
  }) {
    final estadoBruto =
        (j['estado_publico'] ?? j['estado'] ?? 'recebida') as String;
    final criadaBruta = j['criada_em'] as String?;
    return ProtocoloDenuncia(
      protocolo: j['protocolo'] as String,
      tipo: (j['tipo'] as String?) ?? tipoPadrao ?? 'denuncia_outro',
      estadoPublico: estadoPublicoDenuncia(estadoBruto),
      criadaEm: criadaBruta != null
          ? DateTime.parse(criadaBruta).toUtc()
          : DateTime.now().toUtc(),
    );
  }
}

/// Repositório da tela X20 (`abrir_ocorrencia` e `listar_meus_protocolos`).
class DenunciaRepositorio {
  DenunciaRepositorio(Ref ref)
    : _chamar = ((nome, params) => chamarRpc(ref, nome, params, (v) => v));

  DenunciaRepositorio.comRpc(RpcBruta rpc)
    : _chamar = ((nome, params) async {
        try {
          return await rpc(nome, params);
        } on PostgrestException catch (e) {
          throw erroDePostgrest(e);
        } on ErroApp {
          rethrow;
        } catch (_) {
          throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
        }
      });

  final Future<dynamic> Function(String nome, Map<String, dynamic> params)
  _chamar;

  Future<ProtocoloDenuncia> abrir({
    required String bolaoId,
    required String tipo,
    required String relato,
    required String chave,
  }) async {
    final r = await _chamar('abrir_ocorrencia', {
      'p_bolao_id': bolaoId,
      'p_tipo': tipo,
      'p_relato': relato,
      'p_chave': chave,
    });
    final Map<String, dynamic> linha;
    if (r is List && r.isNotEmpty) {
      linha = Map<String, dynamic>.from(r.first as Map);
    } else if (r is Map) {
      linha = Map<String, dynamic>.from(r);
    } else {
      throw ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado'));
    }
    return ProtocoloDenuncia.fromJson(linha, tipoPadrao: tipo);
  }

  Future<List<ProtocoloDenuncia>> meusProtocolos(String bolaoId) async {
    final r = await _chamar('listar_meus_protocolos', {'p_bolao_id': bolaoId});
    final lista = (r as List?) ?? const [];
    return [
      for (final item in lista)
        ProtocoloDenuncia.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
  }
}
