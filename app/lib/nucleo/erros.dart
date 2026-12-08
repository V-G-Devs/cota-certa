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
  'selo_apos_abertura_lotericas': 'Com esse fechamento, o selo automático cairia depois da abertura das lotéricas.',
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
  // F06: pagamentos (modo simples)
  'reserva_inexistente': 'Reserva não encontrada.',
  'reserva_nao_ativa': 'Sua reserva de 48h venceu e a cota voltou para o bolão.',
  'bolao_fechado': 'O bolão já fechou para novos pagamentos.',
  'sem_recebedor_pix': 'Chave Pix do organizador não configurada.',
  'pagamento_ja_confirmado': 'Este pagamento já foi confirmado.',
  'ja_informado_chave_antiga': 'Você já avisou o pagamento na chave antiga. O organizador vai conferir.',
  'prazo_conciliacao_encerrado': 'O prazo para confirmar pagamentos acabou.',
  'prazo_desfazer_encerrado': 'O prazo para desfazer a confirmação acabou.',
  'valor_menor_que_esperado': 'O valor recebido é menor que o da reserva.',
  'valor_recebido_obrigatorio': 'Informe o valor recebido.',
  'autodeclaracao_so_do_organizador': 'Só as cotas do organizador podem ser autodeclaradas.',
  'estado_pagamento_invalido': 'Não dá para fazer essa ação no estado atual do pagamento.',
  'decisao_invalida': _generica,
  'chave_pix_bloqueada_apos_fechamento': 'A chave não pode mais ser trocada.',
  'motivo_obrigatorio': 'Informe o motivo para continuar.',
  'versao_chave_inexistente': 'Versão da chave não encontrada.',
  'desistencia_apos_fechamento': 'Depois do fechamento não há devolução. Peça ao organizador para transferir a cota.',
  'ajuste_inexistente': 'Devolução não encontrada.',
  'ajuste_ja_quitado': 'Esta devolução já foi quitada.',
  'valor_excede_devido': 'O valor informado passa do saldo devido.',
  'cota_inexistente': 'Cota não encontrada.',
  'cota_nao_paga': 'Só cotas pagas podem ser transferidas.',
  'novo_titular_invalido': 'Escolha outro participante ativo deste bolão.',
  'transferencia_encerrada': 'Transferências só são permitidas até o sorteio.',
  'cota_transferida': 'Uma cota desta reserva já foi transferida. A confirmação não pode ser desfeita.',
  // F07: números (sugestões e ranking)
  'sugestoes_encerradas': 'O bolão já fechou',
  'modo_sem_sugestoes': 'Neste bolão os números não vêm de sugestões',
  'modo_sem_jogos_manuais': 'Neste bolão os jogos não são escolhidos pelo organizador.',
  'dezenas_invalidas': 'Escolha de 1 a 6 dezenas diferentes, de 01 a 60',
  // F08: fechamento, montagem e selo
  'item_selado_imutavel': 'A lista já está selada e não pode mudar.',
  'fechamento_antes_do_horario': 'O bolão só fecha no horário marcado.',
  'configuracao_invalida': _generica,
  'base_final_pendente': 'Aguarde o fim da confirmação de pagamentos.',
  'base_mudou': 'Os pagamentos mudaram. Atualizando os jogos.',
  'custo_invalido': _generica,
  'orcamento_excedido': 'O custo dos jogos passa do dinheiro confirmado.',
  'sobra_invalida': _generica,
  'jogos_repetidos': 'Dois jogos não podem ter 6 ou mais dezenas iguais.',
  'prazo_nao_vencido': 'O prazo de confirmação ainda não acabou.',
  'conciliacao_em_andamento': 'Ainda dá para confirmar pagamentos até {hora}. O selo libera depois disso.',
  'candidata_final_pendente': 'Os jogos finais ainda estão sendo montados. Tente em instantes.',
  'candidata_desatualizada': 'Os jogos mudaram. Mostramos a versão nova.',
  'sem_jogos_para_selar': 'O dinheiro confirmado não compra nenhum jogo. Só dá para cancelar com devolução.',
  'semente_nao_confere': 'Os jogos não puderam ser selados. Fale com o suporte.',
  'passe_ligado_sem_suporte': 'A cobrança do Passe não está disponível nesta versão.',
  'cancelamento_com_aposta_registrada': 'Já existem apostas registradas. Não dá mais para cancelar o bolão.',
  'lista_nao_selada': 'A lista de jogos ainda não foi selada.',
  'valor_acima_do_devido': 'O valor informado passa do saldo devido.',
  'hash_invalido': _generica,
  'data_invalida': _generica,
  'lista_inexistente': _generica,
  // F09: folha e registro na lotérica
  'folha_nao_baixada': 'Abra a folha com internet antes de sair de casa.',
  'jogo_inexistente': 'Jogo não encontrado na lista selada.',
  'volante_invalido': 'Confira o número do volante.',
  'prova_obrigatoria': 'Anexe a prova para corrigir um jogo após concluir o registro.',
  'motivo_invalido': 'O motivo pode ter até 500 caracteres.',
  'valor_pago_invalido': 'Confira o valor pago na lotérica.',
  'registro_incompleto': 'Falta confirmar ou declarar jogos da lista.',
  'particao_invalida': 'Confira quais jogos foram registrados e quais ficaram de fora.',
  'nenhuma_aposta_registrada': 'Nenhum jogo foi registrado. Você pode cancelar o bolão.',
  'registro_nao_declarado': 'O registro não foi declarado antes do sorteio.',
  // F10: fotos e evidência
  'formato_nao_suportado': 'Envie uma foto em JPEG, PNG ou WebP.',
  'arquivo_grande_demais': 'A foto passa do limite de 15 MB.',
  'imagem_grande_demais':
      'A foto tem resolução maior do que o app consegue enviar. Tire a foto de novo com resolução menor.',
  'formato_heic': 'Esta foto está em HEIC, formato que este navegador não abre. Escolha outra foto em JPEG.',
  'hash_divergente': 'A foto chegou corrompida ao servidor. Envie novamente.',
  'area_codigo_obrigatoria': 'Marque o código de controle para borrar antes de enviar.',
  'jogo_fora_da_lista': 'Escolha apenas jogos registrados da lista selada.',
  'fotos_completas': 'Todos os jogos já têm foto publicada.',
  'arquivo_nao_encontrado': 'Arquivo não encontrado para publicação. Envie novamente.',
  'carimbo_inexistente': _generica,
  'tsa_nao_configurado': _generica,
  // F11: resultado e conferência
  'resultado_invalido': 'Informe 6 dezenas diferentes, de 01 a 60.',
  'faixas_invalidas': 'Confira os valores informados nas faixas de premiação.',
  'concurso_inexistente': 'Concurso não encontrado.',
  'resultado_inexistente': 'Versão do resultado não encontrada.',
  'operador_repetido': 'Outra pessoa da equipe precisa confirmar este resultado.',
  'conteudo_diferente': 'As dezenas não batem com a proposta. Confira a fonte.',
  'conferencia_inconsistente': _generica,
  'append_only': _generica,
  // F12: rateio e prêmio
  'resultado_nao_oficial': 'Aguarde a confirmação oficial do resultado.',
  'sem_cotas_elegiveis': 'Não há cotas elegíveis para o rateio.',
  'comprovante_obrigatorio': 'Anexe o comprovante antes de continuar.',
  'justificativa_obrigatoria': 'Explique a diferença para o grupo.',
  'rateio_inconsistente': _generica,
  'rateio_nao_calculado': 'Calcule o rateio pelo líquido recebido antes de confirmar.',
  'resultado_retificado': 'O resultado oficial foi retificado. Os repasses foram pausados.',
  'premio_inexistente': 'Repasse de prêmio não encontrado.',
  'total_invalido': 'Confira o valor informado.',
  // F14: avisos e dispositivos push
  'aviso_inexistente': 'Aviso não encontrado.',
  'assinatura_invalida': 'Não foi possível ativar as notificações neste navegador.',
  'tipo_aviso_inexistente': _generica,
  'parametro_aviso_ausente': _generica,
  // F15: apoio e equipe (denúncia X20)
  'relato_curto': 'Conte em pelo menos 10 letras.',
  'relato_longo': 'O relato pode ter até 2000 letras.',
  'limite_denuncias': 'Você já enviou muitas denúncias agora. Tente mais tarde.',
  'tipo_invalido': 'Escolha o motivo da denúncia.',
  'bolao_suspenso': 'Este bolão está pausado pela equipe do Cota Certa.',
  'organizador_suspenso':
      'Sua conta de organizador está pausada pela equipe do Cota Certa. '
      'Responda pelo protocolo para pedir revisão.',
  // F16: beta do AbacatePay
  'conexao_inativa': 'Conecte sua conta AbacatePay e pague o Pix de teste antes de publicar no automático.',
  'conexao_ausente': 'Você ainda não conectou uma conta AbacatePay.',
  'conexao_em_andamento': 'A conexão com o AbacatePay ainda está em teste. Pague o Pix de teste ou desconecte.',
  'declaracao_saque_obrigatoria': 'Confirme que a chave não tem permissão de saque nem de envio de Pix.',
  'abacatepay_indisponivel': 'O AbacatePay não respondeu. Tente de novo em alguns minutos.',
  'abacatepay_recusou': 'O AbacatePay recusou o pedido. Confira sua conta e tente de novo.',
  'abacatepay_chave_recusada': 'O AbacatePay não aceitou essa chave. Confira se copiou a chave inteira.',
  'recurso_desligado': 'Este recurso está desligado no momento.',
  'permissao_cobranca_faltando': 'A chave precisa da permissão de criar e ler cobrança Pix.',
  'permissao_webhook_faltando': 'A chave precisa da permissão de criar webhook.',
  'chave_de_teste_recusada': 'Use a chave de produção do AbacatePay (começa com abc_prod_).',
};

String mensagemDoCodigo(String codigo) => _mensagens[codigo] ?? _generica;

/// Se o código tem entrada própria no catálogo (mesmo que a mensagem seja a genérica).
bool codigoConhecido(String codigo) => _mensagens.containsKey(codigo);

/// As RPCs sinalizam erros de negócio com SQLSTATE P0001 e o código na mensagem.
/// Qualquer outro erro do Postgres vira `erro_inesperado`, sem expor o texto cru.
ErroApp erroDePostgrest(PostgrestException e) {
  final codigo = e.code == 'P0001' ? e.message : 'erro_inesperado';
  final detalhe = e.code == 'P0001' && e.details is String && (e.details as String).isNotEmpty
      ? e.details as String
      : null;
  return ErroApp(codigo, mensagemDoCodigo(codigo), detalhe: detalhe);
}

/// PGX-465: retry dos providers (Riverpod 3 repete toda falha por padrão). Erro do domínio
/// (sem_permissao, 404...) é definitivo e aparece na hora; só falta de rede repete, 3 vezes.
Duration? politicaDeRetry(int tentativa, Object erro) {
  if (erro is! ErroApp || erro.codigo != 'sem_conexao') return null;
  if (tentativa >= 3) return null;
  return Duration(milliseconds: 300 * (1 << tentativa));
}
