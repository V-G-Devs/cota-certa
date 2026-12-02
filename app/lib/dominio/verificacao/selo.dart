import 'erro_verificacao.dart';
import 'hash.dart';
import 'jcs.dart';

/// Jogo como entra no selo `lista-v1`.
class JogoParaSelo {
  final int ordem;
  final List<int> dezenas;
  final int custoCt;
  const JogoParaSelo({required this.ordem, required this.dezenas, required this.custoCt});

  factory JogoParaSelo.fromJson(Map<String, dynamic> j) => JogoParaSelo(
    ordem: j['ordem'] as int,
    dezenas: (j['dezenas'] as List).cast<int>(),
    custoCt: j['custoCt'] as int,
  );
}

/// Lista selada, com as mesmas chaves camelCase do tipo TS `ListaParaSelo`.
class ListaParaSelo {
  final String bolaoId;
  final int concurso;
  final int configVersao;
  final String formato;
  final String seladaEm;
  final List<JogoParaSelo> jogos;
  const ListaParaSelo({
    required this.bolaoId,
    required this.concurso,
    required this.configVersao,
    required this.formato,
    required this.seladaEm,
    required this.jogos,
  });

  factory ListaParaSelo.fromJson(Map<String, dynamic> j) => ListaParaSelo(
    bolaoId: j['bolaoId'] as String,
    concurso: j['concurso'] as int,
    configVersao: j['configVersao'] as int,
    formato: j['formato'] as String,
    seladaEm: j['seladaEm'] as String,
    jogos: [
      for (final jogo in j['jogos'] as List) JogoParaSelo.fromJson(jogo as Map<String, dynamic>),
    ],
  );
}

class SeloCalculado {
  final String versao;
  final String canonico;
  final String hashHex;
  final String codigoPublico;
  const SeloCalculado({
    required this.versao,
    required this.canonico,
    required this.hashHex,
    required this.codigoPublico,
  });
}

final _formatoUtc = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$');

/// Selo `lista-v1` para verificação no app (F13). O selo oficial vem do banco (`selar_lista`,
/// F08); este port tem de dar o mesmo `C028-3EBE` do vetor. Port de `selo.ts`.
SeloCalculado calcularSelo(ListaParaSelo lista) {
  if (!_formatoUtc.hasMatch(lista.seladaEm)) throw const ErroVerificacao('data_invalida');
  if (lista.jogos.isEmpty) throw const ErroVerificacao('lista_invalida');
  final ordens = <int>{};
  final jogos = <Map<String, Object?>>[];
  for (final j in lista.jogos) {
    if (!ordens.add(j.ordem)) throw const ErroVerificacao('lista_invalida');
    final dezenas = [...j.dezenas]..sort();
    for (var i = 0; i < dezenas.length; i++) {
      final d = dezenas[i];
      if (d < 1 || d > 60 || (i > 0 && d == dezenas[i - 1])) {
        throw const ErroVerificacao('lista_invalida');
      }
    }
    jogos.add({'custo_ct': j.custoCt, 'dezenas': dezenas, 'ordem': j.ordem});
  }
  final canonico = canonicalizar({
    'bolao_id': lista.bolaoId.toLowerCase(),
    'concurso': lista.concurso,
    'config_versao': lista.configVersao,
    'formato': lista.formato,
    'jogos': jogos,
    'selada_em': lista.seladaEm,
    'v': 'lista-v1',
  });
  final hashHex = sha256Hex(canonico);
  final codigoPublico = '${hashHex.substring(0, 4)}-${hashHex.substring(4, 8)}'.toUpperCase();
  return SeloCalculado(
    versao: 'v1',
    canonico: canonico,
    hashHex: hashHex,
    codigoPublico: codigoPublico,
  );
}
