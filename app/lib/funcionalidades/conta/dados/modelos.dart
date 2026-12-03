// Modelos da conta (F03). JSON vindo das RPCs `ler_minha_conta`, `ler_documentos_vigentes`,
// `consultar_impedimentos_exclusao`, `solicitar_exclusao` e `consultar_pedido_privacidade`.

DateTime? _data(Object? v) => v == null ? null : DateTime.parse(v as String).toUtc();

class PedidoResumo {
  final String protocolo;
  final String estado;
  final DateTime? prazoEm;
  final DateTime? liberacaoPrevista;
  final DateTime? concluidoEm;
  const PedidoResumo({
    required this.protocolo,
    required this.estado,
    this.prazoEm,
    this.liberacaoPrevista,
    this.concluidoEm,
  });

  factory PedidoResumo.deJson(Map<String, dynamic> j) => PedidoResumo(
        protocolo: j['protocolo'] as String,
        estado: j['estado'] as String,
        prazoEm: _data(j['prazo_em']),
        liberacaoPrevista: _data(j['liberacao_prevista']),
        concluidoEm: _data(j['concluido_em']),
      );
}

class MinhaConta {
  final String perfilId;
  final String? nome;
  final String? nomeCurto;
  final String telefoneE164;
  final int revisao;
  final String status;
  final bool aceitesPendentes;
  final bool jaAceitou;
  final PedidoResumo? pedidoPrivacidade;
  const MinhaConta({
    required this.perfilId,
    required this.nome,
    required this.nomeCurto,
    required this.telefoneE164,
    required this.revisao,
    required this.status,
    required this.aceitesPendentes,
    required this.jaAceitou,
    this.pedidoPrivacidade,
  });

  factory MinhaConta.deJson(Map<String, dynamic> j) => MinhaConta(
        perfilId: j['perfil_id'] as String,
        nome: j['nome'] as String?,
        nomeCurto: j['nome_curto'] as String?,
        telefoneE164: (j['telefone'] as String?) ?? '',
        revisao: (j['revisao'] as num).toInt(),
        status: j['status'] as String,
        aceitesPendentes: j['aceites_pendentes'] as bool,
        jaAceitou: j['ja_aceitou'] as bool,
        pedidoPrivacidade: j['pedido_privacidade'] == null
            ? null
            : PedidoResumo.deJson(Map<String, dynamic>.from(j['pedido_privacidade'] as Map)),
      );
}

class DocumentoVigente {
  final String tipo;
  final int versao;
  final String titulo;
  final String conteudo;
  final bool aceito;
  final DateTime? aceitoEm;
  const DocumentoVigente({
    required this.tipo,
    required this.versao,
    required this.titulo,
    required this.conteudo,
    required this.aceito,
    this.aceitoEm,
  });

  factory DocumentoVigente.deJson(Map<String, dynamic> j) => DocumentoVigente(
        tipo: j['tipo'] as String,
        versao: (j['versao'] as num).toInt(),
        titulo: j['titulo'] as String,
        conteudo: j['conteudo'] as String,
        aceito: (j['aceito'] as bool?) ?? false,
        aceitoEm: _data(j['aceito_em']),
      );
}

class Impedimento {
  final String bolaoId;
  final String bolaoNome;
  final String motivo;
  final DateTime? liberacaoPrevista;
  const Impedimento({required this.bolaoId, required this.bolaoNome, required this.motivo, this.liberacaoPrevista});

  factory Impedimento.deJson(Map<String, dynamic> j) => Impedimento(
        bolaoId: j['bolao_id'] as String,
        bolaoNome: j['bolao_nome'] as String,
        motivo: j['motivo'] as String,
        liberacaoPrevista: _data(j['liberacao_prevista']),
      );
}

class ImpedimentosExclusao {
  final List<Impedimento> impedimentos;
  final PedidoResumo? pedidoAtivo;
  const ImpedimentosExclusao({required this.impedimentos, this.pedidoAtivo});

  factory ImpedimentosExclusao.deJson(Map<String, dynamic> j) => ImpedimentosExclusao(
        impedimentos: [
          for (final i in (j['impedimentos'] as List? ?? const []))
            Impedimento.deJson(Map<String, dynamic>.from(i as Map)),
        ],
        pedidoAtivo: j['pedido_ativo'] == null
            ? null
            : PedidoResumo.deJson(Map<String, dynamic>.from(j['pedido_ativo'] as Map)),
      );
}

/// Resposta de `solicitar_exclusao`. O [recibo] só vem no primeiro pedido (mostrado uma vez).
class PedidoExclusao {
  final String protocolo;
  final String? recibo;
  final String estado;
  final DateTime? prazoEm;
  final DateTime? liberacaoPrevista;
  const PedidoExclusao({
    required this.protocolo,
    required this.recibo,
    required this.estado,
    this.prazoEm,
    this.liberacaoPrevista,
  });

  factory PedidoExclusao.deJson(Map<String, dynamic> j) => PedidoExclusao(
        protocolo: j['protocolo'] as String,
        recibo: j['recibo'] as String?,
        estado: j['estado'] as String,
        prazoEm: _data(j['prazo_em']),
        liberacaoPrevista: _data(j['liberacao_prevista']),
      );
}

class RecursosLogin {
  final bool otpWhatsapp;
  const RecursosLogin({required this.otpWhatsapp});
}
