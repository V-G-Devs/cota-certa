# Decisões do fluxo — Cota Certa

Tomadas pelo Gava em 2026-12-02, a partir das lacunas do mapeamento. Valem sobre o que `01-backend.md`, `02-frontend.md` e `03-passo-a-passo.md` deixaram em aberto.

## D-01 · Pagamento não confirmado no fechamento (L-10)
Só entra no jogo a cota com pagamento confirmado. Depois do horário de fechamento, o organizador tem um prazo curto (padrão 2 horas, em configuração) para marcar quem pagou. O que não estiver confirmado ao fim do prazo fica de fora; a reserva vence e, se houve Pix, o organizador devolve pelo banco e registra a devolução no app.
Por quê: o bolão elástico monta os jogos com o dinheiro que entrou; o organizador não banca quem não pagou. O prazo protege o Pix feito em cima da hora.

## D-02 · Montagem e selo (L-11)
O app monta os jogos sozinho no horário de fechamento (formato escolhido na criação). O organizador revisa e toca "Selar". Se não tocar até o horário limite (em configuração), o app sela sozinho e avisa todos. `montado` = jogos montados e selados.
Por quê: a revisão pega erros; o selo automático no limite evita travar o registro na lotérica no dia 31.

## D-03 · Modo padrão (L-02, L-03)
Em 2026 o padrão é o bolão entre amigos. O Bolão CAIXA oficial sai do MVP e vira a primeira grande funcionalidade de 2027 (fluxo próprio: cotas fixas da lotérica, associação de recibos a participantes).
Por quê: o Bolão CAIXA quebra o bolão elástico e exige telas que não existem; não cabe até a Virada. Fica registrada a vantagem jurídica dele (cada um resgata a própria parte).

## D-04 · Avisos para quem só usa a Web (L-20)
Canal principal: mensagens prontas que o organizador posta no grupo do WhatsApp com um toque. Complementos: notificação do navegador onde houver suporte, página do bolão sempre atualizada e convite para instalar o app logo após a reserva. Sem SMS de aviso (só o código de login).
Por quê: custo do SMS; no iPhone a notificação da Web só funciona com o site instalado.

## D-05 · Registro incompleto às 22h de 31/12 (L-14)
O organizador declara no app os jogos não registrados. O prêmio vale só para os jogos registrados, e a devolução proporcional de cada cota é calculada e registrada no histórico antes do sorteio.
Por quê: deve ser raro; o que importa é ficar documentado para ninguém desconfiar depois.

## D-06 · Passe do bolão (L-01)
Preço fixo por bolão, grátis até um número de participantes (valores em configuração). Passou do limite, o app cobra o organizador, mas só bloqueia o **selo** até o pagamento; a reserva dos participantes nunca é bloqueada. Preço por faixa pode vir depois.
Por quê: não punir o participante por uma decisão do organizador e ainda garantir a cobrança.

## D-07 · Escopo até a Virada (L-55)
Primeiro o modo simples: Pix na chave do organizador e marcação manual de pagos, entre amigos, selo, fotos, resultado e rateio. O modo automático com AbacatePay entra em teste (beta), dependendo do aceite escrito do AbacatePay e de saber se dá para verificar que a chave não permite saque (L-04, L-54).
Por quê: prazo de cerca de 14 dias.

## Pendências para decidir (consolidadas em 2026-12-02)
Juntadas das seções "Atualização com as decisões" dos quatro documentos e da checagem cruzada (`revisao/checagem-cruzada.md`). Os ajustes antigos desta seção (`fechar_bolao` congelando cotas; L-81 e L-82) já foram feitos ou decididos (D-01, D-08, D-09).

1. **Trocar o formato em E02.** A revisão da D-02 deixa trocar o formato escolhido na criação? E a aba `Manual`? *Recomendação:* na 1ª versão, E02 só mostra o formato da criação (escolhido em B05); `Manual` só no modo "Eu escolho". *Arquivos:* 02 (B05, E02), 03 (etapas 1 e 7), 01 (`simular_jogos`).
2. **Horário limite padrão do selo.** Qual o valor padrão de `selo_limite_em`? *Recomendação:* fechamento + 4 h (22:00 no exemplo), validado como posterior a `conciliacao_ate` e anterior à abertura das lotéricas em 31/12. *Arquivos:* 01 (§2 `config_loteria`, §6), 02 (E02), 03 (linha do tempo), 04 (L-76).
3. **Cancelamento (L-16, L-12).** Pode cancelar durante as 2 h? E depois do selo (inclusive automático)? E se o dinheiro pago não compra nenhum jogo? *Recomendação:* cancelar até o selo, com motivo e devoluções em X15; depois do selo, só sem aposta efetiva; com zero jogos, não selar e oferecer cancelamento com devolução. *Arquivos:* 01 (§3), 02 (A06), 03 (linha do tempo, etapa 7), 04 (fluxo 5, L-78).
4. **Bolão parado em `montado`.** O que fazer se o organizador não registra nem declara nada até o sorteio (D-05 não cobre)? *Recomendação:* alertar e escalar à equipe antes do sorteio; sem declaração, bloquear rateio e mostrar "registro não declarado" na transparência (L-78). *Arquivos:* 01 (§3, §6), 03 (etapa 8), 04 (fluxo 5).
5. **Arredondamento da devolução proporcional (L-46 × D-05, L-77).** *Recomendação:* centavos pelo maior resto, desempate estável pelo número da cota, soma fechando com o total devido. *Arquivos:* 01 (§8.1, §8.4), 03 (L-46), 04 (L-77).
6. **"Instalar" na Web (D-04 × D-12).** O convite para instalar após a reserva é adicionar o site à tela inicial? *Recomendação:* sim em 2026 (necessário para a notificação no iPhone); app das lojas depois da Virada. *Arquivos:* 02 (C03, §4), 03 (etapa 3), 04 (fluxo 5).
7. **Telas não-X na 1ª versão.** Avisos, Caixa do bolão, Histórico completo, aprovar pedidos, cadastro manual, co-organizador, trocar chave Pix e cancelar bolão não estão na D-10. *Recomendação:* entram em versão mínima avisos, aprovar pedidos, cadastro manual, trocar chave Pix (com o alerta D06) e cancelar; caixa e histórico como seções de F04; co-organizador mínimo (um convidado, só fotos e contato). *Arquivos:* 02 (rotas, A06, D03, telas complementares), 03 (etapas 2, 5 e 9, L-21), 01 (§4).
8. **Foto só pela câmera na Web (L-40, L-41).** O seletor do navegador também oferece a galeria. *Recomendação:* aceitar o seletor, marcar a origem quando der e valer o horário de recebimento no servidor; não prometer "só câmera" em 2026. *Arquivos:* 02 (F03), 03 (etapa 9, L-40), 01 (§5 evidência).
9. **Offline na lotérica pela Web.** E04–E06 e F03 prometem funcionar sem rede. *Recomendação:* PDF baixado (E06) como plano B; cache no navegador com aviso "abra antes de sair"; fila de fotos só com a aba aberta. *Arquivos:* 02 (§5.3, E04–E06, F03), 03 (etapas 8–9).
10. **Momento de congelar a configuração (L-69).** Criação do rascunho ou `publicar_bolao`? *Recomendação:* na publicação (como no 01), mostrando no rascunho a versão vigente; regras mudadas depois valem só para bolões novos. *Arquivos:* 01 (§3, §8.2), 04 (L-69).
11. **Pagamento informado e não confirmado no fim das 2 h (L-75).** Vira pendência de verificação do organizador? *Recomendação:* sim; Pix achado no extrato vira devolução em X15, não achado marca "Não encontrei". *Arquivos:* 01 (§3, §5), 02 (X14, X15), 03 (etapa 5), 04 (fluxo 5, L-75).
12. **Compromisso da semente × janela de 2 h.** As cotas só congelam em `finalizar_conciliacao`, mas o compromisso é publicado no fechamento. *Recomendação:* publicar o compromisso na publicação (sem `entrada_hash`), vincular ranking e regras no fechamento e remontar a candidata final com a mesma semente. *Arquivos:* 01 (§8.2), 03 (etapa 6), 04 (fluxo 5, L-76).
13. **Onde guardar a pendência do Passe (D-09).** Estado da `compra` ou tabela própria? Só importa com o Passe ligado. *Recomendação:* estado da `compra` ligado ao bolão, com evento `passe_pendente` no histórico. *Arquivos:* 01 (§2, §3), 04 (fluxo 4).
14. **Alcance do bloqueio da D-09.** "Não cria outro bolão até pagar" vale para estorno depois do selo (L-74) e impede publicar rascunhos já criados? *Recomendação:* sim nos dois casos, só com o Passe ligado; nunca afeta participantes. *Arquivos:* 01 (`criar_bolao`, `publicar_bolao`), 04 (fluxo 4, L-74).
15. **Operações de X01 e X04 no catálogo do 01.** O 04 (fluxos 1–2) tem as operações de conta e exclusão; o catálogo do 01 não. Também faltam no 01 `cobrar_fotos_organizador` e `marcar_notificacao_lida`, usadas pelo 02. *Recomendação:* copiar para o §4 do 01 no plano de implementação. *Arquivos:* 01 (§4), 02 (F02, Avisos), 04 (fluxos 1–2).
16. **X16 × E02.** Com o Passe desligado, a espera entre a revisão e o selo automático fica só em E02 — basta? *Recomendação:* sim; E02 mostra "selo automático às HH:MM"; X16 só quando o Passe for ligado. *Arquivos:* 02 (E02), 04 (fluxos 4–5).
17. **Publicar configuração sem X08.** Pelas RPCs `propor_configuracao`/`publicar_configuracao` ou por SQL direto? *Recomendação:* pelas RPCs, chamadas pelo SQL com usuário da equipe, para manter a auditoria; nunca `UPDATE` direto. *Arquivos:* 04 (fluxo 3), 01 (§7).
18. **X06 mínima inclui suspensão?** `decidir_suspensao` entra na tela? *Recomendação:* não; suspensão pela RPC no banco, auditada, até a X06 completa. *Arquivos:* 04 (fluxo 3, L-68).
19. **Custo do SMS de login (L-83).** *Recomendação:* decidir antes de 10/12: sessão longa, código por WhatsApp se for mais barato, e-mail como alternativa. *Arquivos:* 01 (§4 Auth), 02 (A03–A04), 03 (etapa 3), 04 (fluxo 1, L-83).

## D-08 · Passe desligado na Virada 2026 (L-81)
A cobrança do Passe fica desligada pela configuração para os bolões de 2026. O código do Passe continua no plano, mas fora do caminho crítico; ligar depois é mudar a configuração. A Virada serve para medir uso e tamanho dos bolões, que definem o limite grátis.
Por quê: provavelmente não haverá canal de pagamento pronto (lojas em revisão, AbacatePay sem aceite escrito); cobrar só em um canal cria regra diferente por canal.

## D-09 · Passe não pago no limite do selo (L-82)
Quando o Passe estiver ligado: no horário limite o app sela mesmo assim. O Passe vira pendência do organizador, que não cria outro bolão até pagar; a pendência fica no histórico.
Por quê: o grupo já pagou e não pode ser punido pelo organizador; cancelar na véspera gera a desconfiança que o app existe para evitar.

## D-10 · Escopo das telas novas na primeira versão
Entram: X01 minha conta, X03 termos e 18+, X04 excluir conta (app e Web), X09 resultado manual com duas pessoas, X14 confirmar pagos em 2h (variante da tela de pagamentos), X17 declarar jogos não registrados, X20 denunciar. Em versão mínima: X15 devoluções (só registrar) e X06 fila de denúncias.
Depois: X02 trocar telefone e X05 exportar dados (por suporte/e-mail no começo), X07 suporte, X08 configuração e X10 auditoria (equipe usa o banco; o registro de auditoria continua gravado), X11–X13 e X16 do Passe (D-08), X18 repetir bolão e X19 dossiê.
Por quê: manter o que a LGPD e as lojas exigem e o que fecha o fluxo; o resto não prejudica ninguém se esperar.

## D-11 · Onde ficam as credenciais (projeto pessoal)
O Cota Certa é projeto pessoal: não usa o Infisical da Prefeitura. Onde os documentos dizem "Infisical", leia assim:
- Segredos do servidor (chave service_role, chave do AbacatePay, segredo dos webhooks, token das tarefas agendadas): secrets das Edge Functions do Supabase e Supabase Vault.
- Chaves dos organizadores no modo automático (quando existir): Supabase Vault, cifradas.
- Build do app: só a URL e a chave pública do Supabase, via `--dart-define`, vindas dos secrets do GitHub Actions (ou da máquina de quem faz o build).
- Desenvolvimento local: Supabase local (`supabase start`) com chaves de teste; arquivo `.env` local nunca versionado (já está no `.gitignore`).
A regra continua: nenhuma credencial real no código, em `.env` versionado ou em docker-compose.

## D-12 · Hospedagem: Supabase na nuvem, plano Pro
Backend no Supabase gerenciado, plano Pro (cerca de US$ 25/mês + computação e excedentes), com backup diário e sem pausa por inatividade. Não usar VM própria. Enquanto desenvolvemos, tudo roda localmente (`supabase start`); o projeto Pro só precisa existir perto do lançamento (por volta de 10/12). Região: preferir São Paulo (sa-east-1), pela latência e pela LGPD.
Por quê: comparado com Supabase numa VM (economia de uns R$ 80–100/mês), evita administrar backup, atualização e segurança no prazo da Virada.
Consequência registrada: sem conta na Google Play, as lojas ficam para depois da Virada; em 2026 o app sai só na Web (já era o plano).
Em aberto: custo do código de login por SMS (cerca de US$ 0,06 por SMS na Twilio) — avaliar código por WhatsApp, sessão longa e e-mail como alternativa (L-83).
