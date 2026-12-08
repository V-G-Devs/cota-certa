import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/supabase.dart';
import '../../conta/dados/conta_repositorio.dart' show RpcBruta;
import '../../convite/dados/modelos_convite.dart' show ReservaFeita;

/// Pedido de entrada aberto (`listar_pedidos_entrada`). Telefone só chega ao organizador (D-14.3).
class PedidoEntrada {
  final String filaId;
  final String nome;
  final String? telefone;
  final int quantidade;
  final DateTime pedidoEm;
  const PedidoEntrada({
    required this.filaId,
    required this.nome,
    this.telefone,
    required this.quantidade,
    required this.pedidoEm,
  });

  factory PedidoEntrada.deJson(Map<String, dynamic> j) => PedidoEntrada(
        filaId: j['fila_id'] as String,
        nome: j['nome'] as String,
        telefone: j['telefone'] as String?,
        quantidade: (j['quantidade'] as num).toInt(),
        pedidoEm: DateTime.parse(j['pedido_em'] as String).toUtc(),
      );
}

/// Ações do organizador sobre o bolão (F05.6 a F05.8). Toda chamada é RPC autenticada.
class GestaoRepositorio {
  GestaoRepositorio(this._rpc);
  final RpcBruta _rpc;

  Future<dynamic> _chamar(String nome, Map<String, dynamic> params) async {
    try {
      return await _rpc(nome, params);
    } on PostgrestException catch (e) {
      throw erroDePostgrest(e);
    } catch (_) {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
  }

  Future<List<PedidoEntrada>> pedidos(String bolaoId) async {
    final r = await _chamar('listar_pedidos_entrada', {'p_bolao_id': bolaoId});
    return [for (final p in (r as List? ?? const [])) PedidoEntrada.deJson(Map<String, dynamic>.from(p as Map))];
  }

  /// [motivo] vai para `fila_entrada.motivo_decisao` (PGX-471, só na recusa).
  Future<void> decidir(String filaId, {required bool aprovar, String? motivo}) => _chamar('decidir_entrada', {
    'p_fila_id': filaId,
    'p_aprovar': aprovar,
    if (motivo != null && motivo.trim().isNotEmpty) 'p_motivo': motivo.trim(),
  });

  Future<void> configurarAprovacao(String bolaoId, bool exige) =>
      _chamar('configurar_aprovacao', {'p_bolao_id': bolaoId, 'p_exige': exige});

  Future<String> novoCodigo(String bolaoId) async {
    final r = await _chamar('rotacionar_convite', {'p_bolao_id': bolaoId});
    return (r as Map)['codigo'] as String;
  }

  Future<ReservaFeita> cadastrarManual({
    required String bolaoId,
    required String nome,
    required int quantidade,
    required bool declarou18,
    required String chave,
  }) async {
    final r = await _chamar('reservar_presencial', {
      'p_bolao_id': bolaoId,
      'p_nome': nome,
      'p_quantidade': quantidade,
      'p_declarou_18': declarou18,
      'p_chave_idempotencia': chave,
    });
    return ReservaFeita.deJson(Map<String, dynamic>.from(r as Map));
  }

  Future<({String token, DateTime expiraEm})> convidarCoorganizador(String bolaoId) async {
    final r = Map<String, dynamic>.from(await _chamar('convidar_coorganizador', {'p_bolao_id': bolaoId}) as Map);
    return (token: r['token'] as String, expiraEm: DateTime.parse(r['expira_em'] as String).toUtc());
  }

  Future<String> aceitarCoorganizacao(String token) async {
    final r = await _chamar('aceitar_coorganizacao', {'p_token': token});
    return (r as Map)['bolao_id'] as String;
  }

  Future<void> removerCoorganizador(String bolaoId) => _chamar('remover_coorganizador', {'p_bolao_id': bolaoId});
}

final gestaoRepositorioProvider = Provider<GestaoRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  return GestaoRepositorio((nome, params) => cliente.rpc(nome, params: params));
});
