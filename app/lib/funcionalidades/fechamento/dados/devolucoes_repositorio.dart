import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import '../../conta/dados/conta_repositorio.dart' show RpcBruta;
import '../../pagamentos/dados/pagamentos_repositorio.dart';
import 'modelos.dart';

/// Repositório de devoluções (X15 mínima). Reutiliza [PagamentosRepositorio.registrarDevolucao].
class DevolucoesRepositorio {
  DevolucoesRepositorio(this._rpc, this._pagamentos);

  final RpcBruta _rpc;
  final PagamentosRepositorio _pagamentos;

  Future<List<Devolucao>> ler(String bolaoId) async {
    try {
      final r = await _rpc('ler_devolucoes', {'p_bolao_id': bolaoId});
      return ((r as List?) ?? const [])
          .map((e) => Devolucao.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } on PostgrestException catch (e) {
      throw erroDePostgrest(e);
    } on ErroApp {
      rethrow;
    } catch (_) {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
  }

  Future<void> registrar(String ajusteId, int valorCt, String chave) async {
    await _pagamentos.registrarDevolucao(ajusteId, valorCt, chave);
  }
}
