import 'package:supabase_flutter/supabase_flutter.dart';

/// Erro já traduzido para mostrar ao usuário.
class ErroApp implements Exception {
  final String codigo;
  final String mensagem;

  /// `detail` da RPC (ex.: quantas cotas ainda cabem em `limite_por_pessoa`); vazio vira `null`.
  final String? detalhe;
  const ErroApp(this.codigo, this.mensagem, {this.detalhe});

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
  // F05: convite e reserva
  'convite_inexistente': 'Código não encontrado.',
  'convite_revogado': 'Link expirado — peça o link novo ao organizador.',
  'bolao_nao_aberto': 'Este bolão não está aceitando reservas.',
  'prazo_encerrado': 'O prazo para reservar acabou.',
  'cotas_esgotadas': 'As cotas acabaram agora.',
  'limite_por_pessoa': 'Você já chegou ao máximo de cotas por pessoa.',
  'declaracao_18_obrigatoria': 'Marque os dois aceites para continuar.',
  'combinados_nao_aceitos': 'Marque os dois aceites para continuar.',
  'combinados_desatualizados': 'Os combinados mudaram. Leia e aceite a versão nova.',
  'combinados_hash_invalido': _generica,
  'aprovacao_pendente': 'O organizador precisa aprovar sua entrada.',
  'pedido_recusado': 'O organizador recusou o pedido.',
  'ja_na_fila': 'Você já está na fila.',
  'ha_vagas': 'Ainda há cotas livres. Reserve direto.',
  'oferta_inexistente': 'Esta vaga não está mais disponível.',
  'oferta_expirada': 'O prazo da vaga acabou.',
  'quantidade_invalida': 'Escolha uma quantidade válida.',
  'nome_obrigatorio': 'Informe seu nome.',
  'coorganizador_ja_definido': 'Este bolão já tem co-organizador.',
  'organizador_nao_pode': 'Você já organiza este bolão.',
  'convite_coorganizacao_invalido': 'Convite inválido ou expirado.',
  'pedido_ja_decidido': 'Este pedido já foi decidido.',
  'pedido_inexistente': 'Este pedido não existe mais.',
  'limite_participantes': 'Este bolão já chegou ao número máximo de participantes.',
};

String mensagemDoCodigo(String codigo) => _mensagens[codigo] ?? _generica;

/// Se o código tem entrada própria no catálogo (mesmo que a mensagem seja a genérica).
bool codigoConhecido(String codigo) => _mensagens.containsKey(codigo);

/// As RPCs sinalizam erros de negócio com SQLSTATE P0001 e o código na mensagem.
/// Qualquer outro erro do Postgres vira `erro_inesperado`, sem expor o texto cru.
ErroApp erroDePostgrest(PostgrestException e) {
  final codigo = e.code == 'P0001' ? e.message : 'erro_inesperado';
  final detalhe = e.code == 'P0001' && e.details is String && (e.details as String).isNotEmpty ? e.details as String : null;
  return ErroApp(codigo, mensagemDoCodigo(codigo), detalhe: detalhe);
}
