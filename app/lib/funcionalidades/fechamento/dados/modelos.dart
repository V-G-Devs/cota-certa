/// Fase do fluxo de fechamento devolvida por `ler_fechamento`.
enum FaseFechamento {
  aberto,
  conciliando,
  revisao,
  semJogos,
  selado,
  cancelado;

  static FaseFechamento fromJson(String? valor) => switch (valor) {
    'aberto' => FaseFechamento.aberto,
    'conciliando' => FaseFechamento.conciliando,
    'revisao' => FaseFechamento.revisao,
    'sem_jogos' => FaseFechamento.semJogos,
    'selado' => FaseFechamento.selado,
    'cancelado' => FaseFechamento.cancelado,
    _ => FaseFechamento.aberto,
  };
}

class PreviaJogo {
  const PreviaJogo({required this.ordem, required this.dezenas});

  final int ordem;
  final List<int> dezenas;

  factory PreviaJogo.fromJson(Map<String, dynamic> j) => PreviaJogo(
    ordem: (j['ordem'] as num).toInt(),
    dezenas: (j['dezenas'] as List).map((e) => (e as num).toInt()).toList(),
  );
}

class ListaCandidata {
  const ListaCandidata({
    required this.id,
    required this.versao,
    required this.base,
    required this.jogos,
    required this.custoCt,
    required this.sobraCt,
    required this.dezenasSugeridasUsadas,
    required this.previa,
  });

  final String id;
  final int versao;
  final String base;
  final int jogos;
  final int custoCt;
  final int sobraCt;
  final int dezenasSugeridasUsadas;
  final List<PreviaJogo> previa;

  factory ListaCandidata.fromJson(Map<String, dynamic> j) => ListaCandidata(
    id: j['id'] as String,
    versao: (j['versao'] as num).toInt(),
    base: j['base'] as String,
    jogos: (j['jogos'] as num).toInt(),
    custoCt: (j['custo_ct'] as num).toInt(),
    sobraCt: (j['sobra_ct'] as num).toInt(),
    dezenasSugeridasUsadas: (j['dezenas_sugeridas_usadas'] as num?)?.toInt() ?? 0,
    previa: ((j['previa'] as List?) ?? const [])
        .map((e) => PreviaJogo.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );
}

class VerificacaoPendente {
  const VerificacaoPendente({
    required this.pagamentoId,
    required this.reservaId,
    required this.nomeCurto,
    required this.valorCt,
    this.chaveAntigaMascara,
    this.estado = 'verificacao_pendente',
  });

  final String pagamentoId;
  final String reservaId;
  final String nomeCurto;
  final int valorCt;
  final String? chaveAntigaMascara;
  final String estado;

  factory VerificacaoPendente.fromJson(Map<String, dynamic> j) => VerificacaoPendente(
    pagamentoId: j['pagamento_id'] as String,
    reservaId: (j['reserva_id'] as String?) ?? '',
    nomeCurto: j['nome_curto'] as String,
    valorCt: (j['valor_ct'] as num).toInt(),
    chaveAntigaMascara: j['chave_antiga_mascara'] as String?,
    estado: (j['estado'] as String?) ?? 'verificacao_pendente',
  );
}

class Fechamento {
  const Fechamento({
    required this.estado,
    required this.fase,
    required this.fechaEm,
    required this.conciliacaoAte,
    required this.seloLimiteEm,
    this.agoraServidor,
    this.compromissoSementeHex,
    this.publicadoEm,
    required this.formato,
    required this.cotasPagas,
    required this.totalPagoCt,
    required this.cotasFora,
    this.lista,
    this.verificacoesPendentes,
    this.pendentesConfirmacao,
    this.devolucoesPendentes,
    this.ehOrganizador = false,
    this.modoNumeros = 'sugestoes',
    this.jogosManuais,
  });

  final String estado;
  final FaseFechamento fase;
  final DateTime fechaEm;
  final DateTime conciliacaoAte;
  final DateTime seloLimiteEm;
  final DateTime? agoraServidor;
  final String? compromissoSementeHex;
  final DateTime? publicadoEm;
  final String formato;
  final int cotasPagas;
  final int totalPagoCt;
  final int cotasFora;
  final ListaCandidata? lista;
  final List<VerificacaoPendente>? verificacoesPendentes;
  final int? pendentesConfirmacao;
  final int? devolucoesPendentes;
  final bool ehOrganizador;

  /// `sugestoes`, `surpresinha` ou `manual` ("Eu escolho os números", D-13.1).
  final String modoNumeros;

  /// Jogos informados pelo organizador na aba Manual (só para ele).
  final List<List<int>>? jogosManuais;

  factory Fechamento.fromJson(Map<String, dynamic> j) {
    final temChavesOrg =
        j.containsKey('verificacoes_pendentes') || j.containsKey('pendentes_confirmacao');
    return Fechamento(
      estado: j['estado'] as String,
      fase: FaseFechamento.fromJson(j['fase'] as String?),
      fechaEm: DateTime.parse(j['fecha_em'] as String),
      conciliacaoAte: DateTime.parse(j['conciliacao_ate'] as String),
      seloLimiteEm: DateTime.parse(j['selo_limite_em'] as String),
      agoraServidor: j['agora_servidor'] != null ? DateTime.parse(j['agora_servidor'] as String) : null,
      compromissoSementeHex: j['compromisso_semente_hex'] as String?,
      publicadoEm: j['publicado_em'] != null ? DateTime.parse(j['publicado_em'] as String) : null,
      formato: (j['formato'] as String?) ?? 'so6',
      cotasPagas: (j['cotas_pagas'] as num?)?.toInt() ?? 0,
      totalPagoCt: (j['total_pago_ct'] as num?)?.toInt() ?? 0,
      cotasFora: (j['cotas_fora'] as num?)?.toInt() ?? 0,
      lista: j['lista'] is Map
          ? ListaCandidata.fromJson(Map<String, dynamic>.from(j['lista'] as Map))
          : null,
      verificacoesPendentes: j['verificacoes_pendentes'] is List
          ? (j['verificacoes_pendentes'] as List)
                .map((e) => VerificacaoPendente.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList()
          : null,
      pendentesConfirmacao: (j['pendentes_confirmacao'] as num?)?.toInt(),
      devolucoesPendentes: (j['devolucoes_pendentes'] as num?)?.toInt(),
      ehOrganizador: temChavesOrg,
      modoNumeros: (j['modo_numeros'] as String?) ?? 'sugestoes',
      jogosManuais: j['jogos_manuais'] is List
          ? (j['jogos_manuais'] as List)
                .map((jogo) => (jogo as List).map((d) => (d as num).toInt()).toList())
                .toList()
          : null,
    );
  }
}

class ResultadoSelo {
  const ResultadoSelo({
    required this.listaId,
    required this.hash,
    required this.codigoPublico,
    required this.seladaEm,
    required this.origem,
  });

  final String listaId;
  final String hash;
  final String codigoPublico;
  final DateTime seladaEm;
  final String origem;

  factory ResultadoSelo.fromJson(Map<String, dynamic> j) => ResultadoSelo(
    listaId: j['lista_id'] as String,
    hash: j['hash'] as String,
    codigoPublico: j['codigo_publico'] as String,
    seladaEm: DateTime.parse(j['selada_em'] as String),
    origem: j['origem'] as String,
  );
}

class JogoSelado {
  const JogoSelado({
    required this.ordem,
    required this.dezenas,
    required this.custoCt,
    required this.origem,
  });

  final int ordem;
  final List<int> dezenas;
  final int custoCt;
  final String origem;

  factory JogoSelado.fromJson(Map<String, dynamic> j) => JogoSelado(
    ordem: (j['ordem'] as num).toInt(),
    dezenas: (j['dezenas'] as List).map((e) => (e as num).toInt()).toList(),
    custoCt: (j['custo_ct'] as num).toInt(),
    origem: j['origem'] as String,
  );
}

class ListaSelada {
  const ListaSelada({
    required this.listaId,
    required this.codigoPublico,
    required this.hash,
    required this.seladaEm,
    required this.origem,
    required this.sementeHex,
    required this.jogos,
    required this.custoCt,
    required this.sobraCt,
    this.nomeBolao = '',
  });

  final String listaId;
  final String codigoPublico;
  final String hash;
  final DateTime seladaEm;
  final String origem;
  final String sementeHex;
  final List<JogoSelado> jogos;
  final int custoCt;
  final int sobraCt;
  final String nomeBolao;

  factory ListaSelada.fromJson(Map<String, dynamic> j) => ListaSelada(
    listaId: j['lista_id'] as String,
    codigoPublico: j['codigo_publico'] as String,
    hash: j['hash'] as String,
    seladaEm: DateTime.parse(j['selada_em'] as String),
    origem: j['origem'] as String,
    sementeHex: j['semente_hex'] as String,
    jogos: ((j['jogos'] as List?) ?? const [])
        .map((e) => JogoSelado.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    custoCt: (j['custo_ct'] as num).toInt(),
    sobraCt: (j['sobra_ct'] as num).toInt(),
    nomeBolao: (j['nome_bolao'] as String?) ?? '',
  );
}

class Devolucao {
  const Devolucao({
    required this.ajusteId,
    this.cotaNumero,
    this.titularId,
    required this.titularNomeCurto,
    required this.tipo,
    required this.valorDevidoCt,
    required this.valorDevolvidoCt,
    required this.estado,
  });

  final String ajusteId;
  final int? cotaNumero;
  final String? titularId;
  final String titularNomeCurto;
  final String tipo;
  final int valorDevidoCt;
  final int valorDevolvidoCt;
  final String estado;

  int get saldoCt => valorDevidoCt - valorDevolvidoCt;

  factory Devolucao.fromJson(Map<String, dynamic> j) => Devolucao(
    ajusteId: j['ajuste_id'] as String,
    cotaNumero: (j['cota_numero'] as num?)?.toInt(),
    titularId: j['titular_id'] as String?,
    titularNomeCurto: (j['titular_nome_curto'] as String?) ?? 'Participante',
    tipo: j['tipo'] as String,
    valorDevidoCt: (j['valor_devido_ct'] as num).toInt(),
    valorDevolvidoCt: (j['valor_devolvido_ct'] as num).toInt(),
    estado: j['estado'] as String,
  );
}

enum OrigemDevolucao {
  fechamento('Ficou de fora no fechamento'),
  verificacao('Pix achado na verificação'),
  cancelamento('Cancelamento'),
  registro('Jogos não registrados'),
  desistencia('Desistência'),
  excesso('Valor pago a maior'),
  outras('Outras devoluções');

  const OrigemDevolucao(this.rotulo);
  final String rotulo;

  static OrigemDevolucao doTipo(String tipo) => switch (tipo) {
    'devolucao_fora_do_jogo' || 'fora_do_jogo' => fechamento,
    'verificacao' => verificacao,
    'devolucao_cancelamento' || 'cancelamento' => cancelamento,
    'devolucao_jogo_nao_registrado' || 'nao_registrado' => registro,
    'desistencia' => desistencia,
    'excesso' => excesso,
    _ => outras,
  };
}

class ResumoDevolucoes {
  ResumoDevolucoes(Iterable<Devolucao> devolucoes) {
    for (final devolucao in devolucoes) {
      final origem = OrigemDevolucao.doTipo(devolucao.tipo);
      grupos.putIfAbsent(origem, () => []).add(devolucao);
      if (devolucao.estado != 'cancelado') {
        _devidoCt += devolucao.valorDevidoCt;
        _devolvidoCt += devolucao.valorDevolvidoCt;
      }
    }
  }

  final grupos = <OrigemDevolucao, List<Devolucao>>{};
  int _devidoCt = 0;
  int _devolvidoCt = 0;
  int get devidoCt => _devidoCt;
  int get devolvidoCt => _devolvidoCt;
}

/// A RPC da F08 omite o ID. Só um participante recebe uma lista já limitada
/// ao titular. Para uma lista de organizador, o ID é indispensável.
Iterable<Devolucao> parcelasDoTitular(
  Iterable<Devolucao> devolucoes,
  String perfilId, {
  bool somenteTitularNaRpc = false,
}) => devolucoes.where(
  (d) => d.titularId == perfilId || (d.titularId == null && somenteTitularNaRpc),
);
