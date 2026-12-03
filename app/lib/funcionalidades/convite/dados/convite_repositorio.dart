import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/supabase.dart';
import '../../conta/dados/conta_repositorio.dart' show RpcBruta;
import 'modelos_convite.dart';

export 'modelos_convite.dart';

/// Status HTTP e corpo da Edge `obter_convite`.
typedef RespostaEdge = (int status, Object? corpo);

/// 429 do convite: texto próprio, mais curto que o do login (Ruling R15).
const mensagemMuitasTentativasConvite = 'Muitas tentativas. Espere alguns minutos.';

/// Convite e reserva (F05). O visitante lê pela Edge (sem login); reservar e fila são RPCs.
/// Erros saem como [ErroApp] já traduzido.
class ConviteRepositorio {
  // Campos privados: os testes implementam a classe sem precisar dos getters.
  // ignore: prefer_initializing_formals
  ConviteRepositorio({required Future<RespostaEdge> Function(String codigo) obterBruto, required RpcBruta rpc})
      // ignore: prefer_initializing_formals
      : _obterBruto = obterBruto,
        // ignore: prefer_initializing_formals
        _rpc = rpc;
  final Future<RespostaEdge> Function(String codigo) _obterBruto;
  final RpcBruta _rpc;

  Future<ResumoConvite> obter(String codigo) async {
    final RespostaEdge r;
    try {
      r = await _obterBruto(codigo);
    } catch (_) {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
    final (status, corpo) = r;
    return switch (status) {
      200 => ResumoConvite.deJson(Map<String, dynamic>.from(corpo! as Map)),
      404 => const ResumoConvite(situacao: SituacaoConvite.inexistente),
      410 => const ResumoConvite(situacao: SituacaoConvite.revogado),
      429 => throw const ErroApp('muitas_tentativas', mensagemMuitasTentativasConvite),
      _ => throw ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado')),
    };
  }

  Future<dynamic> _chamar(String nome, Map<String, dynamic> params) async {
    try {
      return await _rpc(nome, params);
    } on PostgrestException catch (e) {
      throw erroDePostgrest(e);
    } catch (_) {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
  }

  Map<String, dynamic> _json(Object? v) => Map<String, dynamic>.from(v! as Map);

  Future<ReservaFeita> reservar(PedidoReserva p) async => ReservaFeita.deJson(_json(await _chamar('reservar_cotas', {
        'p_codigo': p.codigo,
        'p_quantidade': p.quantidade,
        'p_nome': p.nome,
        'p_dividida_com': p.divididaCom,
        'p_declarou_18': p.declarou18,
        'p_versao_combinados': p.versaoCombinados,
        'p_chave_idempotencia': p.chave,
      })));

  /// Aceita a oferta da fila ([PedidoReserva.filaId]) com os combinados vigentes (D-14.4).
  Future<ReservaFeita> aceitarOferta(PedidoReserva p) async =>
      ReservaFeita.deJson(_json(await _chamar('aceitar_oferta_vaga', {
        'p_fila_id': p.filaId,
        'p_quantidade': p.quantidade,
        'p_versao_combinados': p.versaoCombinados,
        'p_dividida_com': p.divididaCom,
        'p_chave_idempotencia': p.chave,
      })));

  Future<EntradaFila> entrarFila(PedidoFila p) async => EntradaFila.deJson(_json(await _chamar('entrar_fila', {
        'p_codigo': p.codigo,
        'p_quantidade': p.quantidade,
        'p_nome': p.nome,
        'p_declarou_18': p.declarou18,
        'p_versao_combinados': p.versaoCombinados,
      })));

  Future<void> aceitarCombinados({required String bolaoId, required int versao}) async {
    await _chamar('aceitar_combinados', {'p_bolao_id': bolaoId, 'p_versao': versao, 'p_declarou_18': true});
  }
}

final conviteRepositorioProvider = Provider<ConviteRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  return ConviteRepositorio(
    obterBruto: (codigo) async {
      try {
        final r = await cliente.functions.invoke(
          'obter_convite',
          method: HttpMethod.get,
          queryParameters: {'codigo': codigo},
        );
        return (r.status, r.data);
      } on FunctionException catch (e) {
        return (e.status, e.details);
      }
    },
    rpc: (nome, params) => cliente.rpc(nome, params: params),
  );
});
