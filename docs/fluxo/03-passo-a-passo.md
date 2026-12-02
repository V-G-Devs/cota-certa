# 03 — Passo a passo de ponta a ponta

Este documento descreve, etapa por etapa, tudo o que acontece no Cota Certa: quem age, em que tela, o que o backend grava e o que os outros veem. Fonte de verdade: `docs/fluxo/00-fonte/plano-cota-certa.md` (citado como "plano"). Telas: `docs/fluxo/00-fonte/telas-do-canvas.md` (códigos A01…G06) e códigos T do plano (T02…T47).

Convenções deste documento:

- **Suposição:** marca algo que o plano não define. A pergunta correspondente está em "Lacunas e decisões em aberto" (seção L), com número `L-xx`.
- Nomes de tabelas, colunas e eventos de auditoria (em `codigo`) são **sugestões ilustrativas** derivadas da lista "Dados principais" do plano. O plano não fixa esses nomes.
- Dinheiro sempre em centavos inteiros. Valores, prazos, faixas e IR vêm da tabela de configuração (`configuracao_loteria`), nunca do código.
- Toda mudança de estado do bolão é uma função no banco que trava a linha do bolão (`SELECT ... FOR UPDATE`). Isso vale para todas as etapas e não é repetido em cada passo.
- Todo evento de auditoria entra no histórico encadeado (cada registro guarda o hash do anterior), sem edição nem exclusão.
- Dados de exemplo: Bolão da Firma 2026 (`FIRMA26`), organizador Carlos A. Silva, co-organizadora Ana P., participante Bruno Lima, cota R$ 25,00, 40 cotas, máx. 4 por pessoa, fechamento 30/12 18:00, 36 cotas pagas = R$ 900,00 = 150 jogos de 6, lista selada `A3F9-77C2`, concurso 3100.

---

## Introdução

### Atores

| Ator | Quem é | O que faz no fluxo | O que nunca faz |
|---|---|---|---|
| **Organizador** | Quem cria o bolão (Carlos). Pode ter um co-organizador (Ana P.), que pode enviar fotos e aparece como contato se o organizador sumir. | Cria, convida, confirma pagamentos (modo simples), aprova a montagem, registra na lotérica, fotografa, informa o prêmio recebido, paga os prêmios. | Não cobra taxa do organizador. Não vê telefone de quem não aprovou (exceto no modo "aprovar cada participante", onde vê nome e celular — C04). |
| **Participante** | Quem reservou pelo menos uma cota (Bruno). Pode usar só a Web ou o app instalado. | Reserva, paga por Pix direto ao organizador, sugere dezenas, acompanha bilhete, fotos e resultado, toca "Recebi". | Não vê telefone, comprovante nem CPF de outros; vê só nome curto e quantidade de quem pagou. |
| **Visitante do link** | Quem abriu `cotacerta.app/b/FIRMA26` e ainda não reservou. Sem conta. | Vê a página do convite (C02/T12) e decide entrar, entrar na lista de espera ou pedir aprovação. | Não vê lista de pagos detalhada nem jogos. |
| **App/Supabase** | App Flutter (Android, iOS, Web) + Postgres com RLS, Auth por telefone, Storage, Realtime, Edge Functions, pg_cron. | Guarda o estado, aplica regras, vence reservas, fecha, monta e sela jogos, confere resultado, calcula rateio, grava a auditoria. | Não recebe, guarda nem movimenta dinheiro. Não registra apostas. Não paga prêmios. |
| **AbacatePay** | Provedor de Pix. Duas contas distintas: (a) a conta do **organizador** no modo automático; (b) a conta do **app** para vender o Passe do Bolão na Web. | (a) Gera cobrança Pix das cotas e avisa por webhook quando foi paga. (b) Recebe o pagamento do Passe. | Na conta do organizador, a chave do app não tem permissão de saque nem de envio de Pix. Não usa subconta com split. |
| **Lotérica/Caixa** | Canal oficial de aposta: lotérica, portal/app Loterias CAIXA, Internet Banking. | Registra os jogos (feito pelo organizador, fora do app), emite bilhetes ou recibos (Bolão CAIXA), paga o prêmio. | Não tem integração com o app (não existe API pública). |
| **API de resultados** | API de resultados das Loterias Caixa (pública, sem documentação oficial) e uma API comunitária. | Fornece as dezenas e os valores por faixa. Fallback: entrada manual com dupla confirmação pela equipe do app. | Não tem garantia; resultado fica "provisório" até a confirmação. |
| **Push/WhatsApp** | Push por FCM (notificação do app). WhatsApp só por link de compartilhamento (wa.me / share), sem API. | Push leva avisos individuais. WhatsApp leva mensagens prontas que o próprio usuário envia ao grupo com um toque. | O app nunca dispara mensagem de WhatsApp sozinho (política da Meta de set/2026 não permite conteúdo de loteria na API). |

Atores internos citados pelo plano: **equipe do Cota Certa** (confirma resultado manual, recebe denúncias, painel de suporte só de leitura com ações auditadas) e **tarefas agendadas** (pg_cron).

### Linha do tempo do bolão

Estados do bolão (plano, "Ciclo de vida do bolão"):

```mermaid
stateDiagram-v2
    [*] --> rascunho: organizador começa a criar (B01)
    rascunho --> aberto: Publicar bolão (B05)
    aberto --> fechado: horário de fechamento (30/12 18:00) ou fechamento manual
    fechado --> montado: jogos montados e lista selada (E02/E03)
    montado --> registrado: jogos registrados na lotérica (E04 a E06)
    registrado --> sorteado: resultado oficial confirmado (G02)
    sorteado --> rateado: organizador confirma o rateio (G03)
    rateado --> encerrado: prêmios enviados e confirmados (G04/G05)
    sorteado --> encerrado: bolão sem prêmio (suposição, L-15)
    rascunho --> cancelado
    aberto --> cancelado
    fechado --> cancelado
    montado --> cancelado: suposição, L-16
    encerrado --> [*]
    cancelado --> [*]
```

Significado de cada estado (o que muda para o usuário):

| Estado | Entra quando | O que fica liberado | O que fica bloqueado |
|---|---|---|---|
| `rascunho` | Organizador inicia B01. | Editar tudo. | Convite não abre para ninguém. |
| `aberto` | Organizador toca "Publicar bolão" (B05 → B06). | Convite, reserva, pagamento, sugestões, lista de espera. Regras editáveis só até o 1º pagamento. | Montagem de jogos. |
| `fechado` | Horário marcado (recomendado 30/12 18:00) ou ação do organizador. | Montagem e revisão dos formatos (E02). | Novas reservas, novos pagamentos, troca de sugestões. |
| `montado` | Lista selada com código público (E03). **Suposição:** `fechado` cobre a montagem e `montado` só existe após o selo (L-11). | Folha da lotérica (E04–E06). | Trocar jogo sem registro visível a todos. |
| `registrado` | Organizador conclui o registro (todos os jogos marcados e valor conferido). | Fotos (F03), contagem (G01). | — |
| `sorteado` | Resultado oficial confirmado e conferência feita. | Resultado (G02), rateio estimado/oficial (G03). | — |
| `rateado` | Organizador confirma o valor recebido e o rateio (G03). | Pagar prêmios (G04), "Meu prêmio" (G05). | Mudar o rateio sem novo evento visível. |
| `encerrado` | Todas as cotas premiadas em "recebido" ou bolão sem prêmio (suposição L-15/L-17). | Resumo e dossiê (G06), "Repetir este bolão". | Qualquer alteração. |
| `cancelado` | Organizador cancela (regras do cancelamento não definidas, L-16). | Consulta do histórico. | Tudo o mais. |

Datas que movem o bolão (vêm da configuração):

| Quando | O que acontece |
|---|---|
| Criação até 30/12 | Convite, reservas (valem 48 h), pagamentos, sugestões. |
| A partir de 28/12 | Dica "registre até 30/12" no início, no painel e na folha. |
| 30/12 18:00 (recomendado) | Fechamento, montagem, selo. |
| 31/12 12:00 | Sem fotos: participantes ganham "Cobrar o organizador"; aviso ao co-organizador. |
| 31/12 22:00 | Apostas encerram. Foto depois do sorteio ganha selo vermelho permanente. |
| 01/01/2027 11:00 | Sorteio (cronograma oficial, confirmar). Contagem regressiva (G01) na manhã. |
| Sorteio + 5 dias | Prêmio não enviado: participantes veem "prêmio pendente", cobrança, contato do co-organizador e dossiê. |
| Sorteio + 90 dias | Prazo de resgate do prêmio na Caixa. |

### Estados da cota (bilhete)

Do plano (seção do bilhete e etapas 4–5): `reservada` → `pagamento informado` → `paga` → `registrada` → `premiada` → `prêmio enviado` → `recebido`. Estados laterais citados no plano: `divergente` (vermelho), `aguardando` e `expirou` (modo automático), "verificando pagamento" (debate, proposta 3), `autodeclarada` (cotas do organizador), lista de espera, reembolsada (só cotas "não reembolsadas" entram no rateio).

```mermaid
stateDiagram-v2
    [*] --> reservada: Reservar e ver o Pix (C03)
    reservada --> pagamento_informado: Já paguei (modo simples)
    reservada --> verificando: webhook recebido (modo automático)
    verificando --> paga: cobrança confirmada no AbacatePay
    pagamento_informado --> paga: organizador confirma
    pagamento_informado --> reservada: Não encontrei
    pagamento_informado --> divergente: valor diferente
    divergente --> paga: organizador resolve
    reservada --> liberada: 48 h sem pagamento ou Pix expirou
    paga --> reembolsada: desistência antes do fechamento
    paga --> registrada: lista selada e jogos registrados
    registrada --> premiada: conferência do resultado
    premiada --> premio_enviado: organizador marca como pago
    premio_enviado --> recebido: participante toca Recebi
    liberada --> [*]
```

---

## Etapa 1 — Organizador cria o bolão

Telas: A03–A04 (T02–T03), A05, B01 (T05), B02 (T06), B03 (T07), B04 (T07a), B05 (T08–T09, suposição de correspondência), B06.

**Objetivo.** O organizador sai com um bolão publicado em cerca de 2 minutos: nome, valor e quantidade de cotas, modo de pagamento, chave Pix ou conta AbacatePay, prazo de fechamento, combinados, modo de números e tipo de bolão.

**Gatilho.** Organizador toca "Criar bolão" em A05 (ou "Repetir este bolão" em G06, depois do MVP).

### Passos

1. **Organizador** → abre o app ou a Web e entra com o celular → A03 (T02) "Receber código" → A04 (T03) digita o código de 6 dígitos (SMS ou WhatsApp) → backend: Supabase Auth cria ou recupera a conta pelo telefone; grava `participante` (nome, telefone verificado, aceite de Termos/Privacidade, declaração 18+); evento `conta_criada` ou `login` → ninguém mais vê nada.
2. **Organizador** → toca "Criar bolão" → A05 → B01 (T05) → informa nome do bolão, concurso (Mega da Virada 2026, concurso 3100, vindo da configuração), cor → backend: cria `bolao` com estado `rascunho`, código curto gerado (`FIRMA26`), organizador = usuário; evento `bolao_criado` → ninguém vê (rascunho não abre).
3. **Organizador** → B02 (T06) → escolhe a aba "Pelo valor da cota" ou "Pelos jogos", valor da cota (chips 10/20/25/50/100), quantidade de cotas, máximo por pessoa → backend: calculadora local mostra arrecadação, jogos de 6 possíveis, custo e sobra (R$ 1.000 → 166 jogos de 6 = R$ 996, sobra R$ 4); grava os valores em centavos no rascunho → nenhum.
   - O teto de cotas/participantes vem da configuração: 100 se o ensaio de pico passar, senão 50 (debate).
   - Nota obrigatória: "jogos maiores não aumentam sua chance por real".
4. **Organizador** → B03 (T07) → escolhe o modo de pagamento:
   - **Simples (padrão na Virada)** → informa a chave Pix; o app mostra o nome de quem recebe ("recebe Carlos A. Silva") e avisa que a chave fica travada no bolão → backend: grava `chave_pix` versionada (versão 1) no bolão; evento `chave_pix_definida`.
   - **Automático (beta fechado)** → toca "Conectar AbacatePay" → B04 (T07a) → segue os 3 passos, cola a chave de API → toca "Conectar e testar" → backend (Edge Function): guarda a chave criptografada; chama o AbacatePay para criar o webhook do organizador (URL com segredo); gera um Pix de teste de R$ 0,01 e verifica a leitura ("Testando conexão…" → "Conexão ok"); grava `conexao_abacatepay` ligada à conta do organizador (serve para todos os bolões dele); evento `abacatepay_conectado`.
   - Em ambos: define a data e hora de fechamento (padrão 30/12/2026 18:00, com o texto "as lotéricas lotam") → grava `fecha_em`.
   - Modo automático: a taxa do AbacatePay por Pix é declarada antes do aceite (paga pelo organizador ou descontada do orçamento dos jogos), nunca somada à cota. **Suposição:** a escolha entre "paga pelo organizador" e "desconta do orçamento" é um campo deste passo (L-05).
5. **Organizador** → B05 (T08–T09) → revisa os combinados (prêmio por cota paga; prêmio pequeno também divide, votação opcional; sobra de centavos no caixa; desistência com devolução até o fechamento e depois só transferência; regras travam no 1º pagamento; sem taxa do organizador); escolhe o modo de números (Sugestões do grupo / Surpresinha / Eu escolho); escolhe o tipo (Bolão entre amigos ou Bolão CAIXA oficial) → backend: grava `combinados` com versão e hash do texto; grava `modo_numeros` e `tipo_bolao`; se Bolão CAIXA, aplica os limites da configuração (até 100 cotas, até 10 jogos com a mesma quantidade de dezenas) e trava essas regras na criação (debate, proposta 5) → nenhum.
6. **Organizador** → toca "Publicar bolão" → B05 → B06 → backend: função `publicar_bolao` trava a linha, valida campos obrigatórios, muda `rascunho` → `aberto`; gera o link `cotacerta.app/b/FIRMA26` e a prévia dinâmica (Edge Function de imagem); evento `bolao_publicado` (com hash dos combinados e versão da chave Pix) → organizador vê B06 com a prévia ("0 de 40"), link, código, "Mostrar QR para imprimir" e o aviso "Só convide quem você conhece".

```mermaid
sequenceDiagram
    actor O as Organizador
    participant S as App/Supabase
    participant AP as AbacatePay (conta do organizador)
    O->>S: entra com celular e código (A03, A04)
    S-->>O: sessão autenticada
    O->>S: nome, concurso, cor (B01)
    S->>S: cria bolão em rascunho, gera código FIRMA26
    O->>S: valor da cota, nº de cotas, máx. por pessoa (B02)
    S-->>O: simulação ao vivo (jogos, custo, sobra)
    alt modo simples
        O->>S: chave Pix (B03)
        S->>S: grava chave versão 1, travada no bolão
    else modo automático (beta)
        O->>S: cola chave de API (B04)
        S->>AP: cria webhook e Pix de teste de R$ 0,01
        AP-->>S: teste ok
        S->>S: guarda chave criptografada
    end
    O->>S: combinados, modo de números, tipo de bolão (B05)
    O->>S: Publicar bolão
    S->>S: publicar_bolao trava a linha, rascunho para aberto, evento bolao_publicado
    S-->>O: B06 com link, código, prévia e QR
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Código SMS não chega | A04 oferece reenviar (contador) e "Receber pelo WhatsApp". Aviso fixo: ninguém do Cota Certa pede o código, nem o organizador. |
| Chave AbacatePay com permissão de saque ou envio de Pix | **Suposição:** o teste recusa a chave e pede outra com só "criar e ler cobrança Pix" e "criar webhook" (L-04: o plano não diz se é possível ler as permissões da chave pela API). |
| Teste de conexão falha (chave errada, rede) | B04 mostra o erro e mantém o modo simples disponível. O bolão pode ser publicado no modo simples. |
| Modo automático sem aceite escrito do AbacatePay | Fica desligado (beta fechado); B03 mostra só o simples ou o automático marcado "beta" para convidados. Controle por configuração. |
| Valor da cota não compra nem um jogo de 6 com o mínimo de cotas | **Suposição:** a calculadora avisa e bloqueia "Continuar" (L-12). |
| Fechamento marcado depois de 31/12 22:00 | **Suposição:** o campo não aceita data posterior a um limite da configuração (sugestão: 31/12 12:00) e recomenda 30/12 18:00 (L-13). |
| Bolão CAIXA com mais de 100 cotas ou jogos de tamanhos diferentes | B02/B05 limitam os campos pelos valores da configuração. Limites oficiais divergem nas fontes (R$ 18/R$ 7 ou R$ 10/R$ 4) e precisam ser confirmados (L-02). |
| Organizador sai no meio | O bolão fica em `rascunho` e reaparece em A05 para continuar. **Suposição:** rascunho sem uso some depois de N dias (L-18). |
| "Repetir um bolão anterior" (B01) | Copia grupo, regras e chave do bolão anterior. Prioridade "depois do MVP". |

**Etapa concluída quando:** o bolão está em `aberto`, tem código e link, combinados com hash gravado, chave Pix (versão 1) ou conexão AbacatePay testada, `fecha_em` definido, e o evento `bolao_publicado` está no histórico.

---

## Etapa 2 — Convite pelo WhatsApp

Telas: B06, A06, C01 (T11), C02 (T12), C04 (sem código T no plano), D05 (T24–T26, suposição de correspondência).

**Objetivo.** O convite chega ao grupo pronto, com prévia atualizada, e o visitante entende em 5 segundos quem organiza, quanto custa, quantas cotas restam e até quando, sem instalar nada.

**Gatilho.** Organizador toca "Enviar no WhatsApp" em B06 ou "Enviar convite no WhatsApp" em A06.

### Passos

1. **Organizador** → toca "Enviar no WhatsApp" → B06 / A06 → backend: monta o texto padrão (nome, valor, quantidade de cotas, máximo por pessoa, 3 passos, prazo, link, "O app só organiza. O pagamento é direto comigo.", aviso para só participar se conhecer o organizador); evento `convite_compartilhado` (**suposição:** registrar o toque, não o envio, que o app não vê) → o app abre o share/wa.me; o organizador escolhe o grupo e envia. O grupo vê a mensagem com prévia (C01).
2. **WhatsApp** → busca a prévia do link → Edge Function `/b/CODIGO` → backend: devolve título, descrição e imagem dinâmica com "N de 40 cotas reservadas" e "Restam X cotas", calculados na hora → o grupo vê a capa atualizada (ressalva: o WhatsApp guarda cache da prévia; ver L-19).
3. **Visitante do link** → toca o link → C02 (T12) no navegador do próprio WhatsApp (Flutter Web) ou no app, se instalado (link universal via `app_links`) → backend: lê dados públicos do bolão por uma visão restrita (sem RLS de membro): nome, organizador (nome, "celular verificado"), valor, restantes, prazo, barra reservadas/pagas, "Já estão dentro: Ana P., Bruno L., Dona Cida e mais 19", combinados resumidos; **suposição:** evento `convite_aberto` só como contador agregado, sem identificar o visitante (L-20) → ninguém recebe aviso.
4. **Visitante do link** → toca "Quero participar" (botão fixo) → segue para a Etapa 3.
5. **Organizador** (opcional) → copia o link, o código `FIRMA26` ou imprime o QR (mural) → B06 → nenhum dado novo → quem recebe abre C02 ou digita o código em A05 ("Entrar com código").
6. **Organizador** (opcional) → cadastra manualmente quem não tem smartphone → **suposição de tela** (não desenhada; L-21) → backend: cria a cota em nome da pessoa, sem telefone verificado, marcada como cadastrada pelo organizador; evento `cota_cadastrada_pelo_organizador` → a pessoa aparece na lista com o nome curto.
7. **App/Supabase** (automático, MVP) → lembrete por notificação para quem abriu o link e não reservou → só é possível para quem já tem conta e push (L-20).

```mermaid
sequenceDiagram
    actor O as Organizador
    participant N as WhatsApp
    actor V as Visitante do link
    participant S as App/Supabase
    O->>S: Enviar no WhatsApp (B06)
    S-->>O: texto pronto e link cotacerta.app/b/FIRMA26
    O->>N: envia ao grupo (um toque, pelo próprio usuário)
    N->>S: busca prévia do link
    S-->>N: capa com cotas restantes, calculada na hora
    V->>S: toca o link
    alt app instalado
        S-->>V: abre o bolão no app (link universal)
    else sem app
        S-->>V: C02 no navegador, sem conta
    end
    alt bolão lotado
        S-->>V: C04 com Entrar na lista de espera
    else aprovação ligada
        S-->>V: C04 com Pedir para participar
    else normal
        V->>S: Quero participar
    end
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Link vazou para estranhos | O organizador liga "aprovar cada participante" ou gera um link novo. Com aprovação ligada, o visitante vê C04 "Pede aprovação" e toca "Pedir para participar" → "Pedido enviado ao Carlos"; o organizador vê nome e celular e aprova ou recusa (tela do organizador não desenhada, L-21). Link novo invalida o código antigo (evento `link_regenerado`); quem já reservou não é afetado (**suposição**, L-22). |
| Bolão lotado (40 de 40 reservadas) | C04 "Bolão lotado": botão "Entrar na lista de espera" → "Você é o 3º da fila". Grava `lista_espera` com posição. Quando uma reserva cai, o próximo é avisado (Etapa 3). |
| Bolão em `rascunho`, `fechado` ou `cancelado` | **Suposição:** C02 mostra o estado ("ainda não abriu", "fechado em 30/12 18:00", "cancelado") sem botão de participar (L-23). |
| Código digitado errado em A05 | Mensagem "código não encontrado"; **suposição:** limite de tentativas para evitar varredura de códigos (L-24). |
| Pedido de vitrine pública | Não existe. Bolão só é encontrado por link, código ou QR. A ideia "bolão por indicação" está em avaliação, não neste fluxo. |
| Texto do convite com promessa proibida | O texto padrão não usa logo/nome/cores da Caixa nem "R$ 1 bilhão". **Suposição:** se o texto for editável, o app não edita o que o usuário escreve no WhatsApp (L-25). |

**Etapa concluída quando:** o convite foi compartilhado pelo menos uma vez e o link abre C02 com dados atualizados. (Etapa contínua: segue enquanto o bolão estiver `aberto`.)

---

## Etapa 3 — Participante reserva cotas

Telas: C02 (T12), C03 (T14), A03–A04 (T02–T03), C04, C05 (T17), F02 (T20).

**Objetivo.** O visitante vira participante com uma reserva válida por 48 h, conta criada pelo telefone, 18+ declarado e combinados aceitos.

**Gatilho.** Toque em "Quero participar" (C02) ou chamada da lista de espera.

### Passos

1. **Visitante do link** → toca "Quero participar" → C03 (T14) → escolhe a quantidade (−/+, limitado ao máximo por pessoa e às cotas restantes), vê o total (2 × R$ 25 = R$ 50), informa nome e celular, marca "Tenho 18 anos ou mais" e "Li e aceito os combinados" (link "ler"), opcionalmente "Esta cota é dividida com outra pessoa" → validação local: sem os dois aceites, "Marque os dois aceites para continuar".
2. **Visitante do link** → toca "Reservar e ver o Pix" → C03 → recebe o código por SMS ou WhatsApp → A04 (T03) → backend: Supabase Auth cria a conta pelo telefone sem o visitante perceber (sessão anônima promovida, conforme o técnico); grava `participante` (nome, telefone, 18+ com data/hora, aceite com versão e hash dos combinados).
3. **App/Supabase** → função `reservar_cotas` trava a linha do bolão, confere vagas, máximo por pessoa e limite do plano; cria N registros em `cota` com estado `reservada`, `expira_em = agora + 48 h` (da configuração), número da cota (`07`) e identificador Pix (`FIRMA26C07`); evento `cota_reservada` → o participante vê o bilhete "Cota 07 · reservada — NÃO VÁLIDO ATÉ O PAGAMENTO" (prévia em C03, F02); o organizador vê +2 reservadas no painel (A06) por Realtime; a prévia do link passa a mostrar menos cotas restantes.
4. **App/Supabase** → no modo automático, pede a cobrança ao AbacatePay (Etapa 4) com prazo igual ao da reserva; no simples, monta o QR Pix (padrão do Banco Central) → segue para D01 ou D02.
5. **App/Supabase** (pg_cron) → 6 h antes de vencer → push "Sua reserva vence em 6 h" → participante recebe.
6. **App/Supabase** (pg_cron) → reserva vence sem pagamento → função `vencer_reserva` muda a cota para liberada, devolve a vaga; no automático, a cobrança expira junto; evento `reserva_vencida` → participante recebe aviso; o primeiro da lista de espera recebe "abriu uma vaga".

```mermaid
sequenceDiagram
    actor V as Visitante do link
    participant S as App/Supabase
    participant N as Push
    actor O as Organizador
    V->>S: Quero participar, quantidade, nome, celular, 18+, aceite (C03)
    S-->>V: código por SMS ou WhatsApp (A04)
    V->>S: código
    S->>S: cria conta pelo telefone, grava aceite com hash dos combinados
    S->>S: reservar_cotas trava o bolão e confere vagas e limites
    alt dentro do plano e com vagas
        S->>S: cria cotas reservadas, expira em 48 h, evento cota_reservada
        S-->>V: bilhete reservado e tela do Pix (D01 ou D02)
        S-->>O: painel atualizado em tempo real
    else plano grátis cheio
        S-->>V: limite do plano grátis, avisamos o organizador
        S->>N: oferta do Passe ao organizador (C05)
    else lotado
        S-->>V: lista de espera (C04)
    end
    Note over S: 6 h antes do vencimento
    S->>N: aviso ao participante
    Note over S: vencimento sem pagamento
    S->>S: vencer_reserva libera a vaga
    S->>N: aviso ao primeiro da lista de espera
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Reserva vencida | Cota volta ao bolão; evento `reserva_vencida`; participante avisado; lista de espera chamada. No automático o Pix expira junto e não aceita pagamento atrasado (Etapa 4). |
| Plano grátis cheio (4º participante) | O convidado N+1 vê "esse bolão chegou ao limite do plano grátis, avisamos o Carlos". O organizador recebe C05 (T17) com quem está esperando (Igor G., Juliana T., Marcos V.) e as faixas. Ao pagar o Passe (loja no Android/iOS via RevenueCat; Pix pela conta do app no AbacatePay na Web, liberado pelo webhook), o limite sobe e a fila é chamada. "Agora não" mantém o limite. Evento `passe_comprado`. Preços e modelo (faixa x fixo) não decididos (L-01). |
| Lista de espera | Ordem por chegada. Quando abre vaga, o próximo recebe aviso. **Suposição:** ele tem um prazo curto para reservar antes de passar ao seguinte (L-26). |
| Tentativa acima do máximo por pessoa | O seletor para no máximo ("máx. 4 por pessoa"). A função no banco também recusa (proteção contra corrida). |
| Duas pessoas pegam a última cota ao mesmo tempo | A função trava a linha do bolão; a segunda recebe "acabaram as cotas" e a opção de lista de espera. |
| Mesmo telefone tenta reservar de novo | **Suposição:** soma às cotas existentes até o máximo por pessoa (L-27). |
| Menor de 18 anos | Sem a declaração, não reserva. O app não verifica documento (declaração apenas). |
| Cota dividida com outra pessoa | O nome aparece no bilhete, mas o prêmio vai para o titular. O MVP não fraciona cota. |
| Reserva feita perto do fechamento | **Suposição:** a reserva vence no que ocorrer primeiro: 48 h ou horário de fechamento (L-08). |
| Recuperar a conta (trocou de celular) | Recuperação segura que não passa pelo organizador (debate, proposta 8). Fluxo não desenhado (L-28). |

**Etapa concluída quando:** existe pelo menos uma cota `reservada` do participante, com aceite gravado (versão e hash dos combinados) e prazo de vencimento, e o participante está na tela de pagamento.

---

## Etapa 4 — Pix direto ao organizador (fora do app)

Telas: D01 (T18 simples), D02 (T18 automático), D06 (sem código T), F02 (T20).

**Objetivo.** O participante paga o valor exato, direto ao organizador, conferindo o nome de quem recebe. O app só mostra o QR e, no automático, lê se a cobrança foi paga.

**Gatilho.** Fim da reserva (C03 → D01/D02) ou abertura de uma cota `reservada` pelo bilhete.

### Passos — modo simples (padrão)

1. **App/Supabase** → monta o Pix estático com a chave do organizador, valor total em centavos e identificador `FIRMA26C07` → D01 (T18) mostra "Reserva válida por 47:59", valor, "Para: Carlos A. Silva — confira esse nome no seu banco", QR e copia e cola → nenhum evento.
2. **Participante** → toca "Copiar Pix copia e cola" → paga no app do banco dele (fora do app) → "Pix copiado".
3. **Participante** → toca "Já paguei" → D01 → backend: função `informar_pagamento` muda a cota para `pagamento informado`; evento `pagamento_informado` → participante vê "Você avisou que pagou. O Carlos vai conferir no extrato"; organizador recebe push e vê o item amarelo em D03 ("procure R$ 50,00 com FIRMA26C07 no extrato").

### Passos — modo automático (beta)

1. **App/Supabase** → Edge Function pede ao AbacatePay, com a chave do organizador, uma cobrança Pix com o valor exato, prazo igual ao da reserva e o identificador da cota → grava `pagamento` (id da cobrança, valor, vencimento, estado `aguardando`) → D02 mostra "Cobrança gerada pelo AbacatePay do Carlos", "Este Pix vale por 47:59", "Esperando seu Pix…".
2. **Participante** → copia e paga no banco → fora do app.
3. **AbacatePay** → envia webhook de Pix pago → Edge Function valida o segredo da URL e a assinatura do corpo; grava o aviso bruto (idempotente pelo id da cobrança); coloca o pagamento em "verificando pagamento"; consulta a cobrança no AbacatePay para confirmar; se confere valor e id, função `confirmar_pagamento` muda as cotas para `paga` com selo "Pix recebido na conta do organizador"; evento `pagamento_confirmado_automatico` → a tela do participante muda sozinha por Realtime ("confirmado às 10:07", "Suas 2 cotas estão garantidas. Bilhete atualizado."); o organizador vê em D04; a primeira cota paga trava as regras (evento `regras_travadas`).
4. **App/Supabase** (pg_cron) → se o webhook não chegar, consulta a cobrança de novo periodicamente até o vencimento (plano: "Se o aviso falhar, o app consulta a cobrança de novo") → mesmo efeito do passo 3.

```mermaid
sequenceDiagram
    actor P as Participante
    participant S as App/Supabase
    participant AP as AbacatePay (conta do organizador)
    participant B as Banco do participante
    actor O as Organizador
    alt modo simples
        S-->>P: QR estático com chave do organizador e FIRMA26C07 (D01)
        P->>B: paga o Pix fora do app
        B-->>O: dinheiro na conta do organizador
        P->>S: Já paguei
        S->>S: cota em pagamento informado, evento pagamento_informado
        S-->>O: push, item amarelo em D03
    else modo automático
        S->>AP: cria cobrança com valor e prazo da reserva
        AP-->>S: QR e id da cobrança
        S-->>P: D02 esperando seu Pix
        P->>B: paga o Pix fora do app
        B-->>AP: dinheiro na conta AbacatePay do organizador
        AP->>S: webhook Pix pago
        S->>S: valida segredo e assinatura, estado verificando
        S->>AP: consulta a cobrança
        AP-->>S: paga, valor confere
        S->>S: confirmar_pagamento, cota paga, regras travadas
        S-->>P: tela muda sozinha, bilhete pago
        S-->>O: D04 atualizado
    end
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Pix expirado (automático) | A cobrança vence com a reserva; a cota é liberada ("Pix expirou · cota liberada", vermelho em D04); não aceita pagamento atrasado. Para entrar de novo, o participante faz nova reserva se houver vaga. |
| Pix pago depois de expirar (automático) | **Suposição:** se o AbacatePay ainda aceitar o pagamento ou um webhook chegar tarde, o app registra o pagamento como "pago fora do prazo", não devolve a cota sozinho e avisa o organizador para devolver ou reativar manualmente (L-06). |
| Pagamento atrasado (simples) | O participante paga depois de a reserva cair. O dinheiro está com o organizador e o app não sabe. **Suposição:** o organizador pode reativar a cota se houver vaga ou devolver fora do app (L-06). |
| Pagou a mais ou pagou duas vezes | Simples: o organizador marca `divergente` (D03) e resolve fora do app. Automático: o segundo webhook não confirma de novo (idempotência). Reembolso preparado pelo app exige permissão de reembolso na chave e é "depois do MVP"; no MVP o organizador devolve pelo banco e registra (L-07). |
| Pagou valor menor | Simples: `divergente`. Automático: a cobrança tem valor fixo; **suposição:** o AbacatePay não aceita valor diferente (confirmar, L-07). |
| Webhook duplicado, fora de ordem ou falso | Validação de segredo e assinatura; registro idempotente pelo id da cobrança; consulta de confirmação antes de marcar como paga. Pix nunca se perde nem conta duas vezes (debate, proposta 3). |
| Chave Pix ou conta conectada do organizador mudou | Nova versão da chave; todos os participantes recebem D06 com antes e depois mascarados; bolão pausado por 24 h (pagamentos voltam depois); botões "Confirmar com o Carlos no WhatsApp", "Está tudo certo" e "Algo estranho? Denunciar" (vai à equipe do Cota Certa, com protocolo). Eventos `chave_pix_alterada`, `bolao_pausado`, `denuncia_aberta`. QRs gerados com a chave antiga deixam de ser mostrados. |
| Participante pagou na chave antiga durante a troca | **Suposição:** o organizador confirma manualmente se recebeu (L-29). |
| Participante paga em dinheiro na mão | O organizador marca como pago em D03 ("paga, em dinheiro", caso Dona Cida). Selo "Marcado como pago pelo organizador". |
| Taxa do AbacatePay | Nunca somada à cota. Paga pelo organizador ou descontada do orçamento dos jogos, declarada antes do aceite. |
| Texto proibido | Nunca "compre sua cota", "checkout", "o Cota Certa recebeu". Rodapé fixo: "O pagamento vai direto para o organizador. O Cota Certa não recebe nem guarda dinheiro." |

**Etapa concluída quando:** a cota está `pagamento informado` (simples) ou `paga` (automático), ou foi liberada por vencimento, com o evento correspondente no histórico.

---

## Etapa 5 — Organizador marca quem pagou

Telas: A06, D03 (T23 simples), D04 (T23 automático), D05 (T24–T26, suposição), F02.

**Objetivo.** Toda cota informada vira `paga` ou volta a pendente, e o grupo vê a lista de pagos (nome curto e quantidade).

**Gatilho.** Push "Confirme N pagamentos informados" ou o organizador abre a aba Pessoas.

### Passos

1. **Organizador** → abre A06 → toca "Confirmar 3 pagamentos informados" → D03 (T23) → vê filtros (Todos / Informados / Reservados / Pagos / Divergentes) e, em cada item, valor e identificador para procurar no extrato do banco.
2. **Organizador** → confere o extrato do banco dele (fora do app) → toca "Confirmar" (um a um ou em lote) → backend: função `confirmar_pagamento_manual` muda as cotas para `paga` com selo "Marcado como pago pelo organizador" e data/hora; evento `pagamento_confirmado_manual`; o primeiro pagamento trava as regras (evento `regras_travadas`) → participante recebe push e vê o bilhete `paga` ("marcado como pago por Carlos A. Silva · 03/12 11:30"); a lista de pagos visível ao grupo é atualizada.
3. **Organizador** → toca "Não encontrei" → D03 → backend: cota volta para `reservada` (pendente) mantendo o prazo original da reserva (**suposição**, L-09); evento `pagamento_nao_encontrado` → participante recebe aviso educado.
4. **Organizador** → marca como `divergente` quando o valor não bate → evento `pagamento_divergente` → participante é avisado (**suposição** de texto, L-07).
5. **Organizador** → marca as próprias cotas → aparecem como `autodeclarada`.
6. **Organizador** → toca "Cobrar no grupo" → D05 → backend: monta mensagem editável ("22 de 40 cotas pagas. Faltam 18 cotas… link"); por padrão não cita quem não pagou; opção "Incluir lista de quem já pagou" → evento `cobranca_compartilhada` (suposição) → abre o WhatsApp; o grupo recebe.
7. **Modo automático** → esta etapa some. O organizador só acompanha D04 (pagos, aguardando, expirou, card "Saldo na sua conta AbacatePay R$ 775,00 − taxas") e age em exceções (devolução, pagamento em dinheiro). Botão "Lembrar quem falta" → D05.

```mermaid
sequenceDiagram
    actor P as Participante
    participant S as App/Supabase
    actor O as Organizador
    participant N as Push/WhatsApp
    S->>N: push ao organizador, 3 pagamentos informados
    O->>S: abre Pessoas (D03)
    O->>O: confere extrato do banco, fora do app
    alt encontrou
        O->>S: Confirmar
        S->>S: cota paga, evento pagamento_confirmado_manual, regras travam no 1º
        S->>N: push ao participante
        S-->>P: bilhete pago
    else não encontrou
        O->>S: Não encontrei
        S->>S: cota volta a pendente, evento pagamento_nao_encontrado
        S->>N: aviso educado ao participante
    else valor diferente
        O->>S: marca divergente
        S->>N: aviso ao participante
    end
    O->>S: Cobrar no grupo (D05)
    S-->>O: mensagem pronta sem expor quem não pagou
    O->>N: envia no grupo
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Organizador não confirma ninguém | Cotas ficam em `pagamento informado`. **Suposição:** lembretes ao organizador e, no fechamento, regra para informados não confirmados (L-10). |
| Participante quer ver quem pagou | Vê nome curto e quantidade dos pagos. Nunca comprovante, telefone ou CPF. |
| Nomes de quem não pagou | Não vão para o grupo por padrão (decisão do debate). |
| Desistência antes do fechamento | Devolução até o fechamento. MVP: o organizador devolve pelo banco e marca a cota como reembolsada (tela não desenhada, L-30). Depois do MVP: o app prepara o reembolso pelo AbacatePay. Cota reembolsada não entra no rateio e volta a ficar livre (suposição). |
| Desistência depois do fechamento | Só transferência da cota a outra pessoa. Fluxo não definido (L-30). |
| Organizador confirma por engano | **Suposição:** "desfazer confirmação" só antes do fechamento e com evento visível (L-31). |
| Mudar combinados depois do 1º pagamento | Exige novo aceite de todos. Fluxo de reaceite não desenhado (L-32). |

**Etapa concluída quando:** no horário do fechamento, toda cota está em `paga`, `reembolsada` ou liberada, e não restam `pagamento informado` nem `divergente` sem decisão (ou a regra de L-10 foi aplicada).

---

## Etapa 6 — Números: sugestões ou surpresinha

Telas: E01 (T27), E02 (T30), E03 (T31, suposição), F05 (T22, suposição).

**Objetivo.** Definir de onde vêm as dezenas: ranking das sugestões do grupo, surpresinha auditável ou escolha do organizador.

**Gatilho.** Cota `paga` no modo "Sugestões do grupo" libera E01. Nos outros modos, nada é pedido ao participante.

### Passos

1. **Participante pago** → abre E01 (T27) → escolhe até 6 dezenas na grade 01–60 → "Salvar minhas dezenas" → backend: grava `sugestao` (participante, dezenas) com RLS que impede qualquer outro usuário, inclusive o organizador, de ler antes do fechamento (**suposição** quanto ao organizador, L-33); evento `sugestao_salva` (sem as dezenas no evento público) → participante vê "Dezenas salvas. Dá para trocar até 30/12 às 18:00"; o card mostra só o agregado ("18 pessoas já sugeriram · 108 dezenas").
2. **Participante pago** → "Deixar no surpresinha" → grava a escolha → nenhum aviso.
3. **App/Supabase** (fechamento) → quem não sugeriu até o prazo entra no surpresinha; o ranking fecha sozinho (MVP).
4. **App/Supabase** (fechamento, antes de montar) → gera a semente secreta e publica o **hash da semente**; evento `semente_comprometida` → visível na Transparência.
5. **App/Supabase** (depois de montar) → revela a semente; evento `semente_revelada` → qualquer participante pode refazer o sorteio em F05 ("Igual ao jogo 03 da lista selada").
6. **Modo "Eu escolho"** → o organizador informa os jogos na montagem (Etapa 7, "manual").

```mermaid
sequenceDiagram
    actor P as Participante pago
    participant S as App/Supabase
    actor O as Organizador
    P->>S: até 6 dezenas (E01)
    S->>S: grava sugestão, oculta de todos até o fechamento
    S-->>P: salvas, troca até 30/12 18:00
    S-->>O: só o agregado, N pessoas e N dezenas
    Note over S: fechamento
    S->>S: ranking fecha, quem não sugeriu vai ao surpresinha
    S->>S: publica hash da semente secreta
    S->>S: monta jogos (Etapa 7)
    S->>S: revela a semente
    P->>S: refaz o sorteio na verificação (F05)
    S-->>P: mesmos jogos da lista selada
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Mais de 6 dezenas | E01 bloqueia: "Já tem 6…". |
| Participante não pago tenta sugerir | Bloqueado: só participante pago sugere. **Suposição:** quem pagar depois ainda pode sugerir até o fechamento. |
| Cota reembolsada depois de sugerir | **Suposição:** a sugestão sai do ranking (L-34). |
| Ninguém sugeriu | Tudo vira surpresinha auditável. |
| Empate no ranking | Critério de desempate não definido (L-35). |
| Verificação não bate | F05 mostra a divergência; botão "Algo não bate? Avisar" abre denúncia à equipe do Cota Certa. |

**Etapa concluída quando:** no fechamento, as sugestões estão congeladas, o hash da semente está publicado e, após a montagem, a semente está revelada.

---

## Etapa 7 — Fechamento: o app monta e sela os jogos

Telas: A06, E02 (T30), E03 (T31, suposição), F04 (T38), C05 (T17).

**Objetivo.** Transformar o dinheiro efetivamente pago em jogos, sem repetição, e selar a lista com código público antes do registro.

**Gatilho.** Horário de fechamento (pg_cron) ou "Fechar e montar jogos" em A06 (liberado a partir do horário marcado).

### Passos

1. **App/Supabase** (pg_cron no horário) → função `fechar_bolao` trava a linha, muda `aberto` → `fechado`; reservas pendentes caem; congela sugestões; soma só cotas `paga` (e autodeclaradas, ver L-36); evento `bolao_fechado` com total pago (36 cotas, 90000 centavos) → participantes recebem push; convite passa a mostrar "fechado".
2. **App/Supabase** → calcula os formatos com o dinheiro pago: "Só de 6", "Equilibrado" (alguns de 7 ou 8 e o resto de 6), "Concentrado" (poucos jogos grandes) ou manual. Preço de um jogo de n dezenas = C(n,6) × R$ 6,00. A sobra vira jogos de 6 até não caber; o resto fica no caixa e aparece no rateio. Regra: dois jogos nunca têm 6 ou mais dezenas em comum. Dezenas do ranking entram primeiro; o resto vem do surpresinha com a semente comprometida.
3. **Organizador** → recebe "seus jogos estão prontos" → E02 (T30) → vê "Pago 36 cotas · R$ 900,00", abas de formato, "150 jogos de 6 dezenas · sobra R$ 0,00 · 42 dezenas sugeridas usadas" e os primeiros jogos. O plano diz que no automático a montagem usa o formato escolhido na criação; E02 permite trocar o formato antes de selar (conflito, L-11).
4. **Organizador** → toca "Selar lista e avisar o grupo" → E02 → backend: confere se o Passe exigido está pago (cobrança "no mais tardar antes de selar", L-01); função `selar_lista` grava `jogo` (número, dezenas, volante), calcula o hash da lista e gera o código público (`A3F9-77C2`), data e hora; muda `fechado` → `montado`; revela a semente; evento `lista_selada` com o hash; o ponto final do histórico recebe carimbo de tempo externo → E03 mostra código, "Ninguém, nem o organizador, troca um jogo sem que todos vejam"; push a todos; mensagem pronta para o grupo com o código.
5. **Organizador** → toca "Avisar o grupo no WhatsApp" → E03 → grupo recebe o código.
6. **Participante** → abre F04 (T38) ou F05 → vê "Jogos selados · A3F9-77C2" e pode verificar.

```mermaid
sequenceDiagram
    participant S as App/Supabase
    actor O as Organizador
    actor P as Participante
    participant N as Push/WhatsApp
    participant TS as Carimbo de tempo externo
    Note over S: 30/12 18:00 pg_cron
    S->>S: fechar_bolao, aberto para fechado, soma só cotas pagas
    S->>N: push a todos, bolão fechado
    S->>S: publica hash da semente, calcula formatos
    S->>N: push ao organizador, jogos prontos
    O->>S: revisa formato (E02)
    alt Passe necessário e não pago
        S-->>O: pede o Passe antes de selar (C05)
    end
    O->>S: Selar lista e avisar o grupo
    S->>S: selar_lista grava jogos, hash, código A3F9-77C2, fechado para montado
    S->>S: revela semente, evento lista_selada
    S->>TS: carimbo do ponto final do histórico
    S->>N: push a todos com o código
    O->>N: envia código no grupo
    P->>S: abre Transparência e verificação (F04, F05)
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Nem todas as cotas foram pagas | Bolão elástico: o número de jogos é refeito com o dinheiro pago e mostrado a todos. Cota não vendida não vira prejuízo do organizador. |
| Cotas em `pagamento informado` no fechamento (simples) | Não definido (L-10). Recomendação: bloquear o selo até o organizador decidir cada uma, com prazo curto. |
| Pagamentos em "verificando" no fechamento (automático) | **Suposição:** aguardar a consulta terminar antes de somar (L-10). |
| Dinheiro pago não compra nem um jogo | Não definido (L-12). Recomendação: oferecer cancelamento com devolução fora do app. |
| Organizador não fecha nem sela | **Suposição:** o fechamento é automático; o selo depende de toque do organizador (E02). Lembretes e, depois, aviso ao co-organizador (L-11). |
| Taxa do AbacatePay descontada do orçamento | O valor disponível para jogos é o pago menos as taxas declaradas (L-05). |
| Formato com jogos de 7+ | Texto obrigatório: a chance de sena por real é a mesma em qualquer formato; nunca "aumenta a chance". |
| Alteração depois de selada | Qualquer mudança gera evento visível a todos ("corrigido"). Não há edição silenciosa. |
| Bolão CAIXA | Limite de até 10 jogos com a mesma quantidade de dezenas e cotas conforme a lotérica. Como o bolão elástico se encaixa nisso não está definido (L-03). |

**Etapa concluída quando:** o bolão está em `montado`, a lista tem hash e código público, a semente foi revelada, o carimbo de tempo foi obtido e todos foram avisados.

---

## Etapa 8 — Registrar na lotérica (fora do app)

Telas: E03, E04 (T32), E05 (T33), E06 (T34), A05 (dica de prazo).

**Objetivo.** O organizador transcreve todos os jogos selados sem erro no canal oficial e confere o valor pago com o valor esperado.

**Gatilho.** "Ir para a folha da lotérica" em E03, ou o QR do PDF.

### Passos

1. **Organizador** → escolhe onde vai registrar → E04/E05/E06 → backend: divide os jogos pelos limites de cada canal (volantes) a partir da configuração → mostra a folha certa.
2. **Organizador** → aba **Volante** (E04/T32) → copia o desenho de cada jogo na grade 01–60 → toca "Marquei no volante" → backend: grava `jogo.registrado_em`; evento `jogo_marcado` → progresso "Registrados x de 150".
3. **Organizador** → aba **Digitação** (E05/T33) → um jogo por tela, números grandes, "Ler em voz alta" (TTS) para ditar ao atendente ou "Copiar" para o app Loterias CAIXA; tela sempre acesa → "Registrei este jogo" (com "Desfazer") → mesmo registro do passo 2.
4. **Organizador** → aba **PDF** (E06/T34) → baixa a folha A4 com todos os jogos, volante, caixa "registrado", coluna "Nº no bilhete", total esperado (150 × R$ 6,00 = R$ 900,00) e QR do checklist → leva impresso à lotérica.
5. **Lotérica/Caixa** → registra as apostas e cobra → fora do app.
6. **Organizador** → digita o valor que pagou na lotérica → **suposição de tela** (não desenhada, L-37) → backend: compara com o esperado; se diferente, lista os jogos não marcados; quando tudo bate, função `concluir_registro` muda `montado` → `registrado`; evento `registro_concluido` (valor pago, valor esperado) → participantes recebem push e veem na Transparência "150 de 150 jogos registrados"; bilhetes passam a `registrada`.
7. **Modo Bolão CAIXA** → a lotérica emite um recibo por cota → o organizador associa cada recibo a um participante (tela não desenhada, L-03) → bilhete do participante mostra o número do recibo.

```mermaid
sequenceDiagram
    actor O as Organizador
    participant S as App/Supabase
    participant L as Lotérica/Caixa
    actor P as Participante
    O->>S: abre a folha (E04, E05 ou E06)
    S-->>O: jogos divididos por volante, PDF com total esperado
    O->>L: entrega volantes, dita ou digita no app oficial
    L-->>O: bilhetes e valor cobrado
    loop cada jogo
        O->>S: Marquei ou Registrei este jogo
        S->>S: grava registro do jogo, evento jogo_marcado
    end
    O->>S: valor pago na lotérica
    alt valor igual ao esperado
        S->>S: concluir_registro, montado para registrado
        S-->>P: push, 150 de 150 registrados
    else valor diferente
        S-->>O: lista dos jogos não marcados
    end
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Jogo registrado errado | O organizador informa os números que saíram no bilhete. O jogo real passa a valer, marcado "corrigido"; evento `jogo_corrigido`; todos são avisados. A conferência (Etapa 10) usa o bilhete real. |
| Não conseguiu registrar tudo até 31/12 22:00 | Os jogos de fora geram devolução proporcional calculada pelo app; o organizador devolve fora do app. Na conferência aparecem como "teria acertado, mas não foi registrado". Transição de estado nesse caso não definida (L-14). |
| Valor cobrado diferente do esperado | O app mostra quais jogos não foram marcados. |
| Registro pelo app Loterias CAIXA | "Copiar números" em E05. Prêmios até R$ 2.428,80 de apostas digitais podem chegar por Pix (segundo a imprensa). |
| Prazo | A partir de 28/12, dica "registre até 30/12". **Suposição:** lembretes extras em 31/12 (L-38). |
| Robô para registrar | Não existe e não será feito (sem API pública; caso "Unindo Sonhos"). |

**Etapa concluída quando:** todos os jogos selados estão marcados como registrados (ou corrigidos, ou declarados não registrados com devolução calculada), o valor pago foi conferido e o bolão está em `registrado`.

---

## Etapa 9 — Fotos dos bilhetes: a prova

Telas: F03 (T36–T37, suposição), F04 (T38), F05, G01.

**Objetivo.** Ter fotos de todos os bilhetes, com hash e horário do servidor, antes das 22:00 de 31/12.

**Gatilho.** Registro concluído (ou em andamento); o organizador toca a câmera em F04/E03.

### Passos

1. **Organizador** (ou co-organizador) → abre F03 → câmera do app com moldura ("Foto 7 de 30", "faltam 12h18") → dispara → app calcula o SHA-256 da imagem no aparelho e envia ao Storage.
2. **App/Supabase** → Edge Function recalcula o hash do arquivo recebido, grava `bilhete` (foto, hash, horário do servidor, jogos cobertos, autor); evento `foto_publicada` no histórico encadeado; o ponto final do histórico recebe carimbo de tempo externo → participantes veem na Transparência (F04/T38) "30 fotos publicadas, antes do encerramento", com o código de controle do bilhete **borrado** para participantes.
3. **App/Supabase** (pg_cron, 31/12 12:00) → sem fotos → participantes ganham o botão "Cobrar o organizador"; aviso ao organizador e depois ao co-organizador.
4. **Participante** → vê fotos e linha do tempo em F04 → "Ver histórico completo" ou "Algo não bate? Avisar" → denúncia à equipe do Cota Certa, com protocolo, sem passar pelo organizador (debate, proposta 7); evento `denuncia_aberta`.
5. **Leitura automática** (depois do MVP) → ML Kit lê os números da foto e compara com os jogos selados; só divergências vão ao organizador.

```mermaid
sequenceDiagram
    actor O as Organizador ou co-organizador
    participant S as App/Supabase
    participant TS as Carimbo de tempo externo
    actor P as Participante
    participant N as Push
    O->>S: foto pela câmera do app com hash local (F03)
    S->>S: recalcula hash, grava bilhete com horário do servidor
    S->>S: evento foto_publicada no histórico encadeado
    S->>TS: carimbo do ponto final do histórico
    S-->>P: Transparência com foto e código borrado (F04)
    Note over S: 31/12 12:00 sem fotos
    S->>N: Cobrar o organizador liberado aos participantes
    S->>N: aviso ao co-organizador
    alt foto depois do sorteio
        S->>S: aceita com selo vermelho permanente
    end
    P->>S: Algo não bate? Avisar
    S->>S: denúncia com protocolo para a equipe
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Foto atrasada (depois das 22:00 de 31/12, antes do sorteio) | **Suposição:** aceita com selo de atraso; o plano só define selo vermelho para foto depois do sorteio (L-39). |
| Foto depois do sorteio | Aceita, com selo vermelho permanente. |
| Organizador sem fotos às 12:00 de 31/12 | Botão "Cobrar o organizador"; co-organizador pode enviar. |
| Foto de galeria em vez de câmera | Plano diz "foto tirada pela câmera do app". **Suposição:** galeria/print só para o print do app oficial, com marca de origem (L-40). |
| Upload falha (sem internet na lotérica) | **Suposição:** o app guarda a foto e o hash local com horário do aparelho e envia depois; vale o horário do servidor (L-41). |
| Foto ilegível ou errada | **Suposição:** o organizador publica outra; a antiga fica no histórico marcada como substituída, nunca apagada. |
| Participante pede a foto sem borrão | Não: bilhete de loteria vale para quem o tem em mãos. |

**Etapa concluída quando:** cada jogo registrado está coberto por pelo menos uma foto com hash e horário do servidor, e o histórico tem carimbo de tempo externo posterior às fotos.

---

## Bilhete digital do participante

Telas: F01, F02 (T20), F05 (T22, suposição), C03 (prévia), G02, G05.

**Objetivo.** Dar a cada participante um comprovante de cota que mostra em um olhar onde ele está, da reserva ao prêmio recebido.

**Gatilho.** Criado na reserva (Etapa 3) e atualizado a cada mudança de estado da cota, até a Etapa 12.

### Passos

1. **App/Supabase** → cria o bilhete na reserva, com código de verificação (`CC-FIRMA26-07-K7Q2`, `cotacerta.app/v/K7Q2`) → participante vê F02 cinza com faixa vermelha "NÃO VÁLIDO ATÉ O PAGAMENTO".
2. **App/Supabase** → a cada evento da cota, atualiza a aparência: `reservada` → `pagamento informado` → `paga` (selo conforme o modo) → `registrada` → `premiada` (borda dourada, "sua parte: R$ —" até o oficial) → `prêmio enviado` → `recebido`.
3. **Participante** → abre F01 (carteira) → F02 → vê cota, titular, valor, participação (1/36 = 2,78%), jogos do bolão (todos), código da lista selada, fotos, resultado; no Bolão CAIXA, o número do recibo oficial.
4. **Participante** → "Compartilhar" → backend gera imagem para o status do WhatsApp **sem** as fotos dos bilhetes oficiais → share.
5. **Qualquer pessoa** → abre `/v/K7Q2` (F05) → página pública: "Esta cota é verdadeira", paga e incluída nos jogos, lista selada, número de fotos antes das 22h; sem telefone, valores nem fotos; "Refaça o sorteio você mesmo" com a semente revelada.

```mermaid
sequenceDiagram
    actor P as Participante
    participant S as App/Supabase
    actor X as Qualquer pessoa com o código
    S->>S: cria bilhete na reserva com código de verificação
    S-->>P: F02 reservada, não válido até o pagamento
    loop cada mudança de estado da cota
        S-->>P: bilhete atualizado em tempo real
    end
    P->>S: Compartilhar
    S-->>P: imagem sem fotos dos bilhetes oficiais
    X->>S: abre /v/K7Q2 (F05)
    S-->>X: cota existe e está paga, sem telefone, valores nem fotos
    X->>S: refaz o sorteio com a semente revelada
    S-->>X: igual ao jogo da lista selada
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Verificação de cota não paga | **Suposição:** F05 mostra "reservada, não válida até o pagamento" (L-42). |
| Verificação de cota liberada ou reembolsada | **Suposição:** "esta cota não está ativa" (L-42). |
| Código de verificação adivinhado | **Suposição:** código com entropia suficiente e limite de consultas (L-24). |
| Cota dividida | Nome da outra pessoa aparece; prêmio vai para o titular. |
| Participante só na Web | Bilhete acessível pelo link do bolão após login por telefone. |

**Concluído quando:** o bilhete termina em `recebido` (ou o bolão é encerrado sem prêmio, L-15).

---

## Etapa 10 — Resultado: o app confere sozinho

Telas: G01 (T40), G02 (T41), F04, F02.

**Objetivo.** Conferir todos os jogos de todos os bolões assim que o resultado sair, marcar provisório até a confirmação e avisar todos.

**Gatilho.** pg_cron no horário do sorteio (01/01 11:00) em diante; ou entrada manual da equipe.

### Passos

1. **App/Supabase** → na manhã do sorteio, G01: contagem regressiva e checklist (150 jogos registrados, lista selada, 30 fotos com hash, 36 cotas pagas) → push "Hoje é o dia".
2. **App/Supabase** (pg_cron) → consulta a API de resultados (Caixa; API comunitária como segunda fonte) → grava `resultado` com dezenas e valores por faixa, estado "provisório"; evento `resultado_provisorio`.
3. **App/Supabase** → confere todos os jogos de todos os bolões: para um jogo de n dezenas com k acertos, gera C(k,j)·C(n−k,6−j) prêmios de j acertos (jogo de 8 com 5 acertos = 3 quinas e 15 quadras); jogo corrigido usa o bilhete real; jogo não registrado aparece como "teria acertado, mas não foi registrado" → G02 com "Provisório · aguardando confirmação".
4. **Equipe do Cota Certa** → entrada manual com dupla confirmação (duas pessoas), uma vez para todos os bolões → backend: se bate com a API, resultado vira "oficial"; função `marcar_sorteado` muda `registrado` → `sorteado` em cada bolão; evento `resultado_oficial` → G02 "Resultado oficial · conferido às 11:17".
5. **App/Supabase** → push a todos ("O bolão foi premiado! 1 quina · 3 quadras" ou resultado sem prêmio) e mensagem pronta para o grupo → bilhetes premiados passam a `premiada`.
6. **Organizador** → "Avisar o grupo" → WhatsApp → grupo recebe.

```mermaid
sequenceDiagram
    participant S as App/Supabase
    participant R as API de resultados
    actor E as Equipe do Cota Certa
    actor P as Participante
    actor O as Organizador
    participant N as Push/WhatsApp
    Note over S: 01/01 manhã, contagem (G01)
    S->>R: consulta resultado
    R-->>S: dezenas e faixas
    S->>S: grava provisório, confere todos os jogos
    S-->>P: G02 provisório
    E->>S: entrada manual, 1ª confirmação
    E->>S: entrada manual, 2ª confirmação
    alt API e manual iguais
        S->>S: resultado oficial, registrado para sorteado
        S->>N: push a todos, premiado ou não
        S-->>O: mensagem pronta para o grupo
        O->>N: Avisar o grupo
    else divergência
        S->>S: mantém provisório e alerta a equipe
    end
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| API fora do ar ou formato mudou | Resultado só pela entrada manual com dupla confirmação. |
| Resultado provisório diferente do oficial | Conferência refeita com o oficial; evento `resultado_corrigido`; avisos de correção. **Suposição:** push de prêmio só depois do oficial (L-43). |
| API e manual divergem | Não definido (L-43). Recomendação: manter provisório e escalar para a equipe. |
| Bolão que não chegou a `registrado` | Não definido (L-14). |
| Bolão sem prêmio | **Suposição:** G02 sem destaque dourado e caminho direto para encerrado (L-15). |
| Valores por faixa ainda não publicados | Rateio fica "Estimado" com `R$ [oficial]` até a Caixa divulgar. |

**Etapa concluída quando:** o resultado está "oficial", todos os jogos foram conferidos, o bolão está em `sorteado` e todos foram avisados.

---

## Etapa 11 — Rateio: de onde vem cada centavo

Telas: G03 (T43), G02, T47 (sem correspondência no canvas; L-44).

**Objetivo.** Mostrar a conta completa (bruto por faixa, IR, líquido, valor por cota, sobra) e fechar ao centavo com o valor realmente recebido.

**Gatilho.** Bolão `sorteado` e premiado.

### Passos

1. **App/Supabase** → com os valores oficiais por faixa, calcula o rateio **estimado**: bruto, IR de 30% (configuração), líquido, valor por cota pelo método do maior resto (soma fecha com o líquido) → G03 chip "Estimado"/"Oficial" → todos veem.
2. **Organizador** → resgata o prêmio na Caixa (fora do app) → informa em G03 "Valor recebido da Caixa" e anexa o comprovante → backend: grava `rateio` com valor recebido e comprovante (comprovante visível só ao organizador e ao suporte; **suposição**, L-45); se diferente do calculado, exige explicação textual, visível a todos.
3. **Organizador** → toca "Confirmar rateio" → função `confirmar_rateio` muda `sorteado` → `rateado`; grava a parte de cada cota (só cotas pagas e não reembolsadas no fechamento); sobra de arredondamento vai ao caixa do bolão; evento `rateio_confirmado` → chip "Recebido"; participantes recebem push com a própria parte (G05).
4. **App/Supabase** → prêmio acima do limite de resgate em lotérica → abre o guia: guardar o bilhete original, resgate em agência, prazo de 90 dias, consultar contador sobre o repasse.
5. **Bolão CAIXA** → etapas 11 e 12 somem para o organizador: cada um resgata o próprio recibo com IR retido.

```mermaid
sequenceDiagram
    participant S as App/Supabase
    actor O as Organizador
    participant L as Caixa
    actor P as Participante
    participant N as Push
    S->>S: rateio estimado com faixas oficiais, IR 30 por cento, maior resto
    S-->>P: G03 estimado
    O->>L: resgata o prêmio, fora do app
    L-->>O: valor líquido
    O->>S: valor recebido e comprovante (G03)
    alt diferente do calculado
        S-->>O: pede explicação visível a todos
    end
    O->>S: Confirmar rateio
    S->>S: confirmar_rateio, sorteado para rateado, sobra no caixa
    S->>N: push com a parte de cada um
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Valor recebido diferente do calculado | O organizador explica e todos veem. |
| Método de arredondamento | Plano usa maior resto; o documento jurídico usa truncamento. Escolher e escrever no Termo de Rateio (L-46). |
| Prêmio pequeno | Divide sempre; votação opcional (como funciona a votação: L-47). |
| Termo de Rateio | Aceito por todos antes do sorteio. Em que momento e tela: L-48. |
| Organizador não informa o valor | Entra na regra de "organizador some" (Etapa 12). |
| Repasse alto e CPF | CPF nunca na reserva; opcional no Termo e exigido só para repasse alto. |

**Etapa concluída quando:** o bolão está em `rateado`, com valor recebido, comprovante, parte de cada cota e sobra gravados, e todos avisados.

---

## Etapa 12 — Organizador paga os prêmios (fora do app)

Telas: G04 (T45), G05 (T44), G06 (T46, suposição), D05.

**Objetivo.** Cada cota premiada termina em "prêmio recebido", confirmado pelo próprio dono.

**Gatilho.** Bolão `rateado`.

### Passos

1. **Organizador** → G04 (T45) → abas A pagar / Enviados / Confirmados → em cada item, chave Pix do participante e valor → "Copiar chave" e "Copiar valor" → paga pelo banco dele (fora do app).
2. **Organizador** → "Marcar como pago · anexar comprovante" → backend: cota passa a `prêmio enviado`; evento `premio_enviado` → participante recebe push; G05 mostra "Carlos enviou sua parte · comprovante" e "Confirme que recebeu"; G04 mostra "Aguardando Bruno tocar em Recebi".
3. **Participante** sem chave Pix → organizador toca "Pedir chave no WhatsApp" → mensagem pronta → participante informa a chave (onde: L-49).
4. **Participante** → toca "Recebi" em G05 → cota `recebido`; evento `premio_recebido` → organizador vê em "Confirmados"; "Ciclo encerrado. Obrigado por confiar!".
5. **App/Supabase** → quando todas as cotas premiadas estão `recebido`, função `encerrar_bolao` muda `rateado` → `encerrado` (**suposição**, L-17); evento `bolao_encerrado` → G06: resumo, dossiê em PDF, "Repetir este bolão".
6. **App/Supabase** (pg_cron) → 5 dias sem envio → participantes veem "prêmio pendente", botão de cobrar, contato do co-organizador e o dossiê em PDF (combinados, pagos, jogos selados, fotos com horário, rateio, histórico). O app diz claramente que não obriga ninguém a pagar.

```mermaid
sequenceDiagram
    actor O as Organizador
    participant S as App/Supabase
    participant B as Banco do organizador
    actor P as Participante
    participant N as Push/WhatsApp
    O->>S: abre Pagar os prêmios (G04)
    alt participante sem chave
        O->>N: Pedir chave no WhatsApp
        P->>S: informa a chave Pix
    end
    O->>B: Pix da parte do participante, fora do app
    O->>S: Marcar como pago e anexar comprovante
    S->>S: cota em prêmio enviado
    S->>N: push ao participante
    alt recebeu
        P->>S: Recebi (G05)
        S->>S: cota recebido
    else não recebeu
        P->>S: Não recebi
        S-->>O: aviso de contestação
    end
    Note over S: todas recebidas
    S->>S: encerrar_bolao, rateado para encerrado
    Note over S: 5 dias sem envio
    S-->>P: prêmio pendente, cobrar, co-organizador, dossiê PDF
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Organizador some | Depois de 5 dias: "prêmio pendente", cobrar, contato do co-organizador, dossiê em PDF. O app não obriga ninguém a pagar e diz isso. Bloqueio do organizador só depois de triagem humana. |
| "Não recebi" | Rodapé: "O Cota Certa registra tudo, mas não decide disputas entre participantes." O que acontece depois não está definido (L-50). |
| Participante nunca toca "Recebi" | Não definido (L-17). Recomendação: encerrar automaticamente após N dias com o comprovante anexado. |
| Prêmio ainda não resgatado em 90 dias | Guia de prazo na Etapa 11. **Suposição:** lembretes antes do prazo (L-38). |
| Pagamento automático dos prêmios | Não existe: exigiria permissão de saque na chave do organizador. |
| Reputação no convite | T12 mostra "organizou 3 bolões, prêmios pagos", mas o debate decidiu só gravar eventos em 2026, sem selo (L-51). |
| Repetir este bolão | Depois do MVP. Abre B01 com dados copiados. |

**Etapa concluída quando:** todas as cotas premiadas estão `recebido` (ou a regra de L-17 se aplicou) e o bolão está em `encerrado` com o dossiê disponível.

---

## Jornadas

### Jornada 1 — Carlos, o organizador, do começo ao fim

Em 26/12 Carlos entra com o celular (A03–A04) e cria o Bolão da Firma 2026 (B01). Escolhe cota de R$ 25, 40 cotas, até 4 por pessoa (B02). Fica no modo simples, informa a chave Pix e vê "recebe Carlos A. Silva"; fechamento 30/12 18:00 (B03). Aceita os combinados, deixa "Sugestões do grupo" e "Bolão entre amigos" (B05) e publica (B06). Toca "Enviar no WhatsApp" e posta no grupo do RH (C01). No 4º participante o app avisa que o plano grátis encheu (C05); ele paga o Passe por Pix na Web e a fila entra. Durante os dias seguintes recebe avisos de "pagamento informado", abre o extrato e confirma em lote (D03); para quem não achou, toca "Não encontrei". Usa "Cobrar no grupo" (D05) sem expor ninguém. Às 18:00 de 30/12 o bolão fecha: 36 cotas pagas, R$ 900,00. Ele revisa "Só de 6" (E02), sela a lista `A3F9-77C2` e avisa o grupo (E03). Em 31/12 de manhã vai à lotérica com o PDF (E06), dita os jogos com a tela acesa (E05), informa R$ 900,00 pagos e o bolão vira `registrado`. Fotografa 30 bilhetes antes das 10h (F03). Em 01/01 o app confere: 1 quina e 3 quadras (G02). Ele resgata, informa o valor líquido com comprovante e confirma o rateio (G03). Paga cada um pelo banco, anexa comprovantes (G04). Quando todos tocam "Recebi", o bolão encerra e ele baixa o dossiê (G06).

### Jornada 2 — Bruno, que entra pelo WhatsApp sem instalar

Bruno vê a mensagem do Carlos no grupo, com a capa "28 de 40 cotas reservadas" (C01). Toca o link; abre no navegador do WhatsApp a página do convite (C02): quem organiza, R$ 25, 12 restantes, 4 dias. Toca "Quero participar", escolhe 2 cotas, informa nome e celular, marca 18+ e os combinados (C03), recebe o código por WhatsApp (A04). Vê "Cota 07 · reservada — NÃO VÁLIDO ATÉ O PAGAMENTO" e a tela do Pix com "Para: Carlos A. Silva" (D01). Confere o nome no banco, paga R$ 50,00 e toca "Já paguei". No dia seguinte o bilhete fica verde: "marcado como pago por Carlos A. Silva". Sugere 6 dezenas (E01). Em 30/12 recebe o código da lista selada e, por curiosidade, refaz o sorteio na página de verificação (F05). Em 31/12 vê as fotos com o código borrado (F04). Em 01/01 vê que o bolão foi premiado (G02), acompanha a divisão (G03) e, quando chega o Pix, toca "Recebi" (G05). Tudo sem instalar. Ponto em aberto: como Bruno recebe avisos se não tem o app instalado (L-20).

### Jornada 3 — Gustavo, que paga errado e Igor, que paga atrasado

Gustavo reserva 2 cotas (R$ 50) mas paga R$ 25 e toca "Já paguei". Carlos não encontra R$ 50 no extrato e marca `divergente` (D03). Gustavo recebe aviso, paga a diferença por Pix e avisa no grupo; Carlos confirma e a cota fica `paga`. (Como registrar dois Pix para a mesma reserva não está definido: L-07.)

Igor reserva 1 cota num bolão no modo automático (D02). Não paga em 48 h: recebe aviso 6 h antes; o Pix expira junto com a reserva, a cota é liberada ("Pix expirou · cota liberada", D04) e a primeira pessoa da lista de espera é chamada. Se Igor tentar pagar o QR antigo, o Pix não é aceito. Para voltar, ele faz nova reserva se houver vaga. Se o bolão já tiver fechado, fica de fora. No modo simples, se Igor pagasse depois de a reserva cair, o dinheiro chegaria ao Carlos sem cota no app; o organizador teria que reativar a cota ou devolver fora do app (L-06).

---

## L — Lacunas e decisões em aberto

Cada item: pergunta e recomendação. Itens já listados no plano em "O que falta você decidir" estão marcados com (plano).

| Nº | Pergunta | Recomendação |
|---|---|---|
| L-01 | (plano) Passe por faixa de participantes ou preço fixo? Plano grátis até 3? Quando a cobrança bloqueia: ao passar do limite, ao selar, ou ambos? | Decidir antes de codar C05. Implementar limite e cobrança como configuração, com o bloqueio "no mais tardar antes de selar". **Decidido em 2026-12-02: ver DECISOES.md (D-06).** |
| L-02 | (plano) Qual o modo padrão: Bolão CAIXA oficial ou entre amigos? Limites oficiais do Bolão CAIXA divergem nas fontes. | Entre amigos como padrão técnico; Bolão CAIXA pré-selecionado em grupos presenciais (roadmap). Confirmar limites na Caixa. **Decidido em 2026-12-02: ver DECISOES.md (D-03).** |
| L-03 | Como o bolão elástico funciona no Bolão CAIXA (cotas e jogos definidos pela lotérica)? Onde o organizador associa cada recibo a cada participante? | Tratar Bolão CAIXA como fluxo próprio: número de cotas fixo, sem montagem elástica; desenhar tela de associação de recibos. **Decidido em 2026-12-02: ver DECISOES.md (D-03).** |
| L-04 | É possível verificar pela API do AbacatePay que a chave não tem permissão de saque? | Verificar na documentação; se não for possível, exigir declaração do organizador e testar uma operação de saque esperando recusa somente se for seguro. |
| L-05 | Taxa do AbacatePay: quem escolhe entre pagar ou descontar do orçamento, e em que tela? | Campo em B03 com texto no convite e nos combinados. |
| L-06 | Pagamento após reserva vencida (simples) ou Pix pago fora do prazo (automático): o que o app faz? | Estado "pago fora do prazo", aviso ao organizador, ações "reativar cota" (se houver vaga) ou "devolvi fora do app". |
| L-07 | Pagou a mais, a menos ou duas vezes no MVP: como registrar complemento e devolução? | Permitir vários pagamentos por reserva com soma; status `divergente` até fechar o valor; botão "devolvi" com comprovante. |
| L-08 | Reserva de 48 h que ultrapassa o fechamento: vence antes? | Vence no que vier primeiro. |
| L-09 | "Não encontrei" reinicia o prazo de 48 h? | Não reinicia; mantém o prazo original. |
| L-10 | No fechamento, o que acontece com cotas `pagamento informado`, `divergente` ou "verificando"? | Bloquear o selo até decisão do organizador, com prazo curto e aviso ao co-organizador. **Decidido em 2026-12-02: ver DECISOES.md (D-01).** |
| L-11 | Montagem e selo: automáticos no horário (tabela "O que é automático") ou com revisão do organizador (E02)? `montado` é antes ou depois do selo? | Montagem automática com o formato da criação; organizador pode trocar e precisa tocar "Selar"; `montado` = selado. **Decidido em 2026-12-02: ver DECISOES.md (D-02).** |
| L-12 | Valor mínimo: e se o pago não compra nenhum jogo, ou a calculadora indica menos de 1 jogo? | Bloquear na criação; no fechamento, oferecer cancelamento com devolução fora do app. |
| L-13 | Limite máximo para a data de fechamento? | Configuração com teto (sugestão 31/12 12:00) e alerta forte após 30/12 18:00. |
| L-14 | Bolão que não completou o registro até 31/12 22:00: vai para `registrado` parcial? Como fica a devolução proporcional? | Permitir concluir o registro com "jogos não registrados" declarados; devolução proporcional calculada e registrada antes do sorteio. **Decidido em 2026-12-02: ver DECISOES.md (D-05).** |
| L-15 | Bolão sem prêmio: `sorteado` → `encerrado` direto? | Sim, automaticamente após o resultado oficial. |
| L-16 | Cancelamento: quem pode, até quando, e o que acontece com os pagamentos? | Só organizador, até `montado`; exige registro de devolução de cada cota paga; todos avisados. |
| L-17 | Encerramento quando alguém nunca toca "Recebi"? | Encerrar após N dias (configuração) com comprovante anexado, marcando "não confirmado pelo participante". |
| L-18 | Rascunhos abandonados expiram? | Expirar após 30 dias sem edição. |
| L-19 | Cache da prévia do WhatsApp impede atualização "sozinha" da contagem. | Aceitar a limitação; usar URL com versão quando a contagem mudar muito. |
| L-20 | Avisos para participante só na Web (sem app): push web, SMS ou nada? E lembrete para "quem abriu o link e não reservou" sem conta? | Web push onde houver suporte; mensagens prontas no WhatsApp pelo organizador; lembrete só para quem tem conta. **Decidido em 2026-12-02: ver DECISOES.md (D-04).** |
| L-21 | Telas não desenhadas: aprovação de participantes, cadastro manual pelo organizador, co-organizador. | Desenhar antes do MVP. |
| L-22 | Gerar link novo invalida reservas existentes? | Não; só o link antigo deixa de abrir o convite. |
| L-23 | O que o convite mostra em `rascunho`, `fechado`, `cancelado`? | Mostrar estado sem botão de participar. |
| L-24 | Proteção contra varredura de códigos de bolão e de verificação. | Limite de tentativas por IP e códigos com entropia suficiente. |
| L-25 | O texto do convite é editável? Como manter os avisos obrigatórios? | Avisos obrigatórios em bloco fixo; resto editável. |
| L-26 | Lista de espera: quanto tempo o chamado tem para reservar? | Prazo curto em configuração (sugestão 6 h), depois chama o próximo. |
| L-27 | Segunda reserva do mesmo participante: soma ou cria nova? | Soma até o máximo por pessoa, com prazo próprio para as novas cotas. |
| L-28 | Recuperação de conta segura (troca de celular). | Definir fluxo com suporte, nunca pelo organizador. |
| L-29 | Pagamento feito na chave antiga durante a troca de chave. | Organizador confirma manualmente; evento visível. |
| L-30 | Desistência: telas de devolução (antes do fechamento) e de transferência de cota (depois). | Desenhar ambas; transferência exige aceite do novo titular. |
| L-31 | Desfazer confirmação de pagamento? | Permitir até o fechamento com evento visível. |
| L-32 | Reaceite dos combinados após o 1º pagamento: e quem não aceitar? | Quem não aceitar pode desistir com devolução. |
| L-33 | O organizador vê as sugestões antes do fechamento? | Não; nem o organizador. |
| L-34 | Sugestão de cota reembolsada sai do ranking? | Sim. |
| L-35 | Desempate do ranking de dezenas. | Usar a semente comprometida para desempatar. |
| L-36 | Cotas autodeclaradas do organizador entram na soma do dinheiro pago e no rateio? | Entram, marcadas como autodeclaradas e visíveis a todos. |
| L-37 | Tela onde o organizador digita o valor pago na lotérica não está no canvas. | Desenhar no fim de E04/E05. |
| L-38 | Lembretes adicionais (31/12, prazo de 90 dias). | Configuração de lembretes por data. |
| L-39 | Foto entre 22:00 de 31/12 e o sorteio: selo próprio? | Selo amarelo "depois do encerramento"; vermelho só depois do sorteio. |
| L-40 | Foto da galeria ou print do app oficial é aceita? | Print do app oficial sim, marcado como "print"; galeria não. |
| L-41 | Upload sem internet na lotérica. | Fila local com hash; vale o horário do servidor. |
| L-42 | O que a verificação pública mostra para cota não paga ou inativa? | Estado claro, sem dados pessoais. |
| L-43 | API e entrada manual divergem; quando disparar o push de prêmio? | Push de prêmio só com resultado oficial; divergência escala para a equipe. |
| L-44 | Tela T47 do plano não tem correspondência no canvas. | Identificar no `planejamento/produto-ux.md`. |
| L-45 | Quem vê o comprovante do prêmio recebido? | Plano: todos veem a diferença explicada; comprovante visível ao grupo (é do bolão) ou só valor? Recomendo valor e comprovante visíveis ao grupo, com dados bancários mascarados. |
| L-46 | Arredondamento: maior resto ou truncamento? | Maior resto, escrito no Termo de Rateio. |
| L-47 | Votação opcional do prêmio pequeno: como funciona? | Fora do MVP; dividir sempre. |
| L-48 | Termo de Rateio: quando e onde é aceito por todos? | Junto com os combinados na reserva, com versão e hash. |
| L-49 | Onde o participante informa a chave Pix para receber o prêmio e quem a vê? | No bilhete, visível só ao organizador e ao próprio, mascarada para os demais. |
| L-50 | "Não recebi": abre o quê? | Abre registro visível ao organizador e protocolo opcional à equipe; o app não decide. |
| L-51 | Reputação no convite em 2026: mostrar ou só gravar eventos? | Seguir o debate: só gravar em 2026. Remover o texto de C02/T12. |
| L-52 | "Já estão dentro: Ana P., Bruno L…" aparece para visitante sem conta: conflito com LGPD (só nome curto de quem pagou)? | Mostrar só nomes curtos de quem pagou, ou só a contagem para visitantes. |
| L-53 | Teto de participantes: 50 ou 100? | Depende do ensaio de pico (debate). Valor em configuração. |
| L-54 | (plano) Aceite escrito do AbacatePay para as duas contas e parecer jurídico/contábil. | Pré-requisito para ligar o modo automático e vender o Passe pela Web. |
| L-55 | (plano) O que cabe nos cerca de 14 dias até a Virada. | Priorizar o caminho simples (modo simples, entre amigos, selo, fotos, resultado, rateio); deixar automático em beta. **Decidido em 2026-12-02: ver DECISOES.md (D-07).** |
| L-56 | (revisão do frontend) De onde vem o nome do recebedor mostrado no Pix? Se o organizador digita, um golpista pode pôr qualquer nome. | Mostrar o nome devolvido pela validação da chave (Pix de teste) e avisar quando a chave mudar (D06). |
| L-57 | O Pix cobre a reserva inteira (várias cotas), mas a rota do pagamento usa uma cota só. | Pagamento ligado à reserva, com a lista de cotas que ele cobre. |
| L-58 | O organizador pode fechar antes do horário marcado? | Só com todas as cotas pagas ou com aviso a todos e novo prazo curto. |
| L-59 | O organizador vê o telefone de todos os participantes? | Sim, só ele e o co-organizador, para cobrar; nunca os outros participantes. |
| L-60 | Como o código do bilhete é borrado na foto mostrada ao grupo? | Organizador marca a área na hora da foto; a original fica só no Storage privado com hash. |
| L-61 | A partir de quando contam os 5 dias de "prêmio pendente"? | Do rateio confirmado pelo organizador (estado `rateado`). |
