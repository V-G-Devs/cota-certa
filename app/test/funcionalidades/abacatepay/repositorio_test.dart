// Repositório do beta AbacatePay: erros das Edges viram ErroApp com mensagem do catálogo.
import 'package:cota_certa/funcionalidades/abacatepay/dados/abacatepay_repositorio.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

AbacatePayRepositorio _repo(Object detalhes) => AbacatePayRepositorio(
  rpc: (_, _) async => null,
  funcao: (_, _) async => throw FunctionException(status: 400, details: detalhes),
);

void main() {
  test('chave_invalida da Edge vira chave recusada pelo AbacatePay', () async {
    await expectLater(
      _repo({'codigo': 'chave_invalida'}).conectar(chave: 'x', taxaPolitica: 'organizador'),
      throwsA(
        isA<ErroApp>()
            .having((e) => e.codigo, 'codigo', 'abacatepay_chave_recusada')
            .having((e) => e.mensagem, 'mensagem', mensagemDoCodigo('abacatepay_chave_recusada')),
      ),
    );
  });

  test('outros códigos passam como vieram', () async {
    await expectLater(
      _repo({'erro': 'permissao_webhook_faltando'}).conectar(chave: 'x', taxaPolitica: 'organizador'),
      throwsA(isA<ErroApp>().having((e) => e.codigo, 'codigo', 'permissao_webhook_faltando')),
    );
  });

  test('PGX-443: falha de rede na Edge vira sem_conexao', () async {
    final repo = AbacatePayRepositorio(
      rpc: (_, _) async => null,
      funcao: (_, _) async => throw FunctionsFetchException(details: Exception('offline')),
    );
    await expectLater(
      repo.conectar(chave: 'x', taxaPolitica: 'organizador'),
      throwsA(isA<ErroApp>().having((e) => e.codigo, 'codigo', 'sem_conexao')),
    );
  });
}
