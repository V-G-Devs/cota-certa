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
Ajustada pela D-17: os lugares acima continuam sendo onde os segredos são usados, mas a fonte passa a ser o Infisical Cloud próprio do Gava.

## D-12 · Hospedagem: Supabase na nuvem, plano Pro
Backend no Supabase gerenciado, plano Pro (cerca de US$ 25/mês + computação e excedentes), com backup diário e sem pausa por inatividade. Não usar VM própria. Enquanto desenvolvemos, tudo roda localmente (`supabase start`); o projeto Pro só precisa existir perto do lançamento (por volta de 10/12). Região: preferir São Paulo (sa-east-1), pela latência e pela LGPD.
Por quê: comparado com Supabase numa VM (economia de uns R$ 80–100/mês), evita administrar backup, atualização e segurança no prazo da Virada.
Consequência registrada: sem conta na Google Play, as lojas ficam para depois da Virada; em 2026 o app sai só na Web (já era o plano).
Em aberto: custo do código de login por SMS (cerca de US$ 0,06 por SMS na Twilio) — avaliar código por WhatsApp, sessão longa e e-mail como alternativa (L-83).

## D-13 · Pendências resolvidas (2026-12-02)
O Gava pediu que as 19 pendências consolidadas fossem resolvidas pelas recomendações do Claude. Cada item abaixo é decisão e vale sobre os documentos.

1. **Formato em E02.** Na 1ª versão, E02 só mostra e revisa o formato escolhido na criação (B05); não troca formato. A aba `Manual` existe só no modo "Eu escolho os números".
2. **Horário limite do selo.** Padrão = fechamento + 4 h (22:00 quando o fechamento é 18:00), em configuração. Validação: posterior a `conciliacao_ate` e anterior à abertura das lotéricas em 31/12.
3. **Cancelamento (L-16, L-12).** O organizador pode cancelar até o selo, inclusive durante as 2 h, com motivo obrigatório e devoluções registradas em X15; todos são avisados. Depois do selo, só se nenhuma aposta foi registrada. Se o dinheiro confirmado não compra nenhum jogo, o app não sela e oferece só o cancelamento com devolução.
4. **Bolão parado em `montado`.** Avisos ao organizador e ao co-organizador a partir de 31/12 12:00 e alerta à equipe às 20:00. Sem registro nem declaração até o sorteio, o rateio fica bloqueado e a transparência mostra "registro não declarado" a todos.
5. **Arredondamento da devolução proporcional.** Centavos pelo maior resto, desempate pelo número da cota, e a soma fecha exatamente com o total devido.
6. **"Instalar" na Web.** Em 2026 o convite após a reserva é para adicionar o site à tela inicial (necessário para notificação no iPhone). App das lojas depois da Virada.
7. **Telas não-X na 1ª versão.** Entram em versão mínima: Avisos, aprovar pedidos de entrada, cadastro manual pelo organizador, trocar chave Pix (com o alerta D06) e cancelar bolão. Caixa do bolão e histórico completo viram seções de F04 (Transparência). Co-organizador mínimo: um convidado, que pode tirar fotos dos bilhetes e é contato de reserva; não mexe em pagamentos nem sela.
8. **Foto do bilhete na Web.** Aceitar o seletor do navegador (câmera ou galeria). Marcar a origem quando o navegador informar; vale o horário de recebimento no servidor, com hash e carimbo de tempo. Em 2026 não se promete "só câmera".
9. **Lotérica sem internet.** Plano B oficial é o PDF da folha (E06) baixado antes. O app mostra "abra a folha antes de sair de casa" e guarda os jogos no navegador; a fila de fotos só envia com a aba aberta.
10. **Congelar a configuração (L-69).** Na publicação do bolão (`publicar_bolao`). O rascunho mostra a versão vigente; mudanças posteriores valem só para bolões novos.
11. **Pagamento informado e não confirmado ao fim das 2 h (L-75).** Fica de fora do jogo e vira pendência de verificação do organizador: Pix achado no extrato vira devolução em X15; não achado fica marcado "Não encontrei".
12. **Compromisso da semente.** O compromisso da semente (hash) é publicado na publicação do bolão, antes de qualquer sugestão; ranking e regras são vinculados no fechamento; a candidata final é remontada com a mesma semente em `finalizar_conciliacao`.
13. **Pendência do Passe (só com Passe ligado).** Estado da `compra` ligada ao bolão, com evento `passe_pendente` no histórico.
14. **Alcance do bloqueio da D-09 (só com Passe ligado).** Vale também para estorno depois do selo e impede publicar rascunhos já criados. Nunca afeta participantes.
15. **Catálogo de operações.** As operações de conta (X01, X03) e de exclusão (X04) do `04` e as RPCs `cobrar_fotos_organizador` e `marcar_notificacao_lida` passam a constar no catálogo do `01` (§4).
16. **X16 × E02.** Com o Passe desligado, E02 mostra "selo automático às HH:MM" e basta; X16 só existe quando o Passe for ligado.
17. **Configuração sem X08.** A equipe altera a configuração só pelas RPCs `propor_configuracao` e `publicar_configuracao`, chamadas pelo SQL com usuário da equipe, para manter a auditoria. Nunca `UPDATE` direto.
18. **X06 mínima.** Não inclui suspensão. Suspender bolão ou organizador é feito pela RPC `decidir_suspensao` no banco, auditada, até existir a X06 completa.
19. **Custo do login por SMS (L-83).** Login por código SMS pelo provedor integrado ao Supabase Auth, com sessão longa: a pessoa entra uma vez por aparelho e continua conectada até sair. Contra abuso e gasto: limite de envios por número e por IP, captcha antes de enviar o código e alerta de gasto mensal no provedor. Antes de 10/12, comparar o preço do código por WhatsApp; se for mais barato e o Supabase Auth suportar, vira o canal padrão com SMS de reserva. Sem login por e-mail em 2026 (o telefone é a identidade).

20. **Limite do horário de fechamento (L-13 × D-13.2).** Fechamento padrão 30/12 18:00 e máximo 30/12 20:00, para o selo automático (fechamento + 4 h) cair até 31/12 00:00. O horário de abertura das lotéricas entra na configuração (padrão 08:00 de 31/12) e é usado na validação.
21. **Arredondamento do rateio do prêmio (L-46).** O mesmo da devolução: centavos pelo maior resto, desempate pelo número da cota, soma fechando com o líquido.
22. **Co-organizador e registro na lotérica.** O co-organizador mínimo vê a folha da lotérica (E04–E06, só leitura) para ajudar a registrar e tira as fotos (F03). Não declara jogos não registrados (X17), não conclui o registro, não mexe em pagamentos, não sela e não cancela.
23. **Rotas das telas mínimas.** Valem as rotas propostas no `02-frontend.md` (`/bolao/:id/pedidos`, `/bolao/:id/pessoas/manual`, `/bolao/:id/chave-pix`, `/bolao/:id/cancelar`, `/bolao/:id/co-organizador`), registradas também no `04`.
24. **Troca da chave Pix do organizador.** Permitida até o fechamento, sempre com o alerta D06 para todos os participantes e registro no histórico. Depois do fechamento, não pode trocar.
25. **Imposto de renda no rateio.** O app não calcula o IR por conta própria: o rateio final usa o valor líquido que o organizador informa ter recebido (a Caixa já retém o imposto na fonte). Antes disso, o app mostra só uma estimativa (bruto menos 30%), marcada como "estimativa". Detalhes fiscais (isenção, unidade de incidência) ficam com o contador e não bloqueiam o app.
26. **Textos que citam o arredondamento.** Combinados, a tela T43/G03 e o termo de rateio passam a dizer: "centavos pelo maior resto, desempate pelo número da cota".
27. **Quem pagou na chave antiga.** Não há pausa de 24 h na troca de chave. Pix feito para a chave antiga aparece para o organizador conferir em X14: achado, confirma; não achado, marca "Não encontrei". O alerta D06 avisa todos na hora da troca.
28. **Nome do recebedor do Pix.** O app mostra o nome cadastrado pelo organizador e sempre o aviso "Confira no seu banco se o nome do recebedor é este antes de confirmar". A conferência real é a tela de confirmação do banco de quem paga.
29. **Prazo de 5 dias do prêmio pendente.** Conta a partir do rateio confirmado (estado `rateado`). O co-organizador só recebe o aviso e serve de contato; não paga nem confirma prêmio.
30. **Desistência e transferência depois do fechamento (L-30).** Desistir depois do fechamento não devolve dinheiro (combinado do plano). Transferir é permitido até o sorteio: o organizador troca o titular da cota, o app avisa os dois e registra no histórico; o acerto de dinheiro entre eles é fora do app. O prêmio vai para o titular no momento do sorteio.

## D-14 · Lacunas restantes dos documentos (2026-12-02)
O Gava pediu que todas as pendências fossem resolvidas. Depois da D-13 ainda havia lacunas nas tabelas dos quatro documentos, cada uma já com uma recomendação escrita.

1. **Regra geral.** Toda lacuna ainda aberta em `01` §9, `02` §7, `03` (L-xx) e `04` (L-62 a L-80) passa a valer **como a recomendação escrita nela**. As exceções estão nos itens 2 a 5.
2. **Fechar antes do horário (02 lacuna 16 × L-58).** Não existe na 1ª versão. Vale "não no MVP"; a L-58 passa a dizer isso.
3. **Telefone dos participantes (02 lacuna 17 × L-59).** O organizador vê o telefone completo dos participantes do próprio bolão, porque precisa cobrar, devolver e pagar o prêmio. O co-organizador não vê. Participantes nunca veem o telefone de outros.
4. **Reaceite (L-32 × D-13.30).** As regras não mudam depois do 1º pagamento (02 lacuna 8). Antes disso, quem não aceita a mudança desiste com devolução. Depois do fechamento não existe reaceite, e vale a D-13.30.
5. **Dependem de terceiros, não do app.** Estes pontos ficam com a recomendação como regra provisória e são confirmados por fora, antes do lançamento:
   - aceite escrito do AbacatePay e parecer sobre o modo automático (L-54, L-04, L-05);
   - LGPD: dados públicos, retenção e papéis (L-66, 01 §9), com advogado;
   - detalhes do IR, com o contador (D-13.25).
   Nenhum deles bloqueia o desenvolvimento.
6. **Formato canônico do selo.** JSON canônico pela RFC 8785 (JCS), com a versão gravada no selo.
7. **Escolhas feitas ao aplicar a D-14** (ficam valendo):
   - visitante sem conta vê só a contagem de pagos (L-52);
   - um operador com vínculo com bolões do concurso pode confirmar o resultado, com o vínculo registrado (L-70);
   - o Pix de teste de R$ 0,01 é pago pelo próprio organizador, para a própria chave;
   - organizador que nunca confirma o rateio recebe lembretes, e o atraso fica visível na transparência;
   - na lista de espera vale o aceite parcial (aceita parte das cotas), e a posição na fila só é vista pelo próprio participante e pelo organizador;
   - a correção do registro vale até o sorteio;
   - nome do bolão com 3 a 40 caracteres; valores iniciais da criação: R$ 25 por cota, 40 cotas, até 4 por pessoa.
   Detalhes menores de tela (estado inicial de um botão, texto de exemplo) são decididos ao desenhar a tela, sem precisar de decisão aqui.

## D-15 · Horários de 31/12 pela configuração (2026-12-02)
O sorteio da Mega da Virada acontece na noite de 31/12, e as apostas fecham antes. Por isso o limite do registro na lotérica e o das fotos não podem ser "22h de 31/12" fixos. Passam a vir da configuração do concurso, com estes padrões até a confirmação no calendário oficial da Caixa:
- apostas encerram 31/12 17:00;
- aviso de registro pendente desde 12:00, alerta à equipe às 15:00;
- limite do registro = encerramento das apostas;
- fotos valem como "antes do sorteio" até o horário do sorteio (padrão 20:00).
Onde os documentos dizem "22h de 31/12", leia "no limite configurado". Ajusta a D-05 e a D-13.4. Confirmar número do concurso e horários antes de 10/12.

## D-16 · Login com Google e Apple e biometria: depois da Virada (2026-12-02)
Em 2026 o login continua só por código no telefone (D-13.19). Entrar com Google, entrar com Apple e a biometria do aparelho ficam para depois da Virada, junto com os apps das lojas (D-12).
Login com Google e Apple, quando entrarem:
- os dois entram juntos. A App Store exige "Entrar com Apple" quando o app oferece login social;
- a conta continua presa ao telefone. Quem entra pelo Google ou pela Apple pela primeira vez confirma o número por código uma vez, e o login social vira um atalho para entrar em outro aparelho;
- é uma conta só por pessoa. O login social é vinculado à conta que já tem aquele telefone e nunca cria uma segunda conta para a mesma pessoa;
- o e-mail que vem do Google ou da Apple não é guardado no perfil nem mostrado a ninguém. Ele fica só no Supabase Auth, onde o provedor o grava. Também não entra em avisos nem na auditoria (D-14.3, D-14.7). Isso vale também para o e-mail oculto da Apple;
- a exclusão de conta (X04) também desfaz os vínculos com o Google e a Apple.
Por quê: o telefone é a identidade do bolão. O organizador precisa dele para cobrar, devolver e pagar o prêmio (D-14.3). O login social não dispensa o código de confirmação, então em 2026 só acrescentaria configuração (OAuth no Google Cloud e na Apple), o risco de contas duplicadas e mais um dado pessoal, sem economizar SMS. Depois da Virada ele ajuda a entrar num aparelho novo sem esperar o código.
Biometria, quando entrar (Face ID e Touch ID no iPhone; reconhecimento facial e impressão digital no Android):
- serve para destravar o app e para confirmar ações sensíveis: confirmar pagamento, selar, trocar a chave Pix e excluir a conta. Não substitui o login nem a confirmação do telefone;
- é opcional e fica desligada até a pessoa ligar em "Minha conta" (X01). Se a biometria falhar ou não existir no aparelho, vale o PIN ou a senha do próprio aparelho;
- o app nunca recebe nem guarda dado biométrico. Quem confere o rosto ou o dedo é o sistema do aparelho, e o app só recebe "confirmado" ou "não confirmado". Nada disso vai para o servidor, para avisos ou para a auditoria;
- na Web, o equivalente são as chaves de acesso (passkeys, WebAuthn), que usam a mesma biometria do aparelho. Elas entram junto, como atalho de login vinculado à conta do telefone.
Por que a biometria também fica para depois: no navegador, o app não consegue pedir o Face ID ou o dedo só para travar uma tela; isso só existe nos apps das lojas, que saem depois da Virada. A sessão longa de 2026 já evita pedir o código toda vez.

## D-17 · Infisical Cloud próprio como fonte dos segredos do time (2026-12-02)
Os valores de configuração e as credenciais que o time compartilha passam a ter **uma fonte**: uma organização **pessoal do Gava no Infisical Cloud**, nunca a instância da Prefeitura. A região é escolhida uma vez, e todos usam MFA.
- Projetos `cota-certa-dev` (ambiente `dev`), `cota-certa-ensaio` (`ensaio`) e `cota-certa-producao` (`producao`). Só o Gava é membro de `producao`. Os agentes de IA usam a identidade `agentes-dev`, que só lê `dev`.
- Os GitHub Environments (`ensaio`, `producao`, `producao-leitura`) e os secrets das Edge Functions de cada projeto Supabase são **cópias**, escritas pelo Secret Sync do Infisical. Ninguém edita o destino à mão. O Vault e as configurações do Auth são aplicados à mão, a partir das pastas de referência.
- Desenvolvimento local: `infisical sm run`. O `supabase/functions/.env` só existe gerado por `infisical sm export` e é apagado depois; continua fora do git. Os testes (`scripts/portao-verde.sh` e o CI) não dependem do Infisical, porque usam só valores de teste públicos.
- Ficam **fora** do Infisical: a chave privada `age` dos backups, as senhas, o MFA e os códigos de recuperação das contas, e dados de participantes ou dumps.
- Quando alguém sai do time: remover do Infisical e **rotacionar** tudo o que a pessoa podia ler.
A regra da D-11 continua: nenhuma credencial real no código, em `.env` versionado ou em docker-compose. A D-17 substitui só o "onde nasce" da D-11.
Por quê: compartilhar chaves sem mandar por chat, ter um lugar só para trocar e revogar, e caber no plano Free (5 identidades, 3 ambientes por projeto, 10 syncs).
Limite aceito: o Free não tem audit log, histórico de versões nem aprovações. O portão de produção continua sendo o revisor do Environment `producao` no GitHub. O Infisical Cloud não é zero-knowledge e não tem região no Brasil. Detalhes e fontes: `docs/pesquisa/infisical-segredos.md`.

## D-18 · Sorteio da Virada 2026 em 01/01/2027 (2026-12-07)
A CAIXA publicou que o concurso **3100**, a Mega da Virada 2026, é sorteado em **1º/01/2027**. O número foi conferido na API oficial de resultados (`numeroConcursoFinal_0_5`). O horário ainda não saiu. As apostas na CAIXA vão até 31/12 às 22h.
- Substitui o item 17 da reconciliação ("sorteio em 31/12/2026, nunca 01/01") e ajusta a D-15 só no dia do sorteio.
- `seed_producao.sql` e `fumaca.sql` exigem o sorteio em 01/01/2027 no fuso de São Paulo e recusam outras datas. O horário continua como parâmetro do seed (`sorteio_previsto_em`, com fuso explícito) até a CAIXA publicar.
- Os prazos do app em 31/12 ficam como estão: aviso às 12h, alerta à equipe às 15h, limite do registro e encerramento das apostas às 17h.
- Nada pode supor que o sorteio cai no mesmo dia do encerramento. O lembrete de registro (três dias antes até o dia) passa a contar do limite do registro, e não do dia do sorteio (`1825_lembrete_registro_pelo_limite.sql`). O aviso "Hoje é o dia do sorteio" sai na manhã de 01/01.
Por quê: com o dado oficial, o seed de produção recusaria o calendário. Manter o encerramento em 31/12 às 17h preserva a folga para o registro na lotérica, que fecha antes das 22h da CAIXA.

## D-19 · Código de login pelo WhatsApp primeiro, SMS como reserva (2026-12-09)
O Gava decidiu manter os dois canais. Com a flag `otp_whatsapp` ligada, o primeiro código vai pelo WhatsApp, e a tela do código oferece "Receber por SMS" como reserva. Com a flag desligada, tudo fica como antes: só SMS.
- A03 manda o código pelo canal da flag e guarda o canal no fluxo de login. Em A04, "Reenviar código" usa o mesmo canal do primeiro envio, e o botão de reserva usa o outro.
- Não há troca automática para SMS: o captcha vale para um envio só, e o Twilio aceita o envio para um número sem WhatsApp e só falha depois, na entrega.
- A flag continua desligada até o remetente e o template do WhatsApp estarem aprovados no Twilio e o login ser testado no ensaio, como pede `docs/lancamento/sms-e-login.md`. Ela é o interruptor para voltar ao SMS se o WhatsApp falhar no pico.
- Resolve a pendência de canal da F17.4 (PGX-245). O orçamento segue para o lançamento, junto com os demais pagamentos.
Por quê: no Brasil o WhatsApp entrega melhor e o código de autenticação custa menos que o SMS da Twilio (cerca de US$ 0,06 por mensagem). O SMS cobre quem não usa WhatsApp.
