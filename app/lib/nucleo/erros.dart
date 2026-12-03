import 'package:supabase_flutter/supabase_flutter.dart';

/// Erro já traduzido para mostrar ao usuário.
class ErroApp implements Exception {
  final String codigo;
  final String mensagem;
  const ErroApp(this.codigo, this.mensagem);

  @override
  String toString() => 'ErroApp($codigo)';
}

const _generica = 'Algo deu errado. Tente de novo.';

/// Códigos lançados pelas RPCs (`raise exception '<codigo>'`). Cada fase acrescenta os seus.
const Map<String, String> _mensagens = {
  'erro_inesperado': _generica,
  // F02 — banco base
  'nao_autenticado': 'Entre com seu celular para continuar.',
  'perfil_inexistente': 'Sua conta ainda não está pronta. Entre de novo.',
  'bolao_inexistente': 'Bolão não encontrado.',
  'sem_permissao': 'Você não tem permissão para fazer isso.',
  'papel_invalido': _generica,
  'config_indisponivel': 'Configuração indisponível. Tente mais tarde.',
  'config_invalida': _generica,
  'config_imutavel': _generica,
  'auditoria_imutavel': _generica,
  'jcs_valor_invalido': _generica,
  'dados_pessoais_no_evento': _generica,
  'idempotencia_conflito': 'Esta ação já foi feita com outros dados. Recarregue a página.',
  'comando_inexistente': _generica,
  // F03 — login e conta
  'sem_conexao': 'Sem conexão. Confira a internet e tente de novo.',
  'captcha_recusado': 'Confirme que você não é um robô e tente de novo.',
  'otp_limite_envio': 'Aguarde para pedir outro código.',
  'codigo_invalido_ou_expirado': 'Código errado ou vencido. Confira ou peça outro.',
  'tentativas_excedidas': 'Muitas tentativas. Espere alguns minutos.',
  'falha_envio_sms': 'Não conseguimos enviar o SMS. Tente de novo em instantes.',
  'telefone_invalido': 'Confira o número com DDD.',
  'erro_login': 'Não foi possível entrar. Tente de novo.',
  'aceite_pendente': 'Aceite os termos atualizados para continuar.',
  'conta_em_exclusao': 'Sua conta está em exclusão.',
  'telefone_nao_verificado': 'Confirme seu celular para continuar.',
  'maioridade_nao_declarada': 'O Cota Certa é só para maiores de 18 anos.',
  'versao_desatualizada': 'Os termos mudaram. Leia a versão nova.',
  'aceite_incompleto': 'Aceite os dois documentos para continuar.',
  'nome_invalido': 'Use de 3 a 60 caracteres no nome.',
  'nome_curto_invalido': 'Use de 2 a 20 caracteres no nome curto.',
  'revisao_conflito': 'Seus dados mudaram em outro aparelho. Confira e salve de novo.',
  'confirmacao_invalida': 'Digite EXCLUIR para confirmar.',
  'reautenticacao_necessaria': 'Confirme seu celular de novo para pedir a exclusão.',
  'chave_invalida': _generica,
  'pedido_nao_encontrado': 'Protocolo ou recibo não confere.',
  'muitas_tentativas': 'Muitas tentativas. Tente de novo em uma hora.',
  'documento_imutavel': _generica,
  'documento_hash_invalido': _generica,
  'aceite_imutavel': _generica,
  // F04 — criar e publicar bolão
  'nome_bolao_invalido': 'O nome precisa ter de 3 a 40 letras.',
  'cor_invalida': _generica,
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
  'campo_desconhecido': _generica,
  'campo_invalido': 'Confira os dados informados.',
  'cifra_indisponivel': _generica,
  'cursor_invalido': _generica,
  'ocupacao_invalida': _generica,
};

String mensagemDoCodigo(String codigo) => _mensagens[codigo] ?? _generica;

/// Se o código tem entrada própria no catálogo (mesmo que a mensagem seja a genérica).
bool codigoConhecido(String codigo) => _mensagens.containsKey(codigo);

/// As RPCs sinalizam erros de negócio com SQLSTATE P0001 e o código na mensagem.
/// Qualquer outro erro do Postgres vira `erro_inesperado`, sem expor o texto cru.
ErroApp erroDePostgrest(PostgrestException e) {
  final codigo = e.code == 'P0001' ? e.message : 'erro_inesperado';
  return ErroApp(codigo, mensagemDoCodigo(codigo));
}
