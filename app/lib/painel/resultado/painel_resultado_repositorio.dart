import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../nucleo/erros.dart';
import '../../nucleo/supabase.dart';

class VersaoResultado {
  const VersaoResultado({
    required this.id,
    required this.versao,
    required this.estado,
    required this.origem,
    required this.faixas,
    required this.criadoEm,
    required this.confirmacoes,
    required this.confirmadoPeloOperador,
    this.confirmadoEm,
    this.motivoDivergencia,
    this.dezenas,
  });

  final String id;
  final int versao;
  final String estado;
  final String origem;
  final Map<String, dynamic> faixas;
  final DateTime criadoEm;
  final DateTime? confirmadoEm;
  final String? motivoDivergencia;
  final int confirmacoes;
  final bool confirmadoPeloOperador;
  final List<int>? dezenas;

  factory VersaoResultado.fromJson(Map<String, dynamic> json) {
    final dezRaw = json['dezenas'];
    final faixasRaw = json['faixas'];
    return VersaoResultado(
      id: json['id'] as String,
      versao: (json['versao'] as num).toInt(),
      estado: json['estado'] as String,
      origem: json['origem'] as String,
      faixas: faixasRaw is Map<String, dynamic>
          ? Map<String, dynamic>.from(faixasRaw)
          : const {},
      criadoEm: DateTime.parse(json['criado_em'] as String),
      confirmadoEm: json['confirmado_em'] != null
          ? DateTime.parse(json['confirmado_em'] as String)
          : null,
      motivoDivergencia: json['motivo_divergencia'] as String?,
      confirmacoes: (json['confirmacoes'] as num?)?.toInt() ?? 0,
      confirmadoPeloOperador: json['confirmado_pelo_operador'] as bool? ?? false,
      dezenas: dezRaw is List
          ? dezRaw.map((e) => (e as num).toInt()).toList(growable: false)
          : null,
    );
  }
}

class PainelResultadoRepositorio {
  PainelResultadoRepositorio(this._cliente);

  /// Construtor protegido para dublês em widget tests.
  PainelResultadoRepositorio.paraTeste() : _cliente = null;

  final SupabaseClient? _cliente;

  Future<Map<String, dynamic>> _chamar(Map<String, dynamic> corpo) async {
    final cliente = _cliente;
    if (cliente == null) {
      throw ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado'));
    }
    try {
      final resp = await cliente.functions
          .invoke('painel_resultado', body: corpo)
          .timeout(const Duration(seconds: 15));
      final dados = resp.data;
      if (resp.status >= 400) {
        final codigo = dados is Map && dados['codigo'] is String
            ? dados['codigo'] as String
            : 'erro_inesperado';
        throw ErroApp(codigo, mensagemDoCodigo(codigo));
      }
      if (dados is Map<String, dynamic>) {
        return dados;
      }
      throw ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado'));
    } on ErroApp {
      rethrow;
    } on FunctionException catch (e) {
      final detalhes = e.details;
      final codigo = detalhes is Map && detalhes['codigo'] is String
          ? detalhes['codigo'] as String
          : 'erro_inesperado';
      throw ErroApp(codigo, mensagemDoCodigo(codigo));
    } on TimeoutException {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    } catch (_) {
      throw ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado'));
    }
  }

  Future<List<VersaoResultado>> listar(String concursoId) async {
    final dados = await _chamar({
      'acao': 'listar',
      'concurso_id': concursoId,
    });
    final lista = dados['versoes'] as List<dynamic>? ?? const [];
    return lista
        .map((e) => VersaoResultado.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<VersaoResultado> propor(
    String concursoId,
    List<int> dezenas,
    Map<String, dynamic> faixas, {
    String? motivoDivergencia,
  }) async {
    final dados = await _chamar({
      'acao': 'propor',
      'concurso_id': concursoId,
      'dezenas': dezenas,
      'faixas': faixas,
      if (motivoDivergencia != null && motivoDivergencia.trim().isNotEmpty)
        'motivo_divergencia': motivoDivergencia.trim(),
    });
    return VersaoResultado.fromJson(dados['resultado'] as Map<String, dynamic>);
  }

  /// [chave] identifica a ação de confirmar: o reenvio com a mesma chave (depois de uma falha de rede)
  /// devolve o resultado da primeira vez em vez de `operador_repetido`.
  Future<VersaoResultado> confirmar(
    String resultadoId,
    List<int> dezenas,
    Map<String, dynamic> faixas, {
    String? chave,
  }) async {
    final dados = await _chamar({
      'acao': 'confirmar',
      'resultado_id': resultadoId,
      'dezenas': dezenas,
      'faixas': faixas,
      'chave': ?chave,
    });
    return VersaoResultado.fromJson(dados['resultado'] as Map<String, dynamic>);
  }
}

final painelResultadoRepositorioProvider = Provider<PainelResultadoRepositorio>((ref) {
  return PainelResultadoRepositorio(ref.watch(supabaseProvider));
});
