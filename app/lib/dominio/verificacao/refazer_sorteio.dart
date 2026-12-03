import 'dart:convert';

import 'compromisso.dart';
import 'conferencia.dart';
import 'maior_resto.dart';
import 'semente.dart' show gerarSurpresinha;
import 'selo.dart';

class DadosVerificacao {
  final Map<String, dynamic> cota;
  final Map<String, dynamic> bolao;
  final Map<String, dynamic> lista;
  final Map<String, dynamic> semente;
  final Map<String, dynamic> reproducao;
  final Map<String, dynamic> rateio;
  final Map<String, dynamic> conferencia;
  final int fotosNoPrazo;

  const DadosVerificacao._({
    required this.cota,
    required this.bolao,
    required this.lista,
    required this.semente,
    required this.reproducao,
    required this.rateio,
    required this.conferencia,
    required this.fotosNoPrazo,
  });

  factory DadosVerificacao.fromJson(Map<String, dynamic> json) =>
      DadosVerificacao._(
        cota: _objeto(json['cota']),
        bolao: _objeto(json['bolao']),
        lista: _objeto(json['lista']),
        semente: _objeto(json['semente']),
        reproducao: _objeto(json['reproducao']),
        rateio: _objeto(json['rateio']),
        conferencia: _objeto(json['conferencia']),
        fotosNoPrazo: json['fotos_no_prazo'] as int? ?? 0,
      );
}

Map<String, dynamic> _objeto(Object? objeto) =>
    objeto is Map<String, dynamic> ? objeto : const {};

class JogoConferido {
  final int ordem;
  final bool igual;
  const JogoConferido(this.ordem, this.igual);
}

class ResultadoRefazer {
  final bool compromissoConfere;
  final bool seloConfere;
  final List<JogoConferido> jogos;
  final String? codigoCalculado;
  final bool? rateioConfere;

  /// `null` quando ainda não há resultado aplicado ao bolão.
  final bool? conferenciaConfere;
  final Contagens? totaisCalculados;

  const ResultadoRefazer({
    required this.compromissoConfere,
    required this.seloConfere,
    required this.jogos,
    required this.codigoCalculado,
    required this.rateioConfere,
    this.conferenciaConfere,
    this.totaisCalculados,
  });
}

List<int> _sortearContextoLegado(
  String semente,
  int ordem,
  int dezenas,
  Map<int, JogoParaSelo> jogos,
) {
  final anteriores = [
    for (final j in jogos.values)
      if (j.ordem < ordem) j.dezenas.toSet(),
  ];
  // montagem-v1 usa a primeira tentativa com menos de seis dezenas em comum com os jogos anteriores.
  for (var tentativa = 0; tentativa < 1000; tentativa++) {
    final gerado = gerarSurpresinha(
      semente,
      'jogo-$ordem-$tentativa',
      1,
      dezenas: dezenas,
    ).single;
    if (anteriores.every((jogo) => gerado.where(jogo.contains).length < 6)) {
      return gerado;
    }
  }
  return const [];
}

bool _iguais(List<int> a, List<int> b) =>
    a.length == b.length &&
    Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);

List<JogoConferido> _conferirJogos(
  String semente,
  Iterable<JogoParaSelo> jogos,
  Map<String, dynamic> reproducao,
) {
  final porOrdem = {for (final jogo in jogos) jogo.ordem: jogo};
  if (reproducao['algoritmo_versao'] != 'montagem-v1') return const [];
  final vistos = <int>{};
  final conferidos = <JogoConferido>[];
  for (final item in reproducao['surpresinha'] as List? ?? const []) {
    final grupo = _objeto(item);
    final ordens = (grupo['ordens'] as List).cast<int>();
    final contexto = grupo['contexto'] as String?;
    final dezenas = porOrdem[ordens.firstOrNull]?.dezenas.length;
    final valido =
        ordens.isNotEmpty &&
        ordens.length == grupo['quantidade'] &&
        dezenas != null;
    final sorteados = valido && contexto != null
        ? gerarSurpresinha(semente, contexto, ordens.length, dezenas: dezenas)
        : const <List<int>>[];
    for (var i = 0; i < ordens.length; i++) {
      final ordem = ordens[i];
      final jogo = porOrdem[ordem];
      final gerado = !valido || jogo == null
          ? const <int>[]
          : contexto == null
          ? _sortearContextoLegado(
              semente,
              ordem,
              jogo.dezenas.length,
              porOrdem,
            )
          : sorteados[i];
      conferidos.add(
        JogoConferido(
          ordem,
          vistos.add(ordem) && jogo != null && _iguais(gerado, jogo.dezenas),
        ),
      );
    }
  }
  return conferidos..sort((a, b) => a.ordem.compareTo(b.ordem));
}

bool? _conferirRateio(Map<String, dynamic> rateio) {
  if (rateio.isEmpty) return null;
  try {
    final parcelas = (rateio['parcelas'] as List).map(_objeto).toList();
    final pesos = [for (final parcela in parcelas) parcela['peso'] as int];
    final resto = rateio['resto'] as int;
    if (resto < 0 || resto >= pesos.fold(0, (soma, peso) => soma + peso)) {
      return false;
    }
    final posicoes = List.generate(pesos.length, (i) => i + 1);
    final calculadas = distribuirMaiorResto(
      BigInt.from(resto),
      pesos,
      posicoes,
    );
    return Iterable<int>.generate(parcelas.length).every(
      (i) =>
          calculadas[i].valor ==
              BigInt.from(parcelas[i]['parcela_normalizada'] as int) &&
          calculadas[i].ordem == parcelas[i]['ordem_resto'],
    );
  } catch (_) {
    return false;
  }
}

Contagens _contagensDe(Object? json) {
  final mapa = _objeto(json);
  return Contagens(
    mapa['sena'] as int,
    mapa['quina'] as int,
    mapa['quadra'] as int,
  );
}

/// Refaz a conferência com as dezenas da lista selada (ou as reais, quando o registro foi
/// corrigido) e compara com os totais que o servidor usou no rateio.
({bool confere, Contagens? totais}) _conferirResultado(
  Map<String, dynamic> conferencia,
  List<JogoParaSelo> selados,
) {
  try {
    final porOrdem = {for (final j in selados) j.ordem: j};
    final itens = (conferencia['jogos'] as List).map(_objeto).toList();
    final ordens = {for (final item in itens) item['ordem'] as int};
    if (ordens.length != itens.length ||
        ordens.length != porOrdem.length ||
        !ordens.every(porOrdem.containsKey)) {
      return (confere: false, totais: null);
    }
    final r = conferirLista([
      for (final item in itens)
        JogoConferencia(
          ordem: item['ordem'] as int,
          dezenas:
              (item['dezenas_reais'] as List?)?.cast<int>() ??
              porOrdem[item['ordem']]!.dezenas,
          registrado: item['vale_para_premio'] as bool,
        ),
    ], (conferencia['sorteadas'] as List).cast<int>());
    return (
      confere: r.totais == _contagensDe(conferencia['totais']),
      totais: r.totais,
    );
  } catch (_) {
    return (confere: false, totais: null);
  }
}

Future<ResultadoRefazer> refazerSorteio(DadosVerificacao dados) async {
  var compromissoConfere = false;
  var seloConfere = false;
  String? codigoCalculado;
  var jogos = const <JogoConferido>[];
  ({bool confere, Contagens? totais})? conferencia;
  final revelada = dados.semente['revelada_hex'] as String?;
  try {
    final texto = dados.lista['canonica'] as String;
    final lista = _objeto(jsonDecode(texto));
    final entrada = ListaParaSelo(
      bolaoId: lista['bolao_id'] as String,
      concurso: lista['concurso'] as int,
      configVersao: lista['config_versao'] as int,
      formato: lista['formato'] as String,
      seladaEm: lista['selada_em'] as String,
      jogos: [
        for (final jogo in (lista['jogos'] as List).map(_objeto))
          JogoParaSelo(
            ordem: jogo['ordem'] as int,
            dezenas: (jogo['dezenas'] as List).cast<int>(),
            custoCt: jogo['custo_ct'] as int,
          ),
      ],
    );
    final selo = calcularSelo(entrada);
    codigoCalculado = selo.codigoPublico;
    seloConfere =
        texto == selo.canonico &&
        dados.lista['hash_hex'] == selo.hashHex &&
        dados.lista['codigo_publico'] == selo.codigoPublico;
    if (dados.conferencia.isNotEmpty) {
      conferencia = _conferirResultado(dados.conferencia, entrada.jogos);
    }
    if (revelada != null) {
      compromissoConfere =
          (dados.reproducao['bolao_id'] ?? entrada.bolaoId) ==
              entrada.bolaoId &&
          await compromissoSemente(entrada.bolaoId, revelada) ==
              dados.semente['compromisso_hex'];
      jogos = _conferirJogos(revelada, entrada.jogos, dados.reproducao);
    }
  } catch (_) {
    // Dados públicos truncados ou inválidos viram falha de verificação.
    if (revelada != null) compromissoConfere = false;
  }
  return ResultadoRefazer(
    compromissoConfere: compromissoConfere,
    seloConfere: seloConfere,
    jogos: jogos,
    codigoCalculado: codigoCalculado,
    rateioConfere: _conferirRateio(dados.rateio),
    conferenciaConfere: dados.conferencia.isEmpty
        ? null
        : conferencia?.confere ?? false,
    totaisCalculados: conferencia?.totais,
  );
}
