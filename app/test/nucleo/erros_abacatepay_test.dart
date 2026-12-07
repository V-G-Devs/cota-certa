// F16 (beta AbacatePay): cada código das Edges e RPCs tem mensagem própria, não a genérica.
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const codigos = [
    'conexao_inativa',
    'conexao_ausente',
    'conexao_em_andamento',
    'declaracao_saque_obrigatoria',
    'abacatepay_indisponivel',
    'abacatepay_recusou',
    'abacatepay_chave_recusada',
    'recurso_desligado',
    'permissao_cobranca_faltando',
    'permissao_webhook_faltando',
    'chave_de_teste_recusada',
  ];

  for (final c in codigos) {
    test('$c tem mensagem própria', () {
      expect(codigoConhecido(c), isTrue);
      expect(mensagemDoCodigo(c), isNot(mensagemDoCodigo('erro_inesperado')));
    });
  }

  test('modo automático sem conexão manda conectar o AbacatePay', () {
    expect(mensagemDoCodigo('conexao_inativa'), contains('AbacatePay'));
  });
}
