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

/// Dados de pagamento Pix de uma reserva devolvidos pela Edge `gerar_pix_cota` (D01).
class PixCota {
  final String pagamentoId;
  final String txid;
  final String brCode;
  final String nomeRecebedor;
  final String mascaraChave;
  final int valorCt;
  final DateTime expiraEm;
  final String estado;
  final AvisoChavePendente? avisoChave;

  const PixCota({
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
      pagamentoId: j['pagamento_id'] as String,
      txid: j['txid'] as String,
      brCode: j['br_code'] as String,
      nomeRecebedor: j['nome_recebedor'] as String,
      mascaraChave: j['mascara_chave'] as String,
      valorCt: (j['valor_ct'] as num).toInt(),
      expiraEm: DateTime.parse(j['expira_em'] as String).toUtc(),
      estado: j['estado'] as String,
      avisoChave: aviso is Map ? AvisoChavePendente.fromJson(Map<String, dynamic>.from(aviso)) : null,
    );
  }
}
