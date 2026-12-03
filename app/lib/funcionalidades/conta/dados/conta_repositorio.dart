import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import 'modelos.dart';

/// Chamada crua de RPC (`supabase.rpc`), injetável para teste.
typedef RpcBruta = Future<dynamic> Function(String nome, Map<String, dynamic> params);

/// Operações da conta (F03.3–F03.6). Erros saem como [ErroApp] já traduzido.
class ContaRepositorio {
  ContaRepositorio(this._rpc);
  final RpcBruta _rpc;

  Future<dynamic> _chamar(String nome, [Map<String, dynamic> params = const {}]) async {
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

  Map<String, dynamic> _mapa(Object? v) => Map<String, dynamic>.from(v as Map);

  Future<MinhaConta> lerMinhaConta() async => MinhaConta.deJson(_mapa(await _chamar('ler_minha_conta')));

  Future<MinhaConta> atualizarPerfil({required String nome, String? nomeCurto, required int revisao}) async =>
      MinhaConta.deJson(_mapa(await _chamar(
        'atualizar_perfil',
        {'p_nome': nome, 'p_nome_curto': nomeCurto, 'p_revisao': revisao},
      )));

  Future<List<DocumentoVigente>> lerDocumentosVigentes() async => [
        for (final d in (await _chamar('ler_documentos_vigentes') as List)) DocumentoVigente.deJson(_mapa(d)),
      ];

  Future<void> registrarAceites({required Map<String, int> versoes, required bool declarou18}) =>
      _chamar('registrar_aceites_conta', {'p_versoes': versoes, 'p_declarou_18': declarou18});

  Future<ImpedimentosExclusao> consultarImpedimentos() async =>
      ImpedimentosExclusao.deJson(_mapa(await _chamar('consultar_impedimentos_exclusao')));

  /// [chave] de idempotência: a mesma para as tentativas do mesmo pedido.
  Future<PedidoExclusao> solicitarExclusao({required String chave}) async => PedidoExclusao.deJson(
        _mapa(await _chamar('solicitar_exclusao', {'p_confirmacao': 'EXCLUIR', 'p_chave': chave})),
      );

  /// Recibo perdido: troca o recibo do pedido ativo (o antigo deixa de valer). Pede login recente.
  Future<PedidoExclusao> reemitirRecibo() async =>
      PedidoExclusao.deJson(_mapa(await _chamar('reemitir_recibo_exclusao')));

  /// Consulta pública (X04). O banco devolve `{"erro": ...}` em vez de lançar, para o contador
  /// de tentativas sobreviver.
  Future<PedidoResumo> consultarPedido({required String protocolo, required String recibo}) async {
    final r = _mapa(await _chamar('consultar_pedido_privacidade', {'p_protocolo': protocolo, 'p_recibo': recibo}));
    final erro = r['erro'] as String?;
    if (erro != null) throw ErroApp(erro, mensagemDoCodigo(erro));
    return PedidoResumo.deJson(r);
  }

  /// Sem resposta, o WhatsApp fica desligado (o SMS sempre funciona).
  Future<RecursosLogin> lerRecursosLogin() async {
    try {
      final r = _mapa(await _rpc('ler_recursos_login', const {}));
      return RecursosLogin(otpWhatsapp: r['otp_whatsapp'] == true);
    } catch (_) {
      return const RecursosLogin(otpWhatsapp: false);
    }
  }
}
