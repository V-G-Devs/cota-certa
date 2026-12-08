import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';

typedef ChamadorRpcResultado = Future<dynamic> Function(
  String nome,
  Map<String, dynamic> params,
);

class ContagemSorteio {
  const ContagemSorteio({
    required this.sorteioPrevistoEm,
    required this.jogosRegistrados,
    required this.jogosNaoRegistrados,
    required this.codigoPublico,
    required this.fotosComHash,
    required this.cotasPagas,
    required this.totalPagoCt,
  });

  final DateTime sorteioPrevistoEm;
  final int jogosRegistrados;
  final int jogosNaoRegistrados;
  final String? codigoPublico;
  final int fotosComHash;
  final int cotasPagas;
  final int totalPagoCt;

  factory ContagemSorteio.fromJson(Map<String, dynamic> json) {
    return ContagemSorteio(
      sorteioPrevistoEm: DateTime.parse(json['sorteio_previsto_em'] as String),
      jogosRegistrados: (json['jogos_registrados'] as num).toInt(),
      jogosNaoRegistrados: (json['jogos_nao_registrados'] as num).toInt(),
      codigoPublico: json['codigo_publico'] as String?,
      fotosComHash: (json['fotos_com_hash'] as num).toInt(),
      cotasPagas: (json['cotas_pagas'] as num).toInt(),
      totalPagoCt: (json['total_pago_ct'] as num).toInt(),
    );
  }
}

class ResultadoConcurso {
  const ResultadoConcurso({
    required this.versao,
    required this.estado,
    required this.origem,
    required this.dezenas,
    required this.oficialEm,
    required this.faixas,
  });

  final int versao;
  final String estado;
  final String origem;
  final List<int> dezenas;
  final DateTime? oficialEm;
  final Map<String, dynamic> faixas;

  bool get oficial => estado == 'oficial';

  factory ResultadoConcurso.fromJson(Map<String, dynamic> json) {
    final faixasRaw = json['faixas'];
    return ResultadoConcurso(
      versao: (json['versao'] as num).toInt(),
      estado: json['estado'] as String,
      origem: json['origem'] as String,
      dezenas: (json['dezenas'] as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toList(growable: false),
      oficialEm: json['oficial_em'] != null
          ? DateTime.parse(json['oficial_em'] as String)
          : null,
      faixas: faixasRaw is Map<String, dynamic>
          ? Map<String, dynamic>.from(faixasRaw)
          : const {},
    );
  }
}

class ResumoConferencia {
  const ResumoConferencia({
    required this.sena,
    required this.quina,
    required this.quadra,
  });

  final int sena;
  final int quina;
  final int quadra;

  int get totalPremios => sena + quina + quadra;

  factory ResumoConferencia.fromJson(Map<String, dynamic> json) {
    return ResumoConferencia(
      sena: (json['sena'] as num?)?.toInt() ?? 0,
      quina: (json['quina'] as num?)?.toInt() ?? 0,
      quadra: (json['quadra'] as num?)?.toInt() ?? 0,
    );
  }
}

class JogoConferido {
  const JogoConferido({
    required this.ordem,
    required this.dezenas,
    required this.acertadas,
    required this.contagens,
    required this.valeParaPremio,
    required this.teriaAcertado,
    required this.corrigido,
  });

  final int ordem;
  final List<int> dezenas;
  final List<int> acertadas;
  final ResumoConferencia contagens;
  final bool valeParaPremio;
  final bool teriaAcertado;
  final bool corrigido;

  factory JogoConferido.fromJson(Map<String, dynamic> json) {
    return JogoConferido(
      ordem: (json['ordem'] as num).toInt(),
      dezenas: (json['dezenas'] as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toList(growable: false),
      acertadas: (json['acertadas'] as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toList(growable: false),
      contagens: ResumoConferencia.fromJson(json['contagens'] as Map<String, dynamic>),
      valeParaPremio: json['vale_para_premio'] as bool,
      teriaAcertado: json['teria_acertado'] as bool,
      corrigido: json['corrigido'] as bool,
    );
  }
}

class ResultadoBolao {
  const ResultadoBolao({
    required this.estadoBolao,
    this.nomeBolao = '',
    required this.registroNaoDeclarado,
    required this.contagem,
    required this.resultado,
    this.conferido = true,
    required this.premiado,
    required this.resumo,
    required this.jogos,
  });

  final String estadoBolao;

  /// PGX-422: vazio em respostas antigas; o G02 cai no nome padrão.
  final String nomeBolao;
  final bool registroNaoDeclarado;
  final ContagemSorteio contagem;
  final ResultadoConcurso? resultado;

  /// A versão em [resultado] já foi conferida neste bolão (no estado em que está).
  /// Falso no intervalo entre a confirmação e a conferência: o resumo ainda não vale.
  final bool conferido;
  final bool premiado;
  final ResumoConferencia resumo;
  final List<JogoConferido> jogos;

  factory ResultadoBolao.fromJson(Map<String, dynamic> json) {
    final resRaw = json['resultado'];
    final jogosRaw = json['jogos'] as List<dynamic>? ?? const [];
    return ResultadoBolao(
      estadoBolao: json['estado_bolao'] as String,
      nomeBolao: (json['nome_bolao'] as String?) ?? '',
      registroNaoDeclarado: json['registro_nao_declarado'] as bool,
      contagem: ContagemSorteio.fromJson(json['contagem'] as Map<String, dynamic>),
      resultado: resRaw is Map<String, dynamic>
          ? ResultadoConcurso.fromJson(resRaw)
          : null,
      conferido: json['conferido'] as bool? ?? true,
      premiado: json['premiado'] as bool,
      resumo: ResumoConferencia.fromJson(json['resumo'] as Map<String, dynamic>),
      jogos: jogosRaw
          .map((e) => JogoConferido.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class ResultadoRepositorio {
  ResultadoRepositorio(this._chamar);

  final ChamadorRpcResultado _chamar;

  Future<ResultadoBolao> ler(String bolaoId) async {
    try {
      final resposta = await _chamar('ler_resultado_bolao', {'p_bolao_id': bolaoId})
          .timeout(const Duration(seconds: 15));
      return ResultadoBolao.fromJson(resposta as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      throw erroDePostgrest(e);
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
