import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'erros.dart';

final supabaseProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

/// Chama uma RPC e converte o resultado. Erros viram [ErroApp] já traduzido.
Future<T> chamarRpc<T>(
  Ref ref,
  String nome,
  Map<String, dynamic> params,
  T Function(dynamic) converter,
) async {
  final dynamic resposta;
  try {
    resposta = await ref
        .read(supabaseProvider)
        .rpc(nome, params: params)
        .timeout(const Duration(seconds: 15));
  } on PostgrestException catch (e) {
    throw erroDePostgrest(e);
  } on http.ClientException {
    throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
  } on TimeoutException {
    throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
  } catch (_) {
    throw ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado'));
  }
  return converter(resposta);
}
