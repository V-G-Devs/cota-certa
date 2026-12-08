import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import '../../conta/dados/conta_repositorio.dart' show RpcBruta;
import 'modelos.dart';

/// Chamada bruta à Edge `gerar_pix_cota`, injetável em testes.
typedef EdgePixCota = Future<Map<String, dynamic>> Function(String reservaId, String chaveRepeticao);

/// Assinatura do Broadcast `pagamento_atualizado` do canal privado `bolao:<id>`: emite o pagamento_id.
typedef OuvirPagamentos = Stream<String> Function(String bolaoId);

/// Repositório de pagamentos (F06.2–F06.10; F16.11 no automático).
class PagamentosRepositorio {
  PagamentosRepositorio(this._rpc, this._edgePix, [this._ouvir]);

  final RpcBruta _rpc;
  final EdgePixCota _edgePix;
  final OuvirPagamentos? _ouvir;

  /// Sem Realtime (testes, sem Supabase), não emite: a D02 relê por tempo.
  Stream<String> mudancasPagamento(String bolaoId) => _ouvir?.call(bolaoId) ?? const Stream.empty();

  Future<EstadoPagamento> estadoPagamentoReserva(String reservaId) async {
    final r = await _chamar('estado_pagamento_reserva', {'p_reserva_id': reservaId});
    return EstadoPagamento.fromJson(Map<String, dynamic>.from(r as Map));
  }

  Future<ResumoAbacatePay> lerResumoAbacatePay(String bolaoId) async {
    final r = await _chamar('resumo_abacatepay_bolao', {'p_bolao_id': bolaoId});
    return ResumoAbacatePay.fromJson(Map<String, dynamic>.from(r as Map));
  }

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

  Future<PixCota> gerarPix(String reservaId, String chaveRepeticao) async {
    try {
      final dados = await _edgePix(reservaId, chaveRepeticao);
      return PixCota.fromJson(dados);
    } on FunctionException catch (e) {
      final detalhes = e.details;
      final codigo = detalhes is Map && detalhes['codigo'] is String ? detalhes['codigo'] as String : 'erro_inesperado';
      throw ErroApp(codigo, mensagemDoCodigo(codigo));
    } on PostgrestException catch (e) {
      throw erroDePostgrest(e);
    } on ErroApp {
      rethrow;
    } catch (_) {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
  }

  /// Reserva ativa e ainda não paga de quem está logado no bolão, ou `null` (PGX-462).
  Future<String?> minhaReservaPendente(String bolaoId) async {
    final r = await _chamar('minha_reserva_pendente', {'p_bolao_id': bolaoId});
    return r is Map ? r['reserva_id'] as String? : null;
  }

  Future<String> informarPagamento(String reservaId) async {
    final r = await _chamar('informar_pagamento', {'p_reserva_id': reservaId});
    return (r as Map)['estado'] as String;
  }

  Future<Map<String, dynamic>> conciliar(String bolaoId, List<Map<String, dynamic>> itens, String chave) async {
    final r = await _chamar('conciliar_pagamentos_manuais', {
      'p_bolao_id': bolaoId,
      'p_itens': itens,
      'p_chave': chave,
    });
    return Map<String, dynamic>.from(r as Map);
  }

  Future<void> confirmarAvisoPix(String bolaoId, String versaoId) async {
    await _chamar('confirmar_aviso_pix', {'p_bolao_id': bolaoId, 'p_versao_chave_id': versaoId});
  }

  Future<Map<String, dynamic>> alterarRecebedor({
    required String bolaoId,
    required String tipo,
    required String chave,
    required String nome,
    required String motivo,
    required String chaveComando,
  }) async {
    final r = await _chamar('alterar_recebedor_pix', {
      'p_bolao_id': bolaoId,
      'p_tipo': tipo,
      'p_chave': chave,
      'p_nome_recebedor': nome,
      'p_motivo': motivo,
      'p_chave_comando': chaveComando,
    });
    return Map<String, dynamic>.from(r as Map);
  }

  Future<void> registrarDesistencia(String reservaId, String motivo, String chave) async {
    await _chamar('registrar_desistencia', {'p_reserva_id': reservaId, 'p_motivo': motivo, 'p_chave': chave});
  }

  Future<Map<String, dynamic>> registrarDevolucao(
    String ajusteId,
    int valorCt,
    String chave, {
    String? comprovanteId,
  }) async {
    final r = await _chamar('registrar_devolucao', {
      'p_ajuste_id': ajusteId,
      'p_valor_ct': valorCt,
      'p_comprovante_id': comprovanteId,
      'p_chave': chave,
    });
    return Map<String, dynamic>.from(r as Map);
  }

  Future<void> transferirCota(String cotaId, String novoParticipanteId, String motivo, String chave) async {
    await _chamar('transferir_cota', {
      'p_cota_id': cotaId,
      'p_novo_participante_id': novoParticipanteId,
      'p_motivo': motivo,
      'p_chave': chave,
    });
  }

  Future<Map<String, dynamic>> listarPessoas(String bolaoId, {String filtro = 'todos'}) async {
    final r = await _chamar('listar_pessoas', {'p_bolao_id': bolaoId, 'p_filtro': filtro});
    return Map<String, dynamic>.from(r as Map);
  }

  Future<String> gerarTextoLembrete(String bolaoId, {bool incluirPagos = false}) async {
    final r = await _chamar('gerar_texto_lembrete', {'p_bolao_id': bolaoId, 'p_incluir_pagos': incluirPagos});
    return r as String;
  }
}
