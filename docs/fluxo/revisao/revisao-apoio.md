# Revisão — 04-fluxos-de-apoio.md (Claude, 2026-12-02)

Documento revisado: [04-fluxos-de-apoio.md](../04-fluxos-de-apoio.md), escrito pelo Codex. Fontes: BRIEF-MAPEAMENTO, DECISOES (D-01 a D-07), plano, 01-backend, 02-frontend e 03-passo-a-passo. As correções foram feitas direto no 04, com edições pontuais. Os outros arquivos não foram editados.

Gravidade: **Alta** = viola regra, decisão ou exigência de loja, ou apresenta invenção como fato. **Média** = risco real de implementação errada. **Baixa** = coerência e clareza.

## Achados

| # | Gravidade | Onde | Problema | Correção |
|---|---|---|---|---|
| 1 | Alta | §2 passo 2, diagrama da exclusão | "O backend bloqueia a execução" da exclusão com bolão em andamento, apresentado como fato. O plano não diz isso. Bloquear o pedido pode contrariar a Apple, que exige iniciar a exclusão no app, e o direito do titular. | Agora é proposta (L-65): o pedido nunca é recusado e sempre gera protocolo. A parte sem pendência é executada. A parte ligada a obrigações abertas fica agendada, com data visível e aviso do que o titular perde. Sessão só é revogada sem pendência. Diagrama refeito. |
| 2 | Alta | §4 passo 6 | Estorno ou reembolso do Passe depois do selo: o texto só dizia "preserva lista...", sem dizer o que acontece com a dívida. | Selo nunca desfeito. Abre pendência financeira (`ocorrencia`) na conta do organizador, sem efeito nos participantes nem nas etapas do bolão selado (L-74). L-74 ganhou a decisão sobre impedir selos futuros do mesmo organizador. |
| 3 | Alta | §4 e §5 (lacuna nova L-82) | Conflito não tratado entre D-02 (app sela sozinho no limite) e D-06 (Passe bloqueia o selo). Se o organizador não paga, o documento só dizia "aguarda nova tentativa". O grupo, que pagou, fica sem selo e talvez sem registro. | Nova L-82, com recomendação e alternativa para decisão do Gava. |
| 4 | Alta | §4 (lacuna nova L-81) | Na Virada a Web sai primeiro e as lojas dependem da revisão. A venda Web depende do aceite do AbacatePay (L-54). Se nenhum canal estiver disponível, o selo fica bloqueado por algo impossível de pagar. | Nova L-81: desligar a exigência do Passe pela configuração enquanto não houver canal. |
| 5 | Alta | §3 passo 7, L-70 | "O proponente não confirma" exigia três pessoas na madrugada de 01/01. A validação dizia "papéis distintos", e o requisito é "pessoas distintas". | Mínimo inviolável: duas pessoas diferentes sobre o mesmo hash. Exigir terceiro e tratar conflito de interesse ficaram em L-70, com recomendação. |
| 6 | Média | §2 Dados | O texto dizia que eventos não são alterados, mas não dizia como. O 01-backend tem `evento_auditoria.ator_ref` e `dados_publicaveis`; se guardarem `auth.users.id` ou nome, a anonimização quebra o hash. | Explicitado: ator, payload, hash de entrada e hash da lista só com referências opacas. O dado pessoal fica em tabela fora do cálculo. A exclusão apaga a linha ou referência, e a cadeia continua verificável. |
| 7 | Média | §2 prazos, L-65, L-66 | Os prazos de 30, 15 e 7 dias podiam ser lidos como legais. Bases de retenção sem marcação. Papel LGPD (o plano, item 4, supõe o organizador como controlador) ausente. | Marcados como proposta de produto, "a confirmar com jurídico". Bases listadas como exemplo a confirmar. Papel do app e do organizador incluído em L-66. |
| 8 | Média | §2 Casos de borda | Faltavam três casos: participante cadastrado presencialmente sem conta (como pede pela Web?), dados que o organizador copiou fora do app, e remoção nos operadores. | Acrescentados os três: verificação alternativa por L-62; aviso em X04 sobre cópias externas; pedido de remoção à RevenueCat, preservando o registro fiscal do Passe. |
| 9 | Média | §4 passo 4, X12, L-73 | "Restaurar compra" pressupõe a restauração da loja. Um Passe por bolão tende a ser consumível, e as lojas não restauram consumíveis. Também não se tratava o preço fixo × faixas de preço das lojas, nem a menção ao pagamento pela Web dentro do app de loja. | A recuperação vem do direito no backend. L-73 ganhou os três pontos, marcados como a confirmar. |
| 10 | Média | §5 passo 3, L-75 | D-01: o texto cobria só "novos Pix" após o corte. O pagamento "informado" (Já paguei) e não confirmado no prazo ficava sem destino; o dinheiro pode ter chegado. | Vira pendência de verificação do organizador: Pix encontrado gera devolução, Pix não encontrado vira "Não encontrei". Marcado como proposta em L-75. |
| 11 | Média | §4 Textos | A tela X12 se chamava "restaurar compra" e não havia regra de texto para o Passe. A regra proíbe "compre" e "checkout". | X12 renomeada para "Passe pela loja e recuperar Passe pago". Incluída a regra de textos ao usuário, com o aviso de que o Passe é pago ao app e não se mistura com o dinheiro das cotas. |
| 12 | Média | §4 Dados | Não havia regra para o identificador enviado à RevenueCat. | `app_user_id` opaco, nunca telefone ou nome. Segredos do Passe vêm do Infisical. |
| 13 | Baixa | §3 Quem faz | MFA e papéis da equipe apresentados como fato. Faltava regra de conflito de interesse. | MFA marcado como proposta. Incluída a proposta de que operador não modera, suspende nem consulta bolão do qual participa. |
| 14 | Baixa | L-69 | O 04 propõe fixar a configuração na criação, mas o 01-backend §3 congela em `publicar_bolao`. | Conflito apontado em L-69 para alinhar. |
| 15 | Baixa | L-76 | Encerrar a conciliação antes das 2 h cortaria a proteção de D-01 ao Pix feito em cima da hora. | Só permitido com todas as reservas confirmadas ou vencidas (ver L-58). |
| 16 | Baixa | §1 e §3 Telas | X01 duplicava a rota `/perfil` do 02-frontend sem citá-la. O formulário de denúncia do membro (`/bolao/:id/denuncia`) não tinha código. | X01 ligada a `/perfil`. Criada X20, "Denunciar e acompanhar protocolo". |
| 17 | Baixa | Outros arquivos (não editados) | O 01-backend mantém `fila_entrada.motivo = plano` e "congela cotas elegíveis" em `fechar_bolao`, anteriores a D-06 e D-01. O 02-frontend mantém "Libere mais vagas" no aviso de limite grátis, contrário a D-06. | Registrado aqui e na seção de revisão do 04 para correção pelo responsável. |

## Conferido e sem problema

- Exclusão no app (Android e iOS) e na página Web pública independente, sem revelar se o telefone tem conta.
- O grupo vê só o nome curto e a quantidade de quem pagou. A equipe não vê telefone, CPF nem comprovante na rotina (L-71 para exceções).
- Auditoria da equipe append-only, inclusive leituras e tentativas negadas, sem conteúdo pessoal.
- Configuração vale só para bolões novos.
- Passe: na Web, AbacatePay na conta do app; nas lojas, RevenueCat. A reserva nunca é bloqueada (D-06). Webhooks são persistidos antes do aceite, deduplicados por evento e transação, e eventos fora de ordem são conciliados. Nunca se concede o Passe pelo retorno do SDK.
- D-01: 2 h em configuração, só o confirmado entra. D-02: Selar manual ou automático no limite, `fechado → montado`. D-05: declaração e devolução proporcional antes do sorteio. Os três coerentes com `DECISOES.md` e os estados do 01-backend.
- O app não recebe dinheiro do bolão: devoluções e prêmios são Pix do organizador no banco. Sem pagamento automático de prêmio.
- Lacunas L-62 a L-80 sem conflito com L-01 a L-61 do 03. Códigos X sem conflito com A–G, T e M (animações do 02).
- Mermaid: 6 blocos renderizados sem erro com `tools/validar_mermaid.py` (antes e depois das edições).

## Telas novas (lista final)

| Código | Nome | Prioridade |
|---|---|---|
| X01 | Minha conta (rota `/perfil`) | MVP |
| X02 | Trocar telefone | MVP |
| X03 | Termos, privacidade e 18+ | MVP |
| X04 | Excluir conta e acompanhar pedido (app e Web pública) | MVP |
| X05 | Exportar meus dados | MVP |
| X06 | Denúncias e moderação | MVP |
| X07 | Consulta de suporte | MVP |
| X08 | Configuração e versões | MVP |
| X09 | Resultado manual | MVP |
| X10 | Auditoria interna | MVP |
| X11 | Pagar Passe na Web | MVP |
| X12 | Passe pela loja e recuperar Passe pago | MVP |
| X13 | Status do Passe | MVP |
| X14 | Confirmar pagamentos no prazo de fechamento | MVP |
| X15 | Devoluções de cotas | MVP |
| X16 | Selo aguardando Passe ou publicação | MVP |
| X17 | Declarar jogos não registrados | MVP |
| X18 | Revisar dados para repetir bolão | Depois |
| X19 | Dossiê em PDF | Depois |
| X20 | Denunciar e acompanhar protocolo | MVP |

Observação: são 18 telas MVP em cerca de 14 dias (D-07). Para cortar escopo, X14 pode ser uma variante de D03 / T23 com contagem regressiva, e X07 e X10 podem começar como consultas internas mínimas. O documento não decide isso.
