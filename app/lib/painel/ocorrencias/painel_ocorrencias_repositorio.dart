import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../nucleo/erros.dart';

class ItemFila {
  const ItemFila({
    required this.id,
    required this.protocolo,
    required this.tipo,
    required this.origem,
    required this.estado,
    required this.prioridade,
    this.bolaoNome,
    this.responsavel,
    required this.versao,
    required this.criadaEm,
  });

  final String id, protocolo, tipo, origem, estado, prioridade;
  final String? bolaoNome, responsavel;
  final int versao;
  final DateTime criadaEm;

  factory ItemFila.fromJson(Map<String, dynamic> json) => ItemFila(
    id: json['id'] as String,
    protocolo: json['protocolo'] as String,
    tipo: json['tipo'] as String,
    origem: json['origem'] as String,
    estado: json['estado'] as String,
    prioridade: json['prioridade'] as String,
    bolaoNome: json['bolao_nome'] as String?,
    responsavel: json['responsavel_nome_curto'] as String?,
    versao: json['versao'] as int,
    criadaEm: DateTime.parse(json['criada_em'] as String),
  );
}

class PainelOcorrenciasRepositorio {
  const PainelOcorrenciasRepositorio(this._cliente);
  final SupabaseClient _cliente;

  Future<dynamic> _chamar(Map<String, dynamic> corpo) async {
    try {
      final resposta = await _cliente.functions
          .invoke('painel_ocorrencias', body: corpo)
          .timeout(const Duration(seconds: 15));
      return resposta.data;
    } on FunctionException catch (e) {
      final detalhes = e.details;
      final codigo = detalhes is Map && detalhes['codigo'] is String
          ? detalhes['codigo'] as String
          : 'erro_inesperado';
      final mensagem = switch (codigo) {
        'mfa_exigido' => 'Confirme a verificação em duas etapas.',
        'conflito_interesse' =>
          'Você participa deste bolão e não pode triar esta ocorrência.',
        'transicao_invalida' => 'Esta mudança de estado não está disponível.',
        'responsavel_sem_papel' =>
          'O responsável precisa ter permissão de triagem.',
        _ => mensagemDoCodigo(codigo),
      };
      throw ErroApp(codigo, mensagem);
    } on TimeoutException {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
  }

  Future<List<ItemFila>> fila({String? estado, DateTime? antesDe}) async {
    final dados = await _chamar({
      'acao': 'listar',
      'estado': ?estado,
      'antes_de': ?antesDe?.toUtc().toIso8601String(),
    });
    final itens = dados['ocorrencias'] as List;
    return itens
        .map((item) => ItemFila.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> ler(String id, String motivo) async {
    final dados = await _chamar({
      'acao': 'ler',
      'ocorrencia_id': id,
      'motivo': motivo,
    }) as Map<String, dynamic>;
    return dados['ocorrencia'] as Map<String, dynamic>;
  }

  Future<int> triar({
    required String id,
    required int versao,
    required String estado,
    String? responsavelId,
    required String prioridade,
    String? notaInterna,
    required String motivo,
  }) async {
    final dados = await _chamar({
      'acao': 'triar',
      'ocorrencia_id': id,
      'versao': versao,
      'estado': estado,
      'responsavel_id': ?responsavelId,
      'prioridade': prioridade,
      'nota_interna': ?notaInterna,
      'motivo': motivo,
    });
    return dados['versao'] as int;
  }
}
