import 'package:cota_certa/funcionalidades/pagamentos/dados/pagamentos_repositorio.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('informarPagamento chama informar_pagamento com p_reserva_id e devolve estado', () async {
    String? nomeChamado;
    Map<String, dynamic>? paramsChamados;
    final repo = PagamentosRepositorio(
      (nome, params) async {
        nomeChamado = nome;
        paramsChamados = params;
        return {'pagamento_id': 'p1', 'estado': 'informado', 'informado_em': '2026-12-28T12:00:00Z'};
      },
      (_, _) async => throw UnimplementedError(),
    );

    final estado = await repo.informarPagamento('r1');
    expect(nomeChamado, 'informar_pagamento');
    expect(paramsChamados, {'p_reserva_id': 'r1'});
    expect(estado, 'informado');
  });

  test('erro P0001 vira ErroApp traduzido', () async {
    final repo = PagamentosRepositorio(
      (_, _) async => throw const PostgrestException(message: 'prazo_conciliacao_encerrado', code: 'P0001'),
      (_, _) async => throw UnimplementedError(),
    );

    expect(
      () => repo.informarPagamento('r1'),
      throwsA(
        isA<ErroApp>().having((e) => e.codigo, 'codigo', 'prazo_conciliacao_encerrado'),
      ),
    );
  });

  test('gerarPix converte resposta da Edge incluindo aviso_chave_pendente', () async {
    final repo = PagamentosRepositorio(
      (_, _) async => throw UnimplementedError(),
      (reservaId, chaveRep) async => {
        'pagamento_id': 'p1',
        'txid': 'FIRMA26C07',
        'valor_ct': 5000,
        'br_code': '000201...',
        'nome_recebedor': 'Carlos A. Silva',
        'mascara_chave': 'c***@email.com',
        'expira_em': '2026-12-30T21:00:00Z',
        'estado': 'aguardando',
        'aviso_chave_pendente': {
          'versao_id': 'v2',
          'mascara_anterior': '(11) *****-4321',
          'mascara_nova': 'c***@email.com',
          'alterada_em': '2026-12-28T14:20:00Z',
        },
      },
    );

    final pix = await repo.gerarPix('r1', 'k1');
    expect(pix.txid, 'FIRMA26C07');
    expect(pix.valorCt, 5000);
    expect(pix.avisoChave?.versaoId, 'v2');
    expect(pix.avisoChave?.mascaraAnterior, '(11) *****-4321');
  });
}
