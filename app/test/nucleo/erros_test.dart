import 'dart:io';

import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  test('todo código lançado pelas migrations da F02 a F05 está no catálogo', () {
    final arquivos = Directory('../supabase/migrations')
        .listSync()
        .whereType<File>()
        .where((f) => RegExp(r'^0[2345]\d\d_.*\.sql$').hasMatch(f.uri.pathSegments.last));
    expect(arquivos, isNotEmpty);
    final codigos = {
      for (final f in arquivos)
        for (final m in RegExp(r"falhar\('([a-z0-9_]+)'").allMatches(f.readAsStringSync())) m.group(1)!,
    };
    expect(codigos, containsAll(['revisao_conflito', 'chave_pix_ausente', 'campo_invalido', 'cifra_indisponivel']));
    for (final c in codigos) {
      expect(codigoConhecido(c), isTrue, reason: c);
    }
  });
  test('mensagens da F03 em pt-BR', () {
    expect(mensagemDoCodigo('revisao_conflito'), 'Seus dados mudaram em outro aparelho. Confira e salve de novo.');
    expect(mensagemDoCodigo('confirmacao_invalida'), 'Digite EXCLUIR para confirmar.');
    expect(mensagemDoCodigo('pedido_nao_encontrado'), 'Protocolo ou recibo não confere.');
    expect(mensagemDoCodigo('telefone_invalido'), 'Confira o número com DDD.');
  });
  test('mensagens da F05 em pt-BR', () {
    expect(mensagemDoCodigo('convite_revogado'), 'Link expirado — peça o link novo ao organizador.');
    expect(mensagemDoCodigo('cotas_esgotadas'), 'As cotas acabaram agora.');
    expect(mensagemDoCodigo('combinados_nao_aceitos'), 'Marque os dois aceites para continuar.');
    expect(mensagemDoCodigo('limite_participantes'), 'Este bolão já chegou ao número máximo de participantes.');
  });
  test('mensagens da F04 em pt-BR', () {
    const esperadas = {
      'nome_bolao_invalido': 'O nome precisa ter de 3 a 40 letras.',
      'concurso_indisponivel': 'Este concurso não está aceitando bolões.',
      'cota_invalida': 'Informe um valor de cota maior que zero.',
      'total_cotas_invalido': 'Quantidade de cotas fora do limite.',
      'max_por_pessoa_invalido': 'O máximo por pessoa precisa ficar entre 1 e o total de cotas.',
      'arrecadacao_insuficiente': 'Com esses valores não dá para comprar nem um jogo.',
      'fechamento_no_passado': 'Escolha um horário de fechamento no futuro.',
      'fechamento_apos_maximo': 'O fechamento passou do horário máximo.',
      'selo_apos_abertura_lotericas':
          'Com esse fechamento, o selo automático cairia depois da abertura das lotéricas.',
      'chave_pix_invalida': 'Chave Pix inválida para o tipo escolhido.',
      'chave_pix_ausente': 'Informe a chave Pix antes de publicar.',
      'nome_recebedor_invalido': 'Informe o nome de quem recebe, como aparece no banco.',
      'modo_pix_indisponivel': 'O modo automático ainda não está disponível.',
      'estado_invalido': 'Esta ação não vale no estado atual do bolão.',
      'regras_travadas': 'As regras travaram no primeiro pagamento e não mudam mais.',
    };
    esperadas.forEach((c, m) => expect(mensagemDoCodigo(c), m, reason: c));
  });

  test('cota_nao_paga global segue a mensagem da transferencia da F06', () {
    // A F07 nao pode trocar o texto global: transferir_cota (F06) usa o mesmo codigo.
    expect(mensagemDoCodigo('cota_nao_paga'), 'Só cotas pagas podem ser transferidas.');
  });

  test('PGX-465: erro do domínio não repete; falta de rede repete poucas vezes', () {
    expect(politicaDeRetry(0, ErroApp('sem_permissao', 'x')), isNull);
    expect(politicaDeRetry(0, ErroApp('erro_inesperado', 'x')), isNull);
    expect(politicaDeRetry(0, StateError('bug')), isNull);
    expect(politicaDeRetry(0, ErroApp('sem_conexao', 'x')), isNotNull);
    expect(politicaDeRetry(2, ErroApp('sem_conexao', 'x')), isNotNull);
    expect(politicaDeRetry(3, ErroApp('sem_conexao', 'x')), isNull);
  });

  test('PGX-465: com a política, sem_permissao chama o servidor uma vez só', () async {
    var chamadas = 0;
    final p = FutureProvider<int>((ref) async {
      chamadas++;
      throw ErroApp('sem_permissao', 'x');
    });
    final c = ProviderContainer(retry: politicaDeRetry);
    addTearDown(c.dispose);
    final sub = c.listen(p, (_, _) {});
    addTearDown(sub.close);
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(chamadas, 1);
    expect(c.read(p).hasError, isTrue);
  });
}
