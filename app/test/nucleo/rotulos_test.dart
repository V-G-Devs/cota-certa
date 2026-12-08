import 'package:cota_certa/funcionalidades/avisos/textos_whatsapp.dart';
import 'package:cota_certa/funcionalidades/verificacao/dados/verificacao_repositorio.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/rotulos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// PGX-433: valores internos (enums) viram texto com acento antes de ir para a tela.
void main() {
  test('eventos do histórico com acento e maiúscula', () {
    expect(rotuloEvento('bolao_criado'), 'Bolão criado');
    expect(rotuloEvento('bolao_publicado'), 'Bolão publicado');
    expect(rotuloEvento('registro_concluido'), 'Registro concluído');
    expect(rotuloEvento('pagamento_nao_localizado'), 'Pagamento não localizado');
    expect(rotuloEvento('chave_pix_definida'), 'Chave Pix definida');
    expect(rotuloEvento('sugestao_salva'), 'Sugestão salva');
    expect(rotuloEvento('devolucao_proporcional_calculada'), 'Devolução proporcional calculada');
    expect(rotuloEvento('evento_que_ainda_nao_existe'), 'Evento que ainda não existe');
  });

  test('tipo de chave, faixa, estado e origem do resultado', () {
    expect(rotuloTipoChave('email'), 'e-mail');
    expect(rotuloTipoChave('cpf'), 'CPF');
    expect(rotuloTipoChave('aleatoria'), 'chave aleatória');
    expect(rotuloFaixa('quina'), 'Quina');
    expect(rotuloEstadoResultado('provisorio'), 'provisório');
    expect(rotuloOrigemResultado('automatico'), 'automático');
    expect(rotuloOrigemResultado('manual'), 'manual');
  });

  test('mensagem da lista selada com plural certo', () {
    final t = textoListaSelada(
      nomeBolao: 'Firma',
      jogos: 1,
      cotas: 1,
      totalCt: 2500,
      codigoPublico: 'ABC',
      link: 'https://x',
    );
    expect(t, contains('Montamos 1 jogo com a 1 cota paga'));
  });

  test('verificação sem rede diz que falta conexão', () async {
    final repo = VerificacaoRepositorio(
      FunctionsClient(
        'https://exemplo.invalid/functions/v1',
        const {},
        httpClient: MockClient((_) => throw http.ClientException('Failed host lookup')),
      ),
    );
    await expectLater(
      repo.porCota('ABC123'),
      throwsA(isA<ErroApp>().having((e) => e.codigo, 'codigo', 'sem_conexao')),
    );
  });
}
