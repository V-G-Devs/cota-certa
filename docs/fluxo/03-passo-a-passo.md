# 03 — Passo a passo de ponta a ponta

> Atualizado em 2026-12-02 com as decisões D-01 a D-14 (ver DECISOES.md).

Este documento descreve, etapa por etapa, tudo o que acontece no Cota Certa: quem age, em que tela, o que o backend grava e o que os outros veem. Fonte de verdade: `docs/fluxo/00-fonte/plano-cota-certa.md` (citado como "plano"). Telas: `docs/fluxo/00-fonte/telas-do-canvas.md` (códigos A01…G06) e códigos T do plano (T02…T47).

Convenções deste documento:

- **Suposição:** marca algo que o plano não define. A pergunta correspondente está em "Lacunas e decisões" (seção L), com número `L-xx`. Desde a D-14 toda L-xx está decidida; onde a suposição virou regra, o texto cita a decisão (D-14.x).
- **Decisões:** onde houver `D-xx`, vale o que está em `docs/fluxo/DECISOES.md`, que prevalece sobre o plano e sobre as suposições deste documento.
- **Canal de 2026:** na Virada 2026 o app sai só na Web (D-12). Tudo o que depende das lojas (Google Play/App Store, RevenueCat, push nativo por FCM, câmera nativa, ML Kit) fica para depois da Virada.
- Nomes de tabelas, colunas e eventos de auditoria (em `codigo`) são **sugestões ilustrativas** derivadas da lista "Dados principais" do plano. O plano não fixa esses nomes.
- Dinheiro sempre em centavos inteiros. Valores, prazos, faixas e IR vêm da tabela de configuração (`configuracao_loteria`), nunca do código.
- Toda mudança de estado do bolão é uma função no banco que trava a linha do bolão (`SELECT ... FOR UPDATE`). Isso vale para todas as etapas e não é repetido em cada passo.
- Todo evento de auditoria entra no histórico encadeado (cada registro guarda o hash do anterior), sem edição nem exclusão.
- Dados de exemplo: Bolão da Firma 2026 (`FIRMA26`), organizador Carlos A. Silva, co-organizadora Ana P., participante Bruno Lima, cota R$ 25,00, 40 cotas, máx. 4 por pessoa, fechamento 30/12 18:00, fim do prazo de confirmação 20:00, selo automático limite 22:00 (fechamento + 4 h — D-13.2), 36 cotas pagas = R$ 900,00 = 150 jogos de 6, lista selada `A3F9-77C2`, concurso 3100.

---

## Introdução

### Atores

| Ator | Quem é | O que faz no fluxo | O que nunca faz |
|---|---|---|---|
| **Organizador** | Quem cria o bolão (Carlos). Pode convidar um co-organizador (Ana P.), em versão mínima (D-13.7): pode tirar fotos dos bilhetes, vê a folha da lotérica (E04–E06) só leitura para ajudar a registrar e é contato de reserva se o organizador sumir; não mexe em pagamentos, não sela, não declara jogos não registrados (X17) e não conclui o registro (D-13.22). | Cria, convida, confirma pagamentos (modo simples, inclusive no prazo de 2 h após o fechamento — D-01), revisa a montagem e toca "Selar" (D-02), registra na lotérica, declara jogos não registrados se for o caso (D-05), fotografa, informa o prêmio recebido, paga os prêmios e as devoluções. | Não cobra taxa do organizador. Não vê telefone de quem não aprovou (exceto no modo "aprovar cada participante", onde vê nome e celular — C04). |
| **Participante** | Quem reservou pelo menos uma cota (Bruno). Em 2026 usa só a Web (caso padrão; D-12); o app instalado pelas lojas vem depois da Virada. | Reserva, paga por Pix direto ao organizador, sugere dezenas, acompanha bilhete, fotos e resultado, toca "Recebi". | Não vê telefone, comprovante nem CPF de outros; vê só nome curto e quantidade de quem pagou. |
| **Visitante do link** | Quem abriu `cotacerta.app/b/FIRMA26` e ainda não reservou. Sem conta. | Vê a página do convite (C02/T12) e decide entrar, entrar na lista de espera ou pedir aprovação. | Não vê lista de pagos detalhada nem jogos. |
| **App/Supabase** | App Flutter (Web em 2026; Android e iOS depois da Virada — D-12) + Supabase na nuvem, plano Pro, região São Paulo (D-12): Postgres com RLS, Auth por telefone, Storage, Realtime, Edge Functions, pg_cron. Segredos do servidor nos secrets das Edge Functions e no Supabase Vault (D-11). | Guarda o estado, aplica regras, vence reservas, fecha, monta os jogos, sela no limite se o organizador não selar (D-02), confere resultado, calcula rateio, grava a auditoria. | Não recebe, guarda nem movimenta dinheiro. Não registra apostas. Não paga prêmios. |
| **AbacatePay** | Provedor de Pix. Duas contas distintas: (a) a conta do **organizador** no modo automático (em teste/beta na 1ª versão — D-07); (b) a conta do **app** para vender o Passe do Bolão na Web (Passe desligado em 2026 — D-08). | (a) Gera cobrança Pix das cotas e avisa por webhook quando foi paga. (b) Recebe o pagamento do Passe. | Na conta do organizador, a chave do app não tem permissão de saque nem de envio de Pix. Não usa subconta com split. |
| **Lotérica/Caixa** | Canal oficial de aposta: lotérica, portal/app Loterias CAIXA, Internet Banking. | Registra os jogos (feito pelo organizador, fora do app), emite bilhetes (ou recibos do Bolão CAIXA, 2027 — D-03), paga o prêmio. | Não tem integração com o app (não existe API pública). |
| **API de resultados** | API de resultados das Loterias Caixa (pública, sem documentação oficial) e uma API comunitária. | Fornece as dezenas e os valores por faixa. Fallback: entrada manual com dupla confirmação pela equipe do app. | Não tem garantia; resultado fica "provisório" até a confirmação. |
| **Avisos/WhatsApp** | Em 2026 (D-04): mensagens prontas no WhatsApp (canal principal), notificação do navegador onde houver suporte e página do bolão sempre atualizada. Push nativo por FCM só depois da Virada (D-12). WhatsApp só por link de compartilhamento (wa.me / share), sem API. | WhatsApp leva mensagens prontas que o organizador (ou o próprio usuário) envia ao grupo com um toque. A notificação do navegador leva avisos individuais a quem permitiu (no iPhone, só com o site adicionado à tela inicial — D-13.6). | O app nunca dispara mensagem de WhatsApp sozinho (política da Meta de set/2026 não permite conteúdo de loteria na API). Sem SMS de aviso: SMS só para o código de login (D-04). |

Atores internos citados pelo plano: **equipe do Cota Certa** (confirma resultado manual, recebe denúncias, painel de suporte só de leitura com ações auditadas) e **tarefas agendadas** (pg_cron).

### Linha do tempo do bolão

Estados do bolão (plano, "Ciclo de vida do bolão"):

```mermaid
stateDiagram-v2
    [*] --> rascunho: organizador começa a criar (B01)
    rascunho --> aberto: Publicar bolão (B05)
    aberto --> fechado: horário de fechamento (padrão 30/12 18:00, máximo 20:00, D-13.20) ou toque do organizador a partir desse horário
    fechado --> montado: fim do prazo de 2 h (D-01), revisão e Selar, ou selo automático no limite, 22:00 no exemplo (D-02, D-13.2)
    montado --> registrado: jogos registrados na lotérica (E04 a E06) ou não registrados declarados (X17, D-05)
    registrado --> sorteado: resultado oficial confirmado (G02)
    sorteado --> rateado: organizador confirma o rateio (G03)
    rateado --> encerrado: prêmios enviados e confirmados (G04/G05)
    sorteado --> encerrado: bolão sem prêmio (D-14.1, L-15)
    rascunho --> cancelado
    aberto --> cancelado: motivo e devoluções em X15 (D-13.3)
    fechado --> cancelado: até o selo, inclusive nas 2 h, ou zero jogos (D-13.3)
    montado --> cancelado: só se nenhuma aposta foi registrada (D-13.3)
    encerrado --> [*]
    cancelado --> [*]
```

Significado de cada estado (o que muda para o usuário):

| Estado | Entra quando | O que fica liberado | O que fica bloqueado |
|---|---|---|---|
| `rascunho` | Organizador inicia B01. | Editar tudo. | Convite não abre para ninguém. |
| `aberto` | Organizador toca "Publicar bolão" (B05 → B06). | Convite, reserva, pagamento, sugestões, lista de espera. Regras editáveis só até o 1º pagamento. | Montagem de jogos. |
| `fechado` | Horário marcado (padrão 30/12 18:00, máximo 30/12 20:00 — D-13.20) ou toque do organizador a partir desse horário (sem fechamento antecipado). | Prazo de 2 h (padrão em configuração) para o organizador marcar quem pagou (X14, variante de D03 — D-01); montagem automática com o formato da criação, refeita a cada confirmação; ao fim do prazo, lista final de cotas e revisão (E02) até o horário limite do selo (padrão fechamento + 4 h, 22:00 no exemplo — D-02, D-13.2). Cancelamento até o selo (D-13.3). | Novas reservas, troca de sugestões, troca de formato (D-13.1). Pagamento não confirmado ao fim do prazo fica de fora e vira pendência de verificação do organizador (D-01, D-13.11). Se o dinheiro confirmado não compra nenhum jogo, o app não sela (D-13.3). |
| `montado` | Lista selada com código público (E03), pelo toque em "Selar" ou pelo selo automático no horário limite (D-02). `montado` = jogos montados e selados (D-02). | Folha da lotérica (E04–E06). Cancelar só se nenhuma aposta foi registrada (D-13.3). | Trocar jogo sem registro visível a todos. Parado em `montado` até o sorteio, sem registro nem declaração: rateio bloqueado e "registro não declarado" para todos (D-13.4). |
| `registrado` | Organizador conclui o registro (todos os jogos marcados e valor conferido) ou declara os jogos não registrados até 31/12 22:00, com devolução proporcional registrada antes do sorteio (X17 — D-05). | Fotos (F03), contagem (G01). | — |
| `sorteado` | Resultado oficial confirmado e conferência feita. | Resultado (G02), rateio estimado/oficial (G03). | — |
| `rateado` | Organizador confirma o valor recebido e o rateio (G03). | Pagar prêmios (G04), "Meu prêmio" (G05). | Mudar o rateio sem novo evento visível. |
| `encerrado` | Todas as cotas premiadas em "recebido" ou bolão sem prêmio (D-14.1, L-15/L-17). | Resumo (G06); dossiê em PDF (X19) e "Repetir este bolão" (X18) depois da 1ª versão (D-10). | Qualquer alteração. |
| `cancelado` | Organizador cancela até o selo (inclusive durante as 2 h), com motivo obrigatório; depois do selo, só se nenhuma aposta foi registrada; ou quando o dinheiro confirmado não compra nenhum jogo, caso em que é a única saída (D-13.3). Devolução das cotas pagas registrada em X15 (versão mínima — D-10); todos avisados. | Consulta do histórico. | Tudo o mais. |

Datas que movem o bolão (vêm da configuração):

| Quando | O que acontece |
|---|---|
| Publicação (B05) | Configuração congelada para o bolão (D-13.10) e compromisso (hash) da semente publicado, antes de qualquer sugestão (D-13.12). |
| Criação até o fechamento | Convite, reservas (valem 48 h), pagamentos, sugestões. Troca da chave Pix permitida só até o fechamento, com alerta D06 a todos e registro no histórico (D-13.24). |
| A partir de 28/12 | Dica "registre até 30/12" no início, no painel e na folha. |
| 30/12 18:00 (padrão; máximo 30/12 20:00, para o selo automático cair até 31/12 00:00 — D-13.20) | Fechamento e montagem automática com o formato da criação (D-02); ranking e regras vinculados à semente já comprometida (D-13.12). |
| Fechamento + 2 h (padrão, configuração; 20:00 no exemplo) | Fim do prazo para marcar quem pagou; o que não foi confirmado fica de fora, vira pendência de verificação do organizador (D-13.11) e a lista final de cotas fecha (D-01). Revisão e "Selar" — o selo manual pode vir a qualquer momento depois disso (ex.: 20:04). |
| Fechamento + 4 h (horário limite do selo; padrão em configuração, 22:00 no exemplo — D-13.2) | Se o organizador não tocou "Selar", o app sela sozinho e avisa todos (D-02). O limite tem de ser posterior a `conciliacao_ate` e anterior à abertura das lotéricas, que está na configuração (padrão 31/12 08:00 — D-13.20). Com o Passe ligado e não pago, sela mesmo assim (D-09; Passe desligado em 2026 — D-08). |
| 31/12 12:00 | Sem fotos: participantes ganham "Cobrar o organizador"; aviso ao co-organizador. Bolão ainda em `montado`: avisos ao organizador e ao co-organizador para registrar ou declarar (D-13.4). |
| 31/12 20:00 | Bolão ainda em `montado`: alerta à equipe do Cota Certa (D-13.4). |
| 31/12 22:00 | Apostas encerram. Jogos que não foram registrados são declarados pelo organizador (X17) e a devolução proporcional é registrada antes do sorteio (D-05). Sem registro nem declaração até o sorteio: rateio bloqueado e "registro não declarado" para todos na Transparência (D-13.4). Foto depois do sorteio ganha selo vermelho permanente. |
| 01/01/2027 11:00 | Sorteio (cronograma oficial, confirmar). Contagem regressiva (G01) na manhã. |
| Rateio confirmado (`rateado`) + 5 dias (D-13.29) | Prêmio não enviado: participantes veem "prêmio pendente", cobrança, contato do co-organizador (só aviso e contato — D-13.29) e dossiê (PDF depois da 1ª versão — D-10). |
| Sorteio + 90 dias | Prazo de resgate do prêmio na Caixa. |

### Estados da cota (bilhete)

Do plano (seção do bilhete e etapas 4–5): `reservada` → `pagamento informado` → `paga` → `registrada` → `premiada` → `prêmio enviado` → `recebido`. Estados laterais citados no plano: `divergente` (vermelho), `aguardando` e `expirou` (modo automático), "verificando pagamento" (debate, proposta 3), `autodeclarada` (cotas do organizador), lista de espera, reembolsada (só cotas "não reembolsadas" entram no rateio). Pela D-01, só entra no jogo a cota com pagamento confirmado ao fim do prazo de 2 h após o fechamento; a reserva não confirmada vence e, se houve pagamento informado, vira pendência de verificação do organizador: Pix achado no extrato vira devolução registrada em X15; não achado fica marcado "Não encontrei" (D-13.11). Pela D-05, se houver jogos não registrados, a cota continua `registrada` para os jogos que valem e recebe a devolução proporcional registrada antes do sorteio.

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
    pagamento_informado --> liberada: não confirmada até o fim do prazo de 2 h (D-01)
    divergente --> liberada: não resolvida até o fim do prazo de 2 h (D-01)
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

**Objetivo.** O organizador sai com um bolão publicado em cerca de 2 minutos: nome, valor e quantidade de cotas, modo de pagamento (simples na 1ª versão; AbacatePay em beta — D-07), chave Pix ou conta AbacatePay, prazo de fechamento, combinados, modo de números e formato da montagem (D-02). Tipo de bolão: em 2026 sempre "entre amigos" (D-03).

**Gatilho.** Organizador toca "Criar bolão" em A05 (ou "Repetir este bolão" em G06/X18, depois da 1ª versão — D-10).

### Passos

1. **Organizador** → abre a Web (em 2026 o app só sai na Web; lojas depois da Virada — D-12) e entra com o celular → A03 (T02) resolve o captcha e toca "Receber código" → A04 (T03) digita o código de 6 dígitos (SMS pelo provedor integrado ao Supabase Auth; WhatsApp só se a comparação de preço antes de 10/12 aprovar; sem login por e-mail em 2026 — D-13.19) → backend: limite de envios por número e por IP; Supabase Auth cria ou recupera a conta pelo telefone e abre uma sessão longa (entra uma vez por aparelho e continua conectado até sair — D-13.19); grava `participante` (nome, telefone verificado, aceite de Termos/Privacidade e declaração 18+ em X03 — D-10); evento `conta_criada` ou `login` → ninguém mais vê nada.
2. **Organizador** → toca "Criar bolão" → A05 → B01 (T05) → informa nome do bolão, concurso (Mega da Virada 2026, concurso 3100, vindo da configuração), cor → backend: cria `bolao` com estado `rascunho`, código curto gerado (`FIRMA26`), organizador = usuário; evento `bolao_criado` → ninguém vê (rascunho não abre).
3. **Organizador** → B02 (T06) → escolhe a aba "Pelo valor da cota" ou "Pelos jogos", valor da cota (chips 10/20/25/50/100), quantidade de cotas, máximo por pessoa → backend: calculadora local mostra arrecadação, jogos de 6 possíveis, custo e sobra (R$ 1.000 → 166 jogos de 6 = R$ 996, sobra R$ 4); grava os valores em centavos no rascunho → nenhum.
   - O teto de cotas/participantes vem da configuração: 100 se o ensaio de pico passar, senão 50 (debate).
   - Nota obrigatória: "jogos maiores não aumentam sua chance por real".
4. **Organizador** → B03 (T07) → escolhe o modo de pagamento:
   - **Simples (padrão na Virada; o que entra na 1ª versão — D-07)** → informa a chave Pix; o app mostra o nome de quem recebe ("recebe Carlos A. Silva") e avisa que a chave fica travada no bolão → backend: grava `chave_pix` versionada (versão 1) no bolão; evento `chave_pix_definida`.
   - **Automático (teste/beta — D-07; depende do aceite escrito do AbacatePay e de L-04/L-54)** → toca "Conectar AbacatePay" → B04 (T07a) → segue os 3 passos, cola a chave de API → toca "Conectar e testar" → backend (Edge Function): guarda a chave cifrada no Supabase Vault (D-11); chama o AbacatePay para criar o webhook do organizador (URL com segredo); gera um Pix de teste de R$ 0,01 e verifica a leitura ("Testando conexão…" → "Conexão ok"); grava `conexao_abacatepay` ligada à conta do organizador (serve para todos os bolões dele); evento `abacatepay_conectado`.
   - Em ambos: define a data e hora de fechamento (padrão 30/12/2026 18:00, máximo 30/12/2026 20:00, com o texto "as lotéricas lotam" — D-13.20) → backend valida que o selo limite (fechamento + 4 h) cai antes da abertura das lotéricas da configuração (padrão 31/12 08:00) → grava `fecha_em`.
   - Modo automático: a taxa do AbacatePay por Pix é declarada antes do aceite (paga pelo organizador ou descontada do orçamento dos jogos), nunca somada à cota. **Decidido provisoriamente (D-14.5, L-05):** a escolha entre "paga pelo organizador" e "desconta do orçamento" é um campo deste passo, com texto no convite e nos combinados; confirmar com o AbacatePay antes do lançamento.
5. **Organizador** → B05 (T08–T09) → revisa os combinados (prêmio por cota paga; prêmio pequeno também divide (votação opcional fora do MVP — D-14.1, L-47); centavos pelo maior resto, desempate pelo número da cota (D-13.26); desistência com devolução até o fechamento e depois sem devolução, só transferência da cota feita pelo organizador até o sorteio (D-13.30); regras travam no 1º pagamento; sem taxa do organizador); escolhe o modo de números (Sugestões do grupo / Surpresinha / Eu escolho); escolhe o formato da montagem que o app usará sozinho no fechamento ("Só de 6", "Equilibrado", "Concentrado" — D-02); na 1ª versão o formato é escolhido aqui, em B05, e não muda depois: E02 só o mostra e revisa (D-13.1); no modo "Eu escolho", os jogos do organizador entram pela aba "Manual" de E02; o tipo é sempre "Bolão entre amigos" em 2026 (D-03) → backend: grava `combinados` com versão e hash do texto; grava `modo_numeros`, formato da montagem e `tipo_bolao` = entre amigos → nenhum.
   - **Bolão CAIXA oficial (2027 — D-03, fluxo próprio):** escolha do tipo em B05; limites da configuração (até 100 cotas, até 10 jogos com a mesma quantidade de dezenas) travados na criação (debate, proposta 5). Fora da 1ª versão.
6. **Organizador** → toca "Publicar bolão" → B05 → B06 → backend: função `publicar_bolao` trava a linha, valida campos obrigatórios, muda `rascunho` → `aberto`; congela a versão da configuração usada pelo bolão (até aqui o rascunho mostrava a vigente; mudanças posteriores valem só para bolões novos — D-13.10); gera a semente secreta da surpresinha e publica o compromisso (hash) dela, antes de qualquer sugestão, com evento `semente_comprometida` (D-13.12); gera o link `cotacerta.app/b/FIRMA26` e a prévia dinâmica (Edge Function de imagem); evento `bolao_publicado` (com hash dos combinados e versão da chave Pix) → organizador vê B06 com a prévia ("0 de 40"), link, código, "Mostrar QR para imprimir" e o aviso "Só convide quem você conhece".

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
    O->>S: combinados, modo de números, formato da montagem (B05)
    O->>S: Publicar bolão
    S->>S: publicar_bolao trava a linha, rascunho para aberto, congela a configuração
    S->>S: publica o hash da semente (D-13.12), evento bolao_publicado
    S-->>O: B06 com link, código, prévia e QR
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Código SMS não chega | A04 oferece reenviar (contador, novo captcha e limite de envios por número e por IP — D-13.19) e "Receber pelo WhatsApp" só se o WhatsApp tiver entrado como canal. Aviso fixo: ninguém do Cota Certa pede o código, nem o organizador. |
| Abuso ou gasto com SMS | Captcha antes de enviar, limite por número e por IP e alerta de gasto mensal no provedor (D-13.19). |
| Chave AbacatePay com permissão de saque ou envio de Pix | **Decidido provisoriamente (D-14.5, L-04):** se a API permitir ler as permissões, o teste recusa a chave e pede outra com só "criar e ler cobrança Pix" e "criar webhook"; se não permitir, vale a declaração do organizador. Confirmar com o AbacatePay antes do lançamento. |
| Teste de conexão falha (chave errada, rede) | B04 mostra o erro e mantém o modo simples disponível. O bolão pode ser publicado no modo simples. |
| Modo automático sem aceite escrito do AbacatePay | Fica desligado; a 1ª versão é o modo simples e o automático entra só em teste/beta quando houver o aceite escrito e a verificação da chave sem saque (D-07, L-04, L-54). B03 mostra só o simples ou o automático marcado "beta" para convidados. Controle por configuração. |
| Valor da cota não compra nem um jogo de 6 com o mínimo de cotas | A calculadora avisa e bloqueia "Continuar" (D-13.3, L-12). |
| Fechamento marcado depois de 30/12 20:00 | O campo não aceita: fechamento padrão 30/12 18:00 e máximo 30/12 20:00, para o selo automático (fechamento + 4 h) cair até 31/12 00:00; o selo limite também é validado contra a abertura das lotéricas da configuração (padrão 31/12 08:00) (D-13.20, L-13). |
| Bolão CAIXA com mais de 100 cotas ou jogos de tamanhos diferentes (2027 — D-03) | B02/B05 limitam os campos pelos valores da configuração. Limites oficiais divergem nas fontes (R$ 18/R$ 7 ou R$ 10/R$ 4) e precisam ser confirmados (L-02). |
| Organizador sai no meio | O bolão fica em `rascunho` e reaparece em A05 para continuar. Rascunho sem edição expira após 30 dias (D-14.1, L-18). |
| "Repetir um bolão anterior" (B01) | Copia grupo, regras e chave do bolão anterior. Depois da 1ª versão (X18 — D-10). |

**Etapa concluída quando:** o bolão está em `aberto`, tem código e link, combinados com hash gravado, chave Pix (versão 1) ou conexão AbacatePay testada, `fecha_em` definido, formato da montagem fixado (D-13.1), configuração congelada (D-13.10), hash da semente publicado (D-13.12), e o evento `bolao_publicado` está no histórico.

---

## Etapa 2 — Convite pelo WhatsApp

Telas: B06, A06, C01 (T11), C02 (T12), C04 (sem código T no plano), D05 (T24–T26, suposição de correspondência).

**Objetivo.** O convite chega ao grupo pronto, com prévia atualizada, e o visitante entende em 5 segundos quem organiza, quanto custa, quantas cotas restam e até quando, sem instalar nada.

**Gatilho.** Organizador toca "Enviar no WhatsApp" em B06 ou "Enviar convite no WhatsApp" em A06.

### Passos

1. **Organizador** → toca "Enviar no WhatsApp" → B06 / A06 → backend: monta o texto padrão (nome, valor, quantidade de cotas, máximo por pessoa, 3 passos, prazo, link, "O app só organiza. O pagamento é direto comigo.", aviso para só participar se conhecer o organizador); evento `convite_compartilhado` (**suposição:** registrar o toque, não o envio, que o app não vê) → o app abre o share/wa.me; o organizador escolhe o grupo e envia. O grupo vê a mensagem com prévia (C01).
2. **WhatsApp** → busca a prévia do link → Edge Function `/b/CODIGO` → backend: devolve título, descrição e imagem dinâmica com "N de 40 cotas reservadas" e "Restam X cotas", calculados na hora → o grupo vê a capa atualizada (ressalva: o WhatsApp guarda cache da prévia; ver L-19).
3. **Visitante do link** → toca o link → C02 (T12) no navegador do próprio WhatsApp (Flutter Web; caso padrão em 2026 — D-12) ou no app, se instalado (link universal via `app_links`; só depois da Virada, quando houver lojas — D-12) → backend: lê dados públicos do bolão por uma visão restrita (sem RLS de membro): nome, organizador (nome, "celular verificado"), valor, restantes, prazo, barra reservadas/pagas, contagem de quem já está dentro (o visitante sem conta não vê nomes — D-14.1, L-52), combinados resumidos; **suposição:** evento `convite_aberto` só como contador agregado, sem identificar o visitante (L-20) → ninguém recebe aviso.
4. **Visitante do link** → toca "Quero participar" (botão fixo) → segue para a Etapa 3.
5. **Organizador** (opcional) → copia o link, o código `FIRMA26` ou imprime o QR (mural) → B06 → nenhum dado novo → quem recebe abre C02 ou digita o código em A05 ("Entrar com código").
6. **Organizador** (opcional) → cadastra manualmente quem não tem smartphone → tela mínima de cadastro manual (1ª versão, sem artboard — D-13.7), RPC `reservar_presencial` → backend: cria a cota em nome da pessoa, sem telefone verificado, marcada como cadastrada pelo organizador; evento `cota_cadastrada_pelo_organizador` → a pessoa aparece na lista com o nome curto.
7. **App/Supabase** (automático) → lembrete para quem abriu o link e não reservou → só para quem já tem conta e permitiu a notificação do navegador; para os demais, o canal é a mensagem pronta que o organizador posta no grupo (D-04). Sem SMS de aviso.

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
    alt sem app (caso padrão em 2026)
        S-->>V: C02 no navegador, sem conta
    else app instalado (depois da Virada, D-12)
        S-->>V: abre o bolão no app (link universal)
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
| Link vazou para estranhos | O organizador liga "aprovar cada participante" ou gera um link novo. Com aprovação ligada, o visitante vê C04 "Pede aprovação" e toca "Pedir para participar" → "Pedido enviado ao Carlos"; o organizador vê nome e celular e aprova ou recusa na tela mínima "Aprovar pedidos" (`decidir_entrada`; 1ª versão, sem artboard — D-13.7). Link novo invalida o código antigo (evento `link_regenerado`); quem já reservou não é afetado (D-14.1, L-22). |
| Bolão lotado (40 de 40 reservadas) | C04 "Bolão lotado": botão "Entrar na lista de espera" → "Você é o 3º da fila". Grava `lista_espera` com posição. Quando uma reserva cai, o próximo é avisado (Etapa 3). |
| Bolão em `rascunho`, `fechado` ou `cancelado` | C02 mostra o estado ("ainda não abriu", "fechado em 30/12 18:00", "cancelado") sem botão de participar (D-14.1, L-23). |
| Código digitado errado em A05 | Mensagem "código não encontrado"; limite de tentativas por IP e códigos com entropia suficiente contra varredura (D-14.1, L-24). |
| Pedido de vitrine pública | Não existe. Bolão só é encontrado por link, código ou QR. A ideia "bolão por indicação" está em avaliação, não neste fluxo. |
| Texto do convite com promessa proibida | O texto padrão não usa logo/nome/cores da Caixa nem "R$ 1 bilhão". Os avisos obrigatórios ficam em bloco fixo e o resto do texto é editável; o app não edita o que o usuário escreve no WhatsApp (D-14.1, L-25). |

**Etapa concluída quando:** o convite foi compartilhado pelo menos uma vez e o link abre C02 com dados atualizados. (Etapa contínua: segue enquanto o bolão estiver `aberto`.)

---

## Etapa 3 — Participante reserva cotas

Telas: C02 (T12), C03 (T14), A03–A04 (T02–T03), C04, C05 (T17), F02 (T20).

**Objetivo.** O visitante vira participante com uma reserva válida por 48 h, conta criada pelo telefone, 18+ declarado e combinados aceitos.

**Gatilho.** Toque em "Quero participar" (C02) ou chamada da lista de espera.

### Passos

1. **Visitante do link** → toca "Quero participar" → C03 (T14) → escolhe a quantidade (−/+, limitado ao máximo por pessoa e às cotas restantes), vê o total (2 × R$ 25 = R$ 50), informa nome e celular, marca "Tenho 18 anos ou mais" e "Li e aceito os combinados" (link "ler"), opcionalmente "Esta cota é dividida com outra pessoa" → validação local: sem os dois aceites, "Marque os dois aceites para continuar".
2. **Visitante do link** → toca "Reservar e ver o Pix" → C03 → resolve o captcha e recebe o código por SMS (WhatsApp só se entrar como canal — D-13.19) → A04 (T03) → backend: limite de envios por número e por IP; Supabase Auth cria a conta pelo telefone sem o visitante perceber (sessão anônima promovida, conforme o técnico) e mantém uma sessão longa: ele entra uma vez por aparelho e continua conectado até sair (D-13.19); grava `participante` (nome, telefone, 18+ com data/hora, aceite com versão e hash dos combinados).
3. **App/Supabase** → função `reservar_cotas` trava a linha do bolão, confere vagas e máximo por pessoa (o limite grátis do Passe nunca bloqueia a reserva — D-06; e o Passe está desligado em 2026 — D-08); cria N registros em `cota` com estado `reservada`, `expira_em = agora + 48 h` (da configuração), número da cota (`07`) e identificador Pix (`FIRMA26C07`); evento `cotas_reservadas` → o participante vê o bilhete "Cota 07 · reservada — NÃO VÁLIDO ATÉ O PAGAMENTO" (prévia em C03, F02); o organizador vê +2 reservadas no painel (A06) por Realtime; a prévia do link passa a mostrar menos cotas restantes. Logo após a reserva, o participante vê o convite para **adicionar o site à tela inicial** (em 2026 é isso que "instalar" quer dizer; no iPhone, é necessário para a notificação — D-13.6) e para permitir a notificação do navegador (D-04). App das lojas depois da Virada (D-12).
4. **App/Supabase** → no simples (1ª versão — D-07), monta o QR Pix (padrão do Banco Central); no modo automático (beta), pede a cobrança ao AbacatePay (Etapa 4) com prazo igual ao da reserva → segue para D01 ou D02.
5. **App/Supabase** (pg_cron) → 6 h antes de vencer → notificação do navegador "Sua reserva vence em 6 h", onde houver suporte e permissão; a página do bolão mostra o prazo (D-04) → participante recebe.
6. **App/Supabase** (pg_cron) → reserva vence sem pagamento → função `expirar_reservas` muda a cota para liberada, devolve a vaga; no automático, a cobrança expira junto; evento `reserva_expirada` → participante vê o aviso na página do bolão e por notificação do navegador, onde houver; o primeiro da lista de espera recebe "abriu uma vaga" pelo mesmo canal (D-04; sem SMS).

```mermaid
sequenceDiagram
    actor V as Visitante do link
    participant S as App/Supabase
    participant N as Avisos (navegador)
    actor O as Organizador
    V->>S: Quero participar, quantidade, nome, celular, 18+, aceite (C03)
    S-->>V: código por SMS ou WhatsApp (A04)
    V->>S: código
    S->>S: cria conta pelo telefone, grava aceite com hash dos combinados
    S->>S: reservar_cotas trava o bolão e confere vagas e máximo por pessoa
    alt com vagas
        S->>S: cria cotas reservadas, expira em 48 h, evento cota_reservada
        S-->>V: bilhete reservado, tela do Pix (D01 ou D02) e convite para adicionar à tela inicial (D-13.6)
        S-->>O: painel atualizado em tempo real
        opt Passe ligado e limite grátis ultrapassado (desligado em 2026, D-08)
            S->>N: oferta do Passe ao organizador (C05), a reserva segue (D-06)
        end
    else lotado
        S-->>V: lista de espera (C04)
    end
    Note over S: 6 h antes do vencimento
    S->>N: aviso ao participante
    Note over S: vencimento sem pagamento
    S->>S: expirar_reservas libera a vaga
    S->>N: aviso ao primeiro da lista de espera
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Reserva vencida | Cota volta ao bolão; evento `reserva_expirada`; participante avisado; lista de espera chamada. No automático o Pix expira junto e não aceita pagamento atrasado (Etapa 4). |
| Passou do limite grátis do Passe | **Desligado em 2026 (D-08):** nenhum bolão da Virada cobra Passe. Quando estiver ligado (D-06): preço fixo por bolão, grátis até N participantes (valores em configuração); passar do limite **não** bloqueia a reserva de ninguém, só o **selo**; o organizador recebe C05 (T17) com a oferta. Pagamento: Pix pela conta do app no AbacatePay na Web, liberado pelo webhook; loja no Android/iOS via RevenueCat só depois da Virada (D-12). Evento `passe_comprado`. Passe não pago no horário limite: sela mesmo assim e vira pendência do organizador (D-09). |
| Lista de espera | Ordem por chegada. Quando abre vaga, o próximo recebe aviso. Ele tem prazo curto em configuração (padrão 6 h) para reservar, depois a vez passa ao seguinte (D-14.1, L-26). |
| Tentativa acima do máximo por pessoa | O seletor para no máximo ("máx. 4 por pessoa"). A função no banco também recusa (proteção contra corrida). |
| Duas pessoas pegam a última cota ao mesmo tempo | A função trava a linha do bolão; a segunda recebe "acabaram as cotas" e a opção de lista de espera. |
| Mesmo telefone tenta reservar de novo | Soma às cotas existentes até o máximo por pessoa, com prazo próprio para as novas cotas (D-14.1, L-27). |
| Menor de 18 anos | Sem a declaração, não reserva. O app não verifica documento (declaração apenas). |
| Cota dividida com outra pessoa | O nome aparece no bilhete, mas o prêmio vai para o titular. O MVP não fraciona cota. |
| Reserva feita perto do fechamento | A reserva vence no que ocorrer primeiro: 48 h ou horário de fechamento (D-14.1, L-08). |
| Recuperar a conta (trocou de celular) | Recuperação segura que não passa pelo organizador (debate, proposta 8). Até a X02 (depois da 1ª versão — D-10), a recuperação é feita pelo suporte, nunca pelo organizador, com o procedimento da L-62 (D-14.1, L-28). |

**Etapa concluída quando:** existe pelo menos uma cota `reservada` do participante, com aceite gravado (versão e hash dos combinados) e prazo de vencimento, e o participante está na tela de pagamento.

---

## Etapa 4 — Pix direto ao organizador (fora do app)

Telas: D01 (T18 simples), D02 (T18 automático), D06 (sem código T), F02 (T20).

**Objetivo.** O participante paga o valor exato, direto ao organizador, conferindo o nome de quem recebe. O app só mostra o QR e, no automático, lê se a cobrança foi paga.

**Gatilho.** Fim da reserva (C03 → D01/D02) ou abertura de uma cota `reservada` pelo bilhete.

### Passos — modo simples (padrão; é o que entra na 1ª versão — D-07)

1. **App/Supabase** → monta o Pix estático com a chave do organizador, valor total em centavos e identificador `FIRMA26C07` → D01 (T18) mostra "Reserva válida por 47:59", valor, "Para: Carlos A. Silva" (nome cadastrado pelo organizador) com o aviso "Confira no seu banco se o nome do recebedor é este antes de confirmar" (D-13.28), QR e copia e cola → nenhum evento.
2. **Participante** → toca "Copiar Pix copia e cola" → paga no app do banco dele (fora do app) → "Pix copiado".
3. **Participante** → toca "Já paguei" → D01 → backend: função `informar_pagamento` muda a cota para `pagamento informado`; evento `pagamento_informado` → participante vê "Você avisou que pagou. O Carlos vai conferir no extrato"; organizador recebe notificação do navegador, onde houver (D-04), e vê o item amarelo em D03 ("procure R$ 50,00 com FIRMA26C07 no extrato"). Só entra no jogo se o organizador confirmar até o fim do prazo de 2 h após o fechamento (D-01).

### Passos — modo automático (teste/beta — D-07)

1. **App/Supabase** → Edge Function pede ao AbacatePay, com a chave do organizador, uma cobrança Pix com o valor exato, prazo igual ao da reserva e o identificador da cota → grava `pagamento` (id da cobrança, valor, vencimento, estado `aguardando`) → D02 mostra "Cobrança gerada pelo AbacatePay do Carlos", "Este Pix vale por 47:59", "Esperando seu Pix…".
2. **Participante** → copia e paga no banco → fora do app.
3. **AbacatePay** → envia webhook de Pix pago → Edge Function valida o segredo da URL e a assinatura do corpo; grava o aviso bruto (idempotente pelo id da cobrança); coloca o pagamento em "verificando pagamento"; consulta a cobrança no AbacatePay para confirmar; se confere valor e id, função `aplicar_pagamento_verificado` muda as cotas para `paga` com selo "Pix recebido na conta do organizador"; evento `pagamento_confirmado` (origem automática) → a tela do participante muda sozinha por Realtime ("confirmado às 10:07", "Suas 2 cotas estão garantidas. Bilhete atualizado."); o organizador vê em D04; a primeira cota paga trava as regras (evento `regras_travadas`).
4. **App/Supabase** (pg_cron) → se o webhook não chegar, consulta a cobrança de novo periodicamente até o vencimento (plano: "Se o aviso falhar, o app consulta a cobrança de novo") → mesmo efeito do passo 3.

```mermaid
sequenceDiagram
    actor P as Participante
    participant S as App/Supabase
    participant AP as AbacatePay (conta do organizador)
    participant B as Banco do participante
    actor O as Organizador
    alt modo simples (1ª versão, D-07)
        S-->>P: QR estático com chave do organizador e FIRMA26C07 (D01)
        P->>B: paga o Pix fora do app
        B-->>O: dinheiro na conta do organizador
        P->>S: Já paguei
        S->>S: cota em pagamento informado, evento pagamento_informado
        S-->>O: aviso no navegador, item amarelo em D03
    else modo automático (beta, D-07)
        S->>AP: cria cobrança com valor e prazo da reserva
        AP-->>S: QR e id da cobrança
        S-->>P: D02 esperando seu Pix
        P->>B: paga o Pix fora do app
        B-->>AP: dinheiro na conta AbacatePay do organizador
        AP->>S: webhook Pix pago
        S->>S: valida segredo e assinatura, estado verificando
        S->>AP: consulta a cobrança
        AP-->>S: paga, valor confere
        S->>S: aplicar_pagamento_verificado, cota paga, regras travadas
        S-->>P: tela muda sozinha, bilhete pago
        S-->>O: D04 atualizado
    end
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Pix expirado (automático) | A cobrança vence com a reserva; a cota é liberada ("Pix expirou · cota liberada", vermelho em D04); não aceita pagamento atrasado. Para entrar de novo, o participante faz nova reserva se houver vaga. |
| Pix pago depois de expirar (automático) | Se o AbacatePay ainda aceitar o pagamento ou um webhook chegar tarde, o app registra o pagamento como "pago fora do prazo", não devolve a cota sozinho e avisa o organizador para devolver ou reativar manualmente (D-14.1, L-06). |
| Pagamento atrasado (simples) | O participante paga depois de a reserva cair. O dinheiro está com o organizador e o app não sabe. Antes do fechamento, o organizador reativa a cota se houver vaga ou registra "devolvi fora do app" (D-14.1, L-06). Depois do fim do prazo de 2 h após o fechamento, a cota fica de fora: o organizador devolve pelo banco e registra a devolução no app (X15, versão mínima — D-01, D-10). |
| Pagou a mais ou pagou duas vezes | Simples: o organizador marca `divergente` (D03) e resolve fora do app. Automático: o segundo webhook não confirma de novo (idempotência). Reembolso preparado pelo app exige permissão de reembolso na chave e é "depois do MVP"; no MVP o organizador devolve pelo banco e registra em X15 (versão mínima — D-10; L-07). |
| Pagou valor menor | Simples: `divergente`. Automático: a cobrança tem valor fixo e o AbacatePay não aceita valor diferente (regra provisória — D-14.5, L-07; confirmar com o AbacatePay antes do lançamento). |
| Webhook duplicado, fora de ordem ou falso | Validação de segredo e assinatura; registro idempotente pelo id da cobrança; consulta de confirmação antes de marcar como paga. Pix nunca se perde nem conta duas vezes (debate, proposta 3). |
| Chave Pix ou conta conectada do organizador mudou (chave Pix trocada) | Só até o fechamento (D-13.24): o organizador troca na tela mínima "Trocar chave Pix" (`alterar_recebedor_pix`; 1ª versão — D-13.7), que avisa antes do alerta a todos; a troca fica registrada no histórico. Depois do fechamento a troca é recusada. Nova versão da chave; todos os participantes recebem D06 na hora, com antes e depois mascarados; sem pausa de 24 h: o Pix já sai com a chave nova (D-13.27); botões "Confirmar com o Carlos no WhatsApp", "Está tudo certo" e "Algo estranho? Denunciar" (X20; vai à equipe do Cota Certa, com protocolo, fila X06 em versão mínima — D-10). Eventos `chave_pix_alterada`, `denuncia_aberta`. QRs gerados com a chave antiga deixam de ser mostrados. |
| Participante pagou na chave antiga durante a troca | O Pix aparece ao organizador em X14 para conferir: achado, confirma; não achado, marca "Não encontrei" (**Decidido: D-13.27**, L-29). |
| Nome do recebedor no Pix | D01/D02 mostram o nome cadastrado pelo organizador e sempre "Confira no seu banco se o nome do recebedor é este antes de confirmar"; a conferência real é a tela de confirmação do banco de quem paga (**Decidido: D-13.28**, L-56). |
| Participante paga em dinheiro na mão | O organizador marca como pago em D03 ("paga, em dinheiro", caso Dona Cida). Selo "Marcado como pago pelo organizador". |
| Taxa do AbacatePay | Nunca somada à cota. Paga pelo organizador ou descontada do orçamento dos jogos, declarada antes do aceite. |
| Texto proibido | Nunca "compre sua cota", "checkout", "o Cota Certa recebeu". Rodapé fixo: "O pagamento vai direto para o organizador. O Cota Certa não recebe nem guarda dinheiro." |

**Etapa concluída quando:** a cota está `pagamento informado` (simples) ou `paga` (automático), ou foi liberada por vencimento, com o evento correspondente no histórico.

---

## Etapa 5 — Organizador marca quem pagou

Telas: A06, D03 (T23 simples), X14 (confirmar pagos no prazo de 2 h, variante de D03 — D-10), D04 (T23 automático, beta), D05 (T24–T26, suposição), X15 (devoluções, versão mínima), F02.

**Objetivo.** Toda cota informada vira `paga` ou volta a pendente, e o grupo vê a lista de pagos (nome curto e quantidade). Só entra no jogo a cota com pagamento confirmado até o fim do prazo de 2 h após o fechamento (D-01).

**Gatilho.** Aviso "Confirme N pagamentos informados" (notificação do navegador onde houver, e o painel A06 — D-04) ou o organizador abre a aba Pessoas. No fechamento, o prazo de 2 h abre X14.

### Passos

1. **Organizador** → abre A06 → toca "Confirmar 3 pagamentos informados" → D03 (T23) → vê filtros (Todos / Informados / Reservados / Pagos / Divergentes) e, em cada item, valor e identificador para procurar no extrato do banco.
2. **Organizador** → confere o extrato do banco dele (fora do app) → toca "Confirmar" (um a um ou em lote) → backend: função `conciliar_pagamentos_manuais` muda as cotas para `paga` com selo "Marcado como pago pelo organizador" e data/hora; evento `pagamento_confirmado` (origem manual); o primeiro pagamento trava as regras (evento `regras_travadas`) → participante recebe notificação do navegador, onde houver (D-04), e vê o bilhete `paga` ("marcado como pago por Carlos A. Silva · 03/12 11:30"); a lista de pagos visível ao grupo é atualizada.
3. **Organizador** → toca "Não encontrei" → D03 → backend: cota volta para `reservada` (pendente) mantendo o prazo original da reserva (D-14.1, L-09); evento `pagamento_nao_localizado` → participante recebe aviso educado.
4. **Organizador** → marca como `divergente` quando o valor não bate → evento `pagamento_divergente` → participante é avisado (D-14.1, L-07).
5. **Organizador** → marca as próprias cotas → aparecem como `autodeclarada`.
6. **Organizador** → toca "Cobrar no grupo" → D05 → backend: monta mensagem editável ("22 de 40 cotas pagas. Faltam 18 cotas… link"); por padrão não cita quem não pagou; opção "Incluir lista de quem já pagou" → evento `cobranca_compartilhada` (suposição) → abre o WhatsApp; o grupo recebe.
7. **Prazo de 2 h após o fechamento (D-01)** → no horário de fechamento o organizador recebe o aviso e o painel abre X14 (variante de D03) com contagem regressiva até o fim do prazo (padrão 2 h, em configuração), pendentes e já confirmados → ele continua confirmando como nos passos 2–4; cada confirmação refaz a montagem candidata (Etapa 7) → ao fim do prazo, o que não estiver confirmado (`reservada`, `pagamento informado`, `divergente` e, no beta, "verificando") fica de fora; a reserva vence e a lista final de cotas fecha. Pagamento informado e não confirmado vira **pendência de verificação** do organizador em X14 (D-13.11, L-75): ele confere o extrato; Pix achado vira devolução que ele faz pelo banco e registra em X15 (versão mínima); não achado fica marcado "Não encontrei" → o titular vê na própria cota (F02) se entrou ou ficou de fora e a situação (em verificação, devolução pendente ou registrada, "Não encontrei"). Só o organizador faz esta etapa; o co-organizador não mexe em pagamentos (D-13.7).
8. **Modo automático (beta — D-07)** → esta etapa some. O organizador só acompanha D04 (pagos, aguardando, expirou, card "Saldo na sua conta AbacatePay R$ 775,00 − taxas") e age em exceções (devolução, pagamento em dinheiro). Botão "Lembrar quem falta" → D05.

```mermaid
sequenceDiagram
    actor P as Participante
    participant S as App/Supabase
    actor O as Organizador
    participant N as Avisos (navegador)/WhatsApp
    S->>N: aviso ao organizador, 3 pagamentos informados
    O->>S: abre Pessoas (D03)
    O->>O: confere extrato do banco, fora do app
    alt encontrou
        O->>S: Confirmar
        S->>S: cota paga, evento pagamento_confirmado, origem manual, regras travam no 1º
        S->>N: aviso ao participante
        S-->>P: bilhete pago
    else não encontrou
        O->>S: Não encontrei
        S->>S: cota volta a pendente, evento pagamento_nao_localizado
        S->>N: aviso educado ao participante
    else valor diferente
        O->>S: marca divergente
        S->>N: aviso ao participante
    end
    O->>S: Cobrar no grupo (D05)
    S-->>O: mensagem pronta sem expor quem não pagou
    O->>N: envia no grupo
    Note over S,O: fechamento, prazo de 2 h para confirmar (X14, D-01)
    O->>S: confirma os últimos pagos (X14)
    S->>S: refaz a montagem candidata a cada confirmação
    Note over S: fim do prazo
    S->>S: não confirmadas ficam de fora, reserva vence, lista final de cotas fecha
    S-->>P: entrou ou ficou de fora (F02)
    opt pendência de verificação (D-13.11)
        O->>O: confere o extrato
        alt achou o Pix
            O->>S: registra devolução feita pelo banco (X15)
        else não achou
            O->>S: marca Não encontrei
        end
    end
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Organizador não confirma ninguém | Cotas ficam em `pagamento informado` até o fim do prazo de 2 h após o fechamento; depois ficam de fora, a reserva vence e cada uma vira pendência de verificação: Pix achado no extrato vira devolução registrada em X15; não achado fica "Não encontrei" (D-13.11). O organizador não banca quem não pagou (D-01). Se nada foi confirmado, o dinheiro não compra nenhum jogo e o app só oferece o cancelamento (D-13.3). |
| Participante quer ver quem pagou | Vê nome curto e quantidade dos pagos. Nunca comprovante, telefone ou CPF. |
| Nomes de quem não pagou | Não vão para o grupo por padrão (decisão do debate). |
| Desistência antes do fechamento | Devolução até o fechamento. MVP: o organizador devolve pelo banco e marca a cota como reembolsada (X15, versão mínima — D-10; tela de desistência ainda não desenhada, L-30). Depois do MVP: o app prepara o reembolso pelo AbacatePay. Cota reembolsada não entra no rateio e volta a ficar livre (D-14.1). |
| Desistência depois do fechamento | Sem devolução (combinado do plano). Transferência permitida até o sorteio: o organizador troca o titular da cota em D03/D04 (`transferir_cota`), o app avisa os dois e registra `cota_transferida` no histórico; o acerto de dinheiro entre eles é fora do app; o prêmio vai para o titular no momento do sorteio (**Decidido: D-13.30**, L-30). |
| Organizador confirma por engano | "Desfazer confirmação" só até o fim do prazo de 2 h após o fechamento (D-01) e com evento visível (D-14.1, L-31). |
| Mudar combinados depois do 1º pagamento | Não pode: as regras não mudam depois do 1º pagamento. Antes dele, a mudança pede novo aceite e quem não aceita desiste com devolução; depois do fechamento não existe reaceite e vale a D-13.30 (D-14.4, L-32). |
| Chave Pix trocada durante a marcação de pagos | Até o fechamento: nova versão da chave, alerta D06 a todos na hora e evento no histórico, sem pausa de 24 h (D-13.27); pagamentos na chave antiga seguem conciliáveis só no destino original e aparecem ao organizador em X14 (achado, confirma; não achado, "Não encontrei" — D-13.27, L-29). Depois do fechamento (inclusive no prazo de 2 h): não pode trocar (D-13.24). |

**Etapa concluída quando:** ao fim do prazo de 2 h após o fechamento, toda cota está em `paga`, `reembolsada` ou liberada; o que não foi confirmado ficou de fora (D-01), a lista final de cotas está fechada e cada pagamento informado e não confirmado virou pendência de verificação do organizador, que termina em devolução registrada em X15 (Pix achado) ou em "Não encontrei" (D-13.11).

---

## Etapa 6 — Números: sugestões ou surpresinha

Telas: E01 (T27), E02 (T30), E03 (T31, suposição), F05 (T22, suposição).

**Objetivo.** Definir de onde vêm as dezenas: ranking das sugestões do grupo, surpresinha auditável ou escolha do organizador.

**Gatilho.** Cota `paga` no modo "Sugestões do grupo" libera E01. Nos outros modos, nada é pedido ao participante.

### Passos

1. **Participante pago** → abre E01 (T27) → escolhe até 6 dezenas na grade 01–60 → "Salvar minhas dezenas" → backend: grava `sugestao` (participante, dezenas) com RLS que impede qualquer outro usuário, inclusive o organizador, de ler antes do fechamento (D-14.1, L-33); evento `sugestao_salva` (sem as dezenas no evento público) → participante vê "Dezenas salvas. Dá para trocar até 30/12 às 18:00"; o card mostra só o agregado ("18 pessoas já sugeriram · 108 dezenas").
2. **Participante pago** → "Deixar no surpresinha" → grava a escolha → nenhum aviso.
3. **App/Supabase** (publicação, Etapa 1 passo 6 — D-13.12) → a semente secreta já foi gerada e o **hash da semente** publicado antes de qualquer sugestão; evento `semente_comprometida` → visível na Transparência desde a publicação.
4. **App/Supabase** (fechamento) → quem não sugeriu até o prazo entra no surpresinha; o ranking fecha sozinho (MVP) e, com as regras de montagem, é vinculado à semente comprometida (D-13.12); a candidata final é remontada com a mesma semente em `finalizar_conciliacao` (Etapa 7).
5. **App/Supabase** (depois do selo, manual ou automático — D-02) → revela a semente; evento `semente_revelada` → qualquer participante pode refazer o sorteio em F05 ("Igual ao jogo 03 da lista selada").
6. **Modo "Eu escolho"** → o organizador informa os jogos na aba "Manual" de E02, que só existe nesse modo (Etapa 7 — D-13.1).

```mermaid
sequenceDiagram
    actor P as Participante pago
    participant S as App/Supabase
    actor O as Organizador
    Note over S: publicação do bolão (D-13.12)
    S->>S: gera a semente secreta e publica o hash
    P->>S: até 6 dezenas (E01)
    S->>S: grava sugestão, oculta de todos até o fechamento
    S-->>P: salvas, troca até 30/12 18:00
    S-->>O: só o agregado, N pessoas e N dezenas
    Note over S: fechamento
    S->>S: ranking fecha, quem não sugeriu vai ao surpresinha
    S->>S: vincula ranking e regras à semente comprometida
    S->>S: monta e sela os jogos (Etapa 7)
    S->>S: revela a semente
    P->>S: refaz o sorteio na verificação (F05)
    S-->>P: mesmos jogos da lista selada
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Mais de 6 dezenas | E01 bloqueia: "Já tem 6…". |
| Participante não pago tenta sugerir | Bloqueado: só participante pago sugere. **Suposição:** quem pagar depois ainda pode sugerir até o fechamento. |
| Cota reembolsada depois de sugerir | A sugestão sai do ranking (D-14.1, L-34). |
| Ninguém sugeriu | Tudo vira surpresinha auditável. |
| Empate no ranking | Desempate pela semente comprometida (D-14.1, L-35). |
| Verificação não bate | F05 mostra a divergência; botão "Algo não bate? Avisar" abre denúncia à equipe do Cota Certa. |

**Etapa concluída quando:** o hash da semente está publicado desde a publicação do bolão (D-13.12), no fechamento as sugestões estão congeladas e vinculadas à semente e, após o selo, a semente está revelada.

---

## Etapa 7 — Fechamento: o app monta e sela os jogos

Telas: A06, X14 (prazo de 2 h), E02 (T30), E03 (T31, suposição), F04 (T38), X15 (devoluções, versão mínima). C05 (T17) e X16 só com o Passe ligado (desligado em 2026 — D-08).

**Objetivo.** Transformar o dinheiro efetivamente pago e confirmado em jogos, sem repetição, e selar a lista com código público antes do registro — pelo toque do organizador ou, se ele não tocar, automaticamente no horário limite (D-02).

**Gatilho.** Horário de fechamento (pg_cron) ou "Fechar e montar jogos" em A06 (liberado a partir do horário marcado).

### Passos

1. **App/Supabase** (pg_cron no horário) → função `fechar_bolao` trava a linha, muda `aberto` → `fechado`; fecha novas reservas; congela sugestões e vincula o ranking e as regras de montagem à semente comprometida na publicação (D-13.12); abre o prazo de confirmação de pagamentos (padrão 2 h, em configuração — D-01; campo `conciliacao_ate`, 20:00 no exemplo) sem derrubar ainda as pendências e fixa o horário limite do selo (`selo_limite_em`, padrão fechamento + 4 h = 22:00 no exemplo, em configuração; posterior a `conciliacao_ate` e anterior à abertura das lotéricas em 31/12 — D-02, D-13.2); evento `bolao_fechado` → participantes veem o aviso (página do bolão e notificação do navegador onde houver — D-04); convite passa a mostrar "fechado".
2. **App/Supabase** → função `montar_jogos` monta os jogos sozinha com o formato escolhido na criação (D-02) e com as cotas já confirmadas: "Só de 6", "Equilibrado" (alguns de 7 ou 8 e o resto de 6) ou "Concentrado" (poucos jogos grandes); no modo "Eu escolho", os jogos do organizador. Preço de um jogo de n dezenas = C(n,6) × R$ 6,00. A sobra vira jogos de 6 até não caber; o resto fica no caixa e aparece no rateio. Regra: dois jogos nunca têm 6 ou mais dezenas em comum. Dezenas do ranking entram primeiro; o resto vem do surpresinha com a semente comprometida. Soma só cotas `paga` (e autodeclaradas, ver L-36). Essa montagem é candidata, sem selo.
3. **Organizador** → durante o prazo de 2 h, confirma os últimos pagamentos em X14 (Etapa 5, passo 7) → a cada confirmação, a montagem candidata é refeita com o novo total.
4. **App/Supabase** (fim do prazo de 2 h, tarefa agendada no `conciliacao_ate`) → função `finalizar_conciliacao` (o bolão continua `fechado`): o que não foi confirmado fica de fora, a reserva vence e a lista final de cotas fecha (D-01); pagamento informado e não confirmado passa ao estado `verificacao_pendente` (evento `verificacao_pendente_aberta` — D-13.11); a candidata final é remontada com a mesma semente (D-13.12) e usa só esse dinheiro (36 cotas, 90000 centavos) → organizador recebe "seus jogos estão prontos, revise e sele; selo automático às 22:00".
   - **Zero jogos (D-13.3, L-12):** se o dinheiro confirmado não compra nenhum jogo, o app não sela — nem pelo toque nem automaticamente — e oferece só "Cancelar bolão" com devolução registrada em X15.
5. **Organizador** → E02 (T30) → revisa "Pago 36 cotas · R$ 900,00", "150 jogos de 6 dezenas · sobra R$ 0,00 · 42 dezenas sugeridas usadas", a faixa "Selo automático às 22:00" (D-13.16) e os primeiros jogos. A montagem usa o formato da criação, que E02 só mostra e revisa, sem trocar (D-13.1); no modo "Eu escolho", ele informa os jogos na aba "Manual". A revisão serve para pegar erros antes do selo (D-02).
   - **Cancelar (D-13.3, L-16):** até o selo, inclusive durante o prazo de 2 h, o organizador pode cancelar com motivo obrigatório (`cancelar_bolao`); as devoluções são registradas em X15 e todos são avisados. Depois do selo, só se nenhuma aposta foi registrada.
6. **Organizador** → toca "Selar" (em qualquer momento entre o fim do prazo e o limite; 20:04 no exemplo) ("Selar lista e avisar o grupo") → E02 → backend: função `selar_lista` grava `jogo` (número, dezenas, volante), calcula o hash da lista e gera o código público (`A3F9-77C2`), data e hora; muda `fechado` → `montado` (`montado` = montado e selado — D-02); revela a semente; evento `lista_selada` com o hash e a origem (manual); o ponto final do histórico recebe carimbo de tempo externo → E03 mostra código, "Ninguém, nem o organizador, troca um jogo sem que todos vejam"; aviso a todos (página e notificação do navegador); mensagem pronta para o grupo com o código.
7. **App/Supabase** (pg_cron no horário limite do selo, 22:00 no exemplo — D-13.2) → se o organizador não tocou "Selar" e há pelo menos um jogo, executa `selar_lista` sozinho com a montagem final; evento `lista_selada` com origem automática → avisa todos e deixa a mensagem pronta para o organizador postar no grupo (D-02, D-04).
8. **Passe do bolão** → **desligado em 2026 (D-08)**: o selo não consulta o Passe nos bolões da Virada. Quando estiver ligado: o Passe bloqueia só o selo, nunca a reserva (D-06); se não estiver pago no horário limite, o app sela mesmo assim e o Passe vira pendência do organizador, que não cria outro bolão até pagar; a pendência fica no histórico (D-09) como estado `pendente_organizador` da compra ligada ao bolão, com evento `passe_pendente` (D-13.13); o bloqueio vale também para estorno depois do selo e impede publicar rascunhos já criados, sem afetar participantes (D-13.14).
9. **Organizador** → toca "Avisar o grupo no WhatsApp" → E03 → grupo recebe o código.
10. **Participante** → abre F04 (T38) ou F05 → vê "Jogos selados · A3F9-77C2" e pode verificar.

```mermaid
sequenceDiagram
    participant S as App/Supabase
    actor O as Organizador
    actor P as Participante
    participant N as Avisos (navegador)/WhatsApp
    participant TS as Carimbo de tempo externo
    Note over S: 30/12 18:00 pg_cron
    S->>S: fechar_bolao, aberto para fechado, abre prazo de 2 h (D-01)
    S->>N: aviso a todos, bolão fechado
    S->>S: vincula ranking e regras à semente da publicação, monta com o formato da criação (D-02, D-13.12)
    loop durante o prazo de 2 h
        O->>S: confirma pagos (X14)
        S->>S: refaz a montagem candidata
    end
    Note over S: fim do prazo de 2 h
    S->>S: finalizar_conciliacao, não confirmadas ficam de fora, verificacao_pendente
    S->>S: remonta a candidata final com a mesma semente
    S->>N: aviso ao organizador, selo automático às 22:00
    alt dinheiro não compra nenhum jogo (D-13.3)
        S-->>O: não sela, oferece só cancelar com devolução (X15)
    else organizador sela
        O->>S: revisa (E02) e toca Selar, ex. 20:04
        S->>S: selar_lista, origem manual
    else 22:00 sem toque
        S->>S: selar_lista automático, origem automática (D-02)
    end
    Note over S: Passe desligado em 2026 (D-08). Ligado e não pago, sela mesmo assim e vira pendência (D-09)
    S->>S: grava jogos, hash, código A3F9-77C2, fechado para montado
    S->>S: revela semente, evento lista_selada
    S->>TS: carimbo do ponto final do histórico
    S->>N: aviso a todos com o código
    O->>N: envia código no grupo
    P->>S: abre Transparência e verificação (F04, F05)
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Nem todas as cotas foram pagas | Bolão elástico: o número de jogos é refeito com o dinheiro pago e mostrado a todos. Cota não vendida não vira prejuízo do organizador. |
| Cotas em `pagamento informado` ou `divergente` no fechamento (simples) | O organizador tem o prazo de 2 h (configuração) para confirmar em X14. Ao fim do prazo, o que não foi confirmado fica de fora e a reserva vence (D-01); o informado vira `verificacao_pendente`: Pix achado no extrato vira devolução registrada em X15, não achado fica "Não encontrei" (D-13.11). |
| Pagamentos em "verificando" no fechamento (automático, beta) | Entram se a confirmação chegar dentro do prazo de 2 h; senão ficam de fora como os demais (D-01). |
| Pix identificado depois do fim do prazo | Não reabre a lista final; a cota fica de fora e o organizador devolve e registra (D-01). |
| Dinheiro pago não compra nem um jogo | O app não sela (nem o selo automático) e oferece só o cancelamento com devolução fora do app, registrada em X15 (D-13.3). |
| Organizador quer cancelar | Até o selo, inclusive durante o prazo de 2 h: motivo obrigatório, devoluções em X15, todos avisados. Depois do selo, só se nenhuma aposta foi registrada (D-13.3). O co-organizador não cancela (D-13.7). |
| Organizador não fecha nem sela | O fechamento é automático. Se ele não tocar "Selar" até o horário limite (padrão fechamento + 4 h, 22:00 no exemplo — D-13.2), o app sela sozinho e avisa todos (D-02). |
| Organizador quer trocar o formato na revisão | Não na 1ª versão: E02 só mostra e revisa o formato escolhido em B05 (D-13.1). |
| Passe exigido e não pago | Desligado em 2026 (D-08). Quando ligado: bloqueia só o selo até o pagamento (D-06); no horário limite sela mesmo assim e o Passe vira pendência do organizador, que não cria outro bolão até pagar (D-09). |
| Taxa do AbacatePay descontada do orçamento (beta — D-07) | O valor disponível para jogos é o pago menos as taxas declaradas (L-05). |
| Formato com jogos de 7+ | Texto obrigatório: a chance de sena por real é a mesma em qualquer formato; nunca "aumenta a chance". |
| Alteração depois de selada | Qualquer mudança gera evento visível a todos ("corrigido"). Não há edição silenciosa. |
| Bolão CAIXA | 2027 (D-03): fluxo próprio, com cotas fixas da lotérica e sem montagem elástica. Fora da 1ª versão. |

**Etapa concluída quando:** o prazo de 2 h terminou, a lista final de cotas está fechada, o bolão está em `montado` (selado pelo organizador ou automaticamente no limite), a lista tem hash e código público, a semente foi revelada, o carimbo de tempo foi obtido e todos foram avisados.

---

## Etapa 8 — Registrar na lotérica (fora do app)

Telas: E03, E04 (T32), E05 (T33), E06 (T34), X17 (declarar jogos não registrados — D-05, D-10), X15 (devoluções, versão mínima), A05 (dica de prazo).

**Objetivo.** O organizador transcreve todos os jogos selados sem erro no canal oficial e confere o valor pago com o valor esperado.

**Gatilho.** "Ir para a folha da lotérica" em E03, ou o QR do PDF.

**Co-organizador (D-13.22).** Vê a folha (E04–E06) só leitura e pode baixar o PDF para ajudar a registrar, e tira as fotos (F03, Etapa 9). Não marca jogos, não declara jogos não registrados (X17) e não conclui o registro: os passos 2–3, 6 e 7 são só do organizador.

### Passos

1. **Organizador** → escolhe onde vai registrar → E04/E05/E06 → backend: divide os jogos pelos limites de cada canal (volantes) a partir da configuração → mostra a folha certa.
2. **Organizador** → aba **Volante** (E04/T32) → copia o desenho de cada jogo na grade 01–60 → toca "Marquei no volante" → backend: grava `jogo.registrado_em`; evento `jogo_marcado` → progresso "Registrados x de 150".
3. **Organizador** → aba **Digitação** (E05/T33) → um jogo por tela, números grandes, "Ler em voz alta" (TTS) para ditar ao atendente ou "Copiar" para o app Loterias CAIXA; tela sempre acesa → "Registrei este jogo" (com "Desfazer") → mesmo registro do passo 2.
4. **Organizador** → aba **PDF** (E06/T34) → baixa a folha A4 com todos os jogos, volante, caixa "registrado", coluna "Nº no bilhete", total esperado (150 × R$ 6,00 = R$ 900,00) e QR do checklist → leva impresso ou no aparelho à lotérica. **Lotérica sem internet (D-13.9):** o PDF baixado antes é o plano B oficial; a folha mostra "Abra a folha antes de sair de casa" e guarda os jogos no navegador para E04/E05 funcionarem sem rede.
5. **Lotérica/Caixa** → registra as apostas e cobra → fora do app.
6. **Organizador** → digita o valor que pagou na lotérica → tela no fim de E04/E05 (não desenhada — D-14.1, L-37) → backend: compara com o esperado; se diferente, lista os jogos não marcados; quando tudo bate, função `concluir_registro` muda `montado` → `registrado`; evento `registro_concluido` (valor pago, valor esperado) → participantes recebem o aviso (página do bolão e notificação do navegador onde houver — D-04) e veem na Transparência "150 de 150 jogos registrados"; bilhetes passam a `registrada`.
7. **Registro incompleto até 31/12 22:00 (D-05)** → o organizador abre X17 e declara quais jogos selados não foram registrados, confirmando o conjunto efetivamente registrado → backend: `concluir_registro` valida a partição (cada jogo selado é registrado ou não registrado, sem duplicidade) e o horário do servidor antes do sorteio; na mesma transação calcula a devolução proporcional de cada cota (centavos pelo maior resto, desempate pelo número da cota, soma fechando exatamente com o total devido — D-13.5) e grava no histórico `jogos_nao_registrados_declarados` e `devolucao_proporcional_calculada`; muda `montado` → `registrado` → todos veem em F04 quais jogos valem e quais foram excluídos; cada titular vê o valor da sua devolução em F02. O prêmio vale só para os jogos registrados. O organizador devolve pelo banco e registra cada envio em X15.
8. **Bolão parado em `montado` (D-13.4)** → **App/Supabase** (pg_cron) → a partir de 31/12 12:00, se o bolão segue em `montado`, avisa o organizador e o co-organizador (página, painel e notificação do navegador onde houver) para registrar ou declarar; às 20:00 alerta a equipe do Cota Certa → se chegar ao sorteio sem registro nem declaração, a transição `marcar_registro_nao_declarado` grava `bolao.registro_nao_declarado_em` (o bolão continua em `montado`, sem estado novo): o rateio fica bloqueado e a Transparência mostra "registro não declarado" a todos.
9. **Modo Bolão CAIXA (2027 — D-03)** → a lotérica emite um recibo por cota → o organizador associa cada recibo a um participante (tela não desenhada, L-03) → bilhete do participante mostra o número do recibo. Fora da 1ª versão.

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
        S-->>P: aviso, 150 de 150 registrados
    else valor diferente
        S-->>O: lista dos jogos não marcados
    else não registrou tudo até 31/12 22:00 (D-05)
        O->>S: declara os jogos não registrados (X17)
        S->>S: devolução proporcional calculada e registrada antes do sorteio
        S->>S: concluir_registro, montado para registrado
        S-->>P: jogos que valem, jogos excluídos e devolução de cada cota
        O->>S: registra as devoluções feitas pelo banco (X15)
    end
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Jogo registrado errado | O organizador informa os números que saíram no bilhete. O jogo real passa a valer, marcado "corrigido"; evento `jogo_corrigido`; todos são avisados. A conferência (Etapa 10) usa o bilhete real. |
| Não conseguiu registrar tudo até 31/12 22:00 | O organizador declara em X17 os jogos não registrados; o prêmio vale só para os registrados; a devolução proporcional de cada cota é calculada e registrada no histórico antes do sorteio, e o bolão vai a `registrado` (D-05). O organizador devolve fora do app e registra em X15. Na conferência os jogos de fora aparecem como "teria acertado, mas não foi registrado". |
| Valor cobrado diferente do esperado | O app mostra quais jogos não foram marcados. |
| Registro pelo app Loterias CAIXA | "Copiar números" em E05. Prêmios até R$ 2.428,80 de apostas digitais podem chegar por Pix (segundo a imprensa). |
| Prazo | A partir de 28/12, dica "registre até 30/12". Em 31/12, com o bolão ainda em `montado`: avisos ao organizador e ao co-organizador a partir das 12:00 e alerta à equipe às 20:00 (D-13.4). Outros lembretes por data, pela configuração e pelos canais da D-04 (D-14.1, L-38). |
| Nada registrado nem declarado até o sorteio | `marcar_registro_nao_declarado` grava `bolao.registro_nao_declarado_em`; o bolão fica em `montado`, o rateio é bloqueado e todos veem "registro não declarado" (D-13.4). |
| Lotérica sem internet | Plano B oficial: PDF da folha (E06) baixado antes. E04/E05 só funcionam sem rede se a folha foi aberta antes de sair de casa (D-13.9). |
| Robô para registrar | Não existe e não será feito (sem API pública; caso "Unindo Sonhos"). |

**Etapa concluída quando:** todos os jogos selados estão marcados como registrados (ou corrigidos, ou declarados não registrados em X17 com devolução proporcional registrada antes do sorteio — D-05), o valor pago foi conferido e o bolão está em `registrado`.

---

## Etapa 9 — Fotos dos bilhetes: a prova

Telas: F03 (T36–T37, suposição), F04 (T38), F05, G01.

**Objetivo.** Ter fotos de todos os bilhetes, com hash e horário do servidor, antes das 22:00 de 31/12.

**Gatilho.** Registro concluído (ou em andamento); o organizador toca a câmera em F04/E03.

### Passos

1. **Organizador** (ou co-organizador, que pode fotografar — D-13.7) → abre F03 na Web → seletor do navegador, que aceita **câmera ou galeria** ("Foto 7 de 30", "faltam 12h18"; moldura onde o navegador permitir); em 2026 não se promete "só câmera" e não há câmera nativa do app, que só sai nas lojas depois da Virada (D-12, D-13.8) → tira ou escolhe a foto → o navegador calcula o SHA-256 da imagem no aparelho e envia ao Storage.
2. **App/Supabase** → Edge Function recalcula o hash do arquivo recebido, grava `bilhete` (foto, hash, horário de recebimento no servidor — que é o que vale —, origem em `bilhete.origem_captura` quando o navegador informar, jogos cobertos, autor — D-13.8); evento `foto_publicada` no histórico encadeado; o ponto final do histórico recebe carimbo de tempo externo → participantes veem na Transparência (F04/T38) "30 fotos publicadas, antes do encerramento", com o código de controle do bilhete **borrado** para participantes.
3. **App/Supabase** (pg_cron, 31/12 12:00) → sem fotos → participantes ganham o botão "Cobrar o organizador" (`cobrar_fotos_organizador`, evento `fotos_cobradas`); aviso ao organizador e depois ao co-organizador (página do bolão e notificação do navegador onde houver — D-04).
4. **Participante** → vê fotos e linha do tempo em F04 → "Ver histórico completo" ou "Algo não bate? Avisar" → denúncia à equipe do Cota Certa (X20), com protocolo, sem passar pelo organizador (debate, proposta 7); evento `denuncia_aberta` → equipe trata na fila X06 (versão mínima — D-10).
5. **Leitura automática** (depois do MVP; depende do app nativo, depois da Virada — D-12) → ML Kit lê os números da foto e compara com os jogos selados; só divergências vão ao organizador.

```mermaid
sequenceDiagram
    actor O as Organizador ou co-organizador
    participant S as App/Supabase
    participant TS as Carimbo de tempo externo
    actor P as Participante
    participant N as Avisos (navegador)
    O->>S: foto pela câmera ou galeria do navegador com hash local (F03 na Web, D-13.8)
    S->>S: recalcula hash, grava bilhete com horário do servidor e origem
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
| Foto atrasada (depois das 22:00 de 31/12, antes do sorteio) | Aceita com selo amarelo "depois do encerramento"; vermelho só depois do sorteio (D-14.1, L-39). |
| Foto depois do sorteio | Aceita, com selo vermelho permanente. |
| Organizador sem fotos às 12:00 de 31/12 | Botão "Cobrar o organizador"; co-organizador pode enviar. |
| Foto de galeria em vez de câmera | Aceita (D-13.8, L-40 decidida). O seletor do navegador oferece câmera ou galeria; a origem é marcada em `bilhete.origem_captura` quando o navegador informar, e vale o horário de recebimento no servidor, com hash e carimbo de tempo. Em 2026 não se promete "só câmera". |
| Upload falha (sem internet na lotérica) | A página guarda a foto e o hash local e envia quando a rede voltar, **só com a aba aberta**; vale o horário do servidor (D-13.9, L-41 decidida). A tela pede para manter a aba aberta. |
| Co-organizador fotografa | Pode: é uma das duas coisas que o co-organizador mínimo faz, além de ser contato de reserva (D-13.7). |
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
3. **Participante** → abre F01 (carteira) → F02 → vê cota, titular, valor, participação (1/36 = 2,78%), jogos do bolão (todos), código da lista selada, fotos, resultado, se entrou ou ficou de fora no fim do prazo de 2 h (D-01) e a devolução proporcional, se houver jogos não registrados (D-05); no Bolão CAIXA (2027 — D-03), o número do recibo oficial.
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
| Verificação de cota não paga | F05 mostra "reservada, não válida até o pagamento" (D-14.1, L-42). |
| Verificação de cota liberada ou reembolsada | "Esta cota não está ativa" (D-14.1, L-42). |
| Código de verificação adivinhado | Código com entropia suficiente e limite de consultas (D-14.1, L-24). |
| Cota dividida | Nome da outra pessoa aparece; prêmio vai para o titular. |
| Participante só na Web (caso padrão em 2026 — D-12) | Bilhete acessível pelo link do bolão após login por telefone. Avisos pela página do bolão, notificação do navegador onde houver e mensagens prontas no grupo (D-04). |

**Concluído quando:** o bilhete termina em `recebido` (ou o bolão é encerrado sem prêmio, L-15).

---

## Etapa 10 — Resultado: o app confere sozinho

Telas: G01 (T40), G02 (T41), F04, F02.

**Objetivo.** Conferir todos os jogos de todos os bolões assim que o resultado sair, marcar provisório até a confirmação e avisar todos.

**Gatilho.** pg_cron no horário do sorteio (01/01 11:00) em diante; ou entrada manual da equipe.

### Passos

1. **App/Supabase** → na manhã do sorteio, G01: contagem regressiva e checklist (150 jogos registrados, lista selada, 30 fotos com hash, 36 cotas pagas) → aviso "Hoje é o dia" (notificação do navegador onde houver; mensagem pronta para o grupo — D-04).
2. **App/Supabase** (pg_cron) → consulta a API de resultados (Caixa; API comunitária como segunda fonte) → grava `resultado` com dezenas e valores por faixa, estado "provisório"; evento `resultado_provisorio`.
3. **App/Supabase** → confere todos os jogos de todos os bolões: para um jogo de n dezenas com k acertos, gera C(k,j)·C(n−k,6−j) prêmios de j acertos (jogo de 8 com 5 acertos = 3 quinas e 15 quadras); jogo corrigido usa o bilhete real; jogo declarado não registrado (X17) não conta para prêmio e aparece como "teria acertado, mas não foi registrado" (D-05) → G02 com "Provisório · aguardando confirmação".
4. **Equipe do Cota Certa** → entrada manual com dupla confirmação (duas pessoas) em X09 (1ª versão — D-10), uma vez para todos os bolões → backend: se bate com a API, resultado vira "oficial"; função `aplicar_resultado` muda `registrado` → `sorteado` em cada bolão; evento `resultado_oficial` → G02 "Resultado oficial · conferido às 11:17".
5. **App/Supabase** → aviso a todos pela página e notificação do navegador onde houver ("O bolão foi premiado! 1 quina · 3 quadras" ou resultado sem prêmio) e mensagem pronta para o grupo (D-04) → bilhetes premiados passam a `premiada`.
6. **Organizador** → "Avisar o grupo" → WhatsApp → grupo recebe.

```mermaid
sequenceDiagram
    participant S as App/Supabase
    participant R as API de resultados
    actor E as Equipe do Cota Certa
    actor P as Participante
    actor O as Organizador
    participant N as Avisos (navegador)/WhatsApp
    Note over S: 01/01 manhã, contagem (G01)
    S->>R: consulta resultado
    R-->>S: dezenas e faixas
    S->>S: grava provisório, confere os jogos, prêmio só dos registrados (D-05)
    S-->>P: G02 provisório
    E->>S: entrada manual, 1ª confirmação (X09)
    E->>S: entrada manual, 2ª confirmação (X09)
    alt API e manual iguais
        S->>S: resultado oficial, registrado para sorteado
        S->>N: aviso a todos, premiado ou não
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
| Resultado provisório diferente do oficial | Conferência refeita com o oficial; evento `resultado_corrigido`; avisos de correção. Aviso de prêmio só depois do oficial (D-14.1, L-43). |
| API e manual divergem | Mantém o provisório e escala para a equipe (D-14.1, L-43). |
| Bolão que não chegou a `registrado` | Pela D-05, o registro incompleto é declarado em X17 antes do sorteio e o bolão vai a `registrado` com os jogos que valem. Bolão que nem isso fez antes do sorteio: `marcar_registro_nao_declarado` grava `bolao.registro_nao_declarado_em`, o bolão continua em `montado`, o rateio fica bloqueado e todos veem "registro não declarado" (D-13.4). |
| Bolão sem prêmio | G02 sem destaque dourado e caminho direto para encerrado após o resultado oficial (D-14.1, L-15). |
| Valores por faixa ainda não publicados | Rateio fica "Estimado" com `R$ [oficial]` até a Caixa divulgar. |

**Etapa concluída quando:** o resultado está "oficial", todos os jogos foram conferidos, o bolão está em `sorteado` e todos foram avisados.

---

## Etapa 11 — Rateio: de onde vem cada centavo

Telas: G03 (T43), G02, T47 (sem correspondência no canvas; identificada no `planejamento/produto-ux.md` no plano de implementação — D-14.1, L-44).

**Objetivo.** Mostrar a conta completa (bruto por faixa, IR, líquido, valor por cota) e fechar ao centavo com o valor líquido realmente recebido. O app não calcula o IR por conta própria: o rateio final usa o líquido que o organizador informa ter recebido (a Caixa já retém o imposto na fonte); antes disso, só uma estimativa (bruto menos 30%), marcada "estimativa". Detalhes fiscais (isenção, unidade de incidência) ficam com o contador e não bloqueiam o app (D-13.25).

**Gatilho.** Bolão `sorteado` e premiado.

### Passos

1. **App/Supabase** → com os valores oficiais por faixa e só os prêmios dos jogos registrados (D-05), calcula o rateio **estimado**: bruto, IR estimado de 30% (alíquota da configuração), líquido estimado, valor por cota pelo método do maior resto (soma fecha com o líquido), tudo com o rótulo "estimativa" (D-13.25) → G03 chip "Estimado"/"Oficial" → todos veem.
2. **Organizador** → resgata o prêmio na Caixa (fora do app; a Caixa retém o IR na fonte) → informa em G03 o valor líquido recebido da Caixa e anexa o comprovante; esse líquido é a base do rateio final (D-13.25) → backend: grava `rateio` com valor recebido e comprovante (valor e comprovante visíveis ao grupo, com dados bancários mascarados — D-14.1, L-45); se diferente do calculado, exige explicação textual, visível a todos.
3. **Organizador** → toca "Confirmar rateio" → função `confirmar_rateio` muda `sorteado` → `rateado`; divide o líquido informado e grava a parte de cada cota (só cotas pagas e não reembolsadas no fechamento), paga ao titular da cota no momento do sorteio (D-13.30); centavos pelo maior resto, desempate pelo número da cota, sem sobra de arredondamento (D-13.21, D-13.26); evento `rateio_confirmado`; começa a contar o prazo de 5 dias do prêmio pendente (D-13.29) → chip "Recebido"; participantes recebem aviso com a própria parte (G05), pela página e notificação do navegador onde houver (D-04).
4. **App/Supabase** → prêmio acima do limite de resgate em lotérica → abre o guia: guardar o bilhete original, resgate em agência, prazo de 90 dias, consultar contador sobre o repasse.
5. **Bolão CAIXA (2027 — D-03)** → etapas 11 e 12 somem para o organizador: cada um resgata o próprio recibo com IR retido.

```mermaid
sequenceDiagram
    participant S as App/Supabase
    actor O as Organizador
    participant L as Caixa
    actor P as Participante
    participant N as Avisos (navegador)
    S->>S: estimativa com faixas oficiais, bruto menos 30 por cento, maior resto
    S-->>P: G03 com rótulo estimativa
    O->>L: resgata o prêmio, fora do app
    L-->>O: valor líquido, IR retido na fonte
    O->>S: líquido recebido e comprovante (G03)
    alt diferente do calculado
        S-->>O: pede explicação visível a todos
    end
    O->>S: Confirmar rateio
    S->>S: confirmar_rateio sobre o líquido informado, sorteado para rateado
    S->>N: aviso com a parte de cada um
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Valor recebido diferente do calculado | O organizador explica e todos veem. Vale o líquido informado (D-13.25). |
| IR: isenção ou unidade de incidência | O app não calcula o IR; detalhes fiscais ficam com o contador e não bloqueiam o rateio (**Decidido: D-13.25**). |
| Cota transferida antes do sorteio | A parte vai ao titular no momento do sorteio (D-13.30). |
| Método de arredondamento | Maior resto, desempate pelo número da cota, soma fechando com o líquido (**Decidido: D-13.21**); combinados, G03/T43 e Termo de Rateio dizem "centavos pelo maior resto, desempate pelo número da cota", no lugar do truncamento do documento jurídico (**Decidido: D-13.26**, L-46). A devolução proporcional da D-05 já tem método: centavos pelo maior resto, desempate pelo número da cota, soma fechando exatamente com o total devido (D-13.5). |
| Registro não declarado | Bolão que chegou ao sorteio em `montado`, sem registro nem declaração, não tem rateio: fica bloqueado e todos veem "registro não declarado" (D-13.4). |
| Prêmio pequeno | Divide sempre; a votação opcional fica fora do MVP (D-14.1, L-47). |
| Termo de Rateio | Aceito por todos antes do sorteio, junto com os combinados na reserva, com versão e hash (D-14.1, L-48). |
| Organizador não informa o valor | Entra na regra de "organizador some" (Etapa 12). |
| Repasse alto e CPF | CPF nunca na reserva; opcional no Termo e exigido só para repasse alto. |

**Etapa concluída quando:** o bolão está em `rateado`, com o líquido recebido informado, comprovante e parte de cada cota gravados, e todos avisados.

---

## Etapa 12 — Organizador paga os prêmios (fora do app)

Telas: G04 (T45), G05 (T44), G06 (T46, suposição), D05. Dossiê em PDF (X19) e "Repetir este bolão" (X18) depois da 1ª versão (D-10).

**Objetivo.** Cada cota premiada termina em "prêmio recebido", confirmado pelo próprio dono.

**Gatilho.** Bolão `rateado`.

### Passos

1. **Organizador** → G04 (T45) → abas A pagar / Enviados / Confirmados → em cada item, chave Pix do participante e valor → "Copiar chave" e "Copiar valor" → paga pelo banco dele (fora do app).
2. **Organizador** → "Marcar como pago · anexar comprovante" → backend: cota passa a `prêmio enviado`; evento `premio_enviado` → participante recebe aviso (página e notificação do navegador onde houver — D-04); G05 mostra "Carlos enviou sua parte · comprovante" e "Confirme que recebeu"; G04 mostra "Aguardando Bruno tocar em Recebi".
3. **Participante** sem chave Pix → organizador toca "Pedir chave no WhatsApp" → mensagem pronta → participante informa a chave no bilhete, visível só ao organizador e ao próprio (D-14.1, L-49).
4. **Participante** → toca "Recebi" em G05 → cota `recebido`; evento `premio_recebido` → organizador vê em "Confirmados"; "Ciclo encerrado. Obrigado por confiar!".
5. **App/Supabase** → quando todas as cotas premiadas estão `recebido`, função `encerrar_bolao` muda `rateado` → `encerrado` (D-14.1, L-17); evento `bolao_encerrado` → G06: resumo; dossiê em PDF (X19) e "Repetir este bolão" (X18) depois da 1ª versão (D-10).
6. **App/Supabase** (pg_cron) → 5 dias sem envio, contados do rateio confirmado (estado `rateado` — D-13.29) → participantes veem "prêmio pendente", botão de cobrar, contato do co-organizador (que só recebe o aviso e serve de contato; não paga nem confirma prêmio — D-13.29) e o dossiê em PDF (combinados, pagos, jogos selados, fotos com horário, rateio, histórico; PDF depois da 1ª versão — D-10; até lá, o histórico na Transparência). O app diz claramente que não obriga ninguém a pagar.

```mermaid
sequenceDiagram
    actor O as Organizador
    participant S as App/Supabase
    participant B as Banco do organizador
    actor P as Participante
    participant N as Avisos (navegador)/WhatsApp
    O->>S: abre Pagar os prêmios (G04)
    alt participante sem chave
        O->>N: Pedir chave no WhatsApp
        P->>S: informa a chave Pix
    end
    O->>B: Pix da parte do participante, fora do app
    O->>S: Marcar como pago e anexar comprovante
    S->>S: cota em prêmio enviado
    S->>N: aviso ao participante
    alt recebeu
        P->>S: Recebi (G05)
        S->>S: cota recebido
    else não recebeu
        P->>S: Não recebi
        S-->>O: aviso de contestação
    end
    Note over S: todas recebidas
    S->>S: encerrar_bolao, rateado para encerrado
    Note over S: 5 dias sem envio desde o rateado
    S-->>P: prêmio pendente, cobrar, co-organizador, histórico (dossiê PDF depois, D-10)
```

### Caminhos alternativos e erros

| Caso | Resposta do sistema |
|---|---|
| Organizador some | Depois de 5 dias contados do `rateado` (D-13.29): "prêmio pendente", cobrar, contato do co-organizador (só aviso e contato — D-13.29), dossiê em PDF (depois da 1ª versão — D-10). O app não obriga ninguém a pagar e diz isso. Bloqueio do organizador só depois de triagem humana. |
| "Não recebi" | Rodapé: "O Cota Certa registra tudo, mas não decide disputas entre participantes." Abre registro visível ao organizador e protocolo opcional à equipe (X20, fila X06 mínima); o app não decide (D-14.1, L-50). |
| Participante nunca toca "Recebi" | Encerra automaticamente após N dias (configuração) com o comprovante anexado, marcado "não confirmado pelo participante" (D-14.1, L-17). |
| Prêmio ainda não resgatado em 90 dias | Guia de prazo na Etapa 11. Lembretes antes do prazo, pela configuração de lembretes por data (D-14.1, L-38). |
| Pagamento automático dos prêmios | Não existe: exigiria permissão de saque na chave do organizador. |
| Reputação no convite | T12 mostra "organizou 3 bolões, prêmios pagos", mas o debate decidiu só gravar eventos em 2026, sem selo (L-51). |
| Repetir este bolão | Depois da 1ª versão (X18 — D-10). Abre B01 com dados copiados. |

**Etapa concluída quando:** todas as cotas premiadas estão `recebido` (ou a regra de L-17 se aplicou) e o bolão está em `encerrado` com o histórico disponível (dossiê em PDF depois da 1ª versão — D-10).

---

## Jornadas

### Jornada 1 — Carlos, o organizador, do começo ao fim

Em 26/12 Carlos abre `cotacerta.app` no navegador do celular (em 2026 só há a Web — D-12), entra com o celular (A03–A04) e cria o Bolão da Firma 2026 (B01). Escolhe cota de R$ 25, 40 cotas, até 4 por pessoa (B02). Fica no modo simples (o da 1ª versão — D-07), informa a chave Pix e vê "recebe Carlos A. Silva"; fechamento 30/12 18:00 (B03). Aceita os combinados, deixa "Sugestões do grupo", o formato "Só de 6" e "Bolão entre amigos" (único tipo em 2026 — D-03) (B05) e publica (B06). Toca "Enviar no WhatsApp" e posta no grupo do RH (C01). O bolão passa de 3 participantes e nada é cobrado: o Passe está desligado na Virada 2026 (D-08), e a reserva de ninguém é bloqueada (D-06). Durante os dias seguintes vê no painel (e na notificação do navegador, quando permitiu) os "pagamentos informados", abre o extrato e confirma em lote (D03); para quem não achou, toca "Não encontrei". Usa "Cobrar no grupo" (D05) sem expor ninguém. Às 18:00 de 30/12 o bolão fecha e o app monta os jogos sozinho com "Só de 6" (D-02). Até as 20:00 Carlos confirma em X14 os últimos Pix que caíram em cima da hora; os informados que ele não achou ficam de fora e, de um deles que pagou tarde demais, ele devolve pelo banco e registra a devolução (X15) (D-01). Fecham 36 cotas pagas, R$ 900,00. Ele revisa (E02), que mostra "Selo automático às 22:00" (D-13.2), toca "Selar" às 20:04 — se esquecesse, o app selaria sozinho às 22:00 (D-02) — e posta no grupo a mensagem pronta com o código `A3F9-77C2` (E03). Na noite de 30/12 abre a folha e baixa o PDF (E06), seguindo o aviso "abra a folha antes de sair de casa" (D-13.9). Em 31/12 de manhã vai à lotérica com o PDF, dita os jogos com a tela acesa (E05), informa R$ 900,00 pagos e o bolão vira `registrado`. Fotografa 30 bilhetes antes das 10h pela câmera do navegador (F03; a galeria também seria aceita — D-13.8); a co-organizadora Ana poderia fotografar por ele (D-13.7). Em 01/01 o app confere: 1 quina e 3 quadras (G02). Ele resgata, informa o valor líquido com comprovante e confirma o rateio (G03). Paga cada um pelo banco, anexa comprovantes (G04). Quando todos tocam "Recebi", o bolão encerra (G06); o dossiê em PDF fica para depois da 1ª versão (D-10).

### Jornada 2 — Bruno, que entra pelo WhatsApp sem instalar (caso padrão em 2026)

Em 2026 este é o caminho de todos os participantes: o app só sai na Web (D-12). Bruno vê a mensagem do Carlos no grupo, com a capa "28 de 40 cotas reservadas" (C01). Toca o link; abre no navegador do WhatsApp a página do convite (C02): quem organiza, R$ 25, 12 restantes, 4 dias. Toca "Quero participar", escolhe 2 cotas, informa nome e celular, marca 18+ e os combinados (C03), recebe o código por WhatsApp (A04). Vê "Cota 07 · reservada — NÃO VÁLIDO ATÉ O PAGAMENTO", a tela do Pix com "Para: Carlos A. Silva" (D01) e o convite para adicionar o site à tela inicial e permitir notificações do navegador (D-04, D-13.6). Como a sessão é longa, ele não precisa digitar código de novo nesse aparelho (D-13.19). Confere o nome no banco, paga R$ 50,00 e toca "Já paguei". No dia seguinte o bilhete fica verde: "marcado como pago por Carlos A. Silva". Sugere 6 dezenas (E01). Em 30/12 vê o código da lista selada na mensagem pronta que o Carlos posta no grupo e, por curiosidade, refaz o sorteio na página de verificação (F05). Em 31/12 vê as fotos com o código borrado (F04). Em 01/01 vê que o bolão foi premiado (G02), acompanha a divisão (G03) e, quando chega o Pix, toca "Recebi" (G05). Tudo sem instalar. Os avisos chegam pelas mensagens prontas que o Carlos posta no grupo, pela página do bolão sempre atualizada e pela notificação do navegador, onde houver suporte (no iPhone, só com o site adicionado à tela inicial); sem SMS de aviso (D-04).

### Jornada 3 — Gustavo, que paga errado e Igor, que paga atrasado

Gustavo reserva 2 cotas (R$ 50) mas paga R$ 25 e toca "Já paguei". Carlos não encontra R$ 50 no extrato e marca `divergente` (D03). Gustavo recebe aviso, paga a diferença por Pix e avisa no grupo; Carlos confirma e a cota fica `paga`. (Dois Pix na mesma reserva são somados — D-14.1, L-07.)

Igor reserva 1 cota num bolão no modo automático (D02; só no teste/beta — D-07). Não paga em 48 h: recebe aviso 6 h antes (notificação do navegador, se permitiu — D-04); o Pix expira junto com a reserva, a cota é liberada ("Pix expirou · cota liberada", D04) e a primeira pessoa da lista de espera é chamada. Se Igor tentar pagar o QR antigo, o Pix não é aceito. Para voltar, ele faz nova reserva se houver vaga. Se o bolão já tiver fechado, fica de fora. No modo simples, se Igor pagasse depois de a reserva cair, o dinheiro chegaria ao Carlos sem cota no app; o organizador teria que reativar a cota ou devolver fora do app (L-06). Se o Pix só aparecesse depois do fim do prazo de 2 h após o fechamento, a cota ficaria de fora e o Carlos devolveria pelo banco e registraria a devolução (X15 — D-01). Se Igor tivesse tocado "Já paguei" e Carlos não confirmasse a tempo, a cota iria para `verificacao_pendente`: Carlos conferiria o extrato e registraria a devolução em X15 ou marcaria "Não encontrei" (D-13.11).

---

## L — Lacunas e decisões

Cada item: pergunta e decisão. Desde a D-14, nenhuma lacuna fica aberta: as recomendações viraram regra (D-14.1), com as exceções D-14.2 a D-14.5. Itens já listados no plano em "O que falta você decidir" estão marcados com (plano).

| Nº | Pergunta | Decisão |
|---|---|---|
| L-01 | (plano) Passe por faixa de participantes ou preço fixo? Plano grátis até 3? Quando a cobrança bloqueia: ao passar do limite, ao selar, ou ambos? | Preço fixo por bolão, grátis até N participantes (configuração); bloqueia só o selo, nunca a reserva (D-06). Desligado na Virada 2026 (D-08); ligado e não pago no limite, sela mesmo assim e vira pendência do organizador (D-09). **Decidido: D-06, D-08, D-09.** |
| L-02 | (plano) Qual o modo padrão: Bolão CAIXA oficial ou entre amigos? Limites oficiais do Bolão CAIXA divergem nas fontes. | Em 2026 o padrão é o bolão entre amigos; Bolão CAIXA oficial sai do MVP e vira a primeira grande funcionalidade de 2027. Limites oficiais a confirmar na Caixa até lá. **Decidido: D-03.** |
| L-03 | Como o bolão elástico funciona no Bolão CAIXA (cotas e jogos definidos pela lotérica)? Onde o organizador associa cada recibo a cada participante? | Bolão CAIXA em 2027, com fluxo próprio: cotas fixas da lotérica, sem montagem elástica, tela de associação de recibos a participantes. **Decidido: D-03.** |
| L-04 | É possível verificar pela API do AbacatePay que a chave não tem permissão de saque? | **Decidido provisoriamente: D-14.5** — confirmar com o AbacatePay antes do lançamento. Se a documentação da API permitir ler as permissões da chave, o app recusa chave com saque; se não permitir, o organizador declara que a chave não tem saque, e o teste de saque esperando recusa só é feito se for seguro. Condiciona o beta do modo automático (D-07). |
| L-05 | Taxa do AbacatePay: quem escolhe entre pagar ou descontar do orçamento, e em que tela? | **Decidido provisoriamente: D-14.5** — confirmar com o AbacatePay antes do lançamento. O organizador escolhe em um campo de B03, com texto no convite e nos combinados. Só no modo automático, em beta (D-07). |
| L-06 | Pagamento após reserva vencida (simples) ou Pix pago fora do prazo (automático): o que o app faz? | **Decidido: D-14.1** — antes do fechamento: estado "pago fora do prazo", aviso ao organizador, ações "reativar cota" (se houver vaga) ou "devolvi fora do app". Depois do fim do prazo de 2 h após o fechamento: a cota fica de fora e o organizador devolve e registra (D-01, X15). |
| L-07 | Pagou a mais, a menos ou duas vezes no MVP: como registrar complemento e devolução? | **Decidido: D-14.1** — vários pagamentos por reserva, somados; status `divergente` até fechar o valor (no máximo até o fim do prazo de 2 h — D-01); botão "devolvi" com comprovante (X15, versão mínima — D-10). |
| L-08 | Reserva de 48 h que ultrapassa o fechamento: vence antes? | **Decidido: D-14.1** — vence no que vier primeiro (48 h ou fechamento). |
| L-09 | "Não encontrei" reinicia o prazo de 48 h? | **Decidido: D-14.1** — não reinicia; mantém o prazo original. |
| L-10 | No fechamento, o que acontece com cotas `pagamento informado`, `divergente` ou "verificando"? | Só entra a cota com pagamento confirmado. Prazo de 2 h após o fechamento (configuração) para o organizador marcar quem pagou (X14); o resto fica de fora, a reserva vence e, se houve Pix, ele devolve pelo banco e registra (X15). A lista final de cotas só fecha ao fim do prazo. **Decidido: D-01.** |
| L-11 | Montagem e selo: automáticos no horário (tabela "O que é automático") ou com revisão do organizador (E02)? `montado` é antes ou depois do selo? | O app monta sozinho no fechamento com o formato da criação; o organizador revisa e toca "Selar"; se não tocar até o horário limite (configuração), o app sela sozinho e avisa todos; `montado` = montado e selado. **Decidido: D-02.** |
| L-12 | Valor mínimo: e se o pago não compra nenhum jogo, ou a calculadora indica menos de 1 jogo? | Bloquear na criação; no fim do prazo de 2 h (D-01), se o dinheiro confirmado não compra nenhum jogo, o app não sela (nem o selo automático) e oferece só o cancelamento com devolução fora do app, registrada em X15. **Decidido: D-13.3.** |
| L-13 | Limite máximo para a data de fechamento? | Fechamento padrão 30/12 18:00 e máximo 30/12 20:00, para o selo automático (fechamento + 4 h) cair até 31/12 00:00; o horário de abertura das lotéricas entra na configuração (padrão 31/12 08:00) e é usado na validação do selo limite. **Decidido: D-13.20.** |
| L-14 | Bolão que não completou o registro até 31/12 22:00: vai para `registrado` parcial? Como fica a devolução proporcional? | O organizador declara os jogos não registrados (X17); prêmio só dos registrados; devolução proporcional de cada cota calculada e registrada no histórico antes do sorteio; o bolão vai a `registrado`. **Decidido: D-05.** |
| L-15 | Bolão sem prêmio: `sorteado` → `encerrado` direto? | **Decidido: D-14.1** — sim, automaticamente após o resultado oficial. |
| L-16 | Cancelamento: quem pode, até quando, e o que acontece com os pagamentos? | Só o organizador (nunca o co-organizador — D-13.7), até o selo, inclusive durante o prazo de 2 h; motivo obrigatório (`cancelar_bolao`); devolução de cada cota paga registrada em X15 (versão mínima — D-10); todos avisados. Depois do selo, só se nenhuma aposta foi registrada; com aposta registrada, o registro incompleto segue a D-05. Se o dinheiro confirmado não compra nenhum jogo, o cancelamento com devolução é a única saída. **Decidido: D-13.3.** |
| L-17 | Encerramento quando alguém nunca toca "Recebi"? | **Decidido: D-14.1** — encerra após N dias (configuração) com comprovante anexado, marcando "não confirmado pelo participante". |
| L-18 | Rascunhos abandonados expiram? | **Decidido: D-14.1** — expira após 30 dias sem edição. |
| L-19 | Cache da prévia do WhatsApp impede atualização "sozinha" da contagem. | **Decidido: D-14.1** — a limitação é aceita; a URL ganha versão quando a contagem muda muito. |
| L-20 | Avisos para participante só na Web (sem app): push web, SMS ou nada? E lembrete para "quem abriu o link e não reservou" sem conta? | Canal principal: mensagens prontas que o organizador posta no WhatsApp com um toque. Complementos: notificação do navegador onde houver suporte (no iPhone, só com o site instalado), página do bolão sempre atualizada e convite para adicionar o site à tela inicial logo após a reserva (D-13.6; app das lojas depois da Virada). Sem SMS de aviso (só o código de login). Lembrete só para quem tem conta. **Decidido: D-04 e D-13.6.** |
| L-21 | Telas não desenhadas: aprovação de participantes, cadastro manual pelo organizador, co-organizador. | Entram na 1ª versão em versão mínima, sem artboard: aprovar pedidos, cadastro manual, trocar chave Pix (com o alerta D06), cancelar bolão e Avisos; Caixa e Histórico viram seções de F04. Co-organizador mínimo: um convidado (`convidar_coorganizador`, `aceitar_coorganizacao`, `remover_coorganizador`), que pode fotografar os bilhetes e é contato de reserva; não mexe em pagamentos, selo nem cancelamento. **Decidido: D-13.7.** |
| L-22 | Gerar link novo invalida reservas existentes? | **Decidido: D-14.1** — não; só o link antigo deixa de abrir o convite. |
| L-23 | O que o convite mostra em `rascunho`, `fechado`, `cancelado`? | **Decidido: D-14.1** — o convite mostra o estado, sem botão de participar. |
| L-24 | Proteção contra varredura de códigos de bolão e de verificação. | **Decidido: D-14.1** — limite de tentativas por IP e códigos com entropia suficiente. |
| L-25 | O texto do convite é editável? Como manter os avisos obrigatórios? | **Decidido: D-14.1** — avisos obrigatórios em bloco fixo; o resto é editável. |
| L-26 | Lista de espera: quanto tempo o chamado tem para reservar? | **Decidido: D-14.1** — prazo curto em configuração (padrão 6 h), depois chama o próximo. Aviso pelos canais da D-04 (sem SMS). |
| L-27 | Segunda reserva do mesmo participante: soma ou cria nova? | **Decidido: D-14.1** — soma até o máximo por pessoa, com prazo próprio para as novas cotas. |
| L-28 | Recuperação de conta segura (troca de celular). | **Decidido: D-14.1** — recuperação pelo suporte, nunca pelo organizador, com o procedimento da L-62 (`04`). Tela X02 (trocar telefone) fica para depois; no começo, por suporte/e-mail (D-10). |
| L-29 | Pagamento feito na chave antiga durante a troca de chave. | Sem pausa de 24 h na troca; o Pix feito para a chave antiga aparece ao organizador em X14 para conferir: achado, confirma; não achado, marca "Não encontrei"; o alerta D06 avisa todos na hora da troca. **Decidido: D-13.27.** |
| L-30 | Desistência: telas de devolução (antes do fechamento) e de transferência de cota (depois). | Devolução antes do fechamento registrada em X15 (versão mínima — D-10). Depois do fechamento, desistir não devolve dinheiro; transferir é permitido até o sorteio: o organizador troca o titular (`transferir_cota` em D03/D04), o app avisa os dois e registra no histórico; o acerto de dinheiro é fora do app e o prêmio vai ao titular no momento do sorteio. **Decidido: D-13.30.** |
| L-31 | Desfazer confirmação de pagamento? | **Decidido: D-14.1** — permitido até o fim do prazo de 2 h após o fechamento (D-01), com evento visível. |
| L-32 | Reaceite dos combinados após o 1º pagamento: e quem não aceitar? | **Decidido: D-14.4** — as regras não mudam depois do 1º pagamento (`02`, lacuna 8). Antes disso, quem não aceita a mudança desiste com devolução. Depois do fechamento não existe reaceite, e vale a D-13.30. |
| L-33 | O organizador vê as sugestões antes do fechamento? | **Decidido: D-14.1** — não; nem o organizador. |
| L-34 | Sugestão de cota reembolsada sai do ranking? | **Decidido: D-14.1** — sim. |
| L-35 | Desempate do ranking de dezenas. | **Decidido: D-14.1** — o desempate usa a semente comprometida. |
| L-36 | Cotas autodeclaradas do organizador entram na soma do dinheiro pago e no rateio? | **Decidido: D-14.1** — entram, marcadas como autodeclaradas e visíveis a todos. |
| L-37 | Tela onde o organizador digita o valor pago na lotérica não está no canvas. | **Decidido: D-14.1** — a tela fica no fim de E04/E05. |
| L-38 | Lembretes adicionais (31/12, prazo de 90 dias). | **Decidido: D-14.1** — configuração de lembretes por data, pelos canais da D-04 (notificação do navegador e mensagem pronta; sem SMS). Em 31/12 já decidido para bolão parado em `montado`: avisos ao organizador e ao co-organizador a partir das 12:00 e alerta à equipe às 20:00 (D-13.4); para o prazo de 90 dias, lembretes antes do vencimento pela mesma configuração. |
| L-39 | Foto entre 22:00 de 31/12 e o sorteio: selo próprio? | **Decidido: D-14.1** — selo amarelo "depois do encerramento"; vermelho só depois do sorteio. |
| L-40 | Foto da galeria ou print do app oficial é aceita? | Aceitar o seletor do navegador (câmera ou galeria, inclusive print do app oficial); marcar a origem em `bilhete.origem_captura` quando o navegador informar; vale o horário de recebimento no servidor, com hash e carimbo de tempo. Em 2026 não se promete "só câmera". **Decidido: D-13.8.** |
| L-41 | Upload sem internet na lotérica. | Plano B oficial: PDF da folha (E06) baixado antes; o app mostra "abra a folha antes de sair de casa" e guarda os jogos no navegador. Fotos: fila local com hash que só envia com a aba aberta; vale o horário do servidor. **Decidido: D-13.9.** |
| L-42 | O que a verificação pública mostra para cota não paga ou inativa? | **Decidido: D-14.1** — estado claro, sem dados pessoais. Inclui a cota que ficou de fora no fim do prazo de 2 h (D-01). |
| L-43 | API e entrada manual divergem; quando disparar o aviso de prêmio? | **Decidido: D-14.1** — aviso de prêmio só com resultado oficial; divergência mantém o provisório e escala para a equipe. Entrada manual em X09 (1ª versão — D-10). |
| L-44 | Tela T47 do plano não tem correspondência no canvas. | **Decidido: D-14.1** — a T47 é identificada no `planejamento/produto-ux.md` no plano de implementação; até lá, G03 cobre a T43. |
| L-45 | Quem vê o comprovante do prêmio recebido? | **Decidido: D-14.1** — valor e comprovante visíveis ao grupo (o comprovante é do bolão), com dados bancários mascarados; todos veem a diferença explicada (plano). |
| L-46 | Arredondamento: maior resto ou truncamento? | Maior resto, escrito no Termo de Rateio. Na devolução proporcional da D-05: centavos pelo maior resto, desempate pelo número da cota, soma fechando exatamente com o total devido. No rateio do prêmio: o mesmo, com a soma fechando com o líquido. **Decidido: D-13.5** (devolução proporcional), **D-13.21** (rateio do prêmio) e **D-13.26** (combinados, G03/T43 e Termo de Rateio dizem "centavos pelo maior resto, desempate pelo número da cota"). |
| L-47 | Votação opcional do prêmio pequeno: como funciona? | **Decidido: D-14.1** — fora do MVP; divide sempre. |
| L-48 | Termo de Rateio: quando e onde é aceito por todos? | **Decidido: D-14.1** — junto com os combinados na reserva, com versão e hash. |
| L-49 | Onde o participante informa a chave Pix para receber o prêmio e quem a vê? | **Decidido: D-14.1** — no bilhete, visível só ao organizador e ao próprio, mascarada para os demais. |
| L-50 | "Não recebi": abre o quê? | **Decidido: D-14.1** — abre registro visível ao organizador e protocolo opcional à equipe (X20, fila X06 em versão mínima — D-10); o app não decide. |
| L-51 | Reputação no convite em 2026: mostrar ou só gravar eventos? | **Decidido: D-14.1** — como no debate, em 2026 só se gravam os eventos; o texto de reputação sai de C02/T12. |
| L-52 | "Já estão dentro: Ana P., Bruno L…" aparece para visitante sem conta: conflito com LGPD (só nome curto de quem pagou)? | **Decidido: D-14.1** — visitante sem conta vê só a contagem; nomes curtos de quem pagou só para participantes do bolão. |
| L-53 | Teto de participantes: 50 ou 100? | **Decidido: D-14.1** — valor em configuração: 50 na largada e 100 só se o ensaio de pico passar (debate; `02`, lacuna 5). |
| L-54 | (plano) Aceite escrito do AbacatePay para as duas contas e parecer jurídico/contábil. | **Decidido provisoriamente: D-14.5** — confirmar com o AbacatePay (aceite escrito) e com advogado e contador (parecer) antes do lançamento. Pré-requisito para ligar o modo automático em beta (D-07) e, quando o Passe for ligado, vendê-lo pela Web (desligado em 2026 — D-08). |
| L-55 | (plano) O que cabe nos cerca de 14 dias até a Virada. | Primeiro o modo simples (Pix na chave do organizador, marcação manual), entre amigos, selo, fotos, resultado e rateio; AbacatePay automático em teste/beta, dependendo de L-04 e L-54. Telas novas conforme D-10; só Web em 2026 (D-12). **Decidido: D-07 (com D-10 e D-12).** |
| L-56 | (revisão do frontend) De onde vem o nome do recebedor mostrado no Pix? Se o organizador digita, um golpista pode pôr qualquer nome. | O app mostra o nome cadastrado pelo organizador e sempre o aviso "Confira no seu banco se o nome do recebedor é este antes de confirmar" (D01, D02, D06); a conferência real é a tela de confirmação do banco de quem paga. **Decidido: D-13.28.** |
| L-57 | O Pix cobre a reserva inteira (várias cotas), mas a rota do pagamento usa uma cota só. | **Decidido: D-14.1** — pagamento ligado à reserva, com a lista de cotas que ele cobre; a rota do Pix usa a reserva (`02`, lacuna 15). |
| L-58 | O organizador pode fechar antes do horário marcado? | **Decidido: D-14.2** — não no MVP: na 1ª versão o organizador não fecha antes do horário marcado; o fechamento acontece no horário (`02`, lacuna 16). |
| L-59 | O organizador vê o telefone de todos os participantes? | **Decidido: D-14.3** — o organizador vê o telefone completo dos participantes do próprio bolão, porque precisa cobrar, devolver e pagar o prêmio. O co-organizador não vê. Participantes nunca veem o telefone de outros (`02`, lacuna 17). |
| L-60 | Como o código do bilhete é borrado na foto mostrada ao grupo? | **Decidido: D-14.1** — quem tira a foto (o organizador, ou o co-organizador — D-13.7) marca a área na hora da foto; a original fica só no Storage privado com hash. |
| L-61 | A partir de quando contam os 5 dias de "prêmio pendente"? | Do rateio confirmado pelo organizador (estado `rateado`). O co-organizador só recebe o aviso e serve de contato; não paga nem confirma prêmio. **Decidido: D-13.29.** |

---

## Atualização com as decisões (2026-12-02)

O que mudou:

- Cabeçalho: linha de atualização, convenção "D-xx prevalece" e canal de 2026 só na Web (D-12).
- Atores: participante só na Web em 2026; Supabase Pro em São Paulo e segredos nos secrets das Edge Functions e no Vault (D-11, D-12); AbacatePay automático em beta (D-07) e conta do Passe desligada (D-08); "Push/WhatsApp" virou "Avisos/WhatsApp" pela D-04 (mensagens prontas, notificação do navegador, página atualizada, sem SMS de aviso); recibos do Bolão CAIXA em 2027 (D-03).
- Linha do tempo: `fechado` → `montado` passa pelo prazo de 2 h (D-01) e pelo Selar ou selo automático no limite (D-02); `montado` → `registrado` aceita a declaração de jogos não registrados (X17, D-05); novas linhas na tabela de datas (fechamento + 2 h, horário limite do selo, declaração até 31/12 22:00); dossiê em PDF e "Repetir" marcados como depois (D-10).
- Estados da cota: `pagamento_informado` e `divergente` não confirmados no fim do prazo de 2 h vão para liberada (D-01).
- Etapa 1: Web em 2026; modo simples é a 1ª versão e automático em teste/beta (D-07); chave do AbacatePay no Vault (D-11); formato da montagem escolhido na criação (D-02); tipo sempre "entre amigos" e Bolão CAIXA marcado 2027 (D-03); X03 para termos e 18+.
- Etapa 2: link universal do app só depois da Virada; lembrete por notificação do navegador ou mensagem do organizador (D-04).
- Etapa 3: o limite grátis do Passe não bloqueia mais a reserva (D-06) e está desligado em 2026 (D-08). O ramo "plano grátis cheio" do diagrama foi trocado por um `opt` que não bloqueia. Avisos pela D-04 e convite para instalar após a reserva.
- Etapa 4: modo simples marcado como 1ª versão e automático como beta (D-07); aviso ao organizador pelo navegador; pagamento atrasado depois do prazo de 2 h fica de fora e vai para X15; denúncia por X20/X06.
- Etapa 5: novo passo 7 com o prazo de 2 h em X14, a exclusão das não confirmadas e a devolução em X15 (D-01). Diagrama ganhou o trecho do prazo. "Concluída quando" e casos alternativos ajustados.
- Etapa 6: semente revelada após o selo (manual ou automático).
- Etapa 7: passos reescritos. O app monta sozinho no fechamento com o formato da criação, refaz a montagem a cada confirmação e fecha a lista ao fim do prazo de 2 h. Depois vêm a revisão em E02 e o "Selar", com selo automático no horário limite (D-02). Passe desligado em 2026 (D-08); quando ligado, segue a D-06 e a D-09. Diagrama reescrito com `loop` do prazo e `alt` selo manual/automático. Bolão CAIXA marcado 2027.
- Etapa 8: novo passo 7 de registro incompleto com X17 e devolução proporcional registrada antes do sorteio (D-05), também incluído no diagrama; Bolão CAIXA 2027.
- Etapa 9: fotos pela câmera do navegador na Web (D-12); ML Kit depende do app nativo; denúncia por X20/X06.
- Bilhete: mostra se a cota entrou ou ficou de fora (D-01) e a devolução proporcional (D-05). Participante só na Web marcado como caso padrão.
- Etapas 10–12: entrada manual em X09; prêmio só dos jogos registrados (D-05); avisos pela D-04; Bolão CAIXA 2027; dossiê em PDF (X19) e "Repetir" (X18) depois (D-10).
- Jornadas: Carlos usa a Web, não paga Passe, confirma pagos até as 20:00 em X14, devolve uma cota em X15 e sela (com selo automático como rede). Bruno, só na Web, é o caso padrão e recebe avisos pela D-04. A L-20 deixou de ser ponto em aberto.
- Lacunas: L-01, L-02, L-03, L-10, L-11, L-14, L-20 e L-55 marcadas com "**Decidido: D-xx**" e com a recomendação alinhada (L-01 com D-06/D-08/D-09; L-02 sem a pré-seleção do Bolão CAIXA; L-10 sem "bloquear o selo"). Ajustadas pela D-01/D-05/D-07/D-10/D-12: L-04, L-05, L-06, L-07, L-12, L-16, L-21, L-26, L-28, L-30, L-31, L-38, L-40, L-41, L-42, L-43, L-46, L-50 e L-54.

Contradições e pontos que as decisões não resolvem:

- **Formato da montagem na criação × troca em E02:** a D-02 diz "formato escolhido na criação" e "o organizador revisa". Não diz se a revisão permite trocar o formato. A tela em que o formato é escolhido na criação também não está fixada (B02 ou B05). *Resolvido: D-13.1 (escolhido em B05; E02 não troca; aba "Manual" só no modo "Eu escolho").*
- **Montagem durante o prazo de 2 h:** a D-02 manda montar no horário de fechamento, mas a D-01 só fecha a lista de cotas ao fim do prazo. Este documento segue o `04-fluxos-de-apoio.md`, fluxo 5: monta uma candidata no fechamento, refaz a cada confirmação e fecha ao fim do prazo. A relação entre o horário limite do selo e o fim do prazo de 2 h (o limite tem de ser posterior) fica para a configuração. *Resolvido: D-13.2 (fechamento + 4 h, 22:00 no exemplo; depois de `conciliacao_ate` e antes da abertura das lotéricas em 31/12).*
- **L-16, cancelamento:** continua aberta. Não está definido se o bolão pode ser cancelado durante o prazo de 2 h nem depois do selo automático. Também não está definido o que fazer se o organizador não sela e o dinheiro pago não compra nenhum jogo (L-12 × D-02). *Resolvido: D-13.3.*
- **Bolão sem registro nenhum antes do sorteio:** a D-05 cobre o registro incompleto declarado. Ela não cobre o organizador que não declara nada até o sorteio (bolão parado em `montado`). *Resolvido: D-13.4.*
- **L-46 × D-05:** o método de arredondamento da devolução proporcional não está decidido. *Resolvido: D-13.5.*
- **Fotos na Web (L-40, L-41):** o seletor de câmera do navegador pode oferecer a galeria. A fila de envio sem internet também precisa funcionar na Web. Nenhuma decisão trata disso. *Resolvido: D-13.8 e D-13.9.*
- **Convite para instalar (D-04) × sem lojas em 2026 (D-12):** em 2026 "instalar" só pode ser o site na tela inicial. A D-04 não diz isso de forma explícita. *Resolvido: D-13.6.*
- **L-21:** as telas de aprovação de participantes, de cadastro manual pelo organizador e de co-organizador não estão entre as telas novas da D-10, embora as etapas 2 e 9 dependam delas. *Resolvido: D-13.7.*
- **Código de login por SMS:** o custo continua em aberto (L-83, D-12). O fluxo ainda oferece SMS ou WhatsApp em A04. *Resolvido: D-13.19.*

D-13 aplicada: pendências resolvidas (2026-12-02):

- **Linha do tempo:** exemplo com fim do prazo às 20:00 e selo automático limite às 22:00 (fechamento + 4 h — D-13.2); o selo manual pode vir antes, depois das 2 h (Carlos sela às 20:04). Tabela de datas ganhou a publicação (configuração congelada e hash da semente — D-13.10, D-13.12), o limite de 22:00 com a validação, 31/12 12:00 e 20:00 para bolão parado em `montado` e o bloqueio do rateio no sorteio (D-13.4). Diagrama de estados com as regras de cancelamento (D-13.3).
- **Etapa 1:** login com captcha, limite por número e IP, sessão longa, SMS pelo provedor do Supabase Auth e WhatsApp só se a comparação de preço aprovar, sem e-mail (D-13.19); formato escolhido em B05 e definitivo (D-13.1); `publicar_bolao` congela a configuração e publica o compromisso da semente (`semente_comprometida`); diagrama ajustado.
- **Etapa 2:** cadastro manual e aprovação de pedidos em telas mínimas (D-13.7).
- **Etapa 3:** instalar = adicionar o site à tela inicial (D-13.6); login com sessão longa (D-13.19); diagrama ajustado.
- **Etapa 4:** troca de chave pela tela mínima, com alerta D06 (D-13.7).
- **Etapa 5:** pendência de verificação (`verificacao_pendente`, D-13.11) no passo 7, no diagrama, nos casos e no "concluída quando"; co-organizador não mexe em pagamentos.
- **Etapa 6:** hash da semente publicado na publicação; ranking e regras vinculados no fechamento; candidata final remontada com a mesma semente em `finalizar_conciliacao` (D-13.12); diagrama ajustado.
- **Etapa 7:** limite às 22:00; `fechar_bolao` vincula a semente; `finalizar_conciliacao` abre `verificacao_pendente` e remonta; zero jogos não sela e só oferece cancelamento; cancelamento até o selo; E02 sem troca de formato e com "Selo automático às 22:00"; pendência do Passe como `pendente_organizador`/`passe_pendente` e alcance do bloqueio (D-13.13, D-13.14). Diagrama com o ramo de zero jogos.
- **Etapa 8:** PDF baixado como plano B e "abra a folha antes de sair de casa" (D-13.9); arredondamento da devolução proporcional (D-13.5); novo passo do bolão parado em `montado` com `marcar_registro_nao_declarado` e `bolao.registro_nao_declarado_em` (D-13.4).
- **Etapa 9:** câmera ou galeria, `bilhete.origem_captura`, horário do servidor (D-13.8); fila de fotos só com a aba aberta (D-13.9); co-organizador fotografa (D-13.7); `cobrar_fotos_organizador`/`fotos_cobradas`. Diagrama ajustado.
- **Etapas 10–11:** registro não declarado bloqueia o rateio (D-13.4); arredondamento da devolução (D-13.5).
- **Jornadas:** Carlos vê "Selo automático às 22:00", baixa o PDF na véspera; Bruno adiciona o site à tela inicial e fica com sessão longa; Igor cita a pendência de verificação.
- **Lacunas:** **Decidido: D-13.n** em L-12, L-16, L-21, L-40, L-41 e L-46 (só a devolução proporcional); L-20 com D-13.6; L-13 e L-38 ajustadas. Contradições da lista acima marcadas como resolvidas.
- **Fechamento (D-13.20):** padrão 30/12 18:00 e máximo 30/12 20:00, abertura das lotéricas na configuração (padrão 31/12 08:00) na validação do selo limite: diagrama de estados, tabelas de estados e de datas, Etapa 1 (passo 4 e caso de fechamento tardio) e L-13 decidida.
- **Rateio (D-13.21):** maior resto com desempate pelo número da cota na Etapa 11; L-46 inteira decidida.
- **Co-organizador na lotérica (D-13.22):** ator, nota da Etapa 8 (vê E04–E06 só leitura e fotografa; não marca, não declara X17, não conclui).
- **Troca de chave Pix (D-13.24):** só até o fechamento, com D06 a todos e histórico (tabela de datas, casos "chave Pix trocada" das Etapas 4 e 5).
- **IR (D-13.25):** Etapa 11 com o rateio final sobre o líquido informado pelo organizador e a estimativa (bruto − 30%) rotulada "estimativa"; diagrama e casos ajustados; sem "sobra de arredondamento no caixa".
- **Texto do arredondamento (D-13.26):** combinados da Etapa 1, caso "Método de arredondamento" da Etapa 11 e L-46.
- **Chave antiga (D-13.27):** casos das Etapas 4 e 5 sem pausa de 24 h (evento `bolao_pausado` retirado) e Pix na chave antiga conferido em X14; L-29 decidida.
- **Nome do recebedor (D-13.28):** passo 1 da Etapa 4 e novo caso da Etapa 4 com o aviso "Confira no seu banco se o nome do recebedor é este antes de confirmar"; L-56 decidida.
- **5 dias (D-13.29):** tabela de datas, Etapa 11 (passo 3), Etapa 12 (passo 6, diagrama e caso "Organizador some") contando do `rateado`, co-organizador só aviso e contato; L-61 decidida.
- **Desistência e transferência (D-13.30):** combinados da Etapa 1, caso "Desistência depois do fechamento" da Etapa 5 (sem devolução; `transferir_cota` pelo organizador até o sorteio, aviso aos dois, histórico, dinheiro fora do app) e Etapa 11 (parte ao titular no sorteio); L-30 decidida.
- Mermaid revalidado.

D-14 aplicada: lacunas restantes (2026-12-02):

- **Seção L:** 42 lacunas marcadas — **Decidido: D-14.1** em L-06 a L-09, L-15, L-17 a L-19, L-22 a L-28, L-31, L-33 a L-39, L-42 a L-45, L-47 a L-53, L-57 e L-60; **D-14.2** em L-58 (sem fechamento antecipado no MVP); **D-14.3** em L-59 (telefone só para o organizador, não para o co-organizador); **D-14.4** em L-32 (reaceite); **Decidido provisoriamente: D-14.5** em L-04, L-05 e L-54 (confirmar com AbacatePay, advogado e contador antes do lançamento). Título e coluna passam a "Lacunas e decisões" e "Decisão"; convenção de "Suposição" no cabeçalho atualizada.
- **Corpo:** as suposições ligadas a essas L-xx viraram regra com a decisão citada — diagrama e tabela de estados (L-15, L-17), Etapa 1 (taxa e chave do AbacatePay como regra provisória D-14.5, rascunho expira em 30 dias, votação opcional fora do MVP), Etapa 2 (visitante sem conta vê só a contagem — L-52; link novo, estados do convite, varredura, texto editável), Etapa 3 (lista de espera com 6 h, segunda reserva, vencimento, recuperação de conta pelo suporte), Etapa 4 (Pix fora do prazo, valor menor no automático como regra provisória D-14.5), Etapa 5 ("Não encontrei", divergente, cota reembolsada, desfazer confirmação e mudança de combinados pela D-14.4), Etapa 6 (sigilo, ranking e desempate pela semente), Etapa 8 (conferência no fim de E04/E05, lembretes), Etapa 9 (selo amarelo/vermelho), bilhete (verificação pública), Etapa 10 (aviso só com o oficial, divergência, bolão sem prêmio), Etapa 11 (T47, comprovante visível ao grupo mascarado — L-45, votação fora do MVP, Termo de Rateio na reserva) e Etapa 12 (chave no bilhete, encerramento após N dias, "Não recebi", lembretes de 90 dias).
- Mermaid revalidado.

Pontos que a D-13 não fecha (ou cria):

- **L-13 × D-13.2:** com o limite do selo antes da abertura das lotéricas em 31/12, o fechamento não pode passar de cerca de 31/12 de madrugada. A sugestão antiga de teto (31/12 12:00) ficou incompatível; o teto exato depende do horário de abertura, que não está na configuração. *Resolvido: D-13.20.*
- **L-46 (rateio do prêmio):** a D-13.5 só decide a devolução proporcional; o arredondamento do rateio continua como recomendação (maior resto). *Resolvido: D-13.21.*
- **Co-organizador e registro na lotérica:** a D-13.7 cita só fotos e contato de reserva; não diz se ele marca jogos registrados (E04–E05). *Resolvido: D-13.22.*
