import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import '../../conta/dados/conta_repositorio.dart' show RpcBruta;
import 'modelos.dart';

/// Repositório do fechamento, selo e cancelamento (F08.11–F08.13).
class FechamentoRepositorio {
  FechamentoRepositorio(this._rpc);

  final RpcBruta _rpc;

  Future<dynamic> _chamar(String nome, Map<String, dynamic> params) async {
    try {
      return await _rpc(nome, params);
    } on PostgrestException catch (e) {
      throw erroDePostgrest(e);
    } on ErroApp {
      rethrow;
    } catch (_) {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
  }

  Future<Fechamento> ler(String bolaoId) async {
    final r = await _chamar('ler_fechamento', {'p_bolao_id': bolaoId});
    return Fechamento.fromJson(Map<String, dynamic>.from(r as Map));
  }

  Future<ResultadoSelo> selar(String bolaoId, String listaId) async {
    final r = await _chamar('selar_lista', {
      'p_bolao_id': bolaoId,
      'p_lista_id': listaId,
    });
    return ResultadoSelo.fromJson(Map<String, dynamic>.from(r as Map));
  }

  Future<void> fechar(String bolaoId) async {
    await _chamar('fechar_bolao', {'p_bolao_id': bolaoId});
  }

  /// Aba Manual da E02 (modo "Eu escolho os números"): substitui os jogos do organizador.
  Future<void> salvarJogosManuais(String bolaoId, List<List<int>> jogos) async {
    await _chamar('salvar_jogos_manuais', {'p_bolao_id': bolaoId, 'p_jogos': jogos});
  }

  Future<void> cancelar(String bolaoId, String motivo, String chave) async {
    await _chamar('cancelar_bolao', {
      'p_bolao_id': bolaoId,
      'p_motivo': motivo,
      'p_chave': chave,
    });
  }

  Future<ListaSelada> lerListaSelada(String bolaoId) async {
    final r = await _chamar('ler_lista_selada', {'p_bolao_id': bolaoId});
    return ListaSelada.fromJson(Map<String, dynamic>.from(r as Map));
  }
}
