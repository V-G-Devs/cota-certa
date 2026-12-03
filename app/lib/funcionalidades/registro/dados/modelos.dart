class JogoFolha {
  const JogoFolha({
    required this.jogoId,
    required this.ordem,
    required this.volante,
    required this.dezenas,
    required this.custoCt,
    required this.status,
    this.dezenasReais,
    this.versao,
    this.custoRealCt,
  });

  factory JogoFolha.deJson(Map<String, dynamic> j) => JogoFolha(
    jogoId: j['jogo_id'] as String,
    ordem: j['ordem'] as int,
    volante: j['volante'] as int,
    dezenas: List<int>.from(j['dezenas'] as List),
    custoCt: j['custo_ct'] as int,
    status: j['status'] as String,
    dezenasReais: j['dezenas_reais'] == null
        ? null
        : List<int>.from(j['dezenas_reais'] as List),
    versao: j['versao'] as int?,
    custoRealCt: j['custo_real_ct'] as int?,
  );

  final String jogoId;
  final int ordem;
  final int volante;
  final List<int> dezenas;
  final int custoCt;
  final String status;
  final List<int>? dezenasReais;
  final int? versao;
  final int? custoRealCt;

  bool get registrado => status == 'registrado' || status == 'corrigido';

  Map<String, dynamic> emJson() => {
    'jogo_id': jogoId,
    'ordem': ordem,
    'volante': volante,
    'dezenas': dezenas,
    'custo_ct': custoCt,
    'status': status,
    'dezenas_reais': dezenasReais,
    'versao': versao,
    'custo_real_ct': custoRealCt,
  };

  JogoFolha comStatus(String novoStatus) => JogoFolha(
    jogoId: jogoId,
    ordem: ordem,
    volante: volante,
    dezenas: dezenas,
    custoCt: custoCt,
    status: novoStatus,
    dezenasReais: dezenasReais,
    versao: versao,
    custoRealCt: custoRealCt,
  );
}

class FolhaRegistro {
  const FolhaRegistro({
    required this.bolaoId,
    required this.nomeBolao,
    required this.organizadorNome,
    required this.concurso,
    required this.fuso,
    required this.estado,
    required this.codigoPublico,
    required this.seladaEm,
    required this.jogosPorVolante,
    required this.limiteRegistro,
    required this.sorteioPrevistoEm,
    required this.esperadoCt,
    required this.precoBaseCt,
    required this.totalJogos,
    required this.registrados,
    required this.naoRegistrados,
    required this.podeEditar,
    required this.jogos,
    this.cotasElegiveis = const [],
    this.offline = false,
    this.pendentes = 0,
    this.mensagem,
  });

  factory FolhaRegistro.deJson(Map<String, dynamic> j) => FolhaRegistro(
    bolaoId: j['bolao_id'] as String,
    nomeBolao: j['nome_bolao'] as String,
    organizadorNome: j['organizador_nome'] as String,
    concurso: j['concurso'] as int,
    fuso: j['fuso'] as String? ?? 'America/Sao_Paulo',
    estado: j['estado'] as String,
    codigoPublico: j['codigo_publico'] as String,
    seladaEm: DateTime.parse(j['selada_em'] as String),
    jogosPorVolante: j['jogos_por_volante'] as int,
    limiteRegistro: DateTime.parse(j['limite_registro'] as String),
    sorteioPrevistoEm: DateTime.parse(j['sorteio_previsto_em'] as String),
    esperadoCt: j['esperado_ct'] as int,
    precoBaseCt: j['preco_base_ct'] as int,
    totalJogos: j['total_jogos'] as int,
    registrados: j['registrados'] as int,
    naoRegistrados: j['nao_registrados'] as int,
    podeEditar: j['pode_editar'] as bool,
    jogos: (j['jogos'] as List)
        .map((x) => JogoFolha.deJson(Map<String, dynamic>.from(x as Map)))
        .toList(),
    cotasElegiveis: List<int>.from(j['cotas_elegiveis'] as List? ?? const []),
  );

  final String bolaoId;
  final String nomeBolao;
  final String organizadorNome;
  final int concurso;
  final String fuso;
  final String estado;
  final String codigoPublico;
  final DateTime seladaEm;
  final int jogosPorVolante;
  final DateTime limiteRegistro;
  final DateTime sorteioPrevistoEm;
  final int esperadoCt;
  final int precoBaseCt;
  final int totalJogos;
  final int registrados;
  final int naoRegistrados;
  final bool podeEditar;
  final List<JogoFolha> jogos;
  final List<int> cotasElegiveis;
  final bool offline;
  final int pendentes;
  final String? mensagem;

  Map<String, dynamic> emJson() => {
    'bolao_id': bolaoId,
    'nome_bolao': nomeBolao,
    'organizador_nome': organizadorNome,
    'concurso': concurso,
    'fuso': fuso,
    'estado': estado,
    'codigo_publico': codigoPublico,
    'selada_em': seladaEm.toUtc().toIso8601String(),
    'jogos_por_volante': jogosPorVolante,
    'limite_registro': limiteRegistro.toUtc().toIso8601String(),
    'sorteio_previsto_em': sorteioPrevistoEm.toUtc().toIso8601String(),
    'esperado_ct': esperadoCt,
    'preco_base_ct': precoBaseCt,
    'total_jogos': totalJogos,
    'registrados': registrados,
    'nao_registrados': naoRegistrados,
    'pode_editar': podeEditar,
    'jogos': jogos.map((j) => j.emJson()).toList(),
    'cotas_elegiveis': cotasElegiveis,
  };

  FolhaRegistro comProgresso(
    List<JogoFolha> novosJogos, {
    bool offline = false,
    int pendentes = 0,
    String? mensagem,
  }) => FolhaRegistro(
    bolaoId: bolaoId,
    nomeBolao: nomeBolao,
    organizadorNome: organizadorNome,
    concurso: concurso,
    fuso: fuso,
    estado: estado,
    codigoPublico: codigoPublico,
    seladaEm: seladaEm,
    jogosPorVolante: jogosPorVolante,
    limiteRegistro: limiteRegistro,
    sorteioPrevistoEm: sorteioPrevistoEm,
    esperadoCt: esperadoCt,
    precoBaseCt: precoBaseCt,
    totalJogos: totalJogos,
    registrados: novosJogos.where((j) => j.registrado).length,
    naoRegistrados: naoRegistrados,
    podeEditar: podeEditar,
    jogos: novosJogos,
    cotasElegiveis: cotasElegiveis,
    offline: offline,
    pendentes: pendentes,
    mensagem: mensagem,
  );
}

class MarcacaoPendente {
  const MarcacaoPendente({
    required this.bolaoId,
    required this.jogoId,
    required this.volante,
    required this.chave,
    required this.criadaEm,
  });

  factory MarcacaoPendente.deJson(Map<String, dynamic> j) => MarcacaoPendente(
    bolaoId: j['bolao_id'] as String,
    jogoId: j['jogo_id'] as String,
    volante: j['volante'] as int,
    chave: j['chave'] as String,
    criadaEm: DateTime.parse(j['criada_em'] as String),
  );

  final String bolaoId;
  final String jogoId;
  final int volante;
  final String chave;
  final DateTime criadaEm;

  Map<String, dynamic> emJson() => {
    'bolao_id': bolaoId,
    'jogo_id': jogoId,
    'volante': volante,
    'chave': chave,
    'criada_em': criadaEm.toUtc().toIso8601String(),
  };
}

class ResultadoConclusao {
  const ResultadoConclusao({
    required this.estado,
    required this.registrados,
    required this.naoRegistrados,
    required this.esperadoCt,
    required this.valorPagoCt,
    required this.diferencaCt,
    required this.devolucaoTotalCt,
  });

  factory ResultadoConclusao.deJson(Map<String, dynamic> j) =>
      ResultadoConclusao(
        estado: j['estado'] as String,
        registrados: j['registrados'] as int,
        naoRegistrados: j['nao_registrados'] as int,
        esperadoCt: j['esperado_ct'] as int,
        valorPagoCt: j['valor_pago_ct'] as int,
        diferencaCt: j['diferenca_ct'] as int,
        devolucaoTotalCt: j['devolucao_total_ct'] as int,
      );

  final String estado;
  final int registrados;
  final int naoRegistrados;
  final int esperadoCt;
  final int valorPagoCt;
  final int diferencaCt;
  final int devolucaoTotalCt;
}
