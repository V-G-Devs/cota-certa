import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('mensagens conhecidas e genérica', () {
    expect(mensagemDoCodigo('bolao_inexistente'), 'Bolão não encontrado.');
    expect(mensagemDoCodigo('sem_permissao'), 'Você não tem permissão para isso.');
    expect(mensagemDoCodigo('codigo_que_nao_existe'), 'Algo deu errado. Tente de novo.');
  });
  test('PostgrestException P0001 vira ErroApp com o código da RPC', () {
    final e = erroDePostgrest(
      const PostgrestException(message: 'sem_permissao', code: 'P0001'),
    );
    expect(e.codigo, 'sem_permissao');
    expect(e.mensagem, 'Você não tem permissão para isso.');
  });
  test('outro código do Postgres vira erro_inesperado', () {
    final e = erroDePostgrest(
      const PostgrestException(message: 'permission denied', code: '42501'),
    );
    expect(e.codigo, 'erro_inesperado');
    expect(e.mensagem, 'Algo deu errado. Tente de novo.');
  });
}
