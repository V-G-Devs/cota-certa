/// Alerta pendente de troca da chave Pix (D06, D-13.27).
class AvisoChavePendente {
  final String versaoId;
  final String mascaraAnterior;
  final String mascaraNova;
  final DateTime alteradaEm;

  const AvisoChavePendente({
    required this.versaoId,
    required this.mascaraAnterior,
    required this.mascaraNova,
    required this.alteradaEm,
  });

  factory AvisoChavePendente.fromJson(Map<String, dynamic> j) => AvisoChavePendente(
    versaoId: j['versao_id'] as String,
    mascaraAnterior: (j['mascara_anterior'] as String?) ?? '',
    mascaraNova: j['mascara_nova'] as String,
    alteradaEm: DateTime.parse(j['alterada_em'] as String).toUtc(),
  );
}

/// Dados de pagamento Pix de uma reserva devolvidos pela Edge `gerar_pix_cota` (D01; D02 no automático).
class PixCota {
  /// `simples` (Pix na chave do organizador, D01) ou `automatico` (cobrança do AbacatePay, D02).
  final String modo;
  final String pagamentoId;
  final String txid;
  final String brCode;
  final String nomeRecebedor;
  final String mascaraChave;
  final int valorCt;
  final DateTime expiraEm;
  final String estado;
  final AvisoChavePendente? avisoChave;

  /// Aviso D-13.28 vindo da Edge no automático.
  final String? avisoRecebedor;

  const PixCota({
    this.modo = 'simples',
    this.avisoRecebedor,
    required this.pagamentoId,
    required this.txid,
    required this.brCode,
    required this.nomeRecebedor,
    required this.mascaraChave,
    required this.valorCt,
    required this.expiraEm,
    required this.estado,
    this.avisoChave,
  });

  factory PixCota.fromJson(Map<String, dynamic> j) {
    final aviso = j['aviso_chave_pendente'];
    return PixCota(
      modo: (j['modo'] as String?) ?? 'simples',
      avisoRecebedor: j['aviso_recebedor'] as String?,
      pagamentoId: j['pagamento_id'] as String,
      // No automático não há txid nem chave do organizador: o Pix é a cobrança do AbacatePay.
      txid: (j['txid'] as String?) ?? '',
      brCode: j['br_code'] as String,
      nomeRecebedor: j['nome_recebedor'] as String,
      mascaraChave: (j['mascara_chave'] as String?) ?? '',
      valorCt: (j['valor_ct'] as num).toInt(),
      expiraEm: DateTime.parse(j['expira_em'] as String).toUtc(),
      estado: j['estado'] as String,
      avisoChave: aviso is Map ? AvisoChavePendente.fromJson(Map<String, dynamic>.from(aviso)) : null,
    );
  }
}

/// Estado do último pagamento da reserva (`estado_pagamento_reserva`), lido pela D02.
class EstadoPagamento {
  final String estado;
  final DateTime? confirmadoEm;

  /// As cotas entraram no jogo (alocação ativa). Falso num Pix recebido fora do prazo (L-06).
  final bool alocado;

  /// Há devolução pendente para este pagamento (Pix fora do prazo).
  final bool devolucaoPendente;

  const EstadoPagamento({required this.estado, this.confirmadoEm, this.alocado = true, this.devolucaoPendente = false});

  factory EstadoPagamento.fromJson(Map<String, dynamic> j) => EstadoPagamento(
    estado: j['estado'] as String,
    confirmadoEm: j['confirmado_em'] == null ? null : DateTime.parse(j['confirmado_em'] as String).toUtc(),
    alocado: (j['alocado'] as bool?) ?? true,
    devolucaoPendente: (j['devolucao_pendente'] as bool?) ?? false,
  );
}

/// Resumo do modo automático na D04 (`resumo_abacatepay_bolao`): soma dos confirmados e das taxas,
/// nunca o saldo real da conta do organizador.
class ResumoAbacatePay {
  final String modoPix;
  final int recebidoCt;
  final int taxasCt;
  final int? webhookSemRespostaMin;

  const ResumoAbacatePay({
    required this.modoPix,
    required this.recebidoCt,
    required this.taxasCt,
    this.webhookSemRespostaMin,
  });

  bool get automatico => modoPix == 'automatico';

  factory ResumoAbacatePay.fromJson(Map<String, dynamic> j) => ResumoAbacatePay(
    modoPix: (j['modo_pix'] as String?) ?? 'simples',
    recebidoCt: (j['recebido_ct'] as num).toInt(),
    taxasCt: (j['taxas_ct'] as num).toInt(),
    webhookSemRespostaMin: (j['webhook_sem_resposta_min'] as num?)?.toInt(),
  );
}
