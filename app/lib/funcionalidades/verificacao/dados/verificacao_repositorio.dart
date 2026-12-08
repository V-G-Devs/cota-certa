import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../dominio/verificacao/refazer_sorteio.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/supabase.dart';

class OpcaoSelo {
  final String hashHex;
  final int concurso;
  final DateTime? seladaEm;

  const OpcaoSelo({
    required this.hashHex,
    required this.concurso,
    this.seladaEm,
  });

  factory OpcaoSelo.fromJson(Map<String, dynamic> json) => OpcaoSelo(
    hashHex: json['hash_hex'] as String,
    concurso: json['concurso'] as int,
    seladaEm: DateTime.tryParse(json['selada_em'] as String? ?? ''),
  );
}

class RespostaSelo {
  final DadosVerificacao? dados;
  final List<OpcaoSelo> opcoes;
  const RespostaSelo({this.dados, this.opcoes = const []});
}

class VerificacaoRepositorio {
  const VerificacaoRepositorio(this._funcoes);
  final FunctionsClient _funcoes;

  Future<DadosVerificacao> porCota(String codigo) async =>
      DadosVerificacao.fromJson(
        await _consultar('verificar_cota', {'codigo': codigo}),
      );

  Future<RespostaSelo> porSelo(String codigo, {String? hashHex}) async {
    final json = await _consultar('verificar_lista', {
      'codigo': codigo,
      'hash': ?hashHex,
    });
    if (json['ambiguo'] == true) {
      return RespostaSelo(
        opcoes: [
          for (final opcao in json['opcoes'] as List)
            OpcaoSelo.fromJson(opcao as Map<String, dynamic>),
        ],
      );
    }
    final dados = DadosVerificacao.fromJson(json);
    if (hashHex != null && dados.lista['hash_hex'] != hashHex.toLowerCase()) {
      throw const ErroApp(
        'selo_divergente',
        'O selo recebido não confere com o hash escolhido.',
      );
    }
    return RespostaSelo(dados: dados);
  }

  Future<Map<String, dynamic>> _consultar(
    String funcao,
    Map<String, String> parametros,
  ) async {
    try {
      final r = await _funcoes
          .invoke(funcao, method: HttpMethod.get, queryParameters: parametros)
          .timeout(const Duration(seconds: 15));
      return (r.data as Map).cast<String, dynamic>();
    } on FunctionException catch (erro) {
      throw switch (erro.status) {
        // PGX-433: sem rede o cliente lança FunctionsFetchException, com status 0.
        0 => ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao')),
        404 => const ErroApp(
          'codigo_nao_encontrado',
          'Código não encontrado. Confira se digitou certo.',
        ),
        429 => const ErroApp(
          'limite_excedido',
          'Muitas consultas. Espere um minuto.',
        ),
        _ => const ErroApp(
          'erro_inesperado',
          'Não foi possível verificar o código.',
        ),
      };
    } on Exception {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
  }
}

final verificacaoRepositorioProvider = Provider<VerificacaoRepositorio>(
  (ref) => VerificacaoRepositorio(ref.watch(supabaseProvider).functions),
);
