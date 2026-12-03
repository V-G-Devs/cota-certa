import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/supabase.dart';
import 'modelos.dart';

class EvidenciasRepositorio {
  const EvidenciasRepositorio(this._ref);

  final Ref _ref;

  SupabaseClient get _cliente => _ref.read(supabaseProvider);

  Future<Cobertura> lerCobertura(String bolaoId) => chamarRpc(
    _ref,
    'ler_cobertura_fotos',
    {'p_bolao_id': bolaoId},
    (dados) => Cobertura.fromJson((dados as Map).cast<String, dynamic>()),
  );

  Future<ResultadoEnvio> enviar(FotoPendente f) async {
    try {
      final authResp = await _cliente.functions
          .invoke(
            'autorizar_upload',
            body: {
              'bolao_id': f.bolaoId,
              'mime': f.mime,
              'bytes': f.bytes.length,
            },
          )
          .timeout(const Duration(seconds: 20));

      final authDados = (authResp.data as Map).cast<String, dynamic>();
      final arquivoId = authDados['arquivo_id'] as String;
      final path = authDados['path'] as String;
      final token = authDados['token'] as String;

      await _cliente.storage
          .from('bilhetes-originais')
          .uploadBinaryToSignedUrl(
            path,
            token,
            f.bytes,
            FileOptions(contentType: f.mime),
          )
          .timeout(const Duration(seconds: 45));

      final pubResp = await _cliente.functions
          .invoke(
            'publicar_evidencia',
            body: {
              'bolao_id': f.bolaoId,
              'arquivo_id': arquivoId,
              'path': path,
              'sha256_cliente': f.sha256,
              'jogo_ids': f.jogoIds,
              'origem_captura': f.origem,
              'area_codigo': f.area.toJson(),
              if (f.substituiId != null) 'substitui_id': f.substituiId,
            },
          )
          .timeout(const Duration(seconds: 30));

      return ResultadoEnvio.fromJson((pubResp.data as Map).cast<String, dynamic>());
    } on FunctionException catch (e) {
      throw _erroDeFunction(e);
    } on StorageException {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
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

  Future<bool> cobrarOrganizador(String bolaoId) => chamarRpc(
    _ref,
    'cobrar_fotos_organizador',
    {'p_bolao_id': bolaoId},
    (dados) => ((dados as Map)['cobrado'] as bool?) ?? false,
  );

  Future<String> urlAssinada(String bucket, String caminho) async {
    try {
      return await _cliente.storage
          .from(bucket)
          .createSignedUrl(caminho, 300)
          .timeout(const Duration(seconds: 15));
    } on http.ClientException {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    } on TimeoutException {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    } catch (_) {
      throw ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado'));
    }
  }

  ErroApp _erroDeFunction(FunctionException e) {
    final details = e.details;
    if (details is Map && details['codigo'] is String) {
      final codigo = details['codigo'] as String;
      return ErroApp(codigo, mensagemDoCodigo(codigo));
    }
    if (e.status == 401) {
      return ErroApp('nao_autenticado', mensagemDoCodigo('nao_autenticado'));
    }
    if (e.status == 403) {
      return ErroApp('sem_permissao', mensagemDoCodigo('sem_permissao'));
    }
    return ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado'));
  }
}
