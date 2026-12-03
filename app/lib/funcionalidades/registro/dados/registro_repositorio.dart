import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../nucleo/erros.dart';
import 'modelos.dart';

class ArquivoFolhaPdf {
  const ArquivoFolhaPdf(this.nome, this.bytes);
  final String nome;
  final Uint8List bytes;
}

class RegistroRepositorio {
  RegistroRepositorio({
    required this._rpc,
    required String urlBase,
    this._baixar,
  }) : _urlBase = Uri.parse(urlBase);

  final Future<dynamic> Function(String, Map<String, dynamic>) _rpc;
  final Uri _urlBase;
  final Future<http.Response> Function(Uri)? _baixar;

  Future<FolhaRegistro> lerFolha(String bolaoId) async {
    final json = await _rpc('ler_folha_registro', {'p_bolao_id': bolaoId});
    return FolhaRegistro.deJson(Map<String, dynamic>.from(json as Map));
  }

  Future<void> marcar(String jogoId, int volante, String chave) async {
    await _rpc('marcar_registro_jogo', {
      'p_jogo_id': jogoId,
      'p_volante': volante,
      'p_chave': chave,
    });
  }

  Future<void> corrigir(
    String jogoId,
    List<int>? dezenasReais,
    String motivo,
    String? provaArquivoId,
    String chave,
  ) async {
    await _rpc('corrigir_registro_jogo', {
      'p_jogo_id': jogoId,
      'p_dezenas_reais': dezenasReais,
      'p_motivo': motivo,
      'p_prova_arquivo_id': provaArquivoId,
      'p_chave': chave,
    });
  }

  Future<ResultadoConclusao> concluir(
    String bolaoId,
    int valorPagoCt,
    List<String> naoRegistrados,
    String? motivo,
    String chave,
  ) async {
    final json = await _rpc('concluir_registro', {
      'p_bolao_id': bolaoId,
      'p_valor_pago_ct': valorPagoCt,
      'p_nao_registrados': naoRegistrados,
      'p_motivo': motivo,
      'p_chave': chave,
    });
    return ResultadoConclusao.deJson(Map<String, dynamic>.from(json as Map));
  }

  Uri urlPdf(String bolaoId) => _urlBase
      .resolve('/functions/v1/gerar_folha_pdf')
      .replace(queryParameters: {'bolao_id': bolaoId});

  Future<ArquivoFolhaPdf> baixarPdf(String bolaoId) async {
    final baixar = _baixar;
    if (baixar == null) {
      throw const ErroApp('erro_inesperado', 'Não foi possível baixar o PDF.');
    }
    final http.Response resposta;
    try {
      resposta = await baixar(urlPdf(bolaoId))
          .timeout(const Duration(seconds: 30));
    } on http.ClientException {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    } on TimeoutException {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
    if (resposta.statusCode != 200) {
      var codigo = 'erro_inesperado';
      try {
        final json = jsonDecode(utf8.decode(resposta.bodyBytes));
        if (json is Map && json['codigo'] is String) {
          codigo = json['codigo'] as String;
        }
      } on FormatException {
        // O gateway também pode responder sem JSON.
      }
      throw ErroApp(codigo, mensagemDoCodigo(codigo));
    }
    final nome = RegExp(r'filename="([\w-]+\.pdf)"')
        .firstMatch(resposta.headers['content-disposition'] ?? '')
        ?.group(1);
    return ArquivoFolhaPdf(nome ?? 'folha-loterica.pdf', resposta.bodyBytes);
  }
}
