// F16.11: modelos lidos no modo automático (resposta da Edge sem txid nem chave do organizador).
import 'package:cota_certa/funcionalidades/pagamentos/dados/modelos.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PixCota lê a resposta automática da gerar_pix_cota', () {
    final pix = PixCota.fromJson({
      'modo': 'automatico',
      'pagamento_id': 'p1',
      'valor_ct': 5000,
      'br_code': '000201ABACATE',
      'br_code_base64': 'data:image/png;base64,AAAA',
      'nome_recebedor': 'Carlos A. Silva',
      'aviso_recebedor': 'Confira no seu banco se o nome do recebedor é este antes de confirmar',
      'expira_em': '2026-12-29T12:30:00Z',
      'estado': 'aguardando',
    });
    expect(pix.modo, 'automatico');
    expect(pix.txid, '');
    expect(pix.mascaraChave, '');
    expect(pix.avisoRecebedor, startsWith('Confira'));
  });

  test('PixCota sem modo é simples (resposta antiga)', () {
    final pix = PixCota.fromJson({
      'pagamento_id': 'p1',
      'txid': 'T1',
      'valor_ct': 2500,
      'br_code': '000201',
      'nome_recebedor': 'Carlos',
      'mascara_chave': '***',
      'expira_em': '2026-12-29T12:30:00Z',
      'estado': 'aguardando',
    });
    expect(pix.modo, 'simples');
  });

  test('ResumoAbacatePay e EstadoPagamento leem os JSON das RPCs', () {
    final r = ResumoAbacatePay.fromJson({
      'modo_pix': 'automatico',
      'recebido_ct': 77500,
      'taxas_ct': 2480,
      'webhook_sem_resposta_min': null,
    });
    expect((r.automatico, r.recebidoCt, r.taxasCt, r.webhookSemRespostaMin), (true, 77500, 2480, null));
    final e = EstadoPagamento.fromJson({'estado': 'confirmado', 'confirmado_em': '2026-12-29T15:07:00+00:00'});
    expect(e.confirmadoEm, DateTime.utc(2026, 12, 29, 15, 7));
    expect((e.alocado, e.devolucaoPendente), (true, false), reason: 'sem os campos: resposta antiga, no jogo');
    final fora = EstadoPagamento.fromJson({'estado': 'confirmado', 'alocado': false, 'devolucao_pendente': true});
    expect((fora.alocado, fora.devolucaoPendente), (false, true));
  });
}
