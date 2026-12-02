import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('mensagens conhecidas e genérica', () {
    expect(mensagemDoCodigo('bolao_inexistente'), 'Bolão não encontrado.');
    expect(mensagemDoCodigo('sem_permissao'), 'Você não tem permissão para fazer isso.');
    expect(mensagemDoCodigo('codigo_que_nao_existe'), 'Algo deu errado. Tente de novo.');
  });
  test('PostgrestException P0001 vira ErroApp com o código da RPC', () {
    final e = erroDePostgrest(
      const PostgrestException(message: 'sem_permissao', code: 'P0001'),
    );
    expect(e.codigo, 'sem_permissao');
    expect(e.mensagem, 'Você não tem permissão para fazer isso.');
  });
  test('outro código do Postgres vira erro_inesperado', () {
    final e = erroDePostgrest(
      const PostgrestException(message: 'permission denied', code: '42501'),
    );
    expect(e.codigo, 'erro_inesperado');
    expect(e.mensagem, 'Algo deu errado. Tente de novo.');
  });
  test('códigos da F02 têm mensagem própria', () {
    expect(mensagemDoCodigo('sem_permissao'), 'Você não tem permissão para fazer isso.');
    expect(mensagemDoCodigo('bolao_inexistente'), 'Bolão não encontrado.');
    expect(mensagemDoCodigo('nao_autenticado'), 'Entre com seu celular para continuar.');
    expect(
      mensagemDoCodigo('idempotencia_conflito'),
      'Esta ação já foi feita com outros dados. Recarregue a página.',
    );
    expect(mensagemDoCodigo('perfil_inexistente'), 'Sua conta ainda não está pronta. Entre de novo.');
    expect(mensagemDoCodigo('config_indisponivel'), 'Configuração indisponível. Tente mais tarde.');
    expect(mensagemDoCodigo('codigo_que_nao_existe'), mensagemDoCodigo('erro_desconhecido'));
  });
  test('todos os códigos da F02 estão no catálogo', () {
    const codigosF02 = [
      'nao_autenticado', 'perfil_inexistente', 'bolao_inexistente', 'sem_permissao',
      'papel_invalido', 'config_indisponivel', 'config_invalida', 'config_imutavel',
      'auditoria_imutavel', 'jcs_valor_invalido', 'dados_pessoais_no_evento',
      'idempotencia_conflito', 'comando_inexistente',
    ];
    for (final c in codigosF02) {
      expect(codigoConhecido(c), isTrue, reason: c);
    }
    expect(codigoConhecido('codigo_que_nao_existe'), isFalse);
  });
  test('códigos internos da F02 usam a mensagem genérica', () {
    for (final c in [
      'papel_invalido', 'jcs_valor_invalido', 'dados_pessoais_no_evento',
      'config_invalida', 'config_imutavel', 'auditoria_imutavel', 'comando_inexistente',
    ]) {
      expect(mensagemDoCodigo(c), 'Algo deu errado. Tente de novo.', reason: c);
    }
  });
}
