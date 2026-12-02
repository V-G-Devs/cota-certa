import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'erros.dart';

final supabaseProvider = Provider<SupabaseClient>((ref) => Supabase.instance.client);

/// Chama uma RPC e converte o resultado. Erros viram [ErroApp] já traduzido.
Future<T> chamarRpc<T>(
  Ref ref,
  String nome,
  Map<String, dynamic> params,
  T Function(dynamic) converter,
) async {
  final dynamic resposta;
  try {
    resposta = await ref.read(supabaseProvider).rpc(nome, params: params);
  } on PostgrestException catch (e) {
    throw erroDePostgrest(e);
  } catch (_) {
    throw ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado'));
  }
  return converter(resposta);
}
