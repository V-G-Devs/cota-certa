import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';

typedef ChamadorRpcRateio = Future<dynamic> Function(
  String nome,
  Map<String, dynamic> params,
);

typedef ChamadorEdgeRateio = Future<Map<String, dynamic>> Function(
  String funcao,
  Map<String, dynamic> corpo,
);

class FaixaPremiada {
  const FaixaPremiada({
    required this.faixa,
    required this.quantidade,
    required this.valorUnitarioCt,
    this.base,
  });

  final String faixa;
  final int quantidade;
  final int? valorUnitarioCt;
  final String? base;

  factory FaixaPremiada.fromJson(Map<String, dynamic> json) {
    return FaixaPremiada(
      faixa: json['faixa'] as String,
      quantidade: (json['quantidade'] as num).toInt(),
      valorUnitarioCt: (json['valor_unitario_ct'] as num?)?.toInt(),
      base: json['base'] as String?,
    );
  }
}

class ParticipanteRateio {
  const ParticipanteRateio({
    required this.nomeCurto,
    required this.cotas,
    required this.valorCt,
  });

  final String nomeCurto;
  final int cotas;
  final int valorCt;

  factory ParticipanteRateio.fromJson(Map<String, dynamic> json) {
    return ParticipanteRateio(
      nomeCurto: json['nome_curto'] as String,
      cotas: (json['cotas'] as num).toInt(),
      valorCt: (json['valor_ct'] as num).toInt(),
    );
  }
}

class MeuPremio {
  const MeuPremio({
    required this.premioParticipanteId,
    required this.valorCt,
    required this.cotas,
    required this.estado,
    required this.enviadoEm,
    required this.recebidoEm,
    required this.comprovanteId,
    required this.chaveMascara,
    required this.atrasado,
    required this.naoConfirmadoPeloParticipante,
  });

  final String? premioParticipanteId;
  final int valorCt;
  final int cotas;
  final String estado;
  final DateTime? enviadoEm;
  final DateTime? recebidoEm;
  final String? comprovanteId;
  final String? chaveMascara;
  final bool atrasado;
  final bool naoConfirmadoPeloParticipante;

  factory MeuPremio.fromJson(Map<String, dynamic> json) {
    return MeuPremio(
      premioParticipanteId: json['premio_participante_id'] as String?,
      valorCt: (json['valor_ct'] as num).toInt(),
      cotas: (json['cotas'] as num).toInt(),
      estado: json['estado'] as String,
      enviadoEm: json['enviado_em'] != null
          ? DateTime.parse(json['enviado_em'] as String)
          : null,
      recebidoEm: json['recebido_em'] != null
          ? DateTime.parse(json['recebido_em'] as String)
          : null,
      comprovanteId: json['comprovante_id'] as String?,
      chaveMascara: json['chave_mascara'] as String?,
      atrasado: (json['atrasado'] as bool?) ?? false,
      naoConfirmadoPeloParticipante:
          (json['nao_confirmado_pelo_participante'] as bool?) ?? false,
    );
  }
}

class ResumoRepassesEncerrado {
  const ResumoRepassesEncerrado({
    required this.confirmados,
    required this.naoConfirmados,
    required this.total,
  });

  final int confirmados;
  final int naoConfirmados;
  final int total;

  factory ResumoRepassesEncerrado.fromJson(Map<String, dynamic> json) {
    return ResumoRepassesEncerrado(
      confirmados: (json['confirmados'] as num?)?.toInt() ?? 0,
      naoConfirmados: (json['nao_confirmados'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
    );
  }
}

class RateioBolao {
  const RateioBolao({
    required this.estagio,
    required this.bloqueio,
    required this.faixasPremiadas,
    required this.brutoCt,
    required this.irCt,
    required this.liquidoEstCt,
    required this.estimativaIncompleta,
    required this.recebidoCt,
    required this.diferencaCt,
    required this.justificativa,
    required this.comprovanteId,
    required this.cotasElegiveis,
    required this.regra,
    required this.porParticipante,
    required this.meuPremio,
    required this.guiaPremioAlto,
    required this.resgateAte,
    required this.confirmadoEm,
    required this.diasParaAtraso,
    this.ehOrganizador = false,
    this.aliquotaIrBp = 3000,
    this.resumoRepasses,
    this.coorganizadorNome,
    this.premiado = false,
    this.estadoBolao,
    this.custoRegistradoCt = 0,
    this.atrasoRateio = false,
    this.rateioPreviaId,
    this.divisaoPrevia = const [],
  });

  final String estagio;
  final String? bloqueio;
  final List<FaixaPremiada> faixasPremiadas;
  final int? brutoCt;
  final int? irCt;
  final int? liquidoEstCt;
  final bool estimativaIncompleta;
  final int? recebidoCt;
  final int? diferencaCt;
  final String? justificativa;
  final String? comprovanteId;
  final int cotasElegiveis;
  final String regra;
  final List<ParticipanteRateio> porParticipante;
  final MeuPremio? meuPremio;
  final bool guiaPremioAlto;
  final String? resgateAte;
  final DateTime? confirmadoEm;
  final int diasParaAtraso;
  final bool ehOrganizador;
  final int aliquotaIrBp;
  final ResumoRepassesEncerrado? resumoRepasses;
  final String? coorganizadorNome;
  final bool premiado;
  final String? estadoBolao;
  final int custoRegistradoCt;
  final bool atrasoRateio;
  final String? rateioPreviaId;
  final List<ParticipanteRateio> divisaoPrevia;

  bool get fonteLiquida =>
      faixasPremiadas.isNotEmpty &&
      faixasPremiadas.every((faixa) => faixa.base == 'liquido');
  bool get bloqueado => bloqueio != null;
  bool get confirmado => estagio == 'recebido';

  factory RateioBolao.fromJson(Map<String, dynamic> json) {
    final faixasRaw = json['faixas_premiadas'] as List<dynamic>? ?? const [];
    final partRaw = json['por_participante'] as List<dynamic>? ?? const [];
    final meuRaw = json['meu_premio'];
    final resumoRaw = json['resumo_repasses'];
    final previa = json['previa_final'] as Map<String, dynamic>?;
    final divisaoPrevia =
        previa?['por_participante'] as List<dynamic>? ?? const [];
    return RateioBolao(
      estagio: json['estagio'] as String,
      bloqueio: json['bloqueio'] as String?,
      faixasPremiadas: faixasRaw
          .map((e) => FaixaPremiada.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      brutoCt: (json['bruto_ct'] as num?)?.toInt(),
      irCt: (json['ir_ct'] as num?)?.toInt(),
      liquidoEstCt: (json['liquido_est_ct'] as num?)?.toInt(),
      estimativaIncompleta: (json['estimativa_incompleta'] as bool?) ?? false,
      recebidoCt: (json['recebido_ct'] as num?)?.toInt(),
      diferencaCt: (json['diferenca_ct'] as num?)?.toInt(),
      justificativa: json['justificativa'] as String?,
      comprovanteId: json['comprovante_id'] as String?,
      cotasElegiveis: (json['cotas_elegiveis'] as num?)?.toInt() ?? 0,
      regra:
          (json['regra'] as String?) ??
          'centavos pelo maior resto, desempate pelo número da cota',
      porParticipante: partRaw
          .map((e) => ParticipanteRateio.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      meuPremio: meuRaw is Map<String, dynamic>
          ? MeuPremio.fromJson(meuRaw)
          : null,
      guiaPremioAlto: (json['guia_premio_alto'] as bool?) ?? false,
      resgateAte: json['resgate_ate'] as String?,
      confirmadoEm: json['confirmado_em'] != null
          ? DateTime.parse(json['confirmado_em'] as String)
          : null,
      diasParaAtraso: (json['dias_para_atraso'] as num?)?.toInt() ?? 5,
      ehOrganizador: (json['eh_organizador'] as bool?) ?? false,
      aliquotaIrBp: (json['aliquota_ir_bp'] as num?)?.toInt() ?? 3000,
      resumoRepasses: resumoRaw is Map<String, dynamic>
          ? ResumoRepassesEncerrado.fromJson(resumoRaw)
          : null,
      coorganizadorNome: json['coorganizador_nome'] as String?,
      premiado: json['premiado'] as bool? ?? faixasRaw.isNotEmpty,
      estadoBolao: json['estado_bolao'] as String?,
      custoRegistradoCt: (json['custo_registrado_ct'] as num?)?.toInt() ?? 0,
      atrasoRateio: json['atraso_rateio'] as bool? ?? false,
      rateioPreviaId: previa?['rateio_id'] as String?,
      divisaoPrevia: divisaoPrevia
          .map((e) => ParticipanteRateio.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class RateioRepositorio {
  RateioRepositorio(this._chamarRpc, this._chamarEdge);

  RateioRepositorio.falso()
    : _chamarRpc = ((_, _) async => throw UnimplementedError()),
      _chamarEdge = ((_, _) async => throw UnimplementedError());

  final ChamadorRpcRateio _chamarRpc;
  final ChamadorEdgeRateio _chamarEdge;

  Future<RateioBolao> ler(String bolaoId) async {
    return _executar(() async {
      final resposta = await _chamarRpc('ler_rateio', {
        'p_bolao_id': bolaoId,
      }).timeout(const Duration(seconds: 15));
      return RateioBolao.fromJson(resposta as Map<String, dynamic>);
    });
  }

  Future<String> calcularFinal(
    String bolaoId,
    int recebidoCt,
    String comprovanteId,
    String? justificativa,
  ) async {
    return _executar(() async {
      final resp = await _chamarEdge('processar_rateio', {
        'bolao_id': bolaoId,
        'modo': 'liquido',
        'recebido_ct': recebidoCt,
        'comprovante_id': comprovanteId,
        'justificativa': justificativa,
      }).timeout(const Duration(seconds: 20));
      final rateio = resp['rateio'] as Map<String, dynamic>?;
      final id = rateio?['id'] as String? ?? resp['rateio_id'] as String?;
      if (id == null || id.isEmpty) {
        throw ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado'));
      }
      return id;
    });
  }

  Future<void> confirmar(String bolaoId, String rateioId, String chave) async {
    return _executar(() async {
      await _chamarRpc('confirmar_rateio', {
        'p_bolao_id': bolaoId,
        'p_rateio_id': rateioId,
        'p_chave': chave,
      }).timeout(const Duration(seconds: 15));
    });
  }

  Future<T> _executar<T>(Future<T> Function() fn) async {
    try {
      return await fn();
    } on PostgrestException catch (e) {
      throw erroDePostgrest(e);
    } on FunctionException catch (e) {
      String codigo = 'erro_inesperado';
      final details = e.details;
      if (details is Map && details['codigo'] is String) {
        codigo = details['codigo'] as String;
      } else if (details is String && details.isNotEmpty) {
        try {
          final parsed = jsonDecode(details);
          if (parsed is Map && parsed['codigo'] is String) {
            codigo = parsed['codigo'] as String;
          }
        } catch (_) {}
      }
      throw ErroApp(codigo, mensagemDoCodigo(codigo));
    } on http.ClientException {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    } on TimeoutException {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    } on ErroApp {
      rethrow;
    } catch (_) {
      throw ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado'));
    }
  }
}
