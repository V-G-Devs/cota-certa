// Modelos do assistente de criação (B01–B06). Dinheiro sempre em centavos inteiros.

DateTime _instante(Object? v) => DateTime.parse(v as String).toUtc();
DateTime? _instanteOuNulo(Object? v) => v == null ? null : _instante(v);
int _inteiro(Object? v) => (v as num).toInt();

/// Intervalo do Postgres em texto (`02:00:00`, `48:00:00`, `30 days`).
Duration intervaloDoPostgres(String texto) {
  final dias = RegExp(r'(\d+)\s+days?').firstMatch(texto);
  final hms = RegExp(r'(\d+):(\d{2}):(\d{2})').firstMatch(texto);
  return Duration(
    days: dias == null ? 0 : int.parse(dias.group(1)!),
    hours: hms == null ? 0 : int.parse(hms.group(1)!),
    minutes: hms == null ? 0 : int.parse(hms.group(2)!),
    seconds: hms == null ? 0 : int.parse(hms.group(3)!),
  );
}

/// Regras da configuração vigente aplicadas ao bolão (`interno.regras_bolao`).
class RegrasBolao {
  final int precoBaseCt;
  final int cotaMinCt;
  final int totalCotasMax;
  final int nomeMin;
  final int nomeMax;
  final int dezenasMax;
  final DateTime fechamentoPadrao;
  final DateTime fechamentoMaximo;
  final DateTime aberturaLotericas;
  final Duration conciliacao;
  final Duration selo;
  final bool abacatepayBeta;
  const RegrasBolao({
    required this.precoBaseCt,
    required this.cotaMinCt,
    required this.totalCotasMax,
    required this.nomeMin,
    required this.nomeMax,
    required this.dezenasMax,
    required this.fechamentoPadrao,
    required this.fechamentoMaximo,
    required this.aberturaLotericas,
    required this.conciliacao,
    required this.selo,
    this.abacatepayBeta = false,
  });

  factory RegrasBolao.deJson(Map<String, dynamic> j) => RegrasBolao(
        precoBaseCt: _inteiro(j['preco_base_ct']),
        cotaMinCt: _inteiro(j['cota_min_ct']),
        totalCotasMax: _inteiro(j['total_cotas_max']),
        nomeMin: _inteiro(j['nome_min']),
        nomeMax: _inteiro(j['nome_max']),
        dezenasMax: _inteiro(j['dezenas_max']),
        fechamentoPadrao: _instante(j['fechamento_padrao']),
        fechamentoMaximo: _instante(j['fechamento_maximo']),
        aberturaLotericas: _instante(j['abertura_lotericas']),
        conciliacao: intervaloDoPostgres(j['conciliacao'] as String),
        selo: intervaloDoPostgres(j['selo'] as String),
        abacatepayBeta: j['abacatepay_beta'] == true,
      );
}

/// Item de `listar_concursos_disponiveis`.
class ConcursoDisponivel {
  final String id;
  final int numero;
  final String nome;
  final DateTime sorteioPrevistoEm;
  final DateTime? fechamentoPadrao;
  final DateTime? fechamentoMaximo;
  const ConcursoDisponivel({
    required this.id,
    required this.numero,
    required this.nome,
    required this.sorteioPrevistoEm,
    this.fechamentoPadrao,
    this.fechamentoMaximo,
  });

  factory ConcursoDisponivel.deJson(Map<String, dynamic> j) => ConcursoDisponivel(
        id: j['id'] as String,
        numero: _inteiro(j['numero']),
        nome: j['nome'] as String,
        sorteioPrevistoEm: _instante(j['sorteio_previsto_em']),
        fechamentoPadrao: _instanteOuNulo(j['fechamento_padrao']),
        fechamentoMaximo: _instanteOuNulo(j['fechamento_maximo']),
      );
}

/// Chave Pix do rascunho como o servidor mostra: nunca a chave em claro.
class ChavePixResumo {
  final String tipo;
  final String mascara;
  final String nomeRecebedor;
  const ChavePixResumo({required this.tipo, required this.mascara, required this.nomeRecebedor});
}

/// Projeção do rascunho (`ler_rascunho` / `editar_rascunho`).
class RascunhoBolao {
  final String id;
  final String nome;
  final String cor;
  final String estado;
  final String concursoId;
  final String? codigo;
  final int cotaCt;
  final int totalCotas;
  final int maxPorPessoa;
  final DateTime fechaEm;
  final DateTime conciliacaoAte;
  final DateTime seloLimiteEm;
  final String modoNumeros;
  final String formato;
  final String modoPix;
  final bool exigeAprovacao;
  final ChavePixResumo? chavePix;
  final String passoRascunho;
  final RegrasBolao regras;

  /// Os 10 itens de `combinados-v1` (só em `ler_rascunho`).
  final List<String> combinados;

  const RascunhoBolao({
    required this.id,
    required this.nome,
    required this.cor,
    required this.estado,
    required this.concursoId,
    this.codigo,
    required this.cotaCt,
    required this.totalCotas,
    required this.maxPorPessoa,
    required this.fechaEm,
    required this.conciliacaoAte,
    required this.seloLimiteEm,
    required this.modoNumeros,
    required this.formato,
    required this.modoPix,
    required this.exigeAprovacao,
    this.chavePix,
    required this.passoRascunho,
    required this.regras,
    this.combinados = const [],
  });

  /// Mesma projeção com outra lista de combinados.
  RascunhoBolao comCombinados(List<String> itens) => RascunhoBolao(
        id: id,
        nome: nome,
        cor: cor,
        estado: estado,
        concursoId: concursoId,
        codigo: codigo,
        cotaCt: cotaCt,
        totalCotas: totalCotas,
        maxPorPessoa: maxPorPessoa,
        fechaEm: fechaEm,
        conciliacaoAte: conciliacaoAte,
        seloLimiteEm: seloLimiteEm,
        modoNumeros: modoNumeros,
        formato: formato,
        modoPix: modoPix,
        exigeAprovacao: exigeAprovacao,
        chavePix: chavePix,
        passoRascunho: passoRascunho,
        regras: regras,
        combinados: itens,
      );

  factory RascunhoBolao.deJson(Map<String, dynamic> j) {
    final chave = j['chave_pix'] as Map?;
    final combinados = j['combinados'] as Map?;
    return RascunhoBolao(
      id: j['id'] as String,
      nome: j['nome'] as String,
      cor: j['cor'] as String,
      estado: j['estado'] as String,
      concursoId: j['concurso_id'] as String,
      codigo: j['codigo'] as String?,
      cotaCt: _inteiro(j['cota_ct']),
      totalCotas: _inteiro(j['total_cotas']),
      maxPorPessoa: _inteiro(j['max_por_pessoa']),
      fechaEm: _instante(j['fecha_em']),
      conciliacaoAte: _instante(j['conciliacao_ate']),
      seloLimiteEm: _instante(j['selo_limite_em']),
      modoNumeros: j['modo_numeros'] as String,
      formato: j['formato'] as String,
      modoPix: j['modo_pix'] as String,
      exigeAprovacao: j['exige_aprovacao'] == true,
      chavePix: chave == null
          ? null
          : ChavePixResumo(
              tipo: chave['tipo'] as String,
              mascara: chave['mascara'] as String,
              nomeRecebedor: chave['nome_recebedor'] as String,
            ),
      passoRascunho: j['passo_rascunho'] as String? ?? 'cotas',
      regras: RegrasBolao.deJson(Map<String, dynamic>.from(j['regras'] as Map)),
      combinados: [for (final i in (combinados?['itens'] as List? ?? const [])) i as String],
    );
  }
}

/// Resposta da Edge `simular_jogos`.
class ResumoSimulacao {
  final int arrecadacaoCt;
  final int jogos;
  final Map<int, int> porTamanho;
  final int custoCt;
  final int sobraCt;
  final bool suficiente;
  const ResumoSimulacao({
    required this.arrecadacaoCt,
    required this.jogos,
    this.porTamanho = const {},
    required this.custoCt,
    required this.sobraCt,
    required this.suficiente,
  });

  factory ResumoSimulacao.deJson(Map<String, dynamic> j) => ResumoSimulacao(
        arrecadacaoCt: _inteiro(j['arrecadacaoCt']),
        jogos: _inteiro(j['jogos']),
        porTamanho: {
          for (final e in ((j['porTamanho'] as Map?) ?? const {}).entries)
            int.parse(e.key as String): _inteiro(e.value),
        },
        custoCt: _inteiro(j['custoCt']),
        sobraCt: _inteiro(j['sobraCt']),
        suficiente: j['suficiente'] == true,
      );
}

/// Resultado de `publicar_bolao`.
class BolaoPublicado {
  final String codigo;
  final String compromissoHex;
  final String urlConvite;
  const BolaoPublicado({required this.codigo, required this.compromissoHex, required this.urlConvite});
}

/// Resposta da Edge `gerar_pix_teste`.
class PixTeste {
  final String copiaECola;
  final String nomeRecebedor;
  final String mascara;
  const PixTeste({required this.copiaECola, required this.nomeRecebedor, required this.mascara});
}
