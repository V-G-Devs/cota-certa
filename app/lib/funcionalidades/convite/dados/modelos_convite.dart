// Modelos do convite (F05). Espelham a resposta da Edge obter_convite e das RPCs de reserva e fila.
// Dinheiro em centavos inteiros; datas em UTC.

DateTime? _data(Object? v) => v == null ? null : DateTime.parse(v as String).toUtc();
int _int(Object? v) => (v as num?)?.toInt() ?? 0;
int? _intOuNulo(Object? v) => (v as num?)?.toInt();
Map<String, dynamic>? _mapa(Object? v) => v == null ? null : Map<String, dynamic>.from(v as Map);

enum SituacaoConvite { ok, inexistente, revogado }

class OrganizadorConvite {
  final String nomeCurto;
  final String iniciais;
  final bool verificado;
  const OrganizadorConvite({required this.nomeCurto, required this.iniciais, required this.verificado});
}

/// Bolão como o convite mostra. Fora de `aberto` só vêm nome, estado e fechamento (L-23).
class BolaoConvite {
  final String? id;
  final String nome;
  final String estado;
  final DateTime? fechaEm;
  final String? concursoNome;
  final DateTime? sorteioPrevistoEm;
  final OrganizadorConvite? organizador;
  final int cotaCt;
  final int totalCotas;
  final int maxPorPessoa;
  final bool exigeAprovacao;

  const BolaoConvite({
    this.id,
    required this.nome,
    required this.estado,
    this.fechaEm,
    this.concursoNome,
    this.sorteioPrevistoEm,
    this.organizador,
    this.cotaCt = 0,
    this.totalCotas = 0,
    this.maxPorPessoa = 0,
    this.exigeAprovacao = false,
  });

  bool get aberto => estado == 'aberto';

  factory BolaoConvite.deJson(Map<String, dynamic> j) {
    final concurso = _mapa(j['concurso']);
    final org = _mapa(j['organizador']);
    return BolaoConvite(
      id: j['id'] as String?,
      nome: j['nome'] as String,
      estado: j['estado'] as String,
      fechaEm: _data(j['fecha_em']),
      concursoNome: concurso?['nome'] as String?,
      sorteioPrevistoEm: _data(concurso?['sorteio_previsto_em']),
      organizador: org == null
          ? null
          : OrganizadorConvite(
              nomeCurto: (org['nome_curto'] as String?) ?? '',
              iniciais: (org['iniciais'] as String?) ?? '',
              verificado: org['verificado'] == true,
            ),
      cotaCt: _int(j['cota_ct']),
      totalCotas: _int(j['total_cotas']),
      maxPorPessoa: _int(j['max_por_pessoa']),
      exigeAprovacao: j['exige_aprovacao'] == true,
    );
  }
}

/// Só números (D-14.7): o visitante nunca vê nomes.
class ContagensConvite {
  final int livres;
  final int reservadas;
  final int pagas;
  final int disponiveis;
  final int participantes;
  const ContagensConvite({
    required this.livres,
    required this.reservadas,
    required this.pagas,
    required this.disponiveis,
    required this.participantes,
  });

  factory ContagensConvite.deJson(Map<String, dynamic> j) => ContagensConvite(
        livres: _int(j['livres']),
        reservadas: _int(j['reservadas']),
        pagas: _int(j['pagas']),
        disponiveis: _int(j['disponiveis']),
        participantes: _int(j['participantes']),
      );
}

class CombinadosConvite {
  final int versao;
  final String hashHex;
  final List<String> itens;
  const CombinadosConvite({required this.versao, required this.hashHex, required this.itens});

  factory CombinadosConvite.deJson(Map<String, dynamic> j) => CombinadosConvite(
        versao: _int(j['versao']),
        hashHex: (j['hash_hex'] as String?) ?? '',
        itens: [for (final i in (j['itens'] as List? ?? const [])) '$i'],
      );
}

/// Entrada de quem está logado na fila (lotação ou aprovação).
class FilaMinha {
  final String id;
  final String motivo;
  final String estado;
  final int? posicao;
  final int quantidade;
  final DateTime? ofertaAte;
  const FilaMinha({
    required this.id,
    required this.motivo,
    required this.estado,
    this.posicao,
    required this.quantidade,
    this.ofertaAte,
  });

  bool get ofertada => estado == 'ofertada';

  factory FilaMinha.deJson(Map<String, dynamic> j) => FilaMinha(
        id: j['id'] as String,
        motivo: j['motivo'] as String,
        estado: j['estado'] as String,
        posicao: _intOuNulo(j['posicao']),
        quantidade: _int(j['quantidade']),
        ofertaAte: _data(j['oferta_ate']),
      );
}

class MinhaSituacao {
  final String papel;
  final int cotas;
  final String? reservaAtivaId;
  final FilaMinha? fila;

  /// Num bolão com aprovação, já pode reservar (o servidor decide, com a regra de `reservar_cotas`).
  final bool entradaLiberada;
  final int? aceiteVersao;
  final bool reaceitePendente;
  const MinhaSituacao({
    required this.papel,
    required this.cotas,
    this.reservaAtivaId,
    this.fila,
    this.entradaLiberada = false,
    this.aceiteVersao,
    this.reaceitePendente = false,
  });

  factory MinhaSituacao.deJson(Map<String, dynamic> j) {
    final fila = _mapa(j['fila']);
    return MinhaSituacao(
      papel: (j['papel'] as String?) ?? 'participante',
      cotas: _int(j['cotas']),
      reservaAtivaId: j['reserva_ativa_id'] as String?,
      fila: fila == null ? null : FilaMinha.deJson(fila),
      entradaLiberada: j['entrada_liberada'] == true,
      aceiteVersao: _intOuNulo(j['aceite_versao']),
      reaceitePendente: j['reaceite_pendente'] == true,
    );
  }
}

/// Resposta de `obter_convite`.
class ResumoConvite {
  final SituacaoConvite situacao;
  final BolaoConvite? bolao;
  final ContagensConvite? contagens;
  final bool lotado;
  final CombinadosConvite? combinados;
  final MinhaSituacao? minhaSituacao;

  const ResumoConvite({
    required this.situacao,
    this.bolao,
    this.contagens,
    this.lotado = false,
    this.combinados,
    this.minhaSituacao,
  });

  factory ResumoConvite.deJson(Map<String, dynamic> j) {
    final situacao = switch (j['situacao']) {
      'ok' => SituacaoConvite.ok,
      'revogado' => SituacaoConvite.revogado,
      _ => SituacaoConvite.inexistente,
    };
    final bolao = _mapa(j['bolao']);
    final contagens = _mapa(j['contagens']);
    final combinados = _mapa(j['combinados']);
    final minha = _mapa(j['minha_situacao']);
    return ResumoConvite(
      situacao: situacao,
      bolao: bolao == null ? null : BolaoConvite.deJson(bolao),
      contagens: contagens == null ? null : ContagensConvite.deJson(contagens),
      lotado: j['lotado'] == true,
      combinados: combinados == null ? null : CombinadosConvite.deJson(combinados),
      minhaSituacao: minha == null ? null : MinhaSituacao.deJson(minha),
    );
  }
}

/// Formulário de C03. A [chave] de idempotência nasce com a tela e se repete nos reenvios.
class PedidoReserva {
  final String codigo;
  final int quantidade;
  final String nome;
  final String? divididaCom;
  final bool declarou18;
  final int versaoCombinados;
  final String chave;

  /// Oferta da fila sendo aceita (C03 chama `aceitar_oferta_vaga` em vez de `reservar_cotas`).
  final String? filaId;

  const PedidoReserva({
    required this.codigo,
    required this.quantidade,
    required this.nome,
    this.divididaCom,
    required this.declarou18,
    required this.versaoCombinados,
    required this.chave,
    this.filaId,
  });
}

/// Formulário de C04 (lista de espera ou pedido de aprovação).
class PedidoFila {
  final String codigo;
  final int quantidade;
  final String nome;
  final bool declarou18;
  final int versaoCombinados;
  const PedidoFila({
    required this.codigo,
    required this.quantidade,
    required this.nome,
    required this.declarou18,
    required this.versaoCombinados,
  });
}

class ReservaFeita {
  final String reservaId;
  final String bolaoId;
  final List<int> numeros;
  final DateTime expiraEm;
  final int totalCt;
  const ReservaFeita({
    required this.reservaId,
    required this.bolaoId,
    required this.numeros,
    required this.expiraEm,
    required this.totalCt,
  });

  factory ReservaFeita.deJson(Map<String, dynamic> j) => ReservaFeita(
        reservaId: j['reserva_id'] as String,
        bolaoId: j['bolao_id'] as String,
        numeros: [for (final n in (j['numeros'] as List? ?? const [])) (n as num).toInt()],
        expiraEm: _data(j['expira_em'])!,
        totalCt: _int(j['total_ct']),
      );
}

class EntradaFila {
  final String filaId;
  final String motivo;
  final int? posicao;
  const EntradaFila({required this.filaId, required this.motivo, this.posicao});

  factory EntradaFila.deJson(Map<String, dynamic> j) => EntradaFila(
        filaId: j['fila_id'] as String,
        motivo: j['motivo'] as String,
        posicao: _intOuNulo(j['posicao']),
      );
}
