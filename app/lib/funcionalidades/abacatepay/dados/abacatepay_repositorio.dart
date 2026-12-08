import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/supabase.dart';
import '../../conta/dados/conta_repositorio.dart' show RpcBruta;
import '../../criar_bolao/dados/criar_bolao_repositorio.dart' show FuncaoBruta;

/// Conexão do organizador com o AbacatePay (F16, beta). Nunca traz a chave.
class ConexaoAbacatePay {
  const ConexaoAbacatePay({
    required this.status,
    required this.saqueDeclaradoAusente,
    required this.taxaPolitica,
    required this.ambiente,
  });

  /// `testando`, `ativa`, `desconectada` ou `erro`.
  final String status;
  final bool saqueDeclaradoAusente;

  /// `organizador` (pago eu) ou `orcamento` (desconta do orçamento dos jogos).
  final String taxaPolitica;
  final String ambiente;

  bool get ativa => status == 'ativa';
  bool get testando => status == 'testando';

  factory ConexaoAbacatePay.deJson(Map<String, dynamic> j) => ConexaoAbacatePay(
    status: j['status'] as String,
    saqueDeclaradoAusente: j['saque_declarado_ausente'] == true,
    taxaPolitica: j['taxa_politica'] as String,
    ambiente: j['ambiente'] as String,
  );
}

/// Pix de teste que o organizador paga para a própria conta (D-14.1).
class PixTesteConexao {
  const PixTesteConexao({required this.brCode, required this.valorCt});
  final String brCode;
  final int valorCt;
}

/// Beta do AbacatePay: recurso do usuário, conexão e Edges de conectar/desconectar.
class AbacatePayRepositorio {
  AbacatePayRepositorio({required this._rpc, required this._funcao});
  final RpcBruta _rpc;
  final FuncaoBruta _funcao;

  Future<dynamic> _chamar(String nome) async {
    try {
      return await _rpc(nome, const {});
    } on PostgrestException catch (e) {
      throw erroDePostgrest(e);
    } catch (_) {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
  }

  /// As Edges da F16 respondem `{ "codigo": "<codigo>" }` nos erros.
  Future<Map<String, dynamic>> _edge(String nome, Map<String, dynamic> corpo) async {
    try {
      final r = await _funcao(nome, corpo);
      return r is Map ? Map<String, dynamic>.from(r) : const {};
    } on FunctionsFetchException {
      // PGX-443: a requisição nem saiu (sem rede).
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    } on FunctionException catch (e) {
      final d = e.details;
      final bruto = d is Map && d['codigo'] is String
          ? d['codigo'] as String
          : d is Map && d['erro'] is String
          ? d['erro'] as String
          : 'erro_inesperado';
      // Nas Edges, chave_invalida é a chave da API recusada; nas RPCs é a chave Pix.
      final codigo = bruto == 'chave_invalida' ? 'abacatepay_chave_recusada' : bruto;
      throw ErroApp(codigo, mensagemDoCodigo(codigo));
    } on ErroApp {
      rethrow;
    } catch (_) {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
  }

  Future<bool> noBeta() async {
    final r = await _chamar('meus_recursos');
    return r is Map && r['abacatepay_beta'] == true;
  }

  /// A conexão em uso (testando ou ativa); senão a mais recente; nula se nunca conectou.
  Future<ConexaoAbacatePay?> minhaConexao() async {
    final lista = [
      for (final c in (await _chamar('ler_minha_conexao_abacatepay') as List))
        ConexaoAbacatePay.deJson(Map<String, dynamic>.from(c as Map)),
    ];
    if (lista.isEmpty) return null;
    return lista.firstWhere((c) => c.ativa || c.testando, orElse: () => lista.first);
  }

  Future<PixTesteConexao> conectar({required String chave, required String taxaPolitica}) async {
    final r = await _edge('conectar_abacatepay', {
      'chave': chave,
      'declaro_sem_saque': true,
      'taxa_politica': taxaPolitica,
    });
    final t = Map<String, dynamic>.from(r['cobranca_teste'] as Map);
    return PixTesteConexao(brCode: t['br_code'] as String, valorCt: (t['valor_ct'] as num).toInt());
  }

  /// Devolve o status depois de conferir o Pix de teste no AbacatePay.
  Future<String> verificar() async => (await _edge('conectar_abacatepay', {'verificar': true}))['status'] as String;

  Future<void> desconectar() => _edge('desconectar_abacatepay', const {});
}

final abacatepayRepositorioProvider = Provider<AbacatePayRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  return AbacatePayRepositorio(
    rpc: (nome, params) => cliente.rpc(nome, params: params),
    funcao: (nome, corpo) async => (await cliente.functions.invoke(nome, body: corpo)).data,
  );
});
