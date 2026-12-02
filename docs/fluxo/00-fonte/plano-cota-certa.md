# Cota Certa

> Conversão fiel em Markdown do artefato "Cota Certa" (plano do sistema), https://claude.ai/artifact/Ue1bAvhyQNVwy76rgAtkTf. Os mockups de celular viraram subseções "Telas desta etapa"; os diagramas SVG viraram listas descritivas. CSS e scripts foram ignorados.

**Plano do sistema · Bolão da Mega da Virada 2026**

O app organiza o bolão da galera do começo ao fim: convite, cotas, controle de quem pagou, montagem dos jogos, folha para a lotérica, fotos dos bilhetes, conferência e divisão do prêmio. Ele **não recebe o dinheiro do bolão e não faz apostas**. O Pix vai direto para o organizador e a aposta é registrada na lotérica ou no app oficial.

Fatos principais:

- Apostas encerram **31/12/2026 · 22h**
- Sorteio **01/01/2027 · 11h** (cronograma oficial, confirmar)
- Aposta simples **R$ 6,00**
- IR sobre prêmio **30%** na fonte
- Prazo de resgate **90 dias**
- App em **Flutter** · Android, iOS e Web

Feito a partir do debate entre 3 agentes (produto, regras/jurídico e técnico) em 01/12/2026. Os números oficiais vieram da pesquisa do agente jurídico e precisam ser conferidos antes do lançamento. Não é parecer jurídico.

## Sumário

Mapa do sistema · O debate · 1 Criar · 2 Convite · 3 Reserva · 4 Pix · 5 Quem pagou · 6 Números · 7 Fechamento · 8 Lotérica · 9 Fotos · Bilhete · 10 Resultado · 11 Rateio · 12 Prêmios · Debate dos 15 · Automático · Por trás · AbacatePay · Como ganhar dinheiro · Bolões abertos · Decisões

---

## Mapa do sistema

Doze etapas em três faixas. Em verde, o que acontece dentro do app. Em laranja, o que fica fora dele de propósito: o dinheiro e a aposta oficial. Em azul, o que o servidor faz sozinho.

**Diagrama: fluxo das 12 etapas do bolão** (legenda: [app] = verde, dentro do app; [fora] = laranja, fora do app; [servidor] = azul, automático)

Faixa 1 — **Antes do fechamento (até 30/12)**, da esquerda para a direita:

1. [app] **1 · Organizador cria** — cota, nº de cotas, regras, chave Pix, data de fechamento → seta para 2
2. [app] **2 · Convite** — link com prévia no WhatsApp, abre no navegador, sem instalar → seta para 3
3. [app] **3 · Reserva de cota** — nome + celular (código), 18+, aceite dos combinados → seta para 4
4. [fora] **4 · Pix direto ao organizador** — app só mostra QR / copia e cola com a chave do organizador → seta para baixo, para 5

Faixa 2 — **Fechamento e registro (30 e 31/12)**, da direita para a esquerda:

5. [app] **5 · Organizador marca pagos** — lista visível ao grupo, cobrança gentil pronta → seta para 6
6. [app] **6 · Números** — sugestões do grupo ou surpresinha auditável → seta para 7
7. [servidor] **7 · Fechamento e selo** — monta jogos com o dinheiro pago, sela a lista com código público → seta para 8
8. [fora] **8 · Registro na lotérica** — folha de volantes / digitação / PDF; ou Bolão CAIXA oficial → seta para baixo, para 9

Faixa 3 — **Sorteio e prêmio (01/01 em diante)**, da esquerda para a direita:

9. [app] **9 · Fotos dos bilhetes** — antes das 22h de 31/12, com hash e carimbo de hora → seta para 10
10. [servidor] **10 · Resultado** — app confere todos os jogos e avisa o grupo → seta para 11
11. [servidor] **11 · Rateio** — bruto, IR, líquido, valor por cota, ao centavo → seta para 12
12. [fora] **12 · Organizador paga** — Pix a cada um, comprovante e "Recebi" do participante

---

## O que o debate decidiu

Cada agente defendeu um lado. Onde discordaram, a última coluna mostra a decisão adotada neste plano.

| Tema | Produto | Regras / jurídico | Técnico | Decisão |
|---|---|---|---|---|
| Formato | Web sem instalar + app opcional | Indiferente | PWA (site instalável) em Next.js + Supabase; loja só em 2027 (conta nova exige 14 dias de testes) | Atualizado em 01/12: **Flutter** + Supabase. O mesmo código gera Android, iOS e a versão Web que abre pelo link do convite. A Web sai primeiro; as lojas entram quando a revisão liberar |
| Pagamento da cota | QR Pix com valor e identificador da cota | Nada de checkout, split ou carteira. Só "reservar cota" | Pix estático gerado no app (padrão do Banco Central), sem empresa de pagamento | Dois modos: automático, com a conta AbacatePay do próprio organizador (sem permissão de saque), e simples, com Pix na chave dele. O dinheiro nunca passa pelo app |
| Tipo de bolão | Bolão informal, o app monta tudo | Bolão CAIXA oficial como padrão: cada um recebe recibo e resgata a própria parte | Suporta os dois com o mesmo modelo de dados | Os dois modos. Falta você decidir qual é o padrão (ver Decisões) |
| Taxa do organizador | Opcional, visível | Proibir: aproxima de exploração de loteria | — | Removida |
| Prêmio pequeno | Reinvestir no próximo bolão | Reinvestir automático é arriscado | — | Divide sempre; votação opcional |
| Entrada | Nome + celular com código | Atrito proposital: código, 18+, aceite dos combinados | Sessão anônima + telefone | Nome + celular com código + 18+ + aceite |
| Prova dos bilhetes | Foto + leitura automática | Foto obrigatória antes das 22h de 31/12 | Hash SHA-256, log encadeado e carimbo de tempo externo; leitura automática é opcional | Foto + hash + selo de hora; leitura automática fica para depois |
| Conciliação do Pix | Comprovante anexado | — | Leitura de comprovante dá falsa segurança | Automática pelo aviso do AbacatePay; manual no modo simples |
| Marca | "Cota Certa" | Sem logo, cores ou nome da Caixa; sem prometer "R$ 1 bilhão" | — | "Cota Certa", verde e dourado próprios |

---

## Etapa 1 — Organizador cria o bolão

Tags: **Organizador** · Meta: pronto em 2 minutos · Telas T05–T09

Quatro passos curtos: nome, cotas e jogos, Pix e prazos, combinados. A calculadora mostra ao vivo quantos jogos o dinheiro compra.

### Bolão elástico

A quantidade de jogos é decidida no fechamento, com o dinheiro **efetivamente pago**. Cota que não vendeu não vira prejuízo do organizador. O app refaz a conta e mostra a todos.

### Quanto custa cada tipo de jogo

| Dezenas no jogo | Apostas simples | Preço |
|---|---:|---:|
| 6 | 1 | R$ 6,00 |
| 7 | 7 | R$ 42,00 |
| 8 | 28 | R$ 168,00 |
| 9 | 84 | R$ 504,00 |
| 10 | 210 | R$ 1.260,00 |
| 12 | 924 | R$ 5.544,00 |
| 15 | 5.005 | R$ 30.030,00 |

> **Info:** O preço de um jogo de *n* dezenas é o número de combinações de 6 entre *n* vezes R$ 6,00. Por isso a **chance de sena por real é a mesma** em qualquer formato. Muda só a distribuição de quinas e quadras. O app nunca vende um formato como "aumenta a chance".

### Combinados (aceitos por todos antes de pagar)

- Prêmio divide por cota paga. Prêmio pequeno também divide; votação opcional.
- Sobra de centavos fica no caixa do bolão e aparece na prestação de contas.
- Desistência: devolução até o fechamento, depois só transferência da cota.
- Regras travam no primeiro pagamento. Mudar exige novo aceite de todos.
- Sem taxa do organizador.

### Telas desta etapa

#### T06 · calculadora (9:41)

- Cabeçalho: ‹ **Cotas e jogos**
- Barra de progresso 50% · "Passo 2 de 4"
- Abas: **Pelo valor da cota** (ativa) | Pelos jogos
- Card "Valor de cada cota": **R$ 25,00** · chips 10 · 20 · **25** (selecionado) · 50 · 100
- Card "Quantidade de cotas": **40** · botões − / +
- Card "Máx. por pessoa": **4** · botões − / +
- Card "Simulação, se todas forem pagas":
  - Arrecadação: **R$ 1.000,00**
  - 166 jogos de 6: **R$ 996,00**
  - Sobra: R$ 4,00
  - "Se nem todas forem pagas, o app refaz a conta no fechamento."
- Botão: **Continuar**

#### T07 · escolher o modo (9:42)

- Cabeçalho: ‹ **Como a galera vai te pagar**
- Progresso 75% · "Passo 3 de 4"
- Aviso (azul): "O dinheiro vai direto para você por Pix. O Cota Certa não toca no dinheiro, só ajuda a controlar quem pagou."
- Rótulo: "Como confirmar os pagamentos?"
- Opção (destacada) **Automático** — status `recomendado` — "Conecte sua conta AbacatePay. Cada Pix pago confirma a cota sozinho. Taxa do AbacatePay por Pix."
- Opção **Simples** — "Pix na sua chave, sem taxa. Você confirma cada pagamento no app."
- Rótulo "Fechamento do bolão" · campo: 30/12/2026 · 18:00
- Texto: "Recomendado fechar até 30/12. As apostas encerram às 22h de 31/12 e as lotéricas lotam."
- Botão: **Continuar**

#### T07a · conectar conta (modo automático) (9:44)

- Cabeçalho: ‹ **Conectar AbacatePay**
- "Leva 5 minutos e você faz uma vez só. Serve para todos os seus bolões."
- Lista de passos:
  1. Crie sua conta em abacatepay.com com seu CPF — status `feito`
  2. Em "Chaves de API", crie uma chave marcando só: **criar e ler cobrança Pix** e **criar webhook** — status `agora`
  3. Cole a chave aqui
- Campo (mono): `abc_live_••••••••••••3f9a`
- Card verde: **Sem permissão de saque** — "O Cota Certa não consegue tirar dinheiro da sua conta. O dinheiro das cotas fica com você e você saca quando quiser."
- Botão: **Conectar e testar**
- Rodapé: "A chave fica guardada criptografada. Você pode desconectar quando quiser."

---

## Etapa 2 — Convite pelo WhatsApp

Tags: **Organizador** · Convidado · Telas T11–T13

O organizador toca **Enviar no WhatsApp** e a mensagem já vai pronta. O link gera uma prévia com a capa do bolão e quantas cotas restam, que é atualizada sozinha.

### O que o convidado vê ao tocar no link

- Abre no navegador do próprio WhatsApp, sem instalar nada e sem conta. É a versão Web do mesmo app Flutter. Quem já tem o app instalado cai direto no bolão (link universal).
- Em 5 segundos ele entende: quem organiza, quanto custa, quantas cotas restam, até quando.
- Vê quem já está dentro (primeiro nome e inicial) e os combinados resumidos.
- Um botão fixo no rodapé: **Quero participar**.

### Também dá para entrar por

- Código do bolão (`FIRMA26`), QR impresso no mural, ou cadastro manual pelo organizador para quem não tem smartphone.

> **Regra do jurídico:** o convite não usa o logo da Caixa e não promete "R$ 1 bilhão". Termina com "O app só organiza. O pagamento é direto comigo." e com o aviso para só participar se conhecer o organizador. Não existe vitrine pública de bolões.

### Casos de borda

- Link vazou para estranhos: o organizador liga "aprovar cada participante" ou gera um link novo.
- Bolão lotado: o botão vira "Entrar na lista de espera", com aviso quando uma reserva cair.

### Telas desta etapa

#### Mensagem pronta + prévia do link (WhatsApp, 9:50)

- Cabeçalho do grupo: **Firma · Galera do RH**
- Mensagem recebida — **Ana**: "bora fazer o bolão da virada esse ano??"
- Mensagem enviada (organizador), com prévia do link:
  - Capa: "BOLÃO ENTRE AMIGOS" · **BOLÃO DA FIRMA 2026** · "R$ 25 por cota · fecha 30/12" · barra de progresso · "28 de 40 cotas reservadas"
  - Título da prévia: **Bolão da Firma 2026: cota de R$ 25,00** — "Restam 12 cotas. Reserve e pague por Pix direto ao organizador."
  - Texto:
    > **Bolão da Mega da Virada: Bolão da Firma 2026**
    >
    > Bora rachar a Virada! Cada cota custa **R$ 25,00**, são **40 cotas** (até 4 por pessoa).
    >
    > 1. Reserve sua cota no link
    > 2. Pague por Pix direto pra mim
    > 3. Acompanhe quem pagou, os jogos e a foto dos bilhetes
    >
    > Prazo: **30/12 às 18h**
    > cotacerta.app/b/FIRMA26
    >
    > Organização: Carlos
    > *O app só organiza. O pagamento é direto comigo.*
  - Hora: 10:02 ✓✓
- Mensagem recebida — **Bruno**: "tô dentro, reservei 2"

#### T12 · página do convite (sem conta) (10:03)

- URL: cotacerta.app/b/FIRMA26
- Capa: status `Convite` · **Bolão da Firma 2026** · "Mega da Virada · apostas até 31/12"
- Organizador: avatar CA · **Carlos A. Silva** · "celular verificado · organizou 3 bolões, prêmios pagos"
- Números: **R$ 25** por cota · **12** restantes · **4 dias** para fechar
- Barra de progresso 70% · "28/40 reservadas · 22 pagas"
- Card **Como funciona**: "1 Reserve · 2 Pague por Pix direto ao Carlos · 3 Acompanhe jogos, fotos e resultado aqui"
- "Já estão dentro: Ana P., Bruno L., Dona Cida e mais 19"
- Botão: **Quero participar**
- Rodapé: "O Cota Certa não recebe dinheiro nem registra apostas."

---

## Etapa 3 — Participante reserva cotas

Tags: **Participante** · Telas T14–T17, T02–T03

A reserva segura a cota por 48 horas. Ela **só vale depois de paga**, e o bilhete deixa isso claro com uma faixa "não válido até o pagamento".

- Pede só nome e celular, confirmado por código (SMS ou WhatsApp). Isso cria a conta sem o convidado perceber.
- Declaração de 18 anos ou mais e aceite dos combinados são obrigatórios.
- "Cota dividida com" aparece no bilhete, mas o prêmio vai para o titular. O MVP não fraciona cota.
- Reserva que vence avisa 6h antes e, ao cair, chama a lista de espera.

### Quando o plano grátis enche

O convidado número N+1 vê "esse bolão chegou ao limite do plano grátis, avisamos o Carlos". O organizador recebe a oferta de pacote na hora em que tem gente esperando, que é quando ele mais vê valor. Passe por bolão, pagamento único, por faixa de participantes: grátis até 3, depois R$ 4,90 (até 10), R$ 9,90 (até 25), R$ 19,90 (até 50), R$ 39,90 (até 100) e R$ 79 acima de 100. Preços propostos na seção [Como ganhar dinheiro](#como-o-app-ganha-dinheiro).

### Telas desta etapa

#### T14 · reserva (10:05)

- Cabeçalho: ‹ **Reservar cotas**
- Card: Bolão da Firma 2026 · **R$ 25 / cota**
- "Quantas cotas?" − **2** + · "máx. 4 por pessoa · restam 12"
- Total: **R$ 50,00**
- Campo "Seu nome": Bruno do RH
- Campo "Seu celular": (11) 9 8123-4321
- ☐ Esta cota é dividida com outra pessoa
- ☑ Tenho 18 anos ou mais
- ☑ Li e aceito os <u>combinados do bolão</u>
- Botão: **Reservar e ver o Pix**
- Rodapé: "Sua reserva vale por 48 h. Sem pagamento, a cota volta para o bolão."

#### T17 · limite do plano grátis (18:20)

- Faixa dourada: **Seu bolão está bombando!**
- "Tem gente querendo entrar, mas o plano grátis vai até **3 participantes**. 3 pessoas estão esperando."
- Lista de preços:
  - Até 10 participantes — **R$ 4,90**
  - Até 25 `mais escolhido` (destacado) — **R$ 9,90**
  - Até 50 — **R$ 19,90**
  - Até 100 · acima de 100 — **R$ 39,90 · R$ 79**
- "Pagamento único, só para este bolão. Inclui lista selada, prova dos bilhetes e termo do bolão em PDF."
- Botões: **Liberar mais vagas** · Agora não (secundário)
- Rodapé: "Pagamento do organizador para o app: pela loja no Android/iOS, por Pix (AbacatePay) na versão Web. Não tem relação com as cotas."

---

## Etapa 4 — Pix direto ao organizador (fora do app)

Tags: **Participante** · Fora do app: o dinheiro · Telas T18–T19

O organizador escolhe um de dois modos na criação do bolão. Nos dois, **o dinheiro vai para o organizador** e nunca passa por uma conta do app.

| | Automático (AbacatePay) | Simples |
|---|---|---|
| **Para onde vai o dinheiro** | Conta AbacatePay do organizador. Ele saca para o banco quando quiser. | Direto na chave Pix do banco do organizador. |
| **Como o Pix é gerado** | O app pede ao AbacatePay, pela conta do organizador, um Pix com o valor da cota e prazo igual ao da reserva. | O app monta o QR no padrão do Banco Central com a chave do organizador. |
| **Confirmação** | Automática, na hora. O AbacatePay avisa o app (webhook) e a cota fica verde. | Participante toca "Já paguei" e o organizador confirma no app. |
| **Selo da cota paga** | "Pix recebido na conta do organizador" | "Marcado como pago pelo organizador" |
| **Custo** | Taxa do AbacatePay por Pix, paga pelo organizador ou descontada do orçamento dos jogos, declarada antes do aceite. Nunca somada à cota. | Sem taxa. |
| **Na Virada 2026** | Beta fechado, ligado só após aceite escrito do AbacatePay (decisão do debate). | Modo padrão. |
| **Para quem** | Bolões grandes, da firma, com muita gente. | Bolão da família, poucos participantes. |

- O nome de quem recebe aparece grande, para conferir no banco antes de pagar.
- Reserva que vence: no modo automático o Pix expira junto e não aceita pagamento atrasado.
- Se a chave Pix ou a conta conectada do organizador mudar, todos os participantes são avisados (proteção contra golpe).

> **Texto proibido:** "compre sua cota", "checkout", "o Cota Certa recebeu". O app nunca diz que recebeu dinheiro. No modo automático, a chave do AbacatePay **não tem permissão de saque**: o app só cria cobranças e lê se foram pagas. Antes de lançar, confirmar com o suporte do AbacatePay que aceitam esse uso e levar o ponto ao advogado.

### Por que não usar a subconta do AbacatePay

Na subconta com divisão de pagamento, o Pix entra primeiro na conta do app e depois é repassado. Isso transforma o app em intermediário do dinheiro do bolão. No modelo acima, cada organizador usa a própria conta.

### Telas desta etapa

#### T18 · modo simples (QR ilustrativo) (10:06)

- Cabeçalho: ‹ **Pague sua cota**
- Faixa dourada: "Reserva válida por 47:59"
- Valor: **R$ 50,00** · "2 cotas · Bolão da Firma 2026"
- Card "Para": **Carlos A. Silva** · "Confira esse nome no seu banco"
- QR Code Pix (ilustrativo)
- Pix copia e cola: `00020126580014BR.GOV.BCB.PIX0136 7d9f2c1a-...-a91e520400005303986540550.005802BR5915CARLOS A SILVA6009SAO PAULO62140510FIRMA26C076304B1E2`
- Botões: **Copiar Pix copia e cola** · Já paguei (secundário)
- Rodapé: "O pagamento vai direto para o organizador. O Cota Certa não recebe nem guarda dinheiro."

#### T18 · modo automático (antes e depois) (10:06)

- Cabeçalho: ‹ **Pague sua cota**
- Faixa dourada: "Este Pix vale por 47:59"
- Valor: **R$ 50,00** · "2 cotas · Bolão da Firma 2026"
- Card "Para": **Carlos A. Silva** · "via AbacatePay · confira no seu banco"
- QR Code Pix (ilustrativo)
- Botão: **Copiar Pix copia e cola**
- Card (antes): **Esperando seu Pix…** — "Assim que você pagar, esta tela muda sozinha." ⏳
- Card (depois): status `confirmado às 10:07` · **Pix recebido na conta do organizador** · "Suas 2 cotas estão garantidas. Bilhete atualizado."
- Rodapé: "Sem "Já paguei": a confirmação vem do próprio Pix."

---

## Etapa 5 — Organizador marca quem pagou

Tags: **Organizador** · Todos veem a lista · Telas T23–T26

**No modo automático esta etapa some:** cada Pix pago fica verde sozinho e o organizador só acompanha o painel. Ele age apenas em exceções, como devolução ou cota de quem pagou em dinheiro.

**No modo simples**, o organizador abre o extrato do banco e confirma em lote. O identificador da cota no Pix (`FIRMA26C07`) ajuda a achar quem é quem.

- Status com cor: cinza reservada, amarelo informado, verde pago, vermelho divergente.
- "Não encontrei" volta a cota para pendente e avisa o participante com educação.
- **Cobrar no grupo** gera a mensagem com quem já pagou e quem falta. Quem cobra é a lista, não o organizador.
- Participantes veem a lista de pagos (nome e quantidade), nunca comprovantes nem telefones.
- As cotas do próprio organizador aparecem como "autodeclaradas".

### Telas desta etapa

#### T23 · modo simples (20:10)

- Cabeçalho: **Pessoas**
- Abas: Resumo | **Pessoas** (ativa) | Jogos | Transparência
- **22 de 40 cotas pagas** · R$ 550 · barra 55%
- Faixa: "Confirme 3 pagamentos informados"
- Lista:
  - BL **Bruno L.** · 2 — "FIRMA26C07 · comprovante" — `informado` (amarelo)
  - HM **Helena M.** · 1 — "reservou há 30h" — `reservada` (cinza)
  - AP **Ana P.** · 2 — "confirmado 03/12" — `pago` (verde)
  - GS **Gustavo S.** · 2 — "valor diferente" — `divergente` (vermelho)
- Botões: **Confirmar** · Não encontrei (secundário)
- Botão WhatsApp: **Cobrar no grupo**

#### T23 · modo automático (20:10)

- Cabeçalho: **Pessoas**
- Abas: Resumo | **Pessoas** (ativa) | Jogos | Transparência
- **31 de 40 cotas pagas** · R$ 775 · barra 78%
- Faixa: "Pagamentos confirmados automaticamente"
- Lista:
  - BL **Bruno L.** · 2 — "Pix recebido 10:07" — `pago`
  - AP **Ana P.** · 2 — "Pix recebido 03/12" — `pago`
  - HM **Helena M.** · 1 — "Pix vence em 18h" — `aguardando` (cinza)
  - IG **Igor G.** · 1 — "Pix expirou · cota liberada" — `expirou` (vermelho)
- Card: "Saldo na sua conta AbacatePay" · **R$ 775,00 − taxas**
- Botão WhatsApp: **Lembrar quem falta**

---

## Etapa 6 — Números: sugestões ou surpresinha

Tags: **Participantes** · Organizador escolhe o modo · Telas T27–T28

Cada participante pago pode sugerir até 6 dezenas (as "da sorte" dele). O organizador escolhe na criação um de três modos: sugestões do grupo, surpresinha total ou ele mesmo escolhe.

- As sugestões viram um ranking. As mais votadas entram primeiro nos jogos, o resto é completado com surpresinha.
- Ninguém vê os números dos outros antes do fechamento (evita "copiar a sorte").

### Surpresinha auditável

No fechamento, o servidor publica o **hash de uma semente secreta**. Depois de montar os jogos, revela a semente. Qualquer participante abre a página de verificação e refaz o sorteio: se der os mesmos jogos, ninguém sorteou de novo até gostar do resultado.

### Telas desta etapa

#### T27 · sugestão de dezenas (12:30)

- Cabeçalho: ‹ **Sugerir números**
- "Escolha até 6 dezenas. Elas entram no ranking do grupo."
- Grade de 01 a 60 (bolinhas), com 07, 13, 22, 31, 48, 59 selecionadas
- Bolas escolhidas: 07 13 22 31 48 59 · "6 de 6"
- Card "Ranking do grupo (revelado no fechamento)": "18 pessoas já sugeriram · 108 dezenas"
- Botões: **Salvar minhas dezenas** · Deixar no surpresinha (secundário)

---

## Etapa 7 — Fechamento: o app monta e sela os jogos (automático)

Tags: **Organizador aperta** · Servidor calcula · Telas T29–T31

No horário marcado (recomendado 30/12 às 18h), o bolão fecha. O app soma só o que foi **marcado como pago** e oferece formatos com o dinheiro disponível.

- **Só jogos de 6**: o máximo de jogos simples.
- **Equilibrado**: alguns jogos de 7 ou 8 e o resto de 6.
- **Concentrado**: poucos jogos grandes.
- Ou manual. Dois jogos nunca repetem combinação (regra: não podem ter 6 ou mais dezenas em comum).
- A sobra vira jogos de 6 até não caber mais. O que sobrar fica no caixa e aparece no rateio.

### Selar

Ao confirmar, a lista é **selada**: ganha data, hora e um código público (`A3F9-77C2`) que é o hash da lista. O código é enviado no grupo do WhatsApp. A partir daí ninguém, nem o organizador, consegue trocar um jogo sem que todos vejam.

### Telas desta etapa

#### T30 · revisar e selar (18:02)

- Cabeçalho: ‹ **Jogos montados**
- Card: Pago · **36 cotas · R$ 900,00**
- Abas: **Só de 6** (ativa) | Equilibrado | Concentrado
- Card: **150 jogos de 6 dezenas** · R$ 900,00 · "sobra R$ 0,00 · 42 dezenas sugeridas usadas"
- Jogos:
  - 01 — 06 10 17 23 41 58
  - 02 — 03 10 17 29 44 51
  - 03 — 02 11 19 33 47 60
- "… e mais 147 jogos"
- Botão: **Selar lista e avisar o grupo**
- Rodapé: "Depois de selada, qualquer alteração fica registrada e visível a todos."

---

## Etapa 8 — Registrar na lotérica: a folha do organizador (fora do app)

Tags: **Organizador** · Fora do app: a aposta oficial · Telas T32–T35

O app pergunta **onde ele vai registrar** e prepara a folha certa para transcrever sem erro.

- **Volante** — Cada jogo aparece na grade de 1 a 60, igual ao volante de papel. É só "copiar o desenho". Os jogos vêm agrupados por volante, com um "Marquei" para cada um.
- **Digitação ou ditado** — Um jogo por tela, números enormes, botão **Ler em voz alta** para ditar ao atendente e **Copiar números** para o app Loterias Caixa. Tela fica acesa.
- **PDF A4** — Tabela com todos os jogos, volante, caixa "registrado" e o **valor total esperado**, para conferir com o que a lotérica cobrou.

### Conferência do registro

- O organizador digita o valor que pagou. Se for diferente do esperado, o app mostra quais jogos não foram marcados.
- Jogo registrado errado: ele informa os números que saíram no bilhete. O jogo real passa a valer, marcado "corrigido", e todos são avisados.
- Não conseguiu registrar tudo: os jogos que ficaram de fora geram devolução proporcional, calculada pelo app.
- A partir de 28/12 aparece a dica "registre até 30/12".

> **Modo Bolão CAIXA oficial (recomendado pelo jurídico):** o organizador pede na lotérica um bolão próprio (até 100 cotas, até 10 jogos com a mesma quantidade de dezenas, sem tarifa quando quem organiza é o apostador). A lotérica emite **um recibo por cota**. O app associa cada recibo a um participante. Na hora do prêmio, cada um resgata a própria parte e o IR já sai na fonte de cada um. Os limites vieram de páginas oficiais e da imprensa e **as fontes divergem** (uma cita bolão mínimo de R$ 18 e cota de R$ 7; outra, R$ 10 e R$ 4). Confirmar na lotérica ou no site da Caixa.

> **Existe API para registrar a aposta?** Não. A pesquisa de 01/12/2026 não encontrou API pública nem programa de parceiros da Caixa para registrar apostas. Por isso esta etapa continua com o organizador. Detalhes na seção "O que é automático".

### Telas desta etapa

#### T32 · modo volante (09:20)

- Cabeçalho: ‹ **Folha para a lotérica**
- Abas: **Volante** (ativa) | Digitação | PDF
- "Registrados 4 de 150" · "Volante 1" · barra 3%
- Card **JOGO 05** · status `6 dezenas`
  - Grade de volante 01–60 com 03, 10, 17, 29, 44, 51 marcadas
  - Bolas grandes: 03 10 17 29 44 51
- Card: "☑ Marquei no volante" · "Jogo 06 ›"

#### T33 · digitação e ditado (09:31)

- Cabeçalho: ‹ **Jogo 05 de 150**
- Abas: Volante | **Digitação** (ativa) | PDF
- Números enormes em grade 3×2: 03 10 17 / 29 44 51
- Botões: Ler em voz alta (secundário) · Copiar números (secundário) · **Registrei este jogo**
- Indicador de progresso: ●●●●●○○○○○○○○○○○○○
- Rodapé: "Tela sempre acesa enquanto você registra."

#### T34 · PDF A4

- Título: **Bolão da Firma 2026 · Mega da Virada 2026**
- "150 jogos de 6 dezenas · selados em 30/12 18:04 · código `A3F9-77C2`"

| Nº | Dezenas | Vol. | Reg. | Nº no bilhete |
|---|---|---|---|---|
| 01 | 06 10 17 23 41 58 | V1 | ☐ | ______ |
| 02 | 03 10 17 29 44 51 | V1 | ☐ | ______ |
| 03 | 02 11 19 33 47 60 | V1 | ☐ | ______ |
| 04 | 05 12 26 38 49 55 | V1 | ☐ | ______ |
| 05 | 03 10 17 29 44 51 | V1 | ☐ | ______ |
| … jogos 06 a 150 | | | | |

- **Total esperado: R$ 900,00** (150 × R$ 6,00). Confira com o valor cobrado.
- "QR no rodapé abre o checklist no celular do organizador."

---

## Etapa 9 — Fotos dos bilhetes: a prova

Tags: **Organizador envia** · Todos conferem · Telas T36–T39

Depois de registrar, o organizador fotografa cada bilhete (ou tira print do app oficial). O prazo é **antes das 22h de 31/12**, quando as apostas encerram.

- A foto é tirada pela câmera do app, com moldura para enquadrar o bilhete.
- O servidor calcula o hash da foto e grava no histórico encadeado, que não aceita edição nem exclusão. O ponto final do histórico recebe carimbo de tempo externo.
- Para os participantes, o código de controle do bilhete aparece **borrado**: bilhete de loteria vale para quem o tem em mãos.
- Foto enviada depois do sorteio é aceita, mas ganha um selo vermelho permanente.
- Às 12h de 31/12 sem fotos, os participantes ganham o botão "Cobrar o organizador". O co-organizador também pode enviar.

### Telas desta etapa

#### T38 · transparência (09:52)

- Cabeçalho: **Transparência**
- Abas: Resumo | Pessoas | Jogos | **Transparência** (ativa)
- Linha do tempo:
  - ✓ **30/12 18:04** Jogos selados · A3F9-77C2
  - ✓ **31/12 09:40** 150 de 150 jogos registrados
  - ✓ **31/12 09:52** 30 fotos publicadas, antes do encerramento
  - ○ **01/01 11:00** Sorteio (pendente)
- Miniaturas de fotos: "jogos 1–5 ✓", "jogos 6–10 ✓", "jogos 11–15 ✓"
- "Código do bilhete borrado para participantes. Cada foto tem hash e horário do servidor."
- Botões (secundários): Ver histórico completo · Algo não bate? Avisar

---

## ★ O bilhete digital do participante

Tags: **Participante** · Vale da etapa 3 à 12 · Telas T20–T22

É o comprovante de cota que fica na carteira do app (aba **Bilhetes**). Ele muda de aparência conforme o status, então o participante sabe em um olhar onde está.

Estados do bilhete: `reservada` → `pagamento informado` → `paga` → `registrada` → `premiada` → `prêmio enviado` → `recebido`

- Mostra cota, titular, valor, participação no prêmio, todos os jogos, as fotos dos bilhetes oficiais e o resultado.
- QR de verificação: qualquer pessoa com o código confere que a cota existe e está paga, sem ver telefone, valores nem fotos.
- Compartilhar gera uma imagem para o status do WhatsApp. As fotos dos bilhetes oficiais **nunca** vão nessa imagem.
- No modo Bolão CAIXA, o bilhete também mostra o número do recibo oficial da cota daquela pessoa.

Mini-bilhetes de exemplo:

1. **Cota 07** · Bruno L. · R$ 25 · `reservada` — em cinza, com faixa vermelha "NÃO VÁLIDO ATÉ O PAGAMENTO"
2. **Cota 07** · Bruno L. · R$ 25 · `paga` — "marcado como pago pelo organizador em 03/12"
3. **Cota 07 · premiada** · Quina + 3 quadras · `sua parte: R$ —` (borda dourada)

### Telas desta etapa

#### T20 · bilhete digital (10:15)

- Cabeçalho: ‹ **Meu bilhete**
- Bilhete:
  - Topo: "COTA CERTA · BILHETE DE COTA" · **Bolão da Firma 2026** · "Mega da Virada 2026 · concurso 3100"
  - Cota: **07 de 36** · status `paga ✓`
  - Titular: **Bruno Lima** · R$ 25,00
  - "marcado como pago por Carlos A. Silva · 03/12 11:30"
  - "Participação: 1/36 = **2,78%** do prêmio"
  - (picote)
  - "Jogos do bolão (de todos)": 06 10 17 23 41 58 / 03 10 17 29 44 51
  - "+ 148 jogos · selados 30/12 18:04 · A3F9-77C2"
  - (picote)
  - QR de verificação · "Verificação" · `CC-FIRMA26-07-K7Q2` · cotacerta.app/v/K7Q2
- Botões: **Compartilhar** · Combinados (secundário)

---

## Etapa 10 — Resultado: o app confere sozinho (automático)

Tags: **Servidor** · Todos recebem o aviso · Telas T40–T42

Na manhã do sorteio aparece a contagem regressiva com "seus 150 jogos estão registrados ✓". Assim que as dezenas saem, o servidor confere todos os jogos de todos os bolões e avisa por notificação e por mensagem pronta para o grupo.

- Fonte do resultado: a API de resultados das Loterias Caixa (pública, mas sem documentação oficial) como tentativa. A garantia é a entrada manual com **dupla confirmação**, feita uma vez pela equipe do app para todos os bolões.
- Enquanto não há confirmação oficial, o resultado aparece como "provisório".
- Conta para jogos de mais de 6 dezenas: um jogo de *n* dezenas com *k* acertos gera C(k,j)·C(n−k,6−j) prêmios de *j* acertos. Exemplo: jogo de 8 com 5 acertos = 3 quinas e 15 quadras.
- Jogo corrigido no registro é conferido pelo bilhete real. Jogo não registrado aparece como "teria acertado, mas não foi registrado".

### Telas desta etapa

#### T41 · resultado (11:18)

- Cabeçalho: **Resultado**
- "Mega da Virada 2026 · concurso 3100 · 01/01/2027"
- Dezenas sorteadas (bolas douradas): 04 10 17 29 44 55
- "Resultado oficial · conferido às 11:17"
- Destaque dourado: **O bolão foi premiado!** · "1 quina · 3 quadras"
- "Jogos premiados":
  - 03 **10 17 29 44** 51 — `quadra`
  - **04 10 17** 22 **44 55** — `quina`
- Botões: **Ver divisão do prêmio** (dourado) · **Avisar o grupo** (WhatsApp)

---

## Etapa 11 — Rateio: de onde vem cada centavo (automático)

Tags: **Servidor calcula** · Organizador informa o valor recebido · Telas T43, T44, T47

O app mostra a conta inteira: prêmio bruto por faixa, IR retido, líquido, valor por cota e sobra de arredondamento.

- **IR de 30% vem retido na fonte.** O rateio usa o valor líquido que o organizador informa, com comprovante. Se for diferente do calculado, ele explica a diferença e todos veem.
- Divisão ao centavo pelo método do maior resto: a soma sempre fecha com o líquido. O documento jurídico usa truncamento: escolher um método e escrever no Termo de Rateio (apontado pelo contador no debate).
- Só entram cotas pagas e não reembolsadas no fechamento.
- Prêmio alto (acima do limite de resgate em lotérica) abre o guia: guardar o bilhete original, resgate em agência, prazo de 90 dias, consultar contador sobre o repasse.

> **Atenção fiscal (jurídico):** no bolão informal, um só resgata e repassa aos outros, e esse repasse pode ser visto como doação (ITCMD). O **Termo de Rateio**, aceito por todos antes do sorteio, documenta que o prêmio é de todos. No modo Bolão CAIXA esse problema não existe: cada recibo é resgatado pelo próprio dono.

### Telas desta etapa

#### T43 · rateio (valores oficiais entram aqui) (14:02)

- Cabeçalho: ‹ **Divisão do prêmio**
- Chips: Estimado | **Oficial** (ativo) | Recebido
- Card "De onde vem o dinheiro":
  - Quina · 1 jogo — R$ [oficial]
  - Quadra · 3 jogos — R$ [oficial]
  - Prêmio bruto — **R$ B**
  - IR retido (30%) — − R$ 0,30·B
  - **Líquido do bolão — R$ L**
- Card: Cotas pagas **36** · Por cota **R$ L ÷ 36**
- "Quem recebe quanto":
  - Ana P. · 2 cotas — **2 partes**
  - Bruno L. · 1 cota — **1 parte**
- Campo: "Valor recebido da Caixa: R$ ____ · anexar comprovante"
- Botão: **Confirmar rateio**

---

## Etapa 12 — Organizador paga os prêmios (fora do app)

Tags: **Organizador paga** · Participante confirma · Telas T44–T46

O organizador vê a lista de quem recebe quanto, com a chave Pix de cada um e botões de copiar. Paga pelo banco dele, anexa o comprovante e marca "enviado". O participante toca **Recebi**.

- Fim do ciclo: cada cota termina em "prêmio recebido" confirmado pelo próprio dono.
- Organizador que some: depois de 5 dias, os participantes veem "prêmio pendente", botão de cobrar, contato do co-organizador e o **dossiê em PDF** (combinados, pagos, jogos selados, fotos com horário, rateio, histórico). O app não obriga ninguém a pagar e diz isso com clareza.
- A reputação do organizador ("organizou 3 bolões, prêmios pagos") aparece nos próximos convites.
- Ao encerrar: **Repetir este bolão** com o mesmo grupo no próximo concurso, que é o que segura o app depois da Virada.

### Telas desta etapa

#### T45 · pagar prêmios (15:40)

- Cabeçalho: ‹ **Pagar os prêmios**
- "12 de 36 cotas pagas" · "R$ — de R$ L" · barra 33%
- Abas: **A pagar (24)** (ativa) | Enviados (8) | Confirmados (4)
- Item **Bruno L. · 1 cota** — `a pagar` — "Pix: (11) 9••••-4321" — botões Copiar chave · Copiar valor · **Marcar como pago**
- Item **Ana P. · 2 cotas** — `sem chave` — botão WhatsApp **Pedir chave no WhatsApp**
- Item **Felipe R. · 1** — `recebido ✓`

#### T44 · meu prêmio (16:05)

- Cabeçalho: **Seu prêmio**
- Valor (dourado): **R$ L ÷ 36** · "1 cota de 36 · Bolão da Firma 2026"
- Linha do tempo:
  - ✓ 01/01 Bolão premiado
  - ✓ 01/01 Rateio oficial divulgado
  - ✓ 03/01 Carlos recebeu o prêmio · comprovante
  - ✓ 04/01 Carlos enviou sua parte · comprovante
  - ○ **Confirme que recebeu**
- Botões: **Recebi ✓** · Não recebi (secundário)
- Rodapé: "O Cota Certa registra tudo, mas não decide disputas entre participantes."

---

## O debate dos 15 usuários

15 agentes (5 Antigravity, 5 Codex, 5 Claude Code) interpretaram usuários e especialistas, escreveram propostas, leram as dos outros, rebateram e votaram em 5 cada (peso 5 a 1). Conclusão: em 2026 o app ganha pela **confiança verificável**; no longo prazo vira uma ferramenta de **dinheiro em grupo com prestação de contas**. Textos completos em `planejamento/debate/` e síntese em `planejamento/debate/sintese.md`.

| # | Proposta | Quem propôs | Votos | Pontos | Quando |
|---|---|---|---:|---:|---|
| 1 | **Travar e versionar quem recebe o Pix**, com pausa e aviso a todos quando a chave muda | Segurança | 7 | 29 | MVP |
| 2 | **Cobrar o software sem ligação com o tamanho do bolão** (preço fixo ou plano por recursos, mostrado antes de publicar) | Advogada | 7 | 17 | MVP · ver conflito abaixo |
| 3 | **Conciliação com estado "verificando pagamento"**: Pix nunca se perde nem conta duas vezes | Confiabilidade | 4 | 18 | MVP |
| 4 | **Painel de suporte só de leitura**, com ações auditadas | Suporte | 4 | 6 | MVP |
| 5 | **Escolher o canal e travar regras do Bolão CAIXA na criação** | Dono de lotérica | 3 | 14 | MVP |
| 6 | Tela de participação com status claros | Acessibilidade | 3 | 12 | MVP |
| 7 | Denúncia que não passa pelo organizador, com protocolo | Segurança | 3 | 11 | MVP |
| 8 | Recuperação de conta segura (não pelo organizador) | Segurança | 3 | 10 | MVP |
| 9 | "Grupo" acima do bolão no modelo de dados | Head de produto | 3 | 10 | MVP (dados) |
| 10 | Tela "Caixa do bolão" fechando ao centavo | Contador | 3 | 9 | MVP simples |

> **Conflito com a seção "Como ganhar dinheiro":** o debate (7 votos, incluindo o agente de vendas) pede cobrança **sem ligação com o número de participantes**, porque cobrar por faixa liga a receita ao tamanho do bolão (risco jurídico apontado pela advogada) e pode travar o organizador de surpresa. A seção "Como ganhar dinheiro" propõe o **Passe do Bolão por faixa de participantes** (R$ 4,90 a R$ 79). As duas propostas ficam na página até vocês decidirem. Um meio-termo possível: preço fixo por bolão até o teto, mostrado antes de publicar, mais o Grupo Fixo e o Kit Prêmio já propostos.

### Conflitos e o que foi decidido

| Conflito | Lados | Decisão recomendada |
|---|---|---|
| AbacatePay automático na Virada | Rafa e Carlos querem; advogada, confiabilidade, segurança, suporte e growth preferem o simples | Simples como padrão. Automático só em beta fechado, ligado depois do aceite escrito do AbacatePay, conciliação pronta e plantão de 30/12 a 01/01. Taxa do Pix nunca entra na cota. |
| Reputação no convite | Bruno quer ver; advogada, head de produto e segurança não | 2026: só gravar os eventos, sem selo. 2027: fatos numéricos com os pontos negativos, só dentro do grupo. |
| Teto de participantes | 50 (growth, advogada) · 100 (lotérica) · 200 (pastor) | 100 se o ensaio de pico passar, senão 50. Acima de 100 só em 2027, em blocos independentes. |
| CPF | Contador quer; LGPD e Dona Cida não | Nunca na reserva. Opcional no Termo, exigido só para repasse alto. |
| Nomes de quem não pagou no grupo | Carlos quer cobrar; acessibilidade e LGPD não | Não vão para o grupo por padrão; a lista mostra só quem pagou. |
| Bloqueio automático do organizador | Bruno quer; suporte é contra | Só depois de triagem humana. |
| Caixa da Turma / bolão de futebol | Rafa quer; contador, Bruno e advogada com ressalvas | Caixa só para sobras, com opção individual, nunca prêmio. Futebol só sem dinheiro. |

### Roadmap

**Virada 2026 (MVP)**

- Os 10 primeiros do ranking
- Modo simples e dinheiro em mãos como padrão
- Bolão CAIXA pré-selecionado em grupos presenciais
- Letra grande e "Confira antes de pagar"
- Dossiê e exportação mínimos

**2027**

- Grupo permanente com escolha do participante
- Repetir bolão e calendário de concursos especiais
- Outras loterias (Lotofácil, Quina, Mega regular)
- Reputação factual, resumo para o IR, fiscal sorteado
- Ranking "Pé-Quente" sem dinheiro

**2028 em diante**

- Núcleo "dinheiro em grupo": rachas, vaquinhas, presentes, viagens
- Coleta comunitária com notas na Transparência
- Vários arrecadadores e modo lotérica parceira
- Sempre sem carteira no app e sem vitrine pública

---

## O que é automático

Regra geral: o organizador **aprova** em vez de **fazer**. Tudo abaixo entra no plano. A última coluna diz o que continua com ele e por quê.

| Etapa | O app faz sozinho | O organizador só | Prioridade |
|---|---|---|---|
| **1 · Criar** | "Repetir bolão" copia grupo, regras e chave do bolão anterior. A calculadora sugere valor e número de cotas pelo tamanho do grupo. | Revisa e publica | Depois do MVP |
| **2–3 · Convite e reserva** | Lembretes por notificação para quem abriu o link e não reservou. Reserva vence sozinha e a lista de espera chama o próximo. | Compartilha a mensagem pronta no grupo (1 toque) | **MVP** |
| **4–5 · Pagamento** | Modo automático: Pix pelo AbacatePay do organizador, confirmação por webhook, Pix expira junto com a reserva. | Nada, salvo exceções | **MVP** |
| **4–5 · Devolução** | Pagou a mais, pagou duas vezes ou desistiu antes do fechamento: o app prepara o reembolso para o próprio pagador. Exige a permissão de reembolso na chave (opcional). | Toca "devolver" | Depois do MVP |
| **6 · Números** | Quem não sugeriu até o prazo entra no surpresinha. O ranking fecha sozinho. | Nada | **MVP** |
| **7 · Fechamento** | No horário marcado: fecha, monta os jogos no formato escolhido na criação, sela a lista, publica o código e avisa todos. | Recebe "seus jogos estão prontos" | **MVP** |
| **8 · Registro** | Divide os jogos pelos limites de cada canal, gera folha e PDF, lembra do prazo a partir de 28/12. | **Registra a aposta** (não automatizável, ver abaixo) | **MVP** |
| **9 · Fotos** | Hash e carimbo de hora. Leitura dos números da foto no celular (ML Kit) e comparação com os jogos selados; só os que não batem vão para o organizador. Sem fotos às 12h de 31/12: cobra o organizador e depois o co-organizador. | Tira as fotos e resolve divergências | Leitura: depois do MVP |
| **10 · Resultado** | Busca o resultado, confere todos os jogos, avisa todos e deixa a mensagem do grupo pronta. | Nada | **MVP** |
| **11 · Rateio** | Busca o valor oficial de cada faixa junto com o resultado e calcula o rateio estimado ao centavo. | Confirma o valor recebido de verdade | **MVP** |
| **12 · Prêmios** | Lista com chave e valor de cada um, botões de copiar, cobrança de quem não informou chave, "Recebi" do participante. | **Paga no banco** (ver abaixo) | **MVP** |
| **Fim** | Dossiê em PDF, reputação do organizador e "Repetir no próximo concurso". | Nada | Depois do MVP |

### Por que o registro da aposta não é automático

Pesquisado em 01/12/2026: **não existe API pública da Caixa para registrar apostas** nem programa de parceiros para isso. Os canais autorizados são as lotéricas, o portal e o app Loterias CAIXA e o Internet Banking CAIXA. O único programa de afiliados encontrado é o da Instantânea Digital (raspadinha), para lotéricas. Empresas que registram apostas por clientes estão sendo processadas pela Caixa (caso "Unindo Sonhos", suspensão mantida pelo TRF-1). Um robô usando o app da Caixa por outra pessoa seria o mesmo problema.

### Por que o pagamento dos prêmios não é automático

Para o app mandar Pix aos ganhadores, a chave do AbacatePay do organizador precisaria da permissão de saque. Isso quebra a proteção "o app não consegue tirar dinheiro da sua conta" e faz o app movimentar dinheiro de prêmio.

### A maior automação: modo Bolão CAIXA

No Bolão CAIXA oficial cada participante tem o próprio recibo e resgata a própria parte. As etapas 11 e 12 somem para o organizador: ele não recebe, não calcula e não repassa prêmio.

### Novidade útil (nov/2026)

Segundo a imprensa, a Caixa passou a pagar por Pix prêmios de até R$ 2.428,80 de apostas feitas nos canais digitais. Se o organizador registrar pelo app Loterias CAIXA, prêmios pequenos (quadra, quina) chegam sem ir à lotérica.

> **WhatsApp:** a API oficial é paga e feita para mensagens individuais com modelos aprovados pela Meta. Postar no grupo da galera continua sendo um toque do organizador na mensagem pronta. Avisos individuais saem por notificação do app.

---

## Por trás: como o sistema é montado

Atualizado em 01/12/2026: o app será feito em **Flutter**, com o mesmo código para Android, iOS e Web, e o Supabase como servidor. A estimativa original do agente técnico (cerca de 17,5 dias de desenvolvimento) era para um site em Next.js e precisa ser refeita para Flutter.

**Diagrama: arquitetura do sistema** (legenda: [app] = verde, [servidor] = azul, [fora] = laranja)

Caixas:

- [app] **App Flutter** — Android, iOS e Web com o mesmo código; Web abre pelo link do WhatsApp
- [app] **Edge Functions (Supabase)** — prévia do link (imagem dinâmica), webhooks AbacatePay, Pix, PDF; rotas `/b/CODIGO` · `/v/CODIGO` · `/verificar`
- [servidor] **Supabase** — Postgres + RLS, login por telefone, fotos no Storage, tempo real; transições em função travada no banco
- [servidor] **Tarefas agendadas** — vencer reservas, fechamento, buscar resultado, conferir, rateio; log encadeado + carimbo de tempo
- [fora] **AbacatePay** — cotas: conta do organizador; pacotes: conta do app; aviso de Pix pago por webhook
- [fora] **Resultado** — API Caixa (sem doc oficial) + manual 2x
- [fora] **Fora do sistema** — Pix entre pessoas (bancos); aposta na lotérica / app Caixa; o app só registra o que aconteceu

Setas:

- App Flutter → Edge Functions
- Edge Functions → Supabase
- Supabase → Tarefas agendadas
- Resultado → Tarefas agendadas
- Edge Functions → AbacatePay

### Ciclo de vida do bolão

`rascunho` → `aberto` → `fechado` → `montado` → `registrado` → `sorteado` → `rateado` → `encerrado`

Mais o estado "cancelado". Cada passagem é uma função no banco que trava o bolão, para que duas ações não aconteçam ao mesmo tempo.

### Dados principais

- Bolão, Cota, Participante, Pagamento
- Sugestão, Jogo, Bilhete (foto + hash)
- Resultado, Rateio, Evento de auditoria
- Plano / Compra, Configuração da loteria

Dinheiro sempre em centavos. Preço, prazos, faixas e IR ficam numa tabela de configuração, não no código.

### Pacotes Flutter previstos

- `supabase_flutter`: login por telefone, banco, fotos, tempo real
- `go_router` + `app_links`: rotas e link do convite
- `flutter_riverpod`: estado
- `qr_flutter`: QR do Pix e do bilhete
- `camera` / `image_picker` + `crypto`: foto do bilhete e hash
- `pdf` + `printing`: folha A4 da lotérica
- `flutter_tts` + `wakelock_plus`: ditar jogos com a tela acesa
- `share_plus` + `url_launcher`: WhatsApp
- `firebase_messaging`: avisos
- `purchases_flutter` (RevenueCat): pacotes nas lojas

Lista inicial; versões e escolhas finais na hora de criar o projeto.

### Como chegar a tempo da Virada

- **Web primeiro:** a versão Flutter Web não passa por revisão de loja e já resolve o convite pelo WhatsApp.
- **Google Play:** conta pessoal nova precisa de 12 testadores por 14 dias antes de publicar. Começar o teste fechado já. Conta de empresa (CNPJ) não tem essa exigência.
- **Política das lojas:** app ligado a loteria pode passar pela revisão de jogos com dinheiro real. Descrever com clareza: organiza, não vende apostas, não recebe dinheiro.
- **Venda do pacote:** dentro do app de loja, em regra, tem que ser pela cobrança da Google Play / Apple (RevenueCat). Na Web, pelo AbacatePay. Confirmar as regras atuais das lojas.

### Confiança, em camadas

- Lista de pagos visível ao grupo
- Jogos selados com código público
- Surpresinha com semente revelada
- Fotos com hash antes das 22h de 31/12
- Histórico encadeado que não se apaga
- Dossiê em PDF no final

---

## Onde o AbacatePay entra

Consultei a documentação atual do AbacatePay. Ele gera cobranças Pix por API, avisa por webhook quando o Pix é pago e permite criar chaves de acesso com permissões limitadas.

### Conta do organizador: as cotas (modo automático)

- Cada organizador tem a própria conta e conecta ao app com uma chave que só cria e lê cobranças Pix e cria o webhook.
- A chave não tem permissão de saque nem de envio de Pix.
- O webhook de Pix pago confirma a cota na hora. Se o aviso falhar, o app consulta a cobrança de novo.
- O webhook é validado pelo segredo na URL e pela assinatura do corpo.

### Conta do app: a receita

- Na versão Web, o organizador compra o Passe do Bolão (faixas de 10, 25, 50, 100…) por Pix e o webhook libera as vagas na hora.
- Nos apps Android e iOS, a venda do pacote é um item digital e, em regra, precisa usar a cobrança da loja (RevenueCat, como o Bolão Entre Amigos).
- O Pix das cotas pelo AbacatePay do organizador é pagamento entre pessoas, não compra dentro do app. Confirmar com as políticas das lojas.

### Não usar: subconta com split

- O Pix das cotas entraria na conta do app e depois seria repassado. O app vira intermediário do dinheiro do bolão, que é o risco jurídico principal.
- Antes de lançar, perguntar ao suporte do AbacatePay se aceitam contas usadas para cotas de bolão de loteria.

---

## Como o app ganha dinheiro

Proposta de monetização a partir de uma pesquisa de mercado, concorrentes, regras e ferramentas feita em 01/12/2026. Preços e números são proposta para testar nesta Virada, não decisão. Não é parecer jurídico.

> **Princípio:** o Cota Certa vende **software ao organizador**. Nunca cobra sobre a cota, a aposta, o valor arrecadado ou o prêmio. Assim ele continua longe da "intermediação" de apostas que a CAIXA contesta na Justiça e não entra no fluxo do dinheiro.

### 1. Passe do Bolão (a receita principal)

Pagamento único do organizador, por bolão: por Pix (AbacatePay) na versão Web e pela cobrança da loja nos apps Android/iOS. O que gera receita é ter **muitos bolões pagando pouco**, não bolões gigantes: por isso a faixa grátis é pequena e o primeiro preço é baixo. A cobrança aparece quando o bolão passa do limite grátis (tela T17) e, no mais tardar, antes de **selar a lista** (etapa 7), que é quando o organizador mais precisa provar ao grupo que está tudo certo.

| Participantes | Preço | Observação |
|---|---:|---|
| até 3 | grátis | Com a marca do Cota Certa. Serve para o app se espalhar: quem participa vira organizador depois. |
| 4 a 10 | R$ 4,90 | O caso mais comum entre amigos e família. |
| 11 a 25 | R$ 9,90 | |
| 26 a 50 | R$ 19,90 | |
| 51 a 100 | R$ 39,90 | |
| mais de 100 | R$ 79,00 | Exige Organizador Verificado. |

O passe inclui: lista selada com código público, fotos dos bilhetes com hash, conciliação automática do Pix (modo AbacatePay), termo do bolão em PDF com data anterior ao sorteio e demonstrativo do rateio. Âncora de valor: o Bolão CAIXA vendido pela lotérica paga até 35% de tarifa sobre a cota; o bolão dos próprios amigos não paga nada, e R$ 4,90 por todo o bolão é irrelevante perto de cotas de R$ 10 a R$ 50.

### 2. Outras fontes de receita

**Pacotes de créditos**

- 3 bolões por R$ 12,90
- 10 bolões por R$ 34,90
- Dilui a taxa do Pix: R$ 0,80 do AbacatePay num passe de R$ 4,90 é 16%.
- Para quem organiza na firma, na família e com os amigos.

**Kit Prêmio (só se ganhar)**

- Preço fixo de R$ 49 a R$ 99, nunca porcentagem do prêmio.
- Termo de partilha assinado por todos (protege contra ITCMD), demonstrativo ao centavo, recibo por participante, roteiro de IR.
- Acontece pouco, mas quem ganhou paga sem pensar.

**Organizador Verificado**

- R$ 9,90 por ano.
- Documento conferido e Pix no CPF do próprio organizador.
- Responde ao medo de golpe de bolão. Obrigatório acima de 100 participantes e no bolão aberto.

**Grupo Fixo (recorrente)**

- R$ 14,90 por mês ou R$ 99 por ano: Pix Automático na Web, assinatura da loja nos apps.
- Bolões ilimitados de qualquer loteria, histórico do grupo, controle da sobra de um bolão para o outro.
- Para turmas que jogam sempre: Mega acumulada, Lotofácil da Independência, Quina de São João.

**Empresas (2027)**

- Bolão da firma, para RH e associações: R$ 199 por ano.
- Lotéricas: painel para gerenciar os clientes de bolão, R$ 99 a R$ 299 por mês. Antes, ler as regras da CAIXA para lotéricas.

### 3. O que fica de fora

| Modelo | Risco | Por quê |
|---|---|---|
| Assinatura ou passe do organizador, recursos premium, software para lotéricas | Baixo | É venda de software, sem ligação com o valor apostado. |
| Taxa de conveniência cobrada de cada participante | Cinzento | Parece tarifa sobre aposta e torna o app fornecedor do participante perante o Código de Defesa do Consumidor. |
| Porcentagem sobre o valor arrecadado (via split) | Cinzento | Obrigaria o app a ser a conta principal no AbacatePay, com o dinheiro das cotas passando por ele. |
| Porcentagem do prêmio | Alto | Liga a receita diretamente ao resultado da loteria. |
| Vender cotas a desconhecidos / marketplace com comissão | Alto | É o modelo dos sites (Sorte Online, Mega Loterias e outros) que a CAIXA processa. |
| Afiliação com sites de bolão ou casas de aposta | Alto | A CAIXA lista esses sites como não autorizados; afiliados respondem junto pelas regras de publicidade. |

### 4. Quanto isso rende

Cenário ilustrativo. Ninguém publica quantos bolões informais existem; a distribuição por tamanho abaixo é suposição.

| Premissa | Valor |
|---|---:|
| Bolões na Virada | 2.000 |
| Por tamanho: até 3 / 4–10 / 11–25 / 26–50 / 51+ | 25% / 45% / 20% / 8% / 2% |
| Bolões acima do grátis que pagam o passe | 40% |
| Preço médio do passe | ≈ R$ 8,80 |
| **Receita de passes, já tirando a taxa do Pix** | **≈ R$ 4.800** |
| Com pacotes, Kit Prêmio e selo | ≈ R$ 6.000 |
| Mesmo cenário com 10.000 bolões | ≈ R$ 25–30 mil |

> **Leitura honesta:** a Virada paga a infraestrutura e prova que o preço funciona, mas não sustenta uma empresa. O negócio de verdade depende do Grupo Fixo e das empresas em 2027 (por exemplo, 500 grupos a R$ 99 por ano = R$ 50 mil recorrentes). A Lotofácil da Independência 2025 arrecadou cerca de R$ 781 milhões, um quarto da Virada: há demanda fora de dezembro.

### 5. Mercado e concorrentes

**Tamanho**

- Mega da Virada 2025: R$ 3,05 bilhões em 112 milhões de apostas (+22,6% sobre 2024).
- Bolões levaram 2 dos 6 prêmios principais em 2025 e 5 de 8 em 2024.
- Loterias CAIXA arrecadam cerca de R$ 26 bilhões por ano.

**Concorrentes diretos**

- O verdadeiro concorrente: grupo de WhatsApp + planilha + foto do bilhete, de graça.
- Bolão Fácil (PWA grátis): controla cotas, mas os dados ficam só no navegador do organizador, sem Pix, prova ou conferência.
- Bolão Entre Amigos: pacotes por bolão, grátis até 4.
- Não encontramos bot de WhatsApp para bolão.

**Indiretos e referências de preço**

- Bolão CAIXA online: tarifa fixa de 35%.
- Vakinha: cerca de 6,4% + R$ 0,50 por doação, e fica com o dinheiro.
- Sympla: 10% do ingresso, mínimo R$ 2,50.
- Splitwise Pro: a partir de R$ 9,90. Apps de bolão da Copa: R$ 7,90 a R$ 18,90 por vaga.

**O espaço que ninguém ocupa**

- Visão para os participantes, não só para o organizador.
- Prova individual e verificável de cada cota.
- Prova do bilhete registrada antes do sorteio.
- Bolões recorrentes além da Virada.

> **Golpes mostram a dor:** em São José da Bela Vista (SP), um bolão ganhou mais de R$ 108 milhões na Virada de 2022 e reclamantes dizem que 44 pessoas pagaram, mas só 9 nomes estavam no bilhete. No Ceará, mais de 500 pessoas caíram num bolão falso com vídeo feito por IA. O Aos Fatos achou mais de 200 anúncios de bolão falso da Virada na Meta. O Cota Certa vende justamente a prova contra isso.

### 6. Ferramentas e custos

| Item | O que a pesquisa achou | Impacto |
|---|---|---|
| Pix (AbacatePay) | R$ 0,80 fixo por Pix, sem mensalidade. Asaas: R$ 1,08 a R$ 2,15. Mercado Pago: 0,99%. | Puxa para passes acima de R$ 4,90 e pacotes. |
| WhatsApp Business API | A política da Meta (set/2026) não permite conteúdo de loteria no Brasil. | Convites só por link wa.me enviado pelo próprio usuário. Nada de disparo automático. |
| Stripe | Proíbe loterias. | Descartada. |
| Lojas de apps | Apple 10% e Google até 15% no Brasil em 2026 sobre o Passe vendido dentro do app. | Com Flutter, a versão Web vende por Pix sem comissão; nos apps a venda passa pela loja (RevenueCat). A margem é maior quando o organizador compra pela Web. |
| Resultado | API da CAIXA e API comunitária funcionaram no teste; nenhuma tem garantia. | Manter a dupla confirmação manual já prevista. |
| Infra (Supabase + hospedagem da Web) | Estimativa feita para Vercel + Supabase, antes da troca para Flutter: cerca de R$ 250–550 por mês com 100 bolões, R$ 550–820 com 1.000, R$ 1.300–2.500 com 10.000 (pico, sem teste de carga). | Coberto pela receita de passes já com poucas centenas de bolões pagos. |

---

## Ideia em avaliação: bolões abertos

A ideia: manter tudo igual (Pix direto ao organizador, app sem dinheiro), mas deixar o organizador abrir o bolão para pessoas de fora, como um servidor de jogo público. Hoje o plano diz "Não existe vitrine pública de bolões" (etapa 2).

**Golpe fica fácil** — Com estranhos, a pessoa paga Pix a quem nunca viu e não tem como recuperar. Uma lista de bolões abertos vira o lugar ideal para golpista juntar cotas e sumir antes de registrar o jogo.

**Organizador vira vendedor de cotas** — Entre amigos é rateio informal. Recolher dinheiro de desconhecidos se parece com a revenda que a CAIXA combate. O app, como quem divulga e aproxima, pode ser visto como intermediário pelo Código de Defesa do Consumidor.

**Plataformas e anúncios** — Divulgar "entre no meu bolão" para o público esbarra nas regras de publicidade de loteria e nas políticas da Meta.

| Versão | Como funciona | Risco | Proposta |
|---|---|---|---|
| **Bolão por indicação** | O organizador permite que cada participante convide mais gente, até um limite. Amigo de amigo, por link, sem lista pública. | Baixo | Lançar agora |
| **Aberto com organizador verificado** | Documento e Pix no CPF do organizador, limite de cotas, termo assinado por todos, prova do bilhete obrigatória antes do sorteio. Link aberto, mas sem página de busca. | Médio | Depois de falar com advogado |
| **Lista pública só de lotéricas** | Só lotérica credenciada abre bolão público (o Bolão CAIXA oficial dela) e paga assinatura para aparecer. Dinheiro não passa pelo app. | Médio | Testar em 2027, com consulta jurídica |
| **Lista pública de bolões abertos** | Qualquer pessoa procura e entra em bolão de qualquer organizador. | Alto | Não fazer |

> **O que pode mudar o cenário:** o CADE abriu processo contra a CAIXA (fev/2025) e impediu, por enquanto, que ela descredencie lotéricas que trabalham com sites intermediários. A Secretaria de Prêmios e Apostas diz que não há proibição expressa à intermediação. Se o CADE decidir contra a CAIXA, a versão com lotéricas fica mais segura. Vale acompanhar.

---

## O que falta você decidir

(Mantida a ordem em que os itens aparecem no documento original.)

1. **Qual é o modo padrão** — **Bolão CAIXA oficial** (cada um com recibo, resgata e paga o próprio IR, até 100 cotas) ou **bolão entre amigos** (mais flexível, mas um só resgata e repassa). O jurídico recomenda o oficial.
2. **Plano grátis e preços** — Proposta: grátis só até **3 participantes** (o Bolão Entre Amigos usa 4) e Passe do Bolão de R$ 4,90 a R$ 79 por faixa. Ver [Como ganhar dinheiro](#como-o-app-ganha-dinheiro). Falta vocês dois baterem o martelo.
3. **Nome** — "Cota Certa" (recomendado), "Bolão Limpo" ou "Racha da Virada" como campanha. Verificar registro de marca.
4. **Advogado e contador** — Validar a premissa "o app só organiza", os textos obrigatórios das telas, a LGPD (o organizador é o controlador dos dados) e a parte fiscal do repasse. Incluir: o modelo de cobrança do Passe, o Kit Prêmio e a versão "bolão aberto"; e a tributação da receita do próprio app (Simples/ISS).
5. **Bolões abertos** — Proposta: lançar só o **bolão por indicação** agora; "aberto com organizador verificado" depois do advogado; nunca a lista pública aberta a qualquer um. Ver [Bolões abertos](#ideia-em-avaliação-bolões-abertos).
7. **Passe por faixa ou preço fixo** — O debate dos 15 pediu cobrança sem ligação com o número de participantes; a seção "Como ganhar dinheiro" propõe o Passe por faixa. Escolher um modelo (ou o meio-termo) e levar ao advogado. Ver [Debate dos 15](#o-debate-dos-15-usuários).
8. **O que cabe até a Virada** — O MVP pedido pelo debate é grande. Decidir o que entra nos cerca de 14 dias de desenvolvimento e o que fica para 2027.
6. **Confirmar com o AbacatePay** — Pedir por escrito que aceitam (a) contas de organizadores recebendo cotas de bolão e (b) a conta do app vendendo o Passe. A Stripe proíbe loterias; outros provedores podem ter regra parecida.

Documentos completos do debate: `planejamento/produto-ux.md` (48 telas e todas as mensagens), `planejamento/regras-juridico.md` (fontes oficiais e avisos por tela) e `planejamento/tecnico.md` (modelo de dados, Pix, algoritmos).
