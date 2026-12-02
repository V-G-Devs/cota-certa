# Mapeamento do Frontend — Cota Certa (Flutter + Web do Convite)

> Atualizado em 2026-12-02 com as decisões D-01 a D-14 (ver DECISOES.md).

Documento de referência do frontend do **Cota Certa** (Android, iOS e Web com a mesma base Flutter; **na Virada 2026 o app sai só na Web — Flutter Web —, e as lojas Google Play/App Store ficam para depois da Virada, D-12**), alinhado ao plano do sistema (`docs/fluxo/00-fonte/plano-cota-certa.md`) e ao inventário de telas do canvas (`docs/fluxo/00-fonte/telas-do-canvas.md`).

Regras invariantes refletidas em toda a interface:

- O app nunca recebe, guarda ou movimenta o dinheiro do bolão. Textos proibidos: "compre sua cota", "checkout", "o Cota Certa recebeu", "R$ 1 bilhão" e qualquer menção visual à marca da CAIXA.
- O app não registra apostas nem paga prêmios automaticamente.
- Valores monetários trafegam em centavos (inteiros) e são formatados na camada de apresentação. Parâmetros de loteria (preço da aposta, prazos, faixas, alíquota de IR) vêm de tabela de configuração no backend.
- LGPD: participantes veem apenas nome curto e quantidade de cotas de quem pagou. Telefone, comprovante e CPF de outros participantes nunca são exibidos a terceiros.
- Status sempre comunicados por cor + texto (nunca só cor). Toque mínimo de 44 px e contraste mínimo de 4,5:1.
- Em 2026 (só Web, D-12): o que depende de app instalado — push nativo (FCM), câmera nativa, compra na loja (RevenueCat), links universais do app — fica **depois da Virada**. Cada tela abaixo diz o comportamento na Web. Avisos seguem a D-04 (mensagens prontas no WhatsApp pelo organizador, notificação do navegador onde houver, página sempre atualizada, convite para adicionar o site à tela inicial — D-13.6; sem SMS de aviso).
- Padrão de 2026: bolão entre amigos; Bolão CAIXA oficial é 2027 (D-03). Passe desligado em 2026 (D-08). Modo automático AbacatePay é beta (D-07); o padrão é o modo simples.

---

## 1. Mapa de navegação completo

O diagrama abaixo separa os domínios de navegação: **Entrada**, **Web do convite e verificação sem conta**, **Visão do organizador**, **Visão do participante**, as **telas X da 1ª versão** (D-10, detalhadas em `04-fluxos-de-apoio.md`) e as **telas mínimas da D-13.7** (Avisos, aprovar pedidos, cadastro manual, trocar chave Pix, cancelar bolão e co-organizador; Caixa e Histórico são seções de `F04`, não telas). Telas marcadas "2027", "beta" ou "desligado 2026" continuam no mapa, mas fora do caminho da Virada. `X09` (resultado manual) e `X06` (fila de denúncias, versão mínima) são do painel interno da equipe e não aparecem na navegação do app.

```mermaid
flowchart TD
    subgraph WEB["Web sem conta (convite e verificacao)"]
        C01["C01 · Convite no WhatsApp (externo)"]
        C02["C02 / T12 · Pagina do convite (/b/:codigo)"]
        C04["C04 · Convite lotado ou pede aprovacao (/b/:codigo)"]
        F05["F05 / T22 · Verificacao publica (/v/:codigo)"]
    end

    subgraph ENTRADA["Entrada e inicio (App e Web)"]
        A01["A01 · Splash (/)"]
        A02["A02 · Onboarding (/onboarding)"]
        A03["A03 / T02 · Login celular (/entrar)"]
        A04["A04 / T03 · Codigo SMS/WhatsApp (/entrar/codigo)"]
        A05["A05 · Inicio / Boloes (/inicio)"]
    end

    subgraph ORG["Visao do organizador"]
        B01["B01 / T05 · Criar: Nome (/bolao/novo/nome)"]
        B02["B02 / T06 · Criar: Cotas e jogos (/bolao/novo/cotas)"]
        B03["B03 / T07 · Criar: Modo pagamento (/bolao/novo/pagamento)"]
        B04["B04 / T07a · Conectar AbacatePay, beta D-07 (/config/abacatepay)"]
        B05["B05 / T09 · Criar: Combinados (/bolao/novo/combinados)"]
        B06["B06 · Bolao publicado (/bolao/:id/publicado)"]
        A06["A06 · Painel do organizador (/bolao/:id)"]
        C05["C05 / T17 · Passe, desligado 2026 D-08 (/bolao/:id/passe)"]
        D03["D03 / T23 · Pessoas modo simples (/bolao/:id/pessoas)"]
        D04["D04 / T23 · Pessoas modo automatico, beta D-07 (/bolao/:id/pessoas)"]
        D05["D05 / T25 · Cobrar no grupo (/bolao/:id/cobrar)"]
        E02["E02 / T30 · Jogos montados, revisar e selar (/bolao/:id/fechamento)"]
        E03["E03 / T31 · Lista selada (/bolao/:id/selado)"]
        E04["E04 / T32 · Folha: Volante (/bolao/:id/registro/volante)"]
        E05["E05 / T33 · Folha: Digitacao/Ditado (/bolao/:id/registro/digitacao)"]
        E06["E06 / T34 · Folha: PDF A4 (/bolao/:id/registro/pdf)"]
        F03["F03 / T36 · Camera foto bilhete (/bolao/:id/fotos/capturar)"]
        G03["G03 / T43 · Divisao do premio / Rateio (/bolao/:id/rateio)"]
        G04["G04 / T45 · Pagar premios (/bolao/:id/pagar-premios)"]
    end

    subgraph PART["Visao do participante (autenticado)"]
        C03["C03 / T14 · Reservar cotas (/b/:codigo/reservar)"]
        D01["D01 / T18 · Pix simples (/bolao/:id/pix/:reservaId)"]
        D02["D02 / T18 · Pix automatico, beta D-07 (/bolao/:id/pix/:reservaId)"]
        D06["D06 · Alerta chave Pix mudou (/bolao/:id/alerta-chave)"]
        E01["E01 / T27 · Sugerir numeros (/bolao/:id/sugerir)"]
        F01["F01 / T20 · Carteira de bilhetes (/bilhetes)"]
        F02["F02 / T20 · Meu bilhete (/bilhetes/:cotaId)"]
        F04["F04 / T38 · Transparencia (/bolao/:id/transparencia)"]
        G01["G01 / T40 · Contagem sorteio (/bolao/:id/contagem)"]
        G02["G02 / T41 · Resultado sorteio (/bolao/:id/resultado)"]
        G05["G05 / T44 · Meu premio (/bolao/:id/meu-premio)"]
        G06["G06 / T46 · Bolao encerrado (/bolao/:id/encerrado)"]
    end

    subgraph XTELAS["Telas X da 1a versao (D-10, ver 04-fluxos-de-apoio.md)"]
        X01["X01 · Minha conta (/perfil)"]
        X03["X03 · Termos, privacidade e 18+ (/conta/termos)"]
        X04["X04 · Excluir conta (/privacidade/excluir-conta)"]
        X14["X14 · Confirmar pagos em 2h (/bolao/:id/conciliacao)"]
        X15["X15 · Devolucoes, minima (/bolao/:id/devolucoes)"]
        X17["X17 · Jogos nao registrados (/bolao/:id/registro/nao-registrados)"]
        X20["X20 · Denunciar e protocolo (/bolao/:id/denuncia)"]
    end

    subgraph MINIMAS["Telas minimas da 1a versao (D-13.7, sem artboard)"]
        AVISOS["Avisos (/avisos)"]
        PEDIDOS["Aprovar pedidos (/bolao/:id/pedidos)"]
        MANUAL["Cadastro manual (/bolao/:id/pessoas/manual)"]
        CHAVE["Trocar chave Pix (/bolao/:id/chave-pix)"]
        CANCELAR["Cancelar bolao (/bolao/:id/cancelar)"]
        COORG["Co-organizador (/bolao/:id/co-organizador)"]
    end

    %% Fluxo Entrada
    A01 --> A02
    A01 --> A05
    A02 --> A03
    A03 --> A04
    A04 --> A05

    %% Fluxo Web Convite
    C01 --> C02
    C01 --> C04
    C02 --> C03
    C03 --> A04
    A04 --> D01
    A04 --> D02
    C03 --> D01
    C03 --> D02
    C03 --> C04
    C03 -.->|"Passe desligado em 2026, D-08"| C05

    %% Fluxo Organizador
    A05 --> B01
    A05 --> A06
    B01 --> B02
    B02 --> B03
    B03 --> B04
    B04 --> B03
    B03 --> B05
    B05 --> B06
    B06 --> C01
    B06 --> A06

    A06 --> D03
    A06 --> D04
    A06 --> D05
    A06 --> C05
    A06 --> E02
    A06 --> E03
    A06 --> E04
    A06 --> F03
    A06 --> F04
    A06 --> G01
    A06 --> G02
    A06 --> G03
    A06 --> G04
    A06 --> G06

    D03 --> D05
    D04 --> D05
    D05 --> C01
    D04 --> B04

    E02 --> E03
    E02 --> C05
    E03 --> C01
    E03 --> F04
    E03 --> E04
    E04 --> E05
    E04 --> E06
    E05 --> E04
    E05 --> E06
    E04 --> F03
    F03 --> F04

    G03 --> G04
    G03 --> G05
    G04 --> G06

    %% Fluxo Participante
    A05 --> F01
    A05 --> F02
    A05 --> C02
    D01 --> F02
    D02 --> F02
    D01 --> D06
    D02 --> D06
    D06 --> D01
    D06 --> C01
    F01 --> F02
    F02 --> F05
    F02 --> D01
    F02 --> D02
    F02 --> E01
    F02 --> F04
    F02 --> G01
    F02 --> G02
    F02 --> G05
    G01 --> G02
    G01 --> F01
    G02 --> G03
    G02 --> G05
    G02 --> C01
    G05 --> G06
    G06 --> B01
    G06 --> A05

    %% Telas X da 1a versao (D-10)
    A04 --> X03
    C03 --> X03
    A05 --> X01
    X01 --> X03
    X01 --> X04
    A06 --> X14
    D03 --> X14
    X14 --> E02
    X14 --> X15
    E04 --> X17
    X17 --> X15
    X17 --> F04
    F02 --> X15
    D06 --> X20
    F04 --> X20
    G05 --> X20

    %% Telas minimas da D-13.7
    A05 --> AVISOS
    AVISOS --> F02
    AVISOS --> A06
    A06 --> PEDIDOS
    C04 -.->|"pedido chega ao organizador"| PEDIDOS
    PEDIDOS --> D03
    A06 --> MANUAL
    D03 --> MANUAL
    MANUAL --> D03
    A06 --> CHAVE
    CHAVE -.->|"alerta aos participantes"| D06
    A06 --> CANCELAR
    E02 --> CANCELAR
    CANCELAR --> X15
    A06 --> COORG
```

---

## 2. Rotas do aplicativo (Flutter + Web)

As rotas usam `go_router` com URLs limpas na Web (canal de 2026, D-12). Links universais (Android App Links / iOS Universal Links) ficam para depois da Virada, quando o app sair nas lojas. Rotas de convite (`/b/:codigo`) e verificação (`/v/:codigo`) também são atendidas por Edge Functions do Supabase para renderizar metatags Open Graph (prévia dinâmica no WhatsApp) antes de carregar o app Flutter Web.

| Rota | Tela Canvas | Tela Plano | Etapa | Quem acessa | Exige login |
|---|---|---|---|---|---|
| `/` | `A01` | — | Entrada | Todos | Não |
| `/onboarding` | `A02` | — | Entrada | Novo usuário (na Web, só quem abre a raiz do site; quem chega pelo convite pula) | Não |
| `/entrar` | `A03` | `T02` | Entrada / 3 | Visitante | Não |
| `/entrar/codigo` | `A04` | `T03` | Entrada / 3 | Visitante em verificação | Não |
| `/inicio` | `A05` | — | Entrada | Organizador e participante | Sim |
| `/bilhetes` | `F01` | `T20` | 3–12 | Participante | Sim |
| `/bilhetes/:cotaId` | `F02` | `T20`–`T21` | 3–12 | Titular da cota | Sim |
| `/avisos` | *(sem artboard; versão mínima na 1ª versão — D-13.7)* | — | Transversal | Organizador e participante | Sim |
| `/perfil` | `X01` *(sem artboard; ver `04-fluxos-de-apoio.md`, fluxo 1)* | — | Transversal | Organizador e participante | Sim |
| `/conta/termos` *(rota proposta)* | `X03` *(sem artboard; `04`, fluxo 1)* | — | Entrada / 3 e nova versão dos termos | Usuário após o OTP | Sim |
| `/privacidade/excluir-conta` | `X04` *(sem artboard; `04`, fluxo 2)* | — | Transversal | Titular (página Web pública + entrada por `X01`) | Não para ler; OTP para pedir |
| `/bolao/novo/nome` | `B01` | `T05` | 1 | Organizador | Sim |
| `/bolao/novo/cotas` | `B02` | `T06` | 1 | Organizador | Sim |
| `/bolao/novo/pagamento` | `B03` | `T07` | 1 | Organizador | Sim |
| `/config/abacatepay` | `B04` | `T07a` | 1 | Organizador (só com o beta ligado, D-07) | Sim |
| `/bolao/novo/combinados` | `B05` | `T08`–`T09` | 1 | Organizador | Sim |
| `/bolao/:id/publicado` | `B06` | — (o plano não dá código T; `T11` é o convite `C01`) | 1–2 | Organizador | Sim |
| `/b/:codigo` | `C02` ou `C04` | `T12` (`C04` sem código T; `T13` por suposição) | 2 | Qualquer pessoa com o link | Não |
| `/b/:codigo/reservar` | `C03` | `T14`–`T16` | 3 | Convidado / participante | Não na abertura; autentica por SMS/WhatsApp ao confirmar |
| `/bolao/:id` | `A06` | — | 2–12 | Organizador; co-organizador em versão mínima (leitura, fotos e contato de reserva — D-13.7) | Sim |
| `/bolao/:id/pedidos` *(rota proposta)* | Aprovar pedidos de entrada *(sem artboard; mínima — D-13.7)* | — | 2–3 | Organizador | Sim |
| `/bolao/:id/pessoas/manual` *(rota proposta)* | Cadastro manual de participante *(sem artboard; mínima — D-13.7)* | — | 2–5 | Organizador | Sim |
| `/bolao/:id/chave-pix` *(rota proposta)* | Trocar chave Pix *(sem artboard; mínima, com o alerta `D06` — D-13.7)* | — | 4–5 | Organizador | Sim |
| `/bolao/:id/cancelar` *(rota proposta)* | Cancelar bolão *(sem artboard; mínima — D-13.3, D-13.7)* | — | 1–8 (até o selo; depois só sem aposta registrada) | Organizador | Sim |
| `/bolao/:id/co-organizador` *(rota proposta)* | Co-organizador *(sem artboard; mínimo: um convidado — D-13.7)* | — | 2–12 | Organizador | Sim |
| `/bolao/:id/passe` | `C05` | `T17` | 7 | Organizador — **desligado em 2026 (D-08)** | Sim |
| `/bolao/:id/pix/:reservaId` | `D01` ou `D02` (beta, D-07) | `T18`–`T19` | 4 | Participante (titular da reserva) | Sim (um Pix cobre a reserva inteira — D-14.1, lacuna 15) |
| `/bolao/:id/pessoas` | `D03` ou `D04` | `T23` | 5 | Organizador (controle) e participante (leitura restrita: só nome curto e quantidade de quem pagou; versão do participante não desenhada) | Sim |
| `/bolao/:id/cobrar` | `D05` | `T25`–`T26` | 5 | Organizador e co-organizador | Sim |
| `/bolao/:id/alerta-chave` | `D06` | — | 4–5 | Participante | Sim |
| `/bolao/:id/sugerir` | `E01` | `T27`–`T28` | 6 | Participante com cota paga | Sim |
| `/bolao/:id/conciliacao` *(rota proposta)* | `X14` *(variante de `D03`/`D04`; `04`, fluxo 5)* | — | 7 (janela de 2h após o fechamento, D-01) | Organizador (o co-organizador não mexe em pagamentos — D-13.7) | Sim |
| `/bolao/:id/devolucoes` *(rota proposta)* | `X15` *(versão mínima: só registrar; `04`, fluxo 5)* | — | 7–9 | Organizador (registra) e titular (vê a própria) | Sim |
| `/bolao/:id/fechamento` | `E02` | `T29`–`T30` | 7 | Organizador | Sim |
| `/bolao/:id/selado` | `E03` | `T31` | 7 | Organizador (e leitura pelo grupo) | Sim |
| `/bolao/:id/registro/volante` | `E04` | `T32` | 8 | Organizador; co-organizador só leitura (D-13.22) | Sim |
| `/bolao/:id/registro/digitacao` | `E05` | `T33` | 8 | Organizador; co-organizador só leitura (D-13.22) | Sim |
| `/bolao/:id/registro/pdf` | `E06` | `T34`–`T35` | 8 | Organizador; co-organizador só leitura, pode baixar o PDF (D-13.22) | Sim |
| `/bolao/:id/registro/nao-registrados` *(rota proposta)* | `X17` *(`04`, fluxo 5; D-05)* | — | 8–9 (até 31/12 22h) | Só organizador (o co-organizador não declara — D-13.22) | Sim |
| `/bolao/:id/fotos/capturar` | `F03` | `T36`–`T37` | 9 | Organizador e co-organizador | Sim |
| `/bolao/:id/transparencia` | `F04` | `T38`–`T39` | 7–12 | Organizador e participantes | Sim |
| `/v/:codigo` | `F05` | `T22` | 3–12 | Qualquer pessoa com QR/código | Não |
| `/verificar` | `F05` (busca) | `T22` | 7–12 | Qualquer pessoa | Não |
| `/bolao/:id/contagem` | `G01` | `T40` | 10 | Organizador e participantes | Sim |
| `/bolao/:id/resultado` | `G02` | `T41`–`T42` | 10 | Organizador e participantes | Sim |
| `/bolao/:id/rateio` | `G03` | `T43` (`T47` por suposição, L-44) | 11 | Organizador (edição/confirmação) e participantes (leitura) | Sim |
| `/bolao/:id/pagar-premios` | `G04` | `T45` | 12 | Organizador | Sim |
| `/bolao/:id/meu-premio` | `G05` | `T44` | 12 | Participante com cota paga | Sim |
| `/bolao/:id/encerrado` | `G06` | `T46` | 12 | Organizador e participantes | Sim |
| `/bolao/:id/caixa` | Seção "Caixa do bolão" de `F04` *(D-13.7; a rota só abre `F04` nessa seção)* | *(Debate #10)* | 5–12 | Organizador e participantes | Sim |
| `/bolao/:id/denuncia` | `X20` *(sem artboard; `04`, fluxo 3)* | *(Debate #7)* | 4–12 | Participante | Sim |
| `/bolao/:id/historico` | Seção "Histórico completo" de `F04` *(D-13.7; a rota só abre `F04` nessa seção)* | `T39` por suposição (também atribuído a `F04`) | 7–12 | Organizador e participantes | Sim |

Observações sobre rotas externas e protótipo:
- `C01` representa a visualização no WhatsApp (app externo) gerada por `share_plus` / `url_launcher` (`wa.me`) com prévia Open Graph servida pela Edge Function `/b/:codigo`.
- Na Web aberta pelo link do convite (`/b/:codigo`), o app pula `A01`/`A02` e renderiza diretamente `C02` (ou `C04`).
- Rotas marcadas "rota proposta" foram adotadas também no `04-fluxos-de-apoio.md` (tabela "Telas novas a desenhar") na checagem cruzada de 2026-12-02; o nome continua sugestão para o plano de implementação. As rotas das telas mínimas da D-13.7 (`/bolao/:id/pedidos`, `/bolao/:id/pessoas/manual`, `/bolao/:id/chave-pix`, `/bolao/:id/cancelar`, `/bolao/:id/co-organizador`) valem como definidas e estão registradas também no `04` (D-13.23).
- Fora do app: `X09` (resultado manual com duas pessoas) e `X06` (fila de denúncias, versão mínima) ficam no painel interno da equipe (`04`, fluxo 3), não no `go_router` do app.
- Telas X adiadas (D-10): `X02` trocar telefone e `X05` exportar dados (por suporte/e-mail no começo), `X07`, `X08`, `X10`, `X11`–`X13` e `X16` do Passe (D-08), `X18` repetir bolão e `X19` dossiê — sem rota na 1ª versão.

---

## 3. Detalhamento tela a tela

Todas as 40 telas do canvas (`A01`–`G06`), as telas complementares previstas no plano/tabbar e as telas X da 1ª versão ligadas ao fluxo de fechamento e registro (`X14`, `X15`, `X17`, detalhadas no `04-fluxos-de-apoio.md`; as demais X estão na tabela de telas complementares). Os nomes de tabelas e RPCs são referência funcional para integração com o backend (Supabase). São sugestões, não decisões: o catálogo de operações de `01-backend.md` (seção 4) prevalece ao implementar (ex.: `criar_bolao`/`editar_rascunho`, `publicar_bolao`, `selar_lista`, `concluir_registro`, `informar_pagamento`, `aplicar_resultado`, `encerrar_bolao`). Pela D-13.15, as operações de conta (`X01`, `X03`), de exclusão (`X04`) e as RPCs `cobrar_fotos_organizador` e `marcar_notificacao_lida`, usadas aqui, passam a constar desse catálogo.

### Grupo A — Entrada e início

#### A01 — Splash (`/` · Entrada)
- **Objetivo:** apresentar a identidade do Cota Certa enquanto inicializa o SDK do Supabase, restaura sessão local e resolve eventual deep link pendente.
- **Dados que mostra:** símbolo animado (`M01`), wordmark "Cota Certa", slogan "Bolão entre amigos, tudo certinho.", selo do concurso ativo ("Mega da Virada 2026").
- **De onde vêm:** ativos locais (bundle) + `config_loteria` (em cache local, atualizado em segundo plano) + `Supabase.instance.client.auth.currentSession`.
- **Ações e backend:**
  - Automática na montagem: verifica sessão (`auth.currentSession`), flag local `onboarding_visto` e rota inicial (na Web de 2026, a própria URL; `app_links` para links universais só depois da Virada, D-12).
  - Toque na tela (se animação já concluiu): avança imediatamente.
- **Estados de interface:**
  - *Carregando:* animação `M01` em execução enquanto verifica sessão.
  - *Vazio:* não se aplica.
  - *Erro:* falha ao renovar token expirado limpa sessão e envia para `A03`. Com a sessão longa da D-13.19, isso deve ser raro: a pessoa entra uma vez por aparelho e continua conectada até sair.
  - *Sem conexão:* usa sessão em cache local e permite abrir `A05` / `F01` em modo leitura offline.
  - *Sucesso:* redireciona automaticamente.
- **Próxima tela:** deep link pendente (`/b/:codigo` -> `C02`/`C04`, `/v/:codigo` -> `F05`, etc.); senão, `A05` (se autenticado), `A03` (se já viu onboarding) ou `A02` (primeiro acesso).

#### A02 — Onboarding (`/onboarding` · Entrada)
- **Objetivo:** explicar em 3 passos curtos a proposta de valor e deixar claro que o dinheiro vai direto ao organizador.
- **Dados que mostra:** 3 slides: (1) "Organize o bolão da galera" (prévia de convite e status Pago/Pendente); (2) "O dinheiro vai direto para quem organiza" (Pix direto ao organizador); (3) "Tudo selado e conferido" (código público, foto antes das 22h de 31/12, conferência automática).
- **De onde vêm:** conteúdo estático local.
- **Ações e backend:**
  - `Pular` / `Começar`: grava `onboarding_visto = true` em armazenamento local (`SharedPreferences`).
  - `Continuar` / gesto horizontal: avança o slide.
- **Estados de interface:**
  - *Carregando / Vazio / Erro / Sem conexão:* não depende de rede; sempre disponível offline.
  - *Sucesso:* grava preferência local e navega.
- **Próxima tela:** `A03` (Login).

#### A03 / T02 — Entrar com celular (`/entrar` · Entrada e Etapa 3)
- **Objetivo:** iniciar autenticação sem senha via celular brasileiro (+55) com envio de código OTP por SMS (D-13.19). Sem login por e-mail em 2026: o telefone é a identidade.
- **Dados que mostra:** campo de telefone (+55), captcha antes do envio do código (D-13.19), aviso de maioridade (18+) e links para Termos de uso e Política de privacidade (o aceite com versão e a declaração 18+ da conta ficam em `X03`, logo após o código; ver `04-fluxos-de-apoio.md`, fluxo 1). SMS só para o código de login (D-04). Canal (D-13.19, L-83 decidida): SMS pelo provedor integrado ao Supabase Auth; antes de 10/12 compara-se o preço do código por WhatsApp — se for mais barato e o Supabase Auth suportar, o WhatsApp vira o padrão e o SMS fica de reserva. O seletor de canal só aparece se o WhatsApp entrar.
- **De onde vêm:** entrada do usuário; textos legais de `config_legal` ou bundle local.
- **Ações e backend:**
  - `Receber código`: valida formato E.164 (`+55`), exige o captcha resolvido e chama `auth.signInWithOtp(phone, channel)` (Supabase Auth com o provedor de SMS integrado), com limite de envios por número e por IP (D-13.19). O alerta de gasto mensal fica no provedor, fora do app.
  - Links `Termos de uso` e `Política de privacidade`: abrem modal/folha de leitura.
- **Estados de interface:**
  - *Carregando:* botão desabilitado com indicador de envio.
  - *Vazio:* botão `Receber código` desabilitado até telefone válido (11 dígitos com DDD).
  - *Erro:* número inválido, captcha não resolvido, limite de envios por número ou por IP atingido (contagem regressiva; D-13.19) ou falha do provedor de SMS (sugere alternar canal só se o WhatsApp tiver entrado como canal).
  - *Sem conexão:* banner "Sem internet. Conecte-se para receber o código."
  - *Sucesso:* navega para `A04` levando telefone e canal escolhido.
- **Próxima tela:** `A04` (Código).

#### A04 / T03 — Código de verificação (`/entrar/codigo` · Entrada e Etapa 3)
- **Objetivo:** confirmar a posse do celular com código de 6 dígitos, prevenindo fraude e criando a conta automaticamente (inclusive vindo da reserva `C03`).
- **Dados que mostra:** telefone mascarado/formatado, link "trocar", 6 caixas numéricas (com suporte a preenchimento automático de SMS), temporizador de reenvio (`0:42`), opção "Receber pelo WhatsApp" (só se o WhatsApp entrar como canal após a comparação de preço — D-13.19), aviso de segurança ("Ninguém do Cota Certa pede este código, nem o organizador").
- **De onde vêm:** parâmetros da rota (`phone`, `channel`, `redirectTo`, `reservaPayload` opcional).
- **Ações e backend:**
  - `Confirmar` (ou auto-envio no 6º dígito): chama `auth.verifyOTP(phone, token)`. Se veio de `C03`, executa em seguida a RPC `reservar_cotas`.
  - `Reenviar` / `Receber pelo WhatsApp`: chama `auth.signInWithOtp` após zerar o contador, com novo captcha e dentro do limite de envios por número e por IP (D-13.19).
  - `Voltar` / `Trocar`: retorna para `A03` (ou `C03`).
- **Estados de interface:**
  - *Carregando:* desabilita campos e exibe estado "Verificando código...".
  - *Vazio:* botão `Confirmar` desabilitado até 6 dígitos.
  - *Erro:* código incorreto (limpa ou destaca caixas em vermelho), código expirado (habilita reenvio), excesso de tentativas (bloqueio temporário).
  - *Sem conexão:* mantém os 6 dígitos preenchidos e exibe botão "Tentar novamente".
  - *Sucesso:* sessão longa salva (a pessoa entra uma vez por aparelho e continua conectada até tocar `Sair` — D-13.19) e avança. Na Web de 2026, o pedido de permissão de notificação do navegador (onde houver suporte) é feito em momento útil, como após a reserva (D-04); registro de token FCM nativo (`registrar_dispositivo`) só depois da Virada, no app das lojas (D-12).
- **Próxima tela:** `X03` (primeiro acesso ou versão nova dos termos), depois `A05` (fluxo normal) ou `D01`/`D02` (quando veio de `C03` com reserva pendente) ou rota original do link.

#### A05 — Início / Bolões (`/inicio` · Entrada)
- **Objetivo:** tela inicial do usuário logado, reunindo o bolão em destaque, a lista de bolões (como organizador e como participante) e atalhos para criar ou entrar por código.
- **Dados que mostra:** saudação ("Oi, Bruno"), card de destaque (contagem de dias para fechar, data do sorteio, barra pagas/reservadas, aviso "registre até 30/12" a partir de 28/12), lista "Seus bolões" com papel (`organiza` / `participa`), status do bolão e progresso, barra inferior (`Bolões`, `Bilhetes`, `Avisos`, `Perfil`).
- **De onde vêm:** tabelas `usuarios`, `boloes`, `participantes`, `cotas`, `config_loteria` via query + canal Realtime em `boloes` e `cotas` do usuário.
- **Ações e backend:**
  - `Criar bolão`: abre `B01`.
  - `Entrar com código` (`#entrar-codigo`): abre modal para digitar código (ex.: `FIRMA26`) e chama RPC `obter_convite` (ou navega para `/b/:codigo`). Código errado: "código não encontrado"; limite de tentativas contra varredura (L-24).
  - Toque em card de bolão em `rascunho` (organizador): retoma o assistente no passo em que parou (`B01`–`B05`). Rascunho fica no servidor desde `B01` (ver `03`, Etapa 1; rascunho sem edição por 30 dias expira — D-14.1, L-18).
  - Toque em card onde o usuário **organiza**: abre `A06`.
  - Toque em card onde o usuário **participa**: abre `F02` (ou `D01`/`D02` se cota ainda não paga, ou `G02`/`G05` se sorteado/premiado).
  - Pull-to-refresh: revalida listas no Supabase.
  - Barra inferior: navega para `/inicio`, `/bilhetes` (`F01`), `/avisos`, `/perfil` (`X01`).
- **Estados de interface:**
  - *Carregando:* esqueletos (`cc-skel`) no card de destaque e na lista.
  - *Vazio:* ilustração discreta + "Você ainda não está em nenhum bolão" + botões `Criar meu primeiro bolão` e `Entrar com código`.
  - *Erro:* card de erro com botão `Tentar novamente`.
  - *Sem conexão:* exibe última lista em cache local com faixa "Modo offline — dados podem estar desatualizados".
  - *Sucesso:* lista ordenada por urgência/status ativo primeiro, encerrados ao final.
- **Próxima tela:** `B01`, `A06`, `F01`, `F02`, `C02`, `/avisos`, `/perfil` (`X01`).

#### A06 — Painel do organizador (`/bolao/:id` · Etapas 2–12)
- **Objetivo:** centro de comando do organizador (e co-organizador) para acompanhar arrecadação, linha de etapas e executar a próxima ação prioritária do bolão.
- **Dados que mostra:** nome do bolão, código (`FIRMA26`), abas internas (`Resumo`, `Pessoas`, `Jogos`, `Transparência`), total pago em reais ("direto na sua conta"), contagem de cotas (pagas, reservadas, livres), linha do tempo de etapas (Aberto -> Fechamento -> Confirmar pagos (2h) -> Selo -> Registro -> Fotos até 31/12 22h -> Sorteio), pendências (ex.: "Confirmar 3 pagamentos informados", "Faltam 1h20 para confirmar os pagos" durante a janela de 2h, "Selo automático às 22:00" — padrão fechamento + 4h, D-13.2 —, pendências de verificação de pagamentos que ficaram de fora — D-13.11 —, fila de espera, pedidos de entrada a aprovar e, a partir de 31/12 12:00 com o bolão ainda em `montado`, "Registre os jogos ou declare os não registrados" — D-13.4). Alertas de limite do plano grátis ficam desligados em 2026 (D-08).
- **De onde vêm:** `boloes`, `cotas`, `pagamentos`, `lista_espera`, `jogos`, `bilhetes_fotos` + Realtime na linha do bolão e nas cotas.
- **Ações e backend:**
  - Aba `Pessoas`: abre `D03` (simples) ou `D04` (automático).
  - Aba `Jogos`: abre `E02` (se fechado), `E03` (se selado) ou prévia de sugestões/configuração (se aberto).
  - Aba `Transparência`: abre `F04`.
  - `Confirmar X pagamentos informados`: abre `D03` filtrado em `informado`.
  - `Enviar convite no WhatsApp`: abre folha de compartilhamento com link `cotacerta.app/b/:codigo` e texto pronto (`C01`).
  - `Cobrar quem falta`: abre `D05`.
  - `Fechar e montar jogos`: botão desabilitado até o horário de fechamento marcado (canvas: "abre em 30/12 18:00"). Pela D-02, o app fecha e monta os jogos sozinho no horário (pg_cron, `fechar_bolao` + `montar_jogos`, com o formato escolhido na criação); depois disso o botão vira `Confirmar pagos (faltam Xh)` e abre `X14` durante a janela de 2h (D-01), e `Revisar e selar` abre `E02`. Não há fechamento antecipado na 1ª versão: o botão só habilita no horário (**D-14.2**, lacuna 16).
  - `Registrar devoluções` (quando há cota que ficou de fora com Pix, pendência de verificação com Pix achado no extrato — D-13.11 —, cancelamento ou jogos não registrados): abre `X15` (versão mínima, D-10).
  - `Cancelar bolão` (D-13.3): visível até o selo, inclusive durante a janela de 2h; abre a tela mínima de cancelamento (`/bolao/:id/cancelar`) com motivo obrigatório, lista das devoluções a registrar em `X15` e aviso a todos (RPC `cancelar_bolao`). Depois do selo, só aparece se nenhuma aposta foi registrada. Se o dinheiro confirmado não compra nenhum jogo, o app não sela e esta é a única saída (com devolução).
  - `Ir para folha da lotérica` (após selar): abre `E04`.
  - `Enviar fotos dos bilhetes`: abre `F03`.
  - `Ver resultado` / `Rateio` / `Pagar prêmios` (após sorteio): abre `G02`, `G03` ou `G04`.
  - Menu do bolão: co-organizador (convidar um), trocar chave Pix (só até o fechamento; sem pausa de 24h — D-13.27; dispara `D06` a todos os participantes na hora e registro no histórico — D-13.24; depois do fechamento o item some), aprovar pedidos de entrada e ligar/desligar "aprovar cada participante", cadastrar participante manualmente, gerar novo código de convite, cancelar bolão (regras acima), abrir `C05` (Passe do Bolão — item escondido em 2026, D-08), acessar Caixa do Bolão (seção de `F04`). Pela D-13.7, essas telas de gestão entram na 1ª versão em versão mínima, sem artboard (derivadas do kit); ver a tabela de telas complementares.
  - Co-organizador (D-13.7): vê o painel em leitura, abre `F03` para fotografar os bilhetes, vê a folha da lotérica (`E04`–`E06`) só leitura para ajudar a registrar e aparece como contato de reserva; não confirma pagamentos (`D03`/`X14`), não troca chave Pix, não cancela, não sela, não transfere cota (D-13.30), não declara jogos não registrados (`X17`) e não conclui o registro (D-13.22); no prêmio pendente só recebe o aviso e serve de contato, sem pagar nem confirmar prêmio (D-13.29). Um por bolão: `convidar_coorganizador` / `aceitar_coorganizacao` / `remover_coorganizador`.
- **Estados de interface:**
  - *Carregando:* esqueleto dos KPIs e da linha de etapas.
  - *Vazio:* "Nenhuma cota reservada ainda" com destaque no botão `Enviar convite no WhatsApp`.
  - *Erro:* erro de permissão (usuário não é organizador -> redireciona para visão de participante) ou falha na transição de estado (ex.: tentar fechar com 0 cotas pagas).
  - *Sem conexão:* mostra último snapshot em cache e desabilita ações mutáveis com aviso.
  - *Sucesso:* painel atualizado em tempo real conforme Pix/reservas entram.
- **Próxima tela:** `D03`, `D04`, `D05`, `X14`, `X15`, `E02`, `E03`, `E04`, `F03`, `F04`, `G01`, `G02`, `G03`, `G04`, `G06`, telas mínimas da D-13.7 (aprovar pedidos, cadastro manual, trocar chave Pix, cancelar, co-organizador), `A05` (voltar); `C05` só quando o Passe for ligado (desligado em 2026, D-08).

---

### Grupo B — Criar bolão (organizador · Etapa 1 e Etapa 2)

#### B01 / T05 — Criar bolão: Nome (`/bolao/novo/nome` · Etapa 1)
- **Objetivo:** iniciar o assistente de 4 passos definindo identidade do bolão, concurso e cor do cartão.
- **Dados que mostra:** barra de progresso (25% · Passo 1 de 4), campo "Nome do bolão", seletor de concurso ("Mega da Virada 2026 · concurso 3100 · sorteio 01/01/2027 11h"), seletor de cor (Floresta, Esmeralda, Ouro, Menta), opção "Repetir um bolão anterior" (se houver bolões passados).
- **De onde vêm:** `config_loteria` (concurso ativo), histórico `boloes` do organizador (para "Repetir"), rascunho do bolão no servidor (estado `rascunho`) espelhado no provider `criarBolaoProvider`.
- **Ações e backend:**
  - `Repetir um bolão anterior`: carrega regras, valor da cota, chave Pix e grupo do bolão selecionado para pré-preencher os passos 1–4. **(depois da 1ª versão — D-10, `X18`)**; oculto na Virada 2026.
  - `Continuar`: valida nome (3 a 40 caracteres, D-14.7) e, no primeiro avanço, chama RPC `criar_bolao` (cria o bolão em `rascunho` e gera o código curto, como no `03`, Etapa 1, passo 2); nos passos seguintes, `editar_rascunho`.
- **Estados de interface:**
  - *Carregando:* carrega concurso ativo de `config_loteria`.
  - *Vazio:* botão `Continuar` desabilitado sem nome.
  - *Erro:* falha ao carregar concurso ativo oferece recarregar.
  - *Sem conexão:* usa `config_loteria` em cache e guarda as escolhas localmente; sincroniza o rascunho com o servidor quando a rede voltar (publicar em `B05` exige conexão).
  - *Sucesso:* avança para `B02`.
- **Próxima tela:** `B02` (Continuar), `A05` (Voltar).

#### B02 / T06 — Criar bolão: Cotas e jogos (`/bolao/novo/cotas` · Etapa 1)
- **Objetivo:** configurar valor da cota, quantidade de cotas e limite por pessoa com simulação em tempo real da quantidade de jogos comprados.
- **Dados que mostra:** progresso (50% · Passo 2 de 4), abas `Pelo valor da cota` | `Pelos jogos`, valor da cota com chips rápidos (R$ 10, 20, 25, 50, 100) ou valor livre, quantidade de cotas (`−/+`), máximo por pessoa (`−/+`), card de simulação (arrecadação total, quantidade de jogos de 6 dezenas, custo dos jogos, sobra em centavos), avisos de bolão elástico e nota educativa ("Jogos com mais dezenas não aumentam a chance por real").
- **De onde vêm:** estado local `criarBolaoProvider` + preço da aposta simples (`config_loteria.preco_aposta_simples_centavos`, ex.: 600 centavos = R$ 6,00) + limites de teto de participantes/cotas.
- **Ações e backend:**
  - Cálculos 100% locais em inteiros (centavos) sem chamada de rede.
  - `Continuar`: valida valor mínimo (cota > 0, arrecadação >= 1 aposta simples, máx. por pessoa <= total de cotas; o bloqueio por arrecadação mínima segue a D-13.3, L-12) e salva no rascunho (`editar_rascunho`).
  - Simulação: a nota obrigatória "jogos maiores não aumentam sua chance por real" é fixa; nunca vender formato como "aumenta a chance".
- **Estados de interface:**
  - *Carregando:* não há (cálculo instantâneo).
  - *Vazio:* valores pré-preenchidos (os do protótipo são R$ 25, 40 cotas, máx. 4; são também o padrão do app, D-14.7).
  - *Erro:* aviso inline se arrecadação mínima não compra 1 jogo ou se ultrapassar o teto do MVP. (Teto de cotas do modo Bolão CAIXA, 100 cotas: 2027 — D-03.)
  - *Sem conexão:* funciona offline.
  - *Sucesso:* avança para `B03`.
- **Próxima tela:** `B03` (Continuar), `B01` (Voltar).

#### B03 / T07 — Criar bolão: Modo de pagamento e prazo (`/bolao/novo/pagamento` · Etapa 1)
- **Objetivo:** definir como o organizador receberá o Pix direto dos participantes, travar a chave Pix do bolão e escolher a data de fechamento.
- **Dados que mostra:** progresso (75% · Passo 3 de 4), banner informativo ("O dinheiro vai direto para você por Pix. O Cota Certa não toca no dinheiro."), escolha entre **Simples** ("Padrão para a Virada, sem taxa"; é o modo da 1ª versão, D-07) e **Automático** (AbacatePay, **beta** — só aparece quando a feature flag está ligada, dependendo do aceite escrito do AbacatePay e de L-04/L-54, D-07), campo de chave Pix (CPF, celular, e-mail ou aleatória) + nome completo do recebedor (como aparece no banco), aviso de chave travada, campo de data/hora de fechamento (padrão `30/12/2026 18:00`, máximo `30/12/2026 20:00` — D-13.20), dica para não deixar para 31/12 e nota de que, depois do fechamento, o organizador tem 2h (configuração) para marcar quem pagou; o que não estiver confirmado fica de fora (D-01); e de que o selo automático acontece às fechamento + 4h (22:00 com o fechamento padrão das 18:00, em configuração — D-13.2).
- **De onde vêm:** `criarBolaoProvider`, `organizadores_integracoes` (status da conexão AbacatePay do usuário), `config_loteria` (data limite das apostas `31/12/2026 22:00`), feature flag `abacatepay_beta_ativo`.
- **Ações e backend:**
  - `Conectar AbacatePay`: abre `B04`.
  - `Alterar` (fechamento): abre seletor de data/hora com teto lido da configuração: padrão 30/12 18:00, máximo 30/12 20:00, para o selo automático (fechamento + 4h) cair até 31/12 00:00 (D-13.20; L-13 decidida).
  - Modo automático: declarar antes do aceite se a taxa do AbacatePay por Pix é paga pelo organizador ou descontada do orçamento dos jogos (nunca somada à cota). Campo não desenhado no canvas; fica em `B03`, com texto no convite e nos combinados (regra provisória D-14.5, L-05).
  - `Continuar`: valida formato da chave Pix (no modo simples) ou existência de chave AbacatePay validada (no modo automático), além de data futura dentro do teto da configuração; fechamento até 30/12 20:00; o horário limite do selo resultante tem de ser posterior a `conciliacao_ate` e anterior à abertura das lotéricas lida da configuração (padrão 31/12 08:00) (D-13.2, D-13.20). Grava a chave como versão 1 no rascunho (`editar_rascunho`).
  - Nome do recebedor: o canvas mostra "recebe Carlos A. Silva", mas o plano não diz se o nome é digitado pelo organizador ou obtido de fonte confiável. Como o participante confere esse nome no banco (`D01`), o app mostra o nome cadastrado com o aviso "Confira no seu banco se o nome do recebedor é este antes de confirmar" (D-13.28, lacuna 14).
- **Estados de interface:**
  - *Carregando:* verifica se o organizador já possui conta AbacatePay conectada.
  - *Vazio:* campo de chave Pix vazio (ou pré-preenchido do perfil/bolão anterior).
  - *Erro:* chave Pix em formato inválido; data de fechamento acima do teto da configuração (30/12 20:00) ou selo limite que não caia antes da abertura das lotéricas (D-13.20); tentativa de escolher Automático sem conectar AbacatePay.
  - *Sem conexão:* permite preencher e validar localmente; conexão AbacatePay exige rede.
  - *Sucesso:* avança para `B05`.
- **Próxima tela:** `B04` (Conectar AbacatePay), `B05` (Continuar), `B02` (Voltar).

#### B04 / T07a — Conectar AbacatePay (`/config/abacatepay` · Etapa 1) — beta (D-07)
- **Nota:** tela do modo automático, que entra em teste (beta) e só aparece com a feature flag ligada (D-07). A chave do organizador fica cifrada no Supabase Vault (D-11).
- **Objetivo:** guiar o organizador a conectar sua própria conta AbacatePay com uma chave de API restrita (sem permissão de saque) para confirmação automática de Pix.
- **Dados que mostra:** badge "Beta", passo a passo (1. criar conta com CPF, 2. gerar chave marcando só "criar e ler cobrança Pix" e "criar webhook", 3. colar chave), campo mascarado da chave API, card de segurança verde ("Sem permissão de saque"), status do teste ("Testando conexão... Pix de teste de R$ 0,01" -> "Conexão ok"), rodapé sobre armazenamento criptografado e desconexão.
- **De onde vêm:** `organizadores_integracoes` (estado atual), entrada do usuário.
- **Ações e backend:**
  - `Conectar e testar`: chama Edge Function `conectar_abacatepay`, que valida escopos da chave (rejeita chave com permissão de saque ou envio de Pix se a API permitir detectar; se não permitir, vale a declaração do organizador — regra provisória D-14.5, L-04), cria cobrança de teste de R$ 0,01 (paga pelo próprio organizador, para a própria conta — D-14.1), registra webhook e salva chave criptografada no servidor, no Supabase Vault (D-11) (nunca retorna a chave em texto claro ao cliente; o app nunca guarda a chave localmente).
  - `Desconectar` (se já conectada): chama Edge Function `desconectar_abacatepay`.
- **Estados de interface:**
  - *Carregando:* etapa visual "Testando conexão com o AbacatePay...".
  - *Vazio:* botão `Conectar e testar` desabilitado sem chave colada.
  - *Erro:* chave inválida, permissões faltando (sem permissão de Pix ou webhook), erro de permissão excessiva (chave com saque), indisponibilidade do AbacatePay (sugere usar modo Simples).
  - *Sem conexão:* bloqueia teste e informa necessidade de internet.
  - *Sucesso:* mostra card "Conexão ok" e retorna para `B03` com modo Automático selecionado.
- **Próxima tela:** `B03` (Voltar / após sucesso).

#### B05 / T08–T09 — Criar bolão: Combinados e publicação (`/bolao/novo/combinados` · Etapa 1)
- **Objetivo:** revisar as regras do bolão, definir modo de escolha dos números e o formato dos jogos e publicar. Em 2026 o tipo é sempre **bolão entre amigos** (D-03).
- **Dados que mostra:** progresso (100% · Passo 4 de 4), lista dos combinados obrigatórios (divisão por cota paga, prêmio pequeno também divide (votação opcional fora do MVP — D-14.1, L-47), centavos pelo maior resto, desempate pelo número da cota — D-13.26, devolução até o fechamento / depois sem devolução, só transferência da cota feita pelo organizador até o sorteio — D-13.30, só entra cota com pagamento confirmado até 2h após o fechamento — D-01, jogos montados e selados pelo app no limite se o organizador não selar — D-02, prêmio só dos jogos registrados com devolução proporcional dos não registrados — D-05, regras travam no 1º pagamento, sem taxa do organizador), seletor de escolha de números (`Sugestões do grupo` | `Surpresinha` | `Eu escolho`), seletor do formato dos jogos (`Só de 6` | `Equilibrado` | `Concentrado`, usado na montagem automática do fechamento — D-02; campo não desenhado no canvas). Na 1ª versão o formato escolhido aqui é definitivo: `E02` só o mostra e revisa, sem trocar (D-13.1). No modo `Eu escolho`, o organizador informa os jogos na aba `Manual` de `E02`. O seletor de tipo de bolão (`Bolão entre amigos` | `Bolão CAIXA oficial`) fica **fora em 2026 (2027 — D-03)**. A opção "Aprovar cada participante" não aparece em `B05` no canvas; o plano a cita como ação do organizador quando o link vaza (Etapa 2). Colocá-la também aqui é sugestão.
- **De onde vêm:** `criarBolaoProvider` + regras padrão de `config_loteria` (o rascunho mostra a versão vigente da configuração; ela só fica congelada para este bolão na publicação — D-13.10).
- **Ações e backend:**
  - (2027 — D-03) Ao escolher `Bolão CAIXA oficial`: valida limites (ex.: até 100 cotas, limite de jogos de mesma quantidade de dezenas) e alerta se a configuração do passo `B02` precisa ajuste.
  - `Publicar bolão`: chama RPC `publicar_bolao` sobre o rascunho já existente (trava a linha, valida campos, muda `rascunho` -> `aberto`, grava hash dos combinados e versão 1 da chave Pix no log encadeado, congela a versão da configuração usada pelo bolão — mudanças posteriores valem só para bolões novos, D-13.10 —, publica o compromisso (hash) da semente da surpresinha antes de qualquer sugestão, evento `semente_comprometida`, D-13.12 (`fechar_bolao` depois vincula ranking e regras), e ativa o convite com o código gerado em `B01`). Exige o aceite vigente dos termos da conta (`X03`). Com o Passe ligado e pendente de outro bolão, a publicação fica bloqueada (D-09, D-13.14; desligado em 2026). Aviso do Passe antes de publicar: modelo decidido (preço fixo, grátis até N participantes, bloqueia só o selo — D-06), mas **desligado em 2026 (D-08)**; nada aparece aqui na Virada.
- **Estados de interface:**
  - *Carregando:* botão em estado "Publicando bolão...".
  - *Vazio:* todas as opções possuem padrão selecionado.
  - *Erro:* falha de validação no servidor ou erro de rede (mantém rascunho intacto para tentar novamente). Incompatibilidade com regras do Bolão CAIXA: 2027 (D-03).
  - *Sem conexão:* exibe aviso "Conecte-se à internet para publicar seu bolão" sem perder os dados preenchidos.
  - *Sucesso:* limpa rascunho local e navega para `B06`.
- **Próxima tela:** `B06` (Publicar bolão), `B03` (Voltar).

#### B06 — Bolão publicado (`/bolao/:id/publicado` · Etapa 2)
- **Objetivo:** confirmar a criação do bolão e impulsionar o primeiro compartilhamento do convite no WhatsApp.
- **Dados que mostra:** título "Bolão publicado! Agora é só chamar a galera.", prévia visual do cartão como aparecerá no WhatsApp (0 de N cotas), link `cotacerta.app/b/:codigo`, código curto (`FIRMA26`) com botão copiar, aviso "Só convide quem você conhece".
- **De onde vêm:** `boloes` (registro recém-criado).
- **Ações e backend:**
  - `Enviar no WhatsApp`: aciona `share_plus` / `url_launcher` (`https://wa.me/?text=...`) com a mensagem pronta e o link do convite (`C01`).
  - `Copiar link` / `Copiar código`: copia para a área de transferência (`Clipboard.setData`) e mostra snackbar de confirmação.
  - `Mostrar QR para imprimir`: abre modal/PDF simples com QR do link `/b/:codigo` para mural da firma/família.
  - `Fechar` / `Ir para o painel`: navega para `A06`.
- **Estados de interface:**
  - *Carregando:* não aplicável (dados recebidos da resposta de `B05` ou lidos do cache).
  - *Vazio:* não se aplica.
  - *Erro:* WhatsApp não instalado faz fallback para a folha de compartilhamento (na Web, Web Share API do navegador onde houver) ou copiar texto.
  - *Sem conexão:* copiar link e gerar QR funcionam offline.
  - *Sucesso:* feedback imediato ao copiar/compartilhar.
- **Próxima tela:** `C01` (WhatsApp externo), `A06` (Painel do organizador).

---

### Grupo C — Convite e reserva (Web sem conta e participante · Etapas 2 e 3)

#### C01 / T11 — Convite no WhatsApp (externo · Etapa 2)
- **Objetivo:** exibir no grupo do WhatsApp a mensagem pronta do organizador com prévia Open Graph dinâmica (capa + contagem atualizada de cotas restantes).
- **Dados que mostra:** imagem OG gerada sob demanda (nome do bolão, valor da cota, data de fechamento, barra de progresso "28 de 40 reservadas"), título e descrição da prévia, texto pronto com 3 passos, link `cotacerta.app/b/:codigo` e aviso obrigatório ("O app só organiza. O pagamento é direto comigo.").
- **De onde vêm:** Edge Function `gerar_previa_convite` (lê dados públicos resumidos de `boloes` e contagem agregada de `cotas` sem expor dados pessoais).
- **Ações e backend:**
  - Toque no link ou na prévia: abre `cotacerta.app/b/:codigo` na versão Flutter Web, no navegador do WhatsApp (único canal em 2026, D-12). Abrir direto no app instalado por link universal: depois da Virada.
- **Estados de interface:**
  - *Carregando / Vazio / Erro / Sem conexão:* controlados pelo WhatsApp; caso a Edge Function falhe ao gerar imagem dinâmica, retorna imagem OG estática de fallback da marca.
  - *Sucesso:* abre `C02` (ou `C04`).
- **Próxima tela:** `C02` (se há vagas e aberto) ou `C04` (se lotado ou exige aprovação).

#### C02 / T12 — Página do convite (sem conta) (`/b/:codigo` · Etapa 2)
- **Objetivo:** permitir que o convidado entenda em 5 segundos quem organiza, quanto custa, quantas cotas restam e os combinados, sem instalar o app nem criar conta.
- **Dados que mostra:** badge `Convite`, nome do bolão, concurso e data limite das apostas, organizador (iniciais, nome curto, "celular verificado"), valor da cota, cotas restantes, contagem regressiva para fechar, barra "reservadas / pagas", card "Como funciona" (3 passos), "Já estão dentro" (o canvas e o T12 mostram "Ana P., Bruno L., Dona Cida e mais 19" para visitante sem conta; isso conflita com a regra LGPD de só mostrar nome curto de quem **pagou**; o visitante sem conta vê só a contagem — D-14.1, L-52), combinados resumidos, rodapé legal ("O Cota Certa não recebe dinheiro nem registra apostas.") e aviso para só participar se conhecer o organizador.
- **De onde vêm:** RPC pública `obter_convite(codigo)` (retorna apenas dados públicos seguros; nunca telefones ou comprovantes) + atualização periódica ou Realtime público do contador de cotas.
- **Ações e backend:**
  - `Quero participar`: verifica estado do bolão e navega para `C03`. O limite do plano grátis nunca bloqueia a reserva (D-06) e o Passe está desligado em 2026 (D-08).
  - Se o usuário já estiver logado e já tiver cota neste bolão: exibe banner "Você já está neste bolão" com atalho para `F02` (ou `D01`/`D02` se pagamento pendente).
- **Estados de interface:**
  - *Carregando:* esqueleto da capa e dos contadores.
  - *Vazio:* bolão ainda com 0 participantes ("Seja o primeiro a reservar").
  - *Erro:* código inexistente, convite revogado/trocado pelo organizador ("Link expirado — peça o link novo ao organizador"). Bolão em `rascunho`, `fechado`, `encerrado` ou `cancelado`: mostra o estado sem botão de participar (D-14.1, L-23).
  - *Chave Pix trocada:* não há pausa (D-13.27); a reserva segue normal e o Pix já sai com a chave nova, depois do alerta `D06` (ver `D01`).
  - *Sem conexão:* mensagem "Sem internet para carregar este convite" + botão `Tentar novamente`.
  - *Sucesso:* exibe página pronta com botão fixo `Quero participar`.
- **Próxima tela:** `C03` (Reservar cotas), `C04` (se lotou ou exige aprovação), `F02` (se já participa).

#### C03 / T14–T16 — Reservar cotas (`/b/:codigo/reservar` · Etapa 3)
- **Objetivo:** reservar de 1 até o máximo permitido de cotas por 48 horas, coletar nome e celular e registrar maioridade (18+) e aceite dos combinados.
- **Dados que mostra:** resumo do bolão e valor por cota, seletor de quantidade (`−/+`, respeitando máximo por pessoa e cotas restantes), total calculado em reais, campo "Seu nome", campo "Seu celular" (pré-preenchido e bloqueado se já logado), checkbox opcional "Esta cota é dividida com outra pessoa" (com campo de nome do parceiro e aviso de que o prêmio vai para o titular), checkboxes obrigatórios "Tenho 18 anos ou mais" e "Li e aceito os combinados do bolão" (link `ler`), prévia do bilhete em estado reservado com faixa "NÃO VÁLIDO ATÉ O PAGAMENTO", rodapé sobre validade de 48h.
- **De onde vêm:** dados públicos de `boloes` + sessão atual (`usuarios` se logado).
- **Ações e backend:**
  - Link `ler` combinados: abre modal com o texto integral dos combinados e do Termo de Rateio.
  - `Reservar e ver o Pix`:
    - Se usuário **não** autenticado: chama `auth.signInWithOtp` e vai para `A04` carregando o payload da reserva; após validar o código, executa a RPC travada `reservar_cotas(bolao_id, qtd, nome, dividida_com, aceitou_18, aceitou_combinados)`.
    - Se usuário **já** autenticado: chama diretamente a RPC `reservar_cotas`.
- **Estados de interface:**
  - *Carregando:* botão "Reservando suas cotas...".
  - *Vazio:* validação inline ("Marque os dois aceites para continuar", "Informe seu nome e celular").
  - *Erro (casos de borda):*
    - *Concorrência / última cota tomada:* "As cotas acabaram agora" -> oferece entrar na lista de espera (`C04`).
    - *Plano grátis cheio (convidado N+1):* **não é erro**: a reserva nunca é bloqueada pelo Passe (D-06). Quando o Passe estiver ligado, o organizador recebe aviso para pagar antes do selo; em 2026 o Passe está desligado (D-08) e nada aparece ao participante.
    - *Limite por pessoa atingido:* informa quantas cotas o usuário ainda pode reservar (se uma segunda reserva soma à primeira: L-27).
    - *Reserva perto do fechamento:* o relógio mostra o que vencer primeiro, 48h ou o fechamento (D-14.1, L-08).
    - *Chave Pix trocada:* não bloqueia a reserva; não há pausa de 24h (D-13.27).
  - *Sem conexão:* mantém formulário preenchido e avisa que é preciso conexão para reservar.
  - *Sucesso:* reserva criada com validade de 48h; navega para tela de Pix. Logo após a reserva aparece o convite da D-04, que em 2026 é para **adicionar o site à tela inicial** (D-13.6; no iPhone, a notificação da Web só funciona assim) e permitir notificações do navegador onde houver suporte. App das lojas: depois da Virada (D-12).
- **Próxima tela:** `A04` (se precisa confirmar celular), `X03` (aceite dos termos da conta no primeiro acesso), `D01` (modo simples), `D02` (modo automático, beta D-07), `C02` (Voltar).

#### C04 — Convite lotado ou exige aprovação (sem código T no plano) (`/b/:codigo` · Etapa 2)
- **Objetivo:** tratar os dois estados de restrição do convite: bolão com 100% das cotas ocupadas (lista de espera) ou bolão com aprovação manual ligada (proteção contra link vazado).
- **Dados que mostra:** cabeçalho do convite (`Bolão da Firma 2026`), estado "Bolão lotado (40 de 40)" com posição na fila ("Você seria o 3º da fila") OU estado "Pede aprovação" explicando que o organizador verá apenas nome e celular para aprovar, aviso de segurança contra links de desconhecidos.
- **De onde vêm:** RPC `obter_convite(codigo)` + contagem de `lista_espera`.
- **Ações e backend:**
  - `Entrar na lista de espera`: pede nome + celular (OTP se não logado) e chama RPC `entrar_fila(bolao_id)`. Quando abre vaga, o chamado recebe aviso (aba `Avisos` e notificação do navegador onde houver, D-04; push nativo depois da Virada) e vai a `C03`; o chamado tem prazo curto em configuração (padrão 6h) para reservar, depois a vez passa ao próximo (D-14.1, L-26).
  - `Pedir para participar`: pede nome + celular (OTP se não logado) e chama RPC `entrar_fila` (pedido de aprovação; `decidir_entrada` do lado do organizador, na tela mínima "Aprovar pedidos" — D-13.7, sem artboard); ao ser aprovado, o convidado recebe aviso (D-04) e segue para `C03`.
- **Estados de interface:**
  - *Carregando:* esqueleto inicial e spinner no botão ao enviar.
  - *Vazio:* não se aplica.
  - *Erro:* usuário já está na lista de espera (mostra posição atual) ou pedido já foi enviado/recusado.
  - *Sem conexão:* aviso de falta de rede ao tentar enviar pedido.
  - *Sucesso:* muda botão para estado confirmado ("Você é o 3º da fila — avisaremos se liberar vaga" ou "Pedido enviado ao Carlos").
- **Próxima tela:** permanece na tela em estado confirmado ou vai para `A05` (se usuário logado); depois, `C03` quando a vaga abrir ou o pedido for aprovado (via aviso, D-04).

#### C05 / T17 — Passe do Bolão (`/bolao/:id/passe` · Etapa 7) — desligado em 2026 (D-08)
- **Nota:** **tela desligada pela configuração na Virada 2026 (D-08)**; o código fica previsto, fora do caminho crítico, e as telas próprias do Passe (`X11`–`X13`, `X16`) são depois da 1ª versão (D-10). O Passe é pagamento do organizador **ao app** (software), sem relação com as cotas. Não usar "compre"/"checkout" nem aqui; preferir "Passe do Bolão". Modelo decidido (D-06): preço fixo por bolão, grátis até N participantes (valores em configuração); passou do limite, o app cobra o organizador e **bloqueia só o selo**, nunca a reserva dos participantes. Preço por faixa pode vir depois.
- **Objetivo (quando ligado):** apresentar ao organizador o Passe do Bolão (pagamento único) quando o bolão passa do limite grátis, para que o selo não fique bloqueado.
- **Dados que mostra:** faixa dourada "Seu bolão está bombando!", número de participantes acima do limite grátis, preço fixo do Passe (da configuração; as faixas do protótipo — até 10 = R$ 4,90 … acima de 100 = R$ 79,00 — não valem, D-06), benefícios incluídos (lista selada, prova dos bilhetes, termo em PDF), aviso de que as reservas continuam normalmente e que só o selo espera o pagamento, rodapé explicando o canal de pagamento (Pix via AbacatePay na Web; loja no Android/iOS via RevenueCat só depois da Virada, D-12; sem relação com as cotas).
- **De onde vêm:** `boloes`, `config_planos` (flag do Passe, preço e limite grátis) + Edge Function `iniciar_compra_passe` (Web). Produtos da loja (`purchases_flutter` / RevenueCat): depois da Virada.
- **Ações e backend:**
  - `Pagar o Passe`:
    - *Web:* chama Edge Function `iniciar_compra_passe` (conta AbacatePay do **app**), exibe QR Pix do passe e aguarda webhook via Realtime para liberar o selo.
    - *Android/iOS (depois da Virada, D-12):* compra in-app via `purchases_flutter` (RevenueCat); webhook/validação libera em `planos_compras` e `boloes`.
  - `Agora não`: fecha a tela e volta ao painel.
  - Passe não pago no horário limite do selo (D-09): o app sela mesmo assim; o Passe vira pendência do organizador, que não cria outro bolão até pagar (a tela mostra a pendência em vez da oferta). A pendência é o estado `pendente_organizador` da `compra` ligada ao bolão, com evento `passe_pendente` no histórico (D-13.13); o bloqueio vale também para estorno depois do selo e impede publicar rascunhos já criados, nunca afetando participantes (D-13.14).
- **Estados de interface:**
  - *Carregando:* gera QR Pix na Web.
  - *Vazio:* se o bolão está dentro do limite grátis ou já tem Passe, exibe status "Passe ativo" / "Grátis".
  - *Erro:* falha no gateway ou Pix do passe expirado (permite gerar novo).
  - *Sem conexão:* bloqueia pagamento e solicita conexão.
  - *Sucesso:* selo liberado e retorna para `A06` (ou `E02` se veio do fechamento).
- **Próxima tela:** `A06` (Painel do organizador) ou `E02` (se acionado antes de selar).

---

### Grupo D — Pagamento e controle (Etapas 4 e 5)

#### D01 / T18 — Pague sua cota: Modo simples (`/bolao/:id/pix/:reservaId` · Etapa 4)
- **Objetivo:** apresentar ao participante o QR Code e Pix copia e cola gerados no padrão do Banco Central com a chave do organizador, para pagamento fora do app.
- **Dados que mostra:** faixa dourada com contagem regressiva da reserva ("Reserva válida por 47:59"), valor total e quantidade de cotas, card "Para" com o nome do recebedor cadastrado pelo organizador em destaque e sempre o aviso "Confira no seu banco se o nome do recebedor é este antes de confirmar" (a conferência real é a tela de confirmação do banco de quem paga — D-13.28), QR Code Pix (`qr_flutter`), código Pix copia e cola com identificador da cota (`FIRMA26C07`), aviso obrigatório no rodapé ("O pagamento vai direto para o organizador. O Cota Certa não recebe nem guarda dinheiro.").
- **De onde vêm:** `cotas`, `boloes` (chave Pix versão ativa e nome do recebedor); payload EMV Pix gerado localmente ou por Edge Function `gerar_pix_cota` + Realtime na linha da cota.
- **Ações e backend:**
  - `Copiar Pix copia e cola`: copia código EMV para a área de transferência (`Clipboard`) e mostra estado "Pix copiado".
  - `Já paguei`: chama RPC `informar_pagamento(reserva_id)` (muda status de `reservada` para `informado`, grava timestamp e notifica organizador). É só declaração do participante; quem confirma é o organizador. Campo de observação ("paguei de conta de terceiro") não está no canvas nem no plano: sugestão.
  - `Voltar`: retorna para `C03` (link do canvas) ou para a tela de origem (`F02` / `A05`) quando aberto pelo bilhete.
  - Um Pix cobre todas as cotas da reserva (canvas: R$ 50,00 por 2 cotas com um só identificador `FIRMA26C07`); a rota usa a reserva (`:reservaId`) e o número de cada cota fica só no bilhete (D-14.1, lacuna 15).
- **Estados de interface:**
  - *Carregando:* carrega dados da cota e gera QR.
  - *Vazio:* não se aplica.
  - *Erro (casos de borda):*
    - *Reserva vencida:* substitui QR por aviso "Sua reserva de 48h venceu e a cota voltou para o bolão" com botão `Reservar novamente` (se houver vaga).
    - *Chave Pix trocada pelo organizador:* o QR da chave antiga some; mostra `D06` e, em seguida, o QR da chave nova, sem pausa de 24h (D-13.27). Quem já pagou na chave antiga usa `Já paguei` normalmente; o organizador confere em `X14`.
    - *Pagamento marcado como "Não encontrei" ou "Divergente":* mostra banner amarelo/vermelho explicando o motivo e orientando falar com o organizador.
  - *Sem conexão:* QR já carregado continua visível e copiável; botão `Já paguei` exige conexão.
  - *Sucesso:* após `Já paguei`, exibe card "Você avisou que pagou. O [Organizador] vai conferir no extrato" + botão `Ver meu bilhete`.
- **Próxima tela:** `F02` (Ver meu bilhete), `D06` (se chave mudou), `C03` (Voltar).

#### D02 / T18–T19 — Pague sua cota: Modo automático (`/bolao/:id/pix/:reservaId` · Etapa 4) — beta (D-07)
- **Nota:** só existe em bolões com o modo automático em teste (beta, D-07). O padrão da Virada é `D01`.
- **Objetivo:** exibir cobrança Pix dinâmica emitida pela conta AbacatePay do organizador e confirmar a cota automaticamente em tempo real assim que o webhook chegar.
- **Dados que mostra:** selo `Automático`, contagem regressiva ("Este Pix vale por 47:59"), valor e cotas, card "Para" com nome do recebedor ("via AbacatePay") e sempre o aviso "Confira no seu banco se o nome do recebedor é este antes de confirmar" (D-13.28), QR Code Pix dinâmico, botão copiar, card de status em tempo real ("Esperando seu Pix..." com pulso visual; ou "Verificando pagamento..." em caso de atraso de conciliação; ou estado confirmado com animação `M02`: "Pix recebido na conta do organizador · confirmado às 10:07"). Sem botão "Já paguei".
- **De onde vêm:** Edge Function `gerar_pix_cota` (cria cobrança na conta do organizador com expiração igual à reserva) + `pagamentos` + Realtime em `cotas` e `pagamentos`.
- **Ações e backend:**
  - `Copiar Pix copia e cola`: copia o código Pix dinâmico.
  - Fallback de conciliação: o plano prevê nova consulta da cobrança pelo servidor quando o aviso falha (pg_cron, Debate #3). Um botão `Verificar agora` para o participante não está no canvas nem no plano: sugestão; se existir, chama Edge Function `reconciliar_cobrancas` e nunca confirma duas vezes.
  - O botão "Demonstração: simular Pix pago" do canvas é só do protótipo e não existe no app.
  - `Ver meu bilhete` (após confirmação): abre `F02`.
- **Estados de interface:**
  - *Carregando:* gerando cobrança Pix na conta do organizador.
  - *Vazio:* não se aplica.
  - *Erro (casos de borda):*
    - *Pix expirado:* QR invalidado (não aceita pagamento atrasado); oferece `Reservar novamente` se houver vaga. Pix pago depois de expirar (webhook tardio): fica "pago fora do prazo", o organizador é avisado e reativa a cota (se houver vaga) ou registra "devolvi fora do app"; depois do prazo de 2h, a cota fica de fora e a devolução vai para `X15` (D-14.1, L-06).
    - *AbacatePay fora do ar ou chave revogada pelo organizador:* exibe aviso claro e orienta falar com o organizador.
    - *Webhook atrasado:* exibe estado "Verificando pagamento..." (nunca perde o Pix nem conta duas vezes).
    - *Pagamento duplicado ou a mais:* exibe aviso de divergência e orienta devolução pelo organizador, pelo banco dele, fora do app (o app não devolve dinheiro no MVP; L-07).
  - *Sem conexão:* QR permanece visível se já carregado; reconecta Realtime ao voltar a rede e faz consulta única para não perder confirmação.
  - *Sucesso:* dispara animação `M02`, atualiza bilhete para `paga` e habilita `Ver meu bilhete`.
- **Próxima tela:** `F02` (Ver meu bilhete), `D06` (se conta/chave mudou), `C03` (Voltar).

#### D03 / T23 — Pessoas: Modo simples (`/bolao/:id/pessoas` · Etapa 5)
- **Objetivo:** permitir que o organizador concilie pagamentos recebidos no extrato bancário (individualmente ou em lote), registre pagamentos em dinheiro e acompanhe pendentes. Participantes que abrem a aba `Pessoas` veem uma versão somente leitura e protegida por LGPD (só nome curto e quantidade de quem pagou).
- **Dados que mostra:** abas do bolão (`Resumo`, `Pessoas` ativa, `Jogos`, `Transparência`), resumo de progresso ("22 de 40 cotas pagas · R$ 550 · 55%"), faixa de pendências ("Confirme 3 pagamentos informados"), filtros (`Todos`, `Informados`, `Reservados`, `Pagos`, `Divergentes`), lista de participantes com iniciais, nome curto, quantidade de cotas, identificador Pix (`FIRMA26C07`), status em cor + texto (`reservada` cinza, `informado` amarelo, `pago` verde, `divergente` vermelho, `em dinheiro`, `autodeclarada` para cotas do organizador).
- **De onde vêm:** `cotas`, `participantes`, `pagamentos` via RLS (organizador vê nome, quantidade, valor e identificador Pix para achar no extrato; o organizador vê também o telefone completo dos participantes do próprio bolão, para cobrar, devolver e pagar o prêmio; o co-organizador não vê — D-14.3, lacuna 17; participante vê apenas a view de pagos: nome curto e quantidade) + Realtime em `cotas`.
- **Ações e backend (organizador):**
  - `Confirmar` (item ou em lote): chama RPC `conciliar_pagamentos_manuais` com a decisão `confirmar` (item ou lote; trava linha, muda para `pago`, grava log de auditoria, avisa o participante pela aba `Avisos` e notificação do navegador onde houver, D-04). Depois do fechamento, a confirmação continua só durante a janela de 2h, na variante `X14` desta tela (D-01; mesma operação `conciliar_pagamentos_manuais`, como no `01` e no `04`, fluxo 5).
  - `Não encontrei`: chama `conciliar_pagamentos_manuais` com a decisão `nao_encontrei` (evento `pagamento_nao_localizado`; volta para `reservada`/pendente, mantendo o prazo original da reserva, D-14.1, L-09, e envia aviso educado ao participante).
  - `Marcar divergente` (ex.: pagou valor diferente ou a mais): chama `conciliar_pagamentos_manuais` com a decisão `divergente` (valor recebido em centavos e nota).
  - `Adicionar participante manual` (para quem não tem smartphone ou pagou em dinheiro): abre a tela mínima de cadastro manual (D-13.7, sem artboard) e chama RPC `reservar_presencial` (nome, quantidade, evidência; pagamento em dinheiro confirmado depois por `conciliar_pagamentos_manuais`).
  - `Marcar minhas cotas` (cotas do próprio organizador): registra como `autodeclarada`, visível a todos. Entram na soma do dinheiro pago e no rateio, marcadas como autodeclaradas e visíveis a todos (D-14.1, L-36). Ação não desenhada.
  - `Aprovar` / `Recusar` pedido de entrada (quando "aprovar cada participante" está ligado; destino do aviso "Novo pedido"): RPC `decidir_entrada`, na tela mínima "Aprovar pedidos" (D-13.7, sem artboard).
  - Somente o organizador age nesta tela; o co-organizador não mexe em pagamentos (D-13.7).
  - `Registrar devolução` (desistência antes do fechamento): o organizador devolve o dinheiro **pelo banco dele, fora do app**, e só registra no app (RPC `registrar_devolucao`), o que libera a vaga e chama a lista de espera. Tela: `X15` em versão mínima, só registrar (D-10). Depois do fechamento, desistir não devolve dinheiro (D-13.30).
  - `Transferir cota` (D-13.30, L-30 decidida; item no menu da pessoa, sem artboard): disponível até o sorteio (some com o bolão em `sorteado` ou depois). O organizador escolhe a cota e o novo titular (membro do bolão ou cadastro manual) e confirma; chama RPC `transferir_cota` (troca o titular, mantém o número da cota, avisa o titular antigo e o novo e registra `cota_transferida` no histórico de `F04`). Texto da confirmação: "O acerto de dinheiro entre vocês é fora do app. O prêmio vai para quem for o titular no momento do sorteio." Só o organizador; o co-organizador não transfere.
  - `Desfazer confirmação` (confirmou por engano): não desenhado; permitido até o fim do prazo de 2h após o fechamento (D-01), com evento visível (D-14.1, L-31).
  - `Cobrar no grupo`: abre `D05`.
- **Estados de interface:**
  - *Carregando:* esqueleto da barra e dos cards da lista.
  - *Vazio:* filtro sem resultados ("Nenhum pagamento informado pendente").
  - *Erro:* tentativa de confirmar cota já expirada ou bolão já fechado exibe mensagem explicativa e atualiza lista.
  - *Sem conexão:* exibe lista em cache; desabilita botões de confirmação com aviso de offline.
  - *Sucesso:* item muda de cor/badge em tempo real e atualiza barra de progresso.
- **Próxima tela:** `D05` (Cobrar no grupo), `X14` (após o fechamento, durante as 2h), `X15` (devoluções), `A06` (Voltar / aba Resumo), `F04` (aba Transparência), `E02`/`E03` (aba Jogos).

#### X14 — Confirmar pagos em 2h (`/bolao/:id/conciliacao`, rota proposta · Etapa 7) — nova na 1ª versão (D-10)
- **Referência:** `04-fluxos-de-apoio.md`, fluxo 5, passos 2–3. Variante de `D03` (e de `D04` no beta) para a janela de conciliação; sem artboard.
- **Objetivo:** dar ao organizador o prazo de 2h após o fechamento (padrão em configuração) para marcar quem pagou; só entra no jogo cota com pagamento confirmado (D-01).
- **Dados que mostra:** contagem até o corte ("Faltam 1h20 para confirmar"), conciliados e pendentes (`informado`, `reservada`), aviso "Quem não for confirmado até [hora] fica de fora; se pagou, você devolve pelo seu banco e registra no app", base atual da candidata de jogos (muda quando a base muda).
- **Pix na chave antiga (D-13.27):** pagamentos informados para a versão anterior da chave aparecem com a marca "chave antiga (••••4321)" para o organizador conferir no extrato: achado, `Confirmar`; não achado, `Não encontrei`.
- **Ações:** `Confirmar` / `Não encontrei` como em `D03` (`conciliar_pagamentos_manuais`, até o corte do servidor, L-75); `Ver jogos montados` abre `E02`; `Cancelar bolão` continua disponível durante as 2h (D-13.3).
- **Pendência de verificação (D-13.11, L-75 decidida):** pagamento informado e não confirmado ao fim das 2h fica de fora do jogo e vira pendência de verificação do organizador (estado `verificacao_pendente`, evento `verificacao_pendente_aberta`). Para cada item, ele confere o extrato e escolhe: `Achei o Pix` → vira devolução a registrar em `X15`; `Não encontrei` → fica marcado "Não encontrei" (visível ao titular em `D01`/`F02`).
- **Estados:** *Carregando/Erro/Sem conexão* como `D03` (confirmar exige conexão); *Prazo encerrado:* lista vira somente leitura com a base final e mostra a seção "Pendências de verificação", com atalho para `E02` e `X15`.
- **Próxima tela:** `E02`, `X15`, `A06`.

#### X15 — Devoluções de cotas, versão mínima (`/bolao/:id/devolucoes`, rota proposta · Etapas 7–9) — mínima na 1ª versão (D-10)
- **Referência:** `04-fluxos-de-apoio.md`, fluxo 5, passos 3, 4 e 7; sem artboard.
- **Objetivo:** o organizador registra a devolução que fez **pelo banco, fora do app**: cota que ficou de fora após as 2h (D-01), inclusive a pendência de verificação em que ele achou o Pix no extrato (D-13.11), desistência antes do fechamento, cancelamento do bolão (D-13.3) e devolução proporcional de jogos não registrados (D-05, arredondada pelo maior resto — D-13.5). Na versão mínima, só registrar.
- **Dados que mostra:** lista de devoluções pendentes por titular (motivo, valor devido em centavos), campo de valor devolvido e comprovante opcional. O titular vê só a própria devolução em `F02`; o grupo vê totais em `F04`.
- **Ações:** `Registrar devolução` (`registrar_devolucao`, sem passar do saldo devido e sem duplicar).
- **Estados:** *Vazio:* "Nenhuma devolução pendente"; registrar exige conexão.
- **Próxima tela:** `A06`, `X14`, `X17`, cancelar bolão (volta após registrar).

#### D04 / T23 — Pessoas: Modo automático (`/bolao/:id/pessoas` · Etapa 5) — beta (D-07)
- **Objetivo:** exibir ao organizador o painel de cotas confirmadas automaticamente via webhook do AbacatePay, com ações apenas para exceções.
- **Dados que mostra:** progresso ("31 de 40 cotas pagas · R$ 775 · 78%"), faixa "Pagamentos confirmados automaticamente pelo seu AbacatePay", lista de pessoas com status (`pago` com horário do Pix, `aguardando` com tempo restante, `verificando`, `expirou · cota liberada`), card "Saldo na sua conta AbacatePay" (`R$ 775,00 − taxas`), botão `Lembrar quem falta`.
- **De onde vêm:** `cotas`, `pagamentos`, `organizadores_integracoes` + Realtime em `cotas` e `pagamentos`. O card "Saldo na sua conta AbacatePay" deve ser a soma das cobranças confirmadas menos taxas, calculada pelo app: a chave do organizador só cria e lê cobranças Pix, então o app não lê o saldo real da conta, para não ampliar o escopo da chave (D-14.1; `01-backend` §9).
- **Ações e backend (organizador):**
  - `Lembrar quem falta`: abre `D05`.
  - Exceção: `Registrar pago em dinheiro` (participante presencial) via RPC `conciliar_pagamentos_manuais` (origem dinheiro).
  - Exceção: `Verificar Pix` (em itens com status `verificando`) chama Edge Function `reconciliar_cobrancas`.
  - `Transferir cota` (D-13.30): igual a `D03` (organizador, até o sorteio, RPC `transferir_cota`, aviso aos dois, histórico, dinheiro fora do app).
  - Exceção (pós-MVP, plano "O que é automático"): `Devolver` prepara reembolso ao próprio pagador se a chave tiver a permissão opcional de reembolso. No MVP o organizador devolve pelo banco e registra (`registrar_devolucao`).
- **Estados de interface:**
  - *Carregando / Vazio / Sem conexão:* equivalentes a `D03`.
  - *Erro:* alerta se webhook do AbacatePay estiver falhando ou chave expirada, com link para `B04`.
  - *Sucesso:* cotas ficam verdes automaticamente sem ação do organizador.
- **Próxima tela:** `D05` (Lembrar quem falta), `B04` (se erro na integração), `A06` (Voltar).

#### D05 / T24–T26 (suposição) — Cobrar no grupo (`/bolao/:id/cobrar` · Etapa 5)
- **Objetivo:** gerar mensagem gentil e editável para o grupo do WhatsApp, respeitando LGPD (por padrão mostra apenas quem já pagou e quantas cotas faltam, sem expor inadimplentes).
- **Dados que mostra:** campo de texto editável pré-preenchido ("22 de 40 cotas pagas. Faltam 18 cotas... cotacerta.app/b/FIRMA26"), toggle `Incluir lista de quem já pagou` (estado inicial não definido no canvas; só lista nomes curtos de quem pagou, nunca de quem não pagou), nota explicativa "Por padrão ninguém é exposto".
- **De onde vêm:** contagem atual de `boloes` e lista de nomes curtos pagos de `cotas`.
- **Ações e backend:**
  - Toggle `Incluir lista de quem já pagou`: regenera texto localmente.
  - `Enviar no WhatsApp`: abre `wa.me/?text=...` / `share_plus` (`C01`).
  - `Copiar texto`: copia para área de transferência.
- **Estados de interface:**
  - *Carregando:* rápido (usa dados já carregados em `D03`/`D04`).
  - *Vazio:* se 100% das cotas já estão pagas, informa "Todas as cotas já foram pagas!".
  - *Erro:* fallback para copiar texto se WhatsApp não abrir.
  - *Sem conexão:* funciona offline para gerar e copiar o texto com último estado em cache.
  - *Sucesso:* texto enviado ou copiado.
- **Próxima tela:** `C01` (WhatsApp externo), `D03`/`D04` (Voltar).

#### D06 — Alerta de segurança: A chave Pix mudou (`/bolao/:id/alerta-chave` · Etapas 4 e 5)
- **Objetivo:** proteger o participante contra golpe de troca de chave Pix, avisando todos na hora da troca e sugerindo conferência direta com o organizador (Debate #1). Não há pausa de 24h nos pagamentos (D-13.27).
- **Dados que mostra:** aviso em destaque com data/hora da troca ("Carlos trocou a chave em 05/12 14:20"), comparação visual `Antes` (mascarada, ex.: celular `••••4321`) vs `Agora` (e-mail `c••••@email.com`), nome do recebedor da chave nova com o aviso "Confira no seu banco se o nome do recebedor é este antes de confirmar" (D-13.28). A contagem da pausa de 24h do canvas ("Pagamentos voltam em 06/12 14:20") sai (D-13.27).
- **De onde vêm:** `bolao_chave_pix_versoes` e `eventos_auditoria` + Realtime. A troca nasce na tela mínima "Trocar chave Pix" do organizador (D-13.7, RPC `alterar_recebedor_pix`), que avisa antes que todos receberão este alerta. A troca só é permitida até o fechamento; cada troca gera este alerta a todos os participantes e um evento no histórico (`F04`); depois do fechamento não há troca, então este alerta não aparece mais por troca nova (D-13.24).
- **Ações e backend:**
  - `Confirmar com o organizador no WhatsApp`: abre WhatsApp (`url_launcher`) com mensagem pronta perguntando sobre a troca.
  - `Está tudo certo`: chama RPC `confirmar_aviso_pix(bolao_id, versao_chave_id)` (registra a ciência e segue para o Pix com a chave nova; sem pausa — D-13.27).
  - `Algo estranho? Denunciar`: abre `/bolao/:id/denuncia` (`X20`; vai direto para a equipe do Cota Certa, sem passar pelo organizador, com número de protocolo — Debate #7).
- **Estados de interface:**
  - *Carregando:* carrega histórico das versões da chave.
  - *Vazio:* não se aplica (tela só aparece quando há troca de chave).
  - *Erro:* falha ao registrar ciência ou denúncia permite tentar novamente. Quem já pagou na chave antiga: o Pix aparece ao organizador em `X14` para conferir — achado, confirma; não achado, marca "Não encontrei" (D-13.27, L-29 decidida). QRs gerados com a chave antiga deixam de ser mostrados.
  - *Sem conexão:* exibe o alerta em cache e não mostra QR até reconectar e carregar a chave vigente.
  - *Sucesso:* ciência registrada ou denúncia protocolada.
- **Próxima tela:** `C01` (WhatsApp), `D01`/`D02` (com a chave nova, após `Está tudo certo`), `/bolao/:id/denuncia` (`X20`), `A05` (Voltar).

---

### Grupo E — Números, fechamento e lotérica (Etapas 6, 7 e 8)

#### E01 / T27–T28 — Sugerir números (`/bolao/:id/sugerir` · Etapa 6)
- **Objetivo:** permitir que cada participante com cota paga sugira até 6 dezenas para o ranking secreto do grupo (revelado apenas no fechamento).
- **Dados que mostra:** instrução ("Sugira até 6 dezenas. Ninguém vê as dos outros antes do fechamento."), contador coletivo ("18 pessoas já sugeriram · 108 dezenas"), grade interativa de `01` a `60` em bolas tocáveis (>= 44 px), resumo das dezenas selecionadas ("6 de 6"), data limite para alteração ("Dá para trocar até 30/12 às 18:00").
- **De onde vêm:** `sugestoes` (apenas a do próprio usuário + contagem agregada via RPC/view, respeitando sigilo antes do fechamento) e `boloes.data_fechamento`.
- **Ações e backend:**
  - Toque em bola `01`–`60`: alterna seleção no estado local (máximo 6; ao tentar marcar a 7ª, exibe aviso "Já tem 6 dezenas escolhidas").
  - `Salvar minhas dezenas`: chama RPC `salvar_sugestao(bolao_id, dezenas[])` (valida que usuário tem cota paga e bolão está `aberto`).
  - `Deixar no surpresinha`: chama RPC `salvar_sugestao` com a opção surpresinha (limpa sugestão individual).
- **Estados de interface:**
  - *Carregando:* carrega sugestão anterior (se houver) e contador.
  - *Vazio:* nenhuma dezena selecionada; botão `Salvar` desabilitado até selecionar pelo menos 1 (ou tocar `Deixar no surpresinha`). Mínimo de dezenas não definido no plano ("até 6"): sugestão.
  - Sigilo: nem o organizador vê as sugestões antes do fechamento (D-14.1, L-33).
  - *Erro:* cota ainda não paga ("Pague sua cota primeiro para sugerir números"), prazo encerrado ("O bolão já fechou"), modo do bolão é "Surpresinha total" ou "Organizador escolhe".
  - *Sem conexão:* mantém dezenas selecionadas na tela e pede conexão para salvar.
  - *Sucesso:* banner "Dezenas salvas. Dá para trocar até [data/hora]".
- **Próxima tela:** `F02` ou `A06` (Voltar).

#### E02 / T29–T30 — Jogos montados / Revisar e selar (`/bolao/:id/fechamento` · Etapa 7)
- **Objetivo:** permitir ao organizador revisar os jogos que o app montou sozinho no fechamento (D-02) e selar definitivamente a lista. Se ele não tocar em `Selar` até o horário limite (padrão fechamento + 4h, 22:00 com fechamento às 18:00, em configuração — D-13.2), o app sela sozinho e avisa todos (D-02). `montado` = jogos montados **e** selados.
- **Linha do tempo da tela (D-01/D-02; `04-fluxos-de-apoio.md`, fluxo 5):** (1) no fechamento, o app monta uma candidata com as cotas confirmadas até ali; (2) durante as 2h de confirmação (`X14`), a candidata muda quando a base muda e a tela mostra "Prévia — ainda pode mudar até [hora do corte]"; (3) no fim do prazo, a lista de cotas fecha e a candidata final é remontada com a mesma semente comprometida na publicação (`finalizar_conciliacao`, D-13.12) e fica pronta para revisar; (4) `Selar` fica habilitado, com a faixa "Selo automático às HH:MM" (ex.: "Selo automático às 22:00" — D-13.2, D-13.16).
- **Dados que mostra:** horário de fechamento, horário do corte das 2h e a faixa "Selo automático às HH:MM" (D-13.16; com o Passe desligado, basta essa faixa, e `X16` só existe quando o Passe for ligado), total efetivamente pago ("36 cotas · R$ 900,00"), quantas cotas ficaram de fora, pendências de verificação (D-13.11) e devoluções pendentes (atalho para `X15`), formato escolhido na criação, só leitura (`Só de 6` | `Equilibrado` | `Concentrado` — D-13.1; as abas de troca de formato do canvas não entram na 1ª versão; a aba `Manual` aparece só no modo "Eu escolho os números"), resumo do formato escolhido (ex.: "150 jogos de 6 dezenas · R$ 900,00 · sobra R$ 0,00"), nota educativa sobre chance por real, quantidade de dezenas sugeridas usadas, informação da surpresinha auditável ("Hash da semente publicado em [data da publicação]" — D-13.12), prévia dos primeiros jogos + "... e mais 147 jogos", rodapé ("Depois de selada, qualquer alteração fica registrada e visível a todos.").
- **De onde vêm:** `boloes`, `cotas` (somente `paga` e não reembolsada; base final só depois do corte das 2h), candidata versionada gerada por `montar_jogos` no servidor (sem repetir combinação de 6+ dezenas). `E02` não chama `simular_jogos`: não há troca de formato na 1ª versão (D-13.1).
- **Ações e backend:**
  - Formato: **decidido na criação** (`B05`) e usado na montagem automática (D-02; L-11 decidida). `E02` só mostra e revisa o formato escolhido; não troca (D-13.1).
  - Aba `Manual` (só no modo "Eu escolho os números" — D-13.1): o organizador informa os próprios jogos, que substituem a montagem automática dentro do orçamento confirmado; fora desse modo, a aba não aparece.
  - `Cancelar bolão` (D-13.3): disponível até o selo; abre a tela mínima de cancelamento.
  - `Selar lista e avisar o grupo`: habilitado só depois do fim da janela de 2h (D-01); antes disso a tela é prévia. Com o fim do prazo, pendências não confirmadas já ficaram de fora (D-01; L-10 decidida), então não bloqueiam o selo. Passe: desligado em 2026 (D-08); quando ligado, só bloqueia o selo manual (D-06) e, no horário limite, o app sela mesmo assim e o Passe vira pendência do organizador (D-09). Chama RPC travada `selar_lista(bolao_id, versao_candidata)` (muda status `fechado` -> `montado`, gera hash público `A3F9-77C2`, revela semente da surpresinha, grava log encadeado com origem manual, avisa todos pela aba `Avisos`/notificação do navegador e oferece a mensagem pronta do WhatsApp, D-04).
  - Selo automático (D-02): no horário limite (ex.: 22:00 — D-13.2), o serviço agendado chama `selar_lista` com origem automática; quem estiver na tela vê `M03` e vai para `E03` com o rótulo "Selado automaticamente às [hora]".
- **Estados de interface:**
  - *Carregando:* calculando combinações ou selando lista.
  - *Vazio (zero jogos — D-13.3, L-12 decidida):* se 0 cotas pagas ou o dinheiro confirmado não compra nem uma aposta simples (preço lido de `config_loteria`, nunca fixo no código), o app não sela (nem manual nem automaticamente) e a tela oferece só `Cancelar bolão` com devolução registrada em `X15`. "Estender prazo" não existe.
  - *Erro:* tentativa de selar lista já selada (inclusive pelo selo automático; redireciona para `E03`) ou candidata antiga aberta no cliente (recarrega a última). Erro de regra do Bolão CAIXA: 2027 (D-03).
  - *Sem conexão:* exige conexão para selar (operação crítica no servidor).
  - *Sucesso:* dispara animação `M03` (Selo da lista) e avança para `E03`.
- **Próxima tela:** `E03` (Lista selada), `X14` (durante as 2h), `X15` (devoluções), cancelar bolão (D-13.3), `A06` (Voltar); `C05` só com o Passe ligado (desligado em 2026, D-08).

#### E03 / T31 — Lista selada (`/bolao/:id/selado` · Etapa 7)
- **Objetivo:** confirmar o selamento imutável dos jogos com código público, revelar a semente da surpresinha e direcionar o organizador para avisar o grupo e registrar na lotérica.
- **Dados que mostra:** selo com código público (`A3F9-77C2`), data/hora do selamento (`30/12 20:04`) e origem ("selado por [Organizador]" ou "selado automaticamente no horário limite", D-02), quantidade de jogos e valor total, semente revelada da surpresinha auditável, aviso "Ninguém, nem o organizador, troca um jogo sem que todos vejam."
- **De onde vêm:** `boloes` (hash público, timestamp, semente revelada), `jogos`.
- **Ações e backend:**
  - `Verificar`: abre `F04` / `F05` para conferir o hash e a semente.
  - `Avisar o grupo no WhatsApp`: abre `share_plus` / `wa.me` com mensagem pronta contendo o código `A3F9-77C2` (`C01`). É o canal principal de aviso para quem só usa a Web (D-04).
  - `Ir para a folha da lotérica`: abre `E04`.
- **Estados de interface:**
  - *Carregando:* leitura rápida de `boloes`.
  - *Vazio / Erro:* se bolão ainda não foi selado, volta para `E02`.
  - *Sem conexão:* exibe dados do selo em cache local.
  - *Sucesso:* tela estável após conclusão da animação `M03`.
- **Próxima tela:** `E04` (Folha da lotérica), `F04` (Verificar), `C01` (WhatsApp), `E02` (Voltar, link do canvas; com a lista já selada, mostra só leitura) ou `A06`.

#### E04 / T32 — Folha para a lotérica: Modo Volante (`/bolao/:id/registro/volante` · Etapa 8)
- **Objetivo:** ajudar o organizador a preencher volantes de papel sem erro, mostrando cada jogo na grade exata de 01 a 60.
- **Dados que mostra:** abas `Volante` (ativa) | `Digitação` | `PDF`, contador "Registrados 4 de 150", número do volante (`Volante 1`), barra de progresso, card `JOGO 05` com badge de dezenas, grade `01`–`60` com dezenas destacadas, bolas grandes embaixo, aviso "Registre até 30/12" (a partir de 28/12), faixa "Abra a folha antes de sair de casa" (D-13.9), controles `Jogo anterior`, `Marquei no volante`, `Próximo jogo`, e menu de exceções ("Jogo registrado errado", "Informar valor pago na lotérica").
- **De onde vêm:** `jogos` (carregados e persistidos em cache local offline para uso dentro da lotérica com sinal fraco).
- **Quem age (D-13.22):** só o organizador marca, corrige e conclui o registro; o co-organizador vê `E04`–`E06` só leitura (sem os botões de marcar, corrigir, informar valor e `X17`), para ajudar na lotérica, e segue para `F03` para as fotos.
- **Ações e backend:**
  - `Marquei no volante`: marca jogo localmente e enfileira chamada à RPC `marcar_registro_jogo(jogo_id, volante_num)`.
  - `Jogo registrado errado` (caso de borda): abre modal para digitar as dezenas reais impressas no bilhete e chama RPC `corrigir_registro_jogo(jogo_id, dezenas_reais[])` (marca jogo como `corrigido`, grava log encadeado e notifica todos).
  - `Informar valor pago na lotérica` (conferência final no fim de `E04`/`E05`; tela não desenhada no canvas — D-14.1, L-37): compara com o esperado; se diferente, destaca jogos não marcados; se algum não foi registrado, calcula a devolução proporcional (a devolução é feita pelo organizador, fora do app). Quando tudo bate, chama RPC travada `concluir_registro(bolao_id, valor_pago_centavos)`, que muda `montado` -> `registrado` e avisa os participantes ("150 de 150 jogos registrados").
  - `Alguns jogos não foram registrados` (registro incompleto até 31/12 22h): abre `X17` (D-05; L-14 decidida).
  - Bolão parado em `montado` (D-13.4): a partir de 31/12 12:00, a tela e o painel mostram ao organizador e ao co-organizador o aviso "Registre os jogos ou declare os não registrados"; às 20:00 a equipe recebe alerta. Sem registro nem declaração até o sorteio, o rateio fica bloqueado e `F04` mostra "registro não declarado" a todos.
  - (2027 — D-03) No modo Bolão CAIXA: associar cada recibo oficial a um participante (tela não desenhada, L-03).
  - Ao completar todos os jogos e concluir o registro: botão para `Ir para fotos dos bilhetes` (`F03`). As fotos podem começar antes, em paralelo.
- **Estados de interface:**
  - *Carregando:* sincroniza lista de jogos ao abrir.
  - *Vazio:* não se aplica (só abre após selar).
  - *Erro:* falha ao sincronizar marcação fica na fila offline sem perder progresso.
  - *Sem conexão (D-13.9):* funciona offline se a folha já foi aberta com rede: o app guarda os jogos no navegador (IndexedDB e app em cache) e mostra "Abra a folha antes de sair de casa"; a marcação local sincroniza quando o sinal voltar. O **plano B oficial** é o PDF da folha (`E06`) baixado antes de sair; a tela oferece `Baixar PDF` como atalho.
  - *Sucesso:* barra de progresso avança; ao atingir 100%, sugere `F03`.
- **Próxima tela:** `E05` (aba Digitação), `E06` (aba PDF), `X17` (jogos não registrados), `F03` (Fotos dos bilhetes), `E03`/`A06` (Voltar).

#### X17 — Declarar jogos não registrados (`/bolao/:id/registro/nao-registrados`, rota proposta · Etapas 8–9) — nova na 1ª versão (D-10)
- **Referência:** `04-fluxos-de-apoio.md`, fluxo 5, passos 6–7; sem artboard.
- **Objetivo:** quando o registro não foi completado até 31/12 às 22h, o organizador declara quais jogos ficaram sem registro; o prêmio vale só para os registrados, e a devolução proporcional de cada cota é calculada e registrada no histórico **antes do sorteio** (D-05).
- **Dados que mostra:** checklist dos jogos selados (registrado / não registrado), custo dos não registrados, devolução calculada por cota (centavos pelo maior resto, desempate pelo número da cota, soma fechando exatamente com o total devido — D-13.5), aviso "Depois de confirmar, todos veem quais jogos valem; a devolução você faz pelo seu banco".
- **Quem age:** só o organizador; o co-organizador não abre esta tela (D-13.22).
- **Ações:** `Confirmar declaração` chama `concluir_registro` com a partição completa registrados/excluídos (bloqueado após o prazo pré-sorteio do servidor); depois, `Registrar devoluções` abre `X15`.
- **Estados:** *Erro:* partição incompleta ou prazo encerrado; exige conexão. *Sucesso:* `F04` mostra jogos válidos e excluídos; cada titular vê sua devolução em `F02`.
- **Próxima tela:** `X15`, `F04`, `A06`.

#### E05 / T33 — Folha para a lotérica: Digitação e ditado (`/bolao/:id/registro/digitacao` · Etapa 8)
- **Objetivo:** otimizar o registro por ditado ao atendente da lotérica ou cópia para o app Loterias CAIXA, com números enormes e tela sempre acesa.
- **Dados que mostra:** cabeçalho `Jogo 05 de 150`, abas `Volante` | `Digitação` (ativa) | `PDF`, dezenas em fonte gigante (grade 3x2), indicador de progresso por bolinhas, aviso "Confira no cupom antes de seguir" e "Tela sempre acesa enquanto você registra".
- **De onde vêm:** `jogos` (cache local + sincronização).
- **Ações e backend:**
  - Ao entrar na tela: ativa `wakelock_plus` (mantém tela acesa); desativa ao sair. Na Web depende do suporte do navegador à trava de tela; sem suporte, mostra dica para ajustar o tempo de tela.
  - `Ler em voz alta`: usa `flutter_tts` (pt-BR) para ditar as dezenas pausadamente (na Web, pela síntese de voz do navegador, quando houver).
  - `Copiar números`: copia dezenas formatadas para a área de transferência (uso no app oficial).
  - `Registrei este jogo`: marca jogo via RPC `marcar_registro_jogo` (com fila offline), exibe snackbar "Jogo X registrado" com ação `Desfazer`, e avança ao próximo jogo.
  - `Desfazer`: chama RPC `corrigir_registro_jogo` (desfazer gera nova versão do registro).
- **Estados de interface:**
  - *Carregando / Erro / Sem conexão:* idênticos a `E04` (offline só se a folha foi aberta antes, com o aviso "Abra a folha antes de sair de casa" e o PDF de `E06` como plano B — D-13.9; fallback se TTS não estiver disponível no dispositivo).
  - *Sucesso:* avança fluidamente até concluir os jogos e sugerir `F03`.
- **Próxima tela:** `E04` (aba Volante), `E06` (aba PDF), `F03` (Fotos), `A06` (Voltar).

#### E06 / T34–T35 — Folha para a lotérica: PDF A4 (`/bolao/:id/registro/pdf` · Etapa 8)
- **Objetivo:** gerar, visualizar, imprimir ou compartilhar a folha A4 com todos os jogos selados, total esperado e QR de acesso ao checklist. É o **plano B oficial** para lotérica sem internet (D-13.9): o organizador baixa o PDF antes de sair de casa.
- **Dados que mostra:** pré-visualização do documento A4 com cabeçalho (organizador, bolão, concurso, data de selamento e código `A3F9-77C2`), instruções em 3 passos, tabela (`Nº`, `Dezenas`, `Volante`, `Reg.`, `Nº no bilhete`), total esperado (`R$ 900,00 = 150 x R$ 6,00`), QR para abrir o checklist no celular e paginação ("Página 1 de 7").
- **De onde vêm:** `boloes` e `jogos` (geração local via pacotes `pdf` + `printing`, ou download de Edge Function `gerar_folha_pdf`).
- **Ações e backend:**
  - `Baixar PDF` / `Imprimir` / `Compartilhar PDF`: aciona `printing` / `share_plus`; o arquivo baixado fica no aparelho e abre sem rede (D-13.9).
  - (2027 — D-03) No modo `Bolão CAIXA oficial`: inclui coluna/seção para anotar o número do recibo oficial de cada cota.
- **Estados de interface:**
  - *Carregando:* gerando páginas do PDF.
  - *Vazio:* não se aplica.
  - *Erro:* falha ao gerar PDF oferece gerar novamente ou usar modo Volante/Digitação.
  - *Sem conexão:* o PDF já baixado abre normalmente; gerar de novo localmente via pacote `pdf` só funciona se os jogos estiverem em cache. Por isso a tela pede para baixar antes de sair de casa (D-13.9).
  - *Sucesso:* PDF exibido e pronto para impressão/envio.
- **Próxima tela:** `E04` (aba Volante), `E05` (aba Digitação), `F03` (Fotos).

---

### Grupo F — Bilhetes, fotos e transparência (Etapas 3–12)

#### F01 / T20 — Carteira de bilhetes (`/bilhetes` · Etapas 3–12)
- **Objetivo:** concentrar todos os bilhetes digitais de cotas do participante em formato de carteira empilhada, mostrando o estado atual de cada um.
- **Dados que mostra:** pilha de bilhetes (ativos na frente, encerrados atrás) com nome do bolão, número da cota, titular, quantidade de jogos, código do selo e status (`reservada` com faixa vermelha "NÃO VÁLIDO ATÉ O PAGAMENTO", `pagamento informado`, `paga`, `registrada`, `premiada`, `prêmio enviado`, `recebido`), legenda "Caminho do bilhete", barra inferior (`Bolões`, `Bilhetes` ativa, `Avisos`, `Perfil`).
- **De onde vêm:** `cotas` do usuário + `boloes` + `rateios` + Realtime em `cotas` (com cache local offline).
- **Ações e backend:**
  - Toque em qualquer bilhete: abre `F02` com o `cotaId`.
  - Barra inferior: alterna entre abas principais.
- **Estados de interface:**
  - *Carregando:* esqueleto de cartões de bilhete.
  - *Vazio:* "Você ainda não tem bilhetes. Entre em um bolão por link ou código." + botão `Entrar com código`.
  - *Erro:* botão `Tentar novamente`.
  - *Sem conexão:* exibe todos os bilhetes salvos em cache local (leitura garantida offline).
  - *Sucesso:* bilhetes ordenados com os mais urgentes/ativos no topo.
- **Próxima tela:** `F02` (Meu bilhete), `A05`, `/avisos`, `/perfil`.

#### F02 / T20–T21 — Meu bilhete digital (`/bilhetes/:cotaId` · Etapas 3–12)
- **Objetivo:** servir como comprovante individual e vivo da cota do participante da etapa 3 à etapa 12, dando acesso rápido a todas as provas e ações do bolão.
- **Dados que mostra:** cabeçalho "COTA CERTA · BILHETE DE COTA", nome do bolão, concurso, número da cota (`07 de 36`), badge de status (muda aparência conforme estado via `M06`), titular, valor, texto de origem da confirmação ("Marcado como pago pelo organizador em 03/12" ou "Pix recebido na conta do organizador"), participação percentual (`1/36 = 2,78%`), nome de "cota dividida com" (se informado), número do recibo oficial (se modo Bolão CAIXA — 2027, D-03), situação da cota após as 2h ("entrou no jogo" ou "ficou de fora — em verificação pelo organizador / devolução pendente ou registrada / Não encontrei", D-01, D-13.11) e devolução proporcional de jogos não registrados, se houver (D-05, `X15`/`X17`), resumo dos jogos selados + código público (`A3F9-77C2`), resultado/prêmio (se premiado), QR de verificação + código `CC-FIRMA26-07-K7Q2` (`cotacerta.app/v/K7Q2`).
- **De onde vêm:** `cotas`, `boloes`, `jogos`, `bilhetes_fotos`, `resultados`, `rateios` + Realtime na cota e no bolão (armazenado em cache local para consulta offline).
- **Ações e backend:**
  - `Compartilhar`: gera imagem estilizada do bilhete para status do WhatsApp (regra obrigatória: **nunca** inclui fotos dos bilhetes oficiais da lotérica nem telefone/CPF).
  - `Combinados`: abre modal com os combinados aceitos e versão do Termo de Rateio.
  - Toque no QR / link `cotacerta.app/v/:codigo`: abre `F05`.
  - Ações contextuais conforme etapa do bolão:
    - Se `reservada`: `Ver Pix para pagar` (`D01`/`D02`) ou `Desistir da cota` (até o fechamento, RPC `registrar_desistencia`).
    - Se `paga` e bolão `aberto` (modo sugestões): `Sugerir números` (`E01`).
    - Se `montado` ou `registrado`: `Ver transparência e fotos` (`F04`).
    - Se 31/12 após 12h sem fotos: botão `Cobrar o organizador` (avisa organizador e co-organizador pela aba `Avisos`/notificação do navegador, D-04, RPC `cobrar_fotos_organizador`, evento `fotos_cobradas`).
    - Se `registrado` na manhã do sorteio: `Contagem para o sorteio` (`G01`).
    - Se `sorteado`: `Ver resultado` (`G02`).
    - Se `rateado` e premiado: `Ver meu prêmio` (`G05`).
- **Estados de interface:**
  - *Carregando:* esqueleto do bilhete.
  - *Vazio:* antes do fechamento, seção de jogos exibe "Os jogos serão montados no fechamento em [data]".
  - *Erro:* cota cancelada/expirada mostra selo cinza "Cota expirada / cancelada".
  - *Sem conexão:* exibe bilhete completo e jogos selados em cache offline; marca horário da última sincronização.
  - *Sucesso:* transição visual suave (`M06`) quando o status muda em tempo real.
- **Próxima tela:** `F05`, `D01`/`D02`, `E01`, `F04`, `X15` (leitura da própria devolução), `G01`, `G02`, `G05`, `F01` (Voltar).

#### F03 / T36–T37 — Câmera: Foto do bilhete (`/bolao/:id/fotos/capturar` · Etapa 9)
- **Objetivo:** capturar as fotos dos bilhetes físicos da lotérica (ou prints do app oficial) antes das 22h de 31/12, calculando hash SHA-256 e vinculando os jogos cobertos. Quem fotografa: organizador ou co-organizador (D-13.7).
- **Dados que mostra:** contador ("Foto 7 de 30"), contagem regressiva até o prazo (`31/12 22h · faltam 12h18`), visor da câmera com moldura de enquadramento (onde o navegador permitir), instrução "Enquadre o bilhete inteiro, com o código visível", seletor dos jogos cobertos por aquele bilhete (ex.: jogos 01–05), miniaturas já enviadas (`+3`) com a origem de cada uma ("câmera", "galeria" ou "não informada").
- **De onde vêm:** pacote `camera` / `image_picker`, `jogos`, `bilhetes_fotos`.
- **Na Web (2026, D-12, D-13.8):** a captura usa o seletor do navegador, que aceita **câmera ou galeria**; em 2026 não se promete "só câmera". A origem é marcada quando o navegador informar; o que vale é o horário de recebimento no servidor, com hash e carimbo de tempo. O visor com moldura do pacote `camera` só onde o navegador permitir. Câmera nativa com visor próprio no app instalado: depois da Virada.
- **Ações e backend:**
  - `Tirar ou escolher foto` (câmera ou galeria, inclusive print do app oficial — D-13.8): obtém a imagem, calcula hash SHA-256 local (`crypto`) para conferência de integridade, sobe para Supabase Storage (bucket privado `bilhetes-originais`), chama Edge Function `publicar_evidencia` (recalcula hash no servidor, grava a origem informada em `bilhete.origem_captura` e o horário de recebimento do servidor — o que vale, D-13.8 —, gera versão com código de controle **borrado** para participantes no bucket `bilhetes-publicos`, grava no log encadeado e solicita carimbo de tempo externo). A foto não muda o estado do bolão: a passagem para `registrado` é feita por `concluir_registro` em `E04`; as fotos têm trilha própria (`01-backend`, seção 3). No MVP, quem tira a foto (organizador ou co-organizador — D-13.7) marca a área do código de controle antes de enviar; o servidor aplica o borrão na versão do grupo e guarda o original privado (D-14.1, lacuna 18).
  - `Concluir`: fecha câmera e abre `F04`.
- **Estados de interface:**
  - *Carregando:* barra de upload por foto ("Enviando e gerando carimbo de hora...").
  - *Vazio:* nenhuma foto enviada ainda ("Comece fotografando o primeiro bilhete").
  - *Erro (casos de borda):*
    - *Permissão de câmera negada:* orienta abrir as configurações do navegador (na Web) ou do sistema, ou escolher a foto da galeria (D-13.8).
    - *Foto enviada depois do sorteio:* aceita o envio, mas exibe aviso claro de que receberá **selo vermelho permanente** (plano, Etapa 9).
    - *Foto entre 22h de 31/12 e o sorteio:* selo amarelo "depois do encerramento"; vermelho só depois do sorteio (D-14.1, L-39).
    - *Foto da galeria ou print do app oficial:* aceita, com a origem marcada quando o navegador informar (D-13.8, L-40 decidida). O plano dizia "foto tirada pela câmera do app"; na Web isso não se garante.
    - *Upload falhou:* salva foto na fila local privada (na Web, IndexedDB) e mostra botão `Reenviar`.
  - *Sem conexão (D-13.9):* permite tirar as fotos e enfileira o upload localmente, mas **a fila só envia com a aba aberta**: a tela avisa "Mantenha esta aba aberta até enviar" e que o horário que vale é o de recebimento no servidor, quando o envio concluir.
  - *Sucesso:* miniatura ganha confirmação e contagem atualiza.
- **Próxima tela:** `F04` (Transparência), `A06` (Voltar).

#### F04 / T38–T39 — Transparência (`/bolao/:id/transparencia` · Etapas 7–12)
- **Objetivo:** oferecer a todos os participantes a linha do tempo auditável do bolão, a galeria de fotos com código borrado, as seções "Caixa do bolão" e "Histórico completo" (D-13.7: viram seções desta tela, não telas próprias) e o canal de denúncia.
- **Dados que mostra:** abas do bolão (`Resumo`, `Pessoas`, `Jogos`, `Transparência` ativa), linha do tempo com datas/horários do servidor (Fechamento, fim das 2h de confirmação com quantas cotas entraram e quantas ficaram de fora (D-01), Jogos selados + código `A3F9-77C2` com origem manual ou automática (D-02), Jogos registrados e, se houver, jogos não registrados declarados com total de devolução devido e declarado devolvido (D-05, `X17`/`X15`), Fotos publicadas antes do encerramento ou com selo vermelho se atrasadas, Sorteio; compromisso da semente com a data da publicação — D-13.12; cancelamento com motivo, se houver — D-13.3), faixa vermelha "Registro não declarado" para todos quando `bolao.registro_nao_declarado_em` está preenchido — bolão que chegou ao sorteio em `montado` sem registro nem declaração (D-13.4), galeria de fotos dos bilhetes (versão borrada para participantes; original apenas para organizador; origem câmera/galeria quando informada — D-13.8), nota "Código do bilhete borrado para participantes. Cada foto tem hash e horário do servidor.", seção **Caixa do bolão** (entradas, saídas, devoluções e sobra ao centavo — Debate #10) e seção **Histórico completo** (log encadeado), ambas da D-13.7.
- **De onde vêm:** `boloes`, `bilhetes_fotos`, `eventos_auditoria` + URLs assinadas do Supabase Storage + Realtime.
- **Ações e backend:**
  - `Ver todas` / toque na miniatura: abre visualizador de imagem em tela cheia com hash SHA-256, horário do servidor e selo de carimbo de tempo.
  - `Ver histórico completo`: rola para a seção "Histórico completo" (deep link `/bolao/:id/historico`; log encadeado completo sem edição/exclusão).
  - `Caixa do bolão`: rola para a seção "Caixa do bolão" (deep link `/bolao/:id/caixa`).
  - `Algo não bate? Avisar`: abre `/bolao/:id/denuncia` (`X20`; canal direto com o suporte do Cota Certa, sem notificar o organizador).
  - Se 31/12 após 12h e sem fotos (participante): botão `Cobrar o organizador`.
- **Estados de interface:**
  - *Carregando:* esqueleto da linha do tempo e grade de miniaturas.
  - *Vazio:* antes do fechamento, mostra itens pendentes ("Aguardando fechamento em 30/12 18:00").
  - *Erro:* falha ao carregar URL assinada de imagem exibe botão `Recarregar foto`.
  - *Sem conexão:* exibe linha do tempo e miniaturas já cacheadas.
  - *Sucesso:* visão completa de confiança em camadas.
- **Próxima tela:** `/bolao/:id/denuncia` (`X20`), `F01`/`A06` (Voltar). Histórico e Caixa são seções desta tela (D-13.7).

#### F05 / T22 — Verificação pública (`/v/:codigo` e `/verificar` · Etapas 3–12)
- **Objetivo:** permitir que qualquer pessoa (sem conta) verifique a autenticidade de uma cota pelo QR do bilhete e refaça matematicamente a surpresinha auditável com a semente revelada.
- **Dados que mostra:** URL `cotacerta.app/v/K7Q2`, selo "Esta cota é verdadeira", número da cota, status (`paga e incluída nos jogos` ou `reservada — não paga`), código da lista selada (`A3F9-77C2`), contagem de fotos registradas antes das 22h de 31/12, nota de privacidade ("Sem telefone, valores nem fotos dos bilhetes"), bloco interativo "Refaça o sorteio você mesmo" exibindo hash publicado antes (na publicação do bolão, antes de qualquer sugestão — D-13.12), semente revelada depois e conferência local determinística ("Igual ao jogo 03 da lista selada").
- **De onde vêm:** Edge Function / RPC pública `verificar_cota(codigo)` (somente leitura, sem dados pessoais).
- **Ações e backend:**
  - `Refazer sorteio`: executa localmente no cliente (Flutter/Web) o mesmo PRNG determinístico a partir da semente revelada e compara o resultado com os jogos selados, sem precisar confiar no servidor.
  - Na rota `/verificar`: campo de busca para digitar um código de cota (`K7Q2`) ou código de selo (`A3F9-77C2`).
- **Estados de interface:**
  - *Carregando:* consultando código.
  - *Vazio:* na rota `/verificar`, campo de busca pronto.
  - *Erro:* código inválido ou não encontrado ("Código não encontrado. Confira se digitou certo.").
  - *Sem conexão:* exige conexão na primeira carga; verificação da semente roda localmente após carregar.
  - *Sucesso:* selo verde de autenticidade + resultado da auditoria da semente.
- **Próxima tela:** `A01`/`A05` (tocar no logo Cota Certa) ou `F02` (se aberto de dentro do app).

---

### Grupo G — Sorteio, rateio e prêmios (Etapas 10, 11 e 12)

#### G01 / T40 — Contagem para o sorteio (`/bolao/:id/contagem` · Etapa 10)
- **Objetivo:** tranquilizar o grupo na manhã do sorteio mostrando a contagem regressiva e que todos os jogos, selos e fotos estão em ordem.
- **Dados que mostra:** título "Hoje é o dia.", relógio regressivo (`HH:MM:SS`) até 01/01/2027 11:00, checklist de integridade (150 jogos registrados, lista selada `A3F9-77C2`, 30 fotos com hash, 36 cotas pagas · R$ 900,00), mensagem "Vamos conferir tudo sozinhos e te avisar."
- **De onde vêm:** `boloes`, `config_loteria.data_sorteio`, contagens de `jogos`, `bilhetes_fotos`, `cotas` + Realtime em `resultados` (para transicionar automaticamente quando sair o resultado).
- **Ações e backend:**
  - `Ver meus jogos`: abre `F01`/`F02`.
  - Automática: quando o evento Realtime de `resultados` chega, oferece transição imediata para `G02`.
- **Estados de interface:**
  - *Carregando:* carrega resumo do bolão.
  - *Vazio:* não se aplica.
  - *Erro (caso de borda):* se houver fotos pendentes ou jogos não registrados, o checklist exibe item em alerta (amarelo/vermelho) com transparência total; jogos declarados não registrados aparecem como "fora do prêmio, devolução registrada" (D-05); bolão ainda em `montado`, sem registro nem declaração, mostra "Registro não declarado" em vermelho (D-13.4).
  - *Sem conexão:* contagem regressiva continua rodando pelo relógio local usando último snapshot; ao reconectar, busca resultado.
  - *Sucesso:* ao zerar o relógio, exibe "Aguardando apuração oficial das dezenas..." até o servidor publicar.
- **Próxima tela:** `G02` (Resultado), `F01`/`F02` (Ver meus jogos).

#### G02 / T41–T42 — Resultado do sorteio (`/bolao/:id/resultado` · Etapa 10)
- **Objetivo:** revelar as dezenas sorteadas com animação (`M04` e `M05`), listar os jogos premiados e acionar a conferência do rateio ou o encerramento.
- **Dados que mostra:** concurso e data, 6 dezenas sorteadas em bolas douradas, badge `Resultado oficial · conferido às 11:17` OU `Provisório · aguardando confirmação` (enquanto não houver dupla confirmação oficial), banner de destaque ("O bolão foi premiado! 1 quina · 3 quadras" ou "Não foi dessa vez"), lista de jogos premiados com acertos destacados (incluindo jogos com > 6 dezenas detalhando múltiplas faixas via combinatória), jogos corrigidos conferidos pelo bilhete real, e eventual aviso de jogo não registrado ("Teria acertado, mas não foi registrado" — o prêmio vale só para os registrados, D-05). Quando o resultado entra pelo caminho manual da equipe (`X09`, duas pessoas, painel interno), o badge indica a fonte; o fluxo está no `04`, fluxo 3.
- **De onde vêm:** `resultados`, `conferencia_jogos`, `jogos` + Realtime (atualiza automaticamente quando resultado `provisorio` vira `oficial`).
- **Ações e backend:**
  - `Repetir animação`: executa novamente `M04` (queda das bolas e marcação de acertos).
  - `Ver divisão do prêmio`: abre `G03` (organizador ou participante) ou `G05` (atalho direto ao prêmio individual).
  - `Avisar o grupo`: abre `share_plus` / `wa.me` com mensagem pronta do resultado (`C01`).
  - Se não houve prêmio: botão `Ver resumo e encerrar` (`G06`). `Repetir este bolão` (`B01`): depois da 1ª versão (D-10, `X18`).
- **Estados de interface:**
  - *Carregando:* busca resultado e conferência.
  - *Vazio:* caso nenhum jogo tenha acertado quadra/quina/sena, exibe tela calma "Não foi dessa vez — 150 jogos conferidos" (botão `Repetir no próximo concurso` depois da 1ª versão, D-10).
  - *Erro (caso de borda):* resultado ainda `provisorio` desabilita confirmação definitiva do rateio e exibe aviso claro "Valores oficiais entram após confirmação".
  - *Sem conexão:* exibe resultado já conferido em cache local.
  - *Sucesso:* se premiado, dispara `M04` seguida de `M05` na primeira abertura.
- **Próxima tela:** `G03` (Divisão do prêmio), `G05` (Meu prêmio), `G06` (Encerrado, se sem prêmio), `C01` (WhatsApp), `G01` (Voltar).

#### G03 / T43 (T47 por suposição, L-44) — Divisão do prêmio / Rateio (`/bolao/:id/rateio` · Etapa 11)
- **Objetivo:** mostrar com transparência ao centavo de onde vem cada valor (bruto, IR, líquido e valor por cota) e permitir ao organizador informar o valor líquido real recebido, com comprovante. O app não calcula o IR: o rateio final usa o líquido informado pelo organizador (a Caixa já retém o imposto na fonte); antes disso, bruto − 30% (alíquota da configuração) aparece só como estimativa (D-13.25).
- **Dados que mostra:** chips de estágio (`Estimado` | `Oficial` | `Recebido`), card "De onde vem o dinheiro" (faixas premiadas, prêmio bruto, "IR retido (30%) — estimativa" e "Líquido — estimativa" até o organizador informar o líquido recebido; depois, "Líquido recebido (informado pelo organizador)" — D-13.25; eventual sobra do orçamento dos jogos), card de divisão (cotas pagas elegíveis, valor por cota calculado em centavos, texto da regra: "centavos pelo maior resto, desempate pelo número da cota", soma fechando com o líquido — D-13.21, D-13.26), lista "Quem recebe quanto" (nome curto do titular no momento do sorteio — D-13.30 —, cotas, valor), nota do Termo de Rateio (com o mesmo texto do arredondamento — D-13.26), guia de prêmio alto (`T47`, exibido quando acima do limite de resgate em lotérica: guardar bilhete original, agência Caixa, prazo de 90 dias, consultar contador). Para o organizador: campo `Valor recebido da Caixa` + upload de comprovante de resgate + campo obrigatório de justificativa se o valor diferir do calculado.
- **De onde vêm:** `rateios`, `rateio_itens`, `resultados`, `cotas`, `config_loteria` (alíquota IR e limite de resgate em lotérica) + Realtime.
- **Ações e backend (organizador):**
  - `Anexar comprovante de resgate`: sobe foto/PDF para Supabase Storage (`comprovantes-resgate`, bucket privado). Valor e comprovante ficam visíveis ao grupo, com dados bancários mascarados (D-14.1, L-45); a diferença em relação ao calculado e a justificativa são visíveis a todos (plano, Etapa 11).
  - `Confirmar rateio`: chama RPC travada `confirmar_rateio(bolao_id, valor_liquido_recebido_centavos, comprovante_url, justificativa)` (calcula divisão final ao centavo a partir do líquido informado — D-13.25 —, muda bolão para `rateado`, notifica todos os participantes; o prazo de 5 dias do prêmio pendente começa aqui — D-13.29).
  - `Ver as N cotas`: expande ou navega para lista completa (`G04` no organizador).
  - Devolução proporcional de jogos não registrados (D-05) aparece em linha própria, sem mudar o peso da cota no prêmio dos jogos registrados.
  - Nota (2027 — D-03): no modo `Bolão CAIXA oficial`, esta tela exibe orientação de resgate individual com o recibo oficial de cada participante (sem etapa de repasse pelo organizador).
- **Estados de interface:**
  - *Carregando:* carrega cálculos do rateio.
  - *Vazio:* antes dos valores oficiais saírem, exibe `R$ [oficial]` nos campos ainda não divulgados.
  - *Estimativa:* enquanto o organizador não informa o líquido recebido, todos os valores de IR, líquido e por cota levam o rótulo "estimativa" (D-13.25).
  - *Erro:* valor informado diferente do calculado sem justificativa bloqueia confirmação; falha no upload do comprovante permite tentar novamente.
  - *Bloqueado (D-13.4):* bolão que chegou ao sorteio em `montado`, sem registro nem declaração de jogos não registrados (`marcar_registro_nao_declarado` grava `bolao.registro_nao_declarado_em`; o bolão continua em `montado`), tem o rateio bloqueado; a tela mostra "Registro não declarado" a todos, sem valores por cota.
  - *Sem conexão:* visualização em cache; confirmação do rateio exige conexão.
  - *Sucesso:* rateio confirmado e publicado; organizador segue para `G04`.
- **Próxima tela:** `G04` (Pagar prêmios, organizador), `G05` (Meu prêmio, participante), `G02` (Voltar).

#### G04 / T45 — Pagar os prêmios (`/bolao/:id/pagar-premios` · Etapa 12)
- **Objetivo:** dar ao organizador um checklist prático para pagar cada ganhador por Pix no próprio banco, anexar comprovantes e acompanhar as confirmações de recebimento.
- **Dados que mostra:** barra de progresso ("12 de 36 cotas pagas · R$ X de R$ L · 33%"), abas `A pagar` | `Enviados` | `Confirmados`, lista de participantes com quantidade de cotas, valor exato a transferir, chave Pix do participante (ou status `sem chave`), aviso "Você paga pelo seu banco. O Cota Certa não movimenta dinheiro."
- **De onde vêm:** `rateio_itens`, `usuarios` (chave Pix informada pelo próprio participante para receber prêmio), `pagamentos_premio` + Realtime.
- **Ações e backend (organizador):**
  - `Copiar chave` e `Copiar valor`: copiam para a área de transferência.
  - `Marcar como pago · anexar comprovante`: abre seletor de imagem/PDF, sobe comprovante para Storage (visível apenas ao organizador e ao respectivo participante — LGPD) e chama RPC `declarar_repasse(rateio_item_id, comprovante_url)`.
  - `Pedir chave no WhatsApp` (quando `sem chave`): abre `wa.me` com mensagem pronta pedindo que o participante cadastre a chave Pix no app.
  - Valores a transferir partem do líquido que o organizador informou em `G03` (D-13.25) e vão ao titular da cota no momento do sorteio (D-13.30).
  - Item `A pagar` há mais de 5 dias contados do rateio confirmado (`rateado`) aparece como atrasado (D-13.29).
  - Quando todas as cotas premiadas estão em `recebido`, o servidor encerra o bolão sozinho (`encerrar_bolao`, D-14.1, L-17, coerente com `G05` e com o `03`) e a tela mostra atalho para `G06`. Não há botão manual de encerrar. Participante que nunca toca `Recebi`: após N dias (configuração) com o comprovante anexado, o repasse fica marcado "não confirmado pelo participante" e o bolão encerra (D-14.1, L-17).
- **Estados de interface:**
  - *Carregando:* esqueleto da lista de repasses.
  - *Vazio:* aba `A pagar` vazia exibe "Todos os prêmios foram enviados! Aguardando confirmações."
  - *Erro:* participante marcou `Não recebi` destaca o item em vermelho com observação para revisão do comprovante.
  - *Sem conexão:* permite visualizar chaves já carregadas; anexar comprovante e marcar pago exigem rede.
  - *Sucesso:* item move de `A pagar` para `Enviados` e, após confirmação do participante, para `Confirmados`.
- **Próxima tela:** `G06` (Bolão encerrado), `G03` (Voltar).

#### G05 / T44 — Meu prêmio (`/bolao/:id/meu-premio` · Etapa 12)
- **Objetivo:** mostrar ao participante o valor líquido da sua parte, permitir informar sua chave Pix de recebimento, ver o comprovante do organizador e encerrar o ciclo tocando em `Recebi`.
- **Dados que mostra:** valor em destaque dourado (parte do líquido informado pelo organizador, com IR já retido na fonte — D-13.25; antes disso, rotulado "estimativa"), proporção das cotas ("1 cota de 36"), campo para cadastrar/confirmar chave Pix própria (se ainda não cadastrada), linha do tempo (Bolão premiado -> Rateio oficial divulgado -> Organizador recebeu + comprovante -> Organizador enviou sua parte + comprovante -> Confirme que recebeu), rodapé ("O Cota Certa registra tudo, mas não decide disputas entre participantes.").
- **De onde vêm:** `rateio_itens` (do usuário), `rateios`, `pagamentos_premio` + Realtime.
- **Ações e backend (participante):**
  - `Salvar minha chave Pix`: chama RPC `salvar_chave_premio(bolao_id, chave_pix)` (visível apenas ao organizador deste bolão e ao próprio; a chave é informada no bilhete e fica mascarada para os demais — D-14.1, L-49).
  - (2027 — D-03) No modo Bolão CAIXA não há repasse: a tela mostra só a orientação de resgate com o recibo individual.
  - `Ver comprovante`: abre imagem/PDF via URL assinada temporária.
  - `Recebi`: chama RPC travada `confirmar_recebimento(rateio_item_id)` (muda cota para `recebido`, encerra ciclo individual e verifica se todas as cotas confirmaram para encerrar o bolão).
  - `Não recebi`: abre formulário curto para informar o problema, chama RPC `contestar_repasse(rateio_item_id, motivo)` e avisa organizador. Para levar à equipe, `Denunciar` abre `X20`. Abre registro visível ao organizador e protocolo opcional à equipe (`X20`, fila `X06` mínima); o app não decide disputas (D-14.1, L-50).
  - *Caso de borda — Organizador some (plano: "depois de 5 dias"; contados a partir do rateio confirmado, estado `rateado` — D-13.29, lacuna 19 decidida):* exibe faixa "Prêmio pendente há mais de 5 dias", botão `Cobrar organizador`, contato do co-organizador (ele só recebe o aviso e serve de contato; não paga nem confirma prêmio — D-13.29), `Denunciar` (`X20`) e botão `Baixar dossiê em PDF` (com combinados, pagos, jogos selados, fotos com horário, rateio e histórico — **depois da 1ª versão, D-10, `X19`**; na Virada, o histórico completo e `F04` cumprem esse papel).
- **Estados de interface:**
  - *Carregando:* carrega linha do tempo e valores.
  - *Vazio:* se o participante não tinha cota paga, informa que apenas cotas pagas participam do rateio.
  - *Erro:* falha ao confirmar `Recebi` permite tentar novamente sem duplicar registro.
  - *Sem conexão:* exibe linha do tempo em cache; confirmar `Recebi` exige conexão.
  - *Sucesso:* exibe "Ciclo encerrado. Obrigado por confiar!" e botão `Ver resumo do bolão`.
- **Próxima tela:** `G06` (Bolão encerrado), `X20` (Denunciar), `A05` (Voltar).

#### G06 / T46 (suposição) — Bolão encerrado (`/bolao/:id/encerrado` · Etapa 12)
- **Objetivo:** consolidar a prestação de contas final. Dossiê em PDF (`X19`) e "Repetir este bolão" (`X18`) ficam para depois da 1ª versão (D-10); na Virada a tela mostra só o resumo.
- **Dados que mostra:** resumo final (cotas pagas, valor apostado, jogos realizados, resultado, divisão ao centavo, "36 de 36 confirmaram", código do selo `A3F9-77C2`, fotos e comprovantes arquivados), selo/resumo factual do organizador (nota: ver Lacunas sobre exibição em 2026 vs 2027), card "Repetir este bolão" com seleção do próximo concurso.
- **De onde vêm:** `boloes`, `rateios`, `eventos_auditoria`, `config_loteria` (próximos concursos).
- **Ações e backend:**
  - (depois da 1ª versão — D-10, `X19`) `Baixar dossiê em PDF`: chama Edge Function `gerar-dossie-pdf(bolao_id)` (reúne combinados, lista de pagos, jogos selados, hashes/horários das fotos, rateio e log encadeado) e abre/compartilha via `printing` / `share_plus`.
  - (depois da 1ª versão — D-10, `X18`) `Repetir este bolão` (organizador): abre `B01` pré-preenchido com o bolão encerrado; exige revisar chave Pix, prazo e novo aceite.
  - Reputação "Carlos organizou 3 bolões · prêmios pagos" (canvas): em 2026 o debate decidiu só gravar os eventos, sem selo; em 2026 não é exibida, e o selo/contador fica para 2027 (D-14.1, L-51 e lacuna 7).
  - `Voltar ao início`: abre `A05`.
- **Estados de interface:**
  - *Carregando:* carrega resumo final ou gera PDF do dossiê.
  - *Vazio:* em bolão sem prêmio, omite bloco de rateio e mantém dossiê completo de provas.
  - *Erro:* falha na geração do PDF oferece `Tentar novamente`.
  - *Sem conexão:* exibe resumo final em cache; gerar PDF do dossiê exige conexão (ou usa arquivo já baixado).
  - *Sucesso:* PDF baixado ou novo rascunho iniciado em `B01` (ambos depois da 1ª versão, D-10).
- **Próxima tela:** `A05` (Voltar); `B01` (Repetir este bolão) depois da 1ª versão.

---

### Telas complementares do plano e da barra inferior (sem artboard no canvas)

As telas abaixo aparecem na barra inferior (`A05`/`F01`), nas ações de telas existentes ou no top 10 do debate do plano, mas ainda não possuem artboard dedicado (`A01`–`G06`).

| Tela / Rota | Etapa | Objetivo e comportamento principal |
|---|---|---|
| **Avisos** (`/avisos`) | Transversal | Lista cronológica de notificações in-app (`notificacoes` + Realtime): confirmações de Pix, troca de chave (`D06`), lembretes de prazo, jogos selados, fotos publicadas, resultado e prêmios. Tocar em um aviso marca como lido (`marcar_notificacao_lida`, grava `notificacao.lida_em`) e abre o deep link correspondente. Em 2026 é o lugar fixo dos avisos individuais na Web (D-04). Entra na 1ª versão em versão mínima (D-13.7). |
| **Perfil = `X01` Minha conta** (`/perfil`; `04`, fluxo 1) | Transversal | Nome curto, telefone verificado, chave Pix padrão para receber prêmios, conexão AbacatePay (`B04`, beta D-07), permissão de notificação do navegador e convite para adicionar o site à tela inicial (D-04, D-13.6), termos/privacidade (`X03`), excluir conta (`X04`) e sair da conta (encerra a sessão longa deste aparelho — D-13.19). Depois da 1ª versão (D-10): trocar telefone (`X02`) e exportar dados (`X05`), por suporte/e-mail no começo; recuperação de conta segura (Debate #8) entra com `X02`. |
| **`X03` Termos, privacidade e 18+** (`/conta/termos`, rota proposta; `04`, fluxo 1) | Entrada, 3 e nova versão | Aceite inicial com versão, declaração 18+ da conta e novo aceite quando a versão muda. Sem aceite vigente: leitura, obrigações, suporte e exclusão continuam; reservar e publicar ficam bloqueados (D-14.1, L-63). |
| **`X04` Excluir conta** (`/privacidade/excluir-conta`; `04`, fluxo 2) | Transversal | Página Web pública + entrada por `X01`: verificação por OTP, impedimentos, confirmação e protocolo. |
| **`X09` Resultado manual** (painel interno; `04`, fluxo 3) | 10 | Equipe propõe e confirma o resultado com duas pessoas quando a fonte automática falha. Não é tela do app; `G01`/`G02` mostram "conferência pendente" até a confirmação. |
| **`X06` Fila de denúncias, mínima** (painel interno; `04`, fluxo 3) | 4–12 | Lado da equipe do `X20`. Não é tela do app. Sem suspensão: suspender bolão ou organizador é feito pela RPC `decidir_suspensao` no banco, auditada, até existir a `X06` completa (D-13.18). |
| **Caixa do bolão** (seção de `F04`; deep link `/bolao/:id/caixa`) | 5–12 | Previsto no Debate #10 e transformado em seção de `F04` (D-13.7): demonstrativo ao centavo de entradas (cotas pagas), saídas (custo real dos jogos registrados, devoluções por desistência/não registro/cancelamento) e sobra do orçamento dos jogos (o rateio não deixa sobra de centavos — D-13.21, D-13.26), fechando exatamente em zero ou no saldo a devolver/ratear. |
| **Denúncia = `X20`** (`/bolao/:id/denuncia`; `04`, fluxo 3) | 4–12 | Previsto no Debate #7 e linkado em `D06`, `F04` e `G05`: formulário simples (motivo + descrição + anexos opcionais) que chama RPC `abrir_ocorrencia`, gera número de protocolo e envia direto ao painel de suporte (nunca notifica o organizador). |
| **Histórico completo** (seção de `F04`; deep link `/bolao/:id/historico` · `T39`) | 7–12 | Seção de `F04` (D-13.7): lista somente leitura de `eventos_auditoria` encadeados (data/hora do servidor, ator, ação, hash anterior e hash atual), sem edição ou exclusão. |
| **Modal Entrar com código** (`#entrar-codigo` em `A05`) | 2 | Campo curto para código do bolão (ex.: `FIRMA26`) + leitura opcional de QR; valida código e navega para `/b/:codigo` (`C02`/`C04`). |
| **Modal Combinados e Termo de Rateio** | 1, 3, 11 | Linkado em `B05`, `C03`, `F02`, `G03`: exibe versão travada dos combinados aceitos pelo grupo, data/hora do aceite do usuário e resumo do Termo de Rateio (arredondamento escrito como "centavos pelo maior resto, desempate pelo número da cota" — D-13.26). Momento do aceite do Termo: L-48. |
| **Aprovar pedidos de entrada** (organizador; `/bolao/:id/pedidos`, rota proposta) | 2–3 | Lista de pedidos com nome e celular; `Aprovar` / `Recusar` (RPC `decidir_entrada`). Versão mínima na 1ª versão, sem artboard (D-13.7; L-21 decidida). |
| **Cadastro manual de participante** (organizador; `/bolao/:id/pessoas/manual`, rota proposta) | 2–5 | Nome, quantidade de cotas, "pago em dinheiro"; sem telefone verificado (RPC `reservar_presencial`). Versão mínima na 1ª versão, sem artboard (D-13.7). |
| **Co-organizador** (organizador; `/bolao/:id/co-organizador`, rota proposta) | 2–12 | Mínimo (D-13.7, lacuna 12 decidida): um convidado, que pode tirar fotos dos bilhetes (`F03`), vê `E04`–`E06` só leitura e é contato de reserva; não mexe em pagamentos, não sela, não declara `X17` nem conclui o registro (D-13.22). A tela só convida e remove (RPCs `convidar_coorganizador`, `aceitar_coorganizacao` do lado do convidado, `remover_coorganizador`; um por bolão). |
| **Trocar chave Pix** (organizador; `/bolao/:id/chave-pix`, rota proposta) | 4–5 | Nova chave + nome do recebedor, confirmação forte e aviso de que todos serão avisados na hora com o alerta `D06`, sem pausa de 24h (D-13.27) (RPC `alterar_recebedor_pix`); a troca fica no histórico. Disponível só até o fechamento; depois a tela mostra "A chave não pode mais ser trocada" (D-13.24). Versão mínima na 1ª versão, sem artboard (D-13.7). |
| **Conferência do valor pago na lotérica** (organizador) | 8 | Valor pago x esperado, jogos não marcados e `concluir_registro`. Não desenhada; fica no fim de `E04`/`E05` (D-14.1, L-37). Jogos não registrados e devolução proporcional: `X17` (D-05). |
| **`X14` Confirmar pagos em 2h** (`/bolao/:id/conciliacao`, rota proposta) | 7 | Variante de `D03`/`D04` na janela de 2h após o fechamento (D-01). Detalhe na seção do Grupo D. |
| **`X17` Declarar jogos não registrados** (`/bolao/:id/registro/nao-registrados`, rota proposta) | 8–9 | D-05. Detalhe na seção do Grupo E. |
| **Associar recibos do Bolão CAIXA** (organizador) | 8 | (2027 — D-03) Um recibo oficial por cota, ligado a cada participante. Não desenhada (L-03). |
| **Devolução / transferência de cota** | 3–9 | Registro de devolução feita fora do app: `X15` em versão mínima (D-10), cobrindo desistência, cota que ficou de fora após as 2h (D-01) e jogos não registrados (D-05). Depois do fechamento não há devolução por desistência; a transferência de titular é a ação `Transferir cota` do organizador em `D03`/`D04`, até o sorteio (RPC `transferir_cota`, aviso aos dois, histórico, dinheiro fora do app — D-13.30, L-30 decidida). |
| **Lista de pagos (visão do participante)** | 5–12 | Só nome curto e quantidade de cotas de quem pagou, sem telefone, comprovante ou CPF. Não desenhada. |
| **Cancelar bolão** (organizador; `/bolao/:id/cancelar`, rota proposta) | 1–8 | Versão mínima na 1ª versão, sem artboard (D-13.7). Regras (D-13.3, L-16 decidida): até o selo, inclusive durante as 2h; motivo obrigatório; devoluções registradas em `X15`; todos avisados (RPC `cancelar_bolao`). Depois do selo, só se nenhuma aposta foi registrada. Se o dinheiro confirmado não compra nenhum jogo, é a única saída. |

---

## 4. Avisos (notificações) e links do WhatsApp

Regra do plano: **avisos individuais** ficam salvos na aba `Avisos` e saem por notificação. **Mensagens no grupo** são sempre enviadas pelo próprio usuário via link do WhatsApp (`wa.me/?text=...` / `share_plus`), pois a política da Meta proíbe disparo automático com conteúdo de loteria na WhatsApp Business API.

Em 2026 o app é só Web (D-12), então os avisos seguem a **D-04** (L-20 decidida):
- **Canal principal:** mensagens prontas que o organizador posta no grupo do WhatsApp com um toque (seção 4.2).
- **Complementos:** notificação do navegador (Web Push) onde houver suporte — no iPhone só com o site adicionado à tela inicial —, aba `Avisos` (versão mínima na 1ª versão — D-13.7) e página do bolão sempre atualizadas (Realtime), e convite para **adicionar o site à tela inicial** logo após a reserva (`C03`; D-13.6: em 2026 "instalar" é isso; app das lojas depois da Virada).
- **Sem SMS de aviso:** SMS só para o código de login.
- **Push nativo (`firebase_messaging` / FCM no Android/iOS):** depois da Virada, quando o app sair nas lojas (D-12).

### 4.1 Avisos individuais (aba `Avisos` + notificação do navegador; push nativo FCM depois da Virada)

Horários e textos citados pelo plano: reserva vencendo (6h antes), vaga na lista de espera, dica de registro a partir de 28/12, cobrança de fotos às 12h de 31/12 e prêmio pendente após 5 dias. Os demais horários e textos abaixo são sugestões. Cada linha vale para a aba `Avisos` e para a notificação do navegador, quando permitida (D-04). Os avisos ao grupo que importam (fechamento, selo, registro, resultado) também têm mensagem pronta para o organizador postar (seção 4.2).

| Evento / Etapa | Quando dispara | Para quem | Título e corpo sugeridos | Deep link de abertura |
|---|---|---|---|---|
| **Reserva vencendo** (Etapa 3) | 6h antes de vencer as 48h da reserva sem pagamento | Participante | **Sua reserva vence em 6h** — Pague o Pix direto ao organizador para garantir suas cotas no [Bolão]. | `/bolao/:id/pix/:reservaId` (`D01`/`D02`) |
| **Reserva vencida** (Etapa 3) | Ao completar 48h sem pagamento (pg_cron) | Participante | **Reserva expirada** — Suas cotas no [Bolão] voltaram para o grupo. | `/b/:codigo` (`C02`) |
| **Vaga na lista de espera** (Etapa 3) | Quando uma reserva vence ou há desistência | Próximo da `lista_espera` | **Abriu vaga no [Bolão]** — Uma cota ficou livre. Reserve agora pelo link. | `/b/:codigo/reservar` (`C03`) |
| **Limite do plano grátis atingido** (Etapa 3) — **desligado em 2026 (D-08)** | Quando a reserva N+1 é feita, com o Passe ligado | Organizador | **Seu bolão está bombando** — O [Bolão] passou do limite grátis. As reservas continuam; pague o Passe antes de selar (D-06). | `/bolao/:id/passe` (`C05`) |
| **Pedido de aprovação** (Etapa 2) | Convidado pede entrada com aprovação ligada | Organizador | **Novo pedido no [Bolão]** — [Nome] pediu para participar. | `/bolao/:id/pessoas` (`D03`/`D04`) |
| **Pagamento informado (simples)** (Etapa 4–5) | Participante toca `Já paguei` em `D01` | Organizador | **[Nome] avisou que pagou** — Confira R$ [valor] ([Pix ID]) no seu extrato. | `/bolao/:id/pessoas` (`D03`) |
| **Cota confirmada** (Etapa 4–5) | Organizador confirma (`D03`) ou webhook AbacatePay (`D02`) | Participante | **Cota confirmada no [Bolão]** — Seu bilhete já está atualizado como pago. | `/bilhetes/:cotaId` (`F02`) |
| **Pagamento não encontrado / divergente** (Etapa 5) | Organizador toca `Não encontrei` ou marca divergência | Participante | **Confira seu pagamento no [Bolão]** — [Organizador] não localizou o Pix de R$ [valor]. Fale com ele. | `/bolao/:id/pix/:reservaId` (`D01`) |
| **Chave Pix alterada (alerta de segurança)** (Etapa 4–5) | Organizador troca chave Pix ou conta conectada | Todos os participantes | **Alerta: a chave Pix mudou** — A chave do [Bolão] mudou agora. Confira com [Organizador] e, ao pagar, confira no seu banco o nome do recebedor (sem pausa — D-13.27, D-13.28). | `/bolao/:id/alerta-chave` (`D06`) |
| **Cota transferida** (Etapas 7–10) | Organizador transfere a cota até o sorteio (`transferir_cota` — D-13.30) | Titular antigo e titular novo | **A cota nº [N] do [Bolão] mudou de titular** — Agora é de [novo titular]. O acerto entre vocês é fora do app; o prêmio vai para o titular no sorteio. | `/bilhetes/:cotaId` (`F02`) |
| **Lembrete de sugerir dezenas** (Etapa 6) | 24h antes do fechamento (se modo sugestões e não sugeriu) | Participantes pagos sem sugestão | **Escolha suas dezenas** — Sugira até 6 números no [Bolão] antes de [data/hora]. | `/bolao/:id/sugerir` (`E01`) |
| **Bolão fechado** (Etapa 7) | No horário de fechamento (`fechar_bolao` + `montar_jogos`, D-02) | Participantes; organizador recebe aviso da janela de 2h | **[Bolão] fechou** — Os jogos já foram montados. O organizador confirma os pagamentos até [hora]; só entra cota confirmada. (Organizador: **Confirme quem pagou até [hora]** — depois disso, quem não estiver confirmado fica de fora, D-01.) | Participante: `/bilhetes/:cotaId` (`F02`); organizador: `/bolao/:id/conciliacao` (`X14`) |
| **Prazo de confirmação acabando** (Etapa 7) | Pouco antes do fim das 2h (horário sugerido) com pendências | Organizador e co-organizador | **Faltam [X] min para confirmar os pagos** — [N] pagamentos ainda não confirmados no [Bolão]. | `/bolao/:id/conciliacao` (`X14`) |
| **Cota ficou de fora** (Etapa 7) | Fim das 2h sem confirmação da cota (D-01) | Titular | **Sua cota ficou fora dos jogos** — O pagamento não foi confirmado a tempo. Se você pagou, o organizador confere o extrato e devolve pelo banco. | `/bilhetes/:cotaId` (`F02`) |
| **Pendências de verificação** (Etapa 7) | Fim das 2h com pagamentos informados e não confirmados (D-13.11) | Organizador | **Confira [N] pagamentos no extrato** — Eles ficaram fora do jogo. Achou o Pix? Registre a devolução. Não achou? Marque "Não encontrei". | `/bolao/:id/conciliacao` (`X14`) |
| **Jogos prontos para selar** (Etapa 7) | Fim das 2h (`finalizar_conciliacao`) | Organizador | **Revise e sele os jogos** — Selo automático às [HH:MM] (padrão 22:00 — D-13.2): se você não selar, o app sela sozinho (D-02). | `/bolao/:id/fechamento` (`E02`) |
| **Bolão cancelado** (Etapas 1–8) | Organizador confirma o cancelamento (`cancelar_bolao`, D-13.3) | Todos os participantes | **[Bolão] foi cancelado** — Motivo: [motivo]. Se você pagou, o organizador devolve pelo banco e registra no app. | `/bolao/:id/transparencia` (`F04`) |
| **Jogos selados** (Etapa 7) | Ao selar a lista (`E02` -> `E03`), pelo organizador ou automaticamente no horário limite (D-02) | Todos os participantes e organizador | **Jogos selados no [Bolão]** — [N] jogos montados. Código público: [HASH]. (Selo automático: "selado automaticamente no horário limite".) | `/bolao/:id/transparencia` (`F04`) |
| **Lembrete de registro na lotérica** (Etapa 8) | A partir de 28/12 (diário até registrar) | Organizador e co-organizador | **Registre até 30/12** — Evite filas no dia 31. Sua folha do [Bolão] está pronta. | `/bolao/:id/registro/volante` (`E04`) |
| **Registro concluído** (Etapa 8) | `concluir_registro` (`montado` -> `registrado`) | Todos os participantes | **Jogos registrados no [Bolão]** — [N] de [N] jogos registrados na lotérica. | `/bolao/:id/transparencia` (`F04`) |
| **Jogos não registrados declarados** (Etapa 8–9) | Organizador confirma `X17` antes do sorteio (D-05) | Todos os participantes | **[N] jogos não foram registrados no [Bolão]** — Eles ficam fora do prêmio; sua devolução de R$ [valor] está registrada. | `/bolao/:id/transparencia` (`F04`) |
| **Jogo corrigido no registro** (Etapa 8) | Organizador informa dezenas reais de um jogo errado | Todos os participantes | **Jogo [N] corrigido no [Bolão]** — O bilhete oficial teve dezenas diferentes. Veja em Transparência. | `/bolao/:id/transparencia` (`F04`) |
| **Registro pendente (bolão parado em `montado`)** (Etapa 8) | A partir de 31/12 12:00 enquanto o bolão estiver em `montado`; às 20:00 alerta à equipe (painel interno, não é aviso do app) (D-13.4) | Organizador e co-organizador | **Registre os jogos do [Bolão]** — Ou declare os não registrados até as 22h. Sem isso, o rateio fica bloqueado e todos verão "registro não declarado". | `/bolao/:id/registro/volante` (`E04`) |
| **Cobrança de fotos (31/12 12h)** (Etapa 9) | 31/12 às 12h sem fotos (pg_cron) ou toque em `Cobrar organizador` | Organizador e co-organizador | **Faltam as fotos dos bilhetes** — Envie as fotos do [Bolão] antes das 22h de hoje. | `/bolao/:id/fotos/capturar` (`F03`) |
| **Fotos publicadas** (Etapa 9) | Organizador conclui envio das fotos (`F03`) | Todos os participantes | **Fotos dos bilhetes publicadas** — [N] fotos com hash e horário no [Bolão]. | `/bolao/:id/transparencia` (`F04`) |
| **Manhã do sorteio** (Etapa 10) | 01/01 às 09:00 (pg_cron) | Todos | **Hoje é o dia do sorteio** — Seus [N] jogos do [Bolão] estão registrados e conferimos sozinhos. | `/bolao/:id/contagem` (`G01`) |
| **Resultado conferido** (Etapa 10) | Servidor confere o resultado **oficial** (dupla confirmação). Push de prêmio com resultado provisório não sai (D-14.1, L-43) | Todos | **Resultado do [Bolão] saiu** — [Resumo: ex. "1 quina e 3 quadras" ou "150 jogos conferidos"]. | `/bolao/:id/resultado` (`G02`) |
| **Rateio oficial publicado** (Etapa 11) | Organizador confirma rateio em `G03` | Participantes pagos | **Divisão do prêmio pronta** — Veja sua parte no [Bolão] e informe sua chave Pix. | `/bolao/:id/meu-premio` (`G05`) |
| **Prêmio enviado** (Etapa 12) | Organizador marca pago + comprovante em `G04` | Participante | **Sua parte foi enviada** — Confira o comprovante do [Bolão] e toque em Recebi. | `/bolao/:id/meu-premio` (`G05`) |
| **Participante confirmou Recebi** (Etapa 12) | Participante toca `Recebi` em `G05` | Organizador | **[Nome] confirmou recebimento** — [X] de [Y] cotas encerradas no [Bolão]. | `/bolao/:id/pagar-premios` (`G04`) |
| **Prêmio pendente (> 5 dias)** (Etapa 12) | 5 dias sem envio registrado (pg_cron), contados do rateio confirmado (`rateado` — D-13.29, lacuna 19 decidida) | Participantes pagos e co-organizador (só aviso e contato — D-13.29) | **Prêmio pendente no [Bolão]** — Você já pode cobrar o organizador ou baixar o dossiê em PDF. | `/bolao/:id/meu-premio` (`G05`) |

### 4.2 Links e mensagens prontas para WhatsApp

Todas as mensagens são disparadas por ação manual do usuário (`url_launcher` com `https://wa.me/?text=...` ou `share_plus`), com URL `https://cotacerta.app/...` (em 2026 abre a Web). Pela D-04, é o **canal principal** de aviso ao grupo; o painel (`A06`) oferece a mensagem pronta de cada marco com um toque.

| Origem (Tela / Etapa) | Destinatário | Texto modelo | Link incluído (abre onde) |
|---|---|---|---|
| **Convite inicial** (`B06`, `A06` · Etapa 2) | Grupo do WhatsApp | "Bolão da Mega da Virada: [Nome]. Cada cota custa R$ [valor], são [N] cotas (até [M] por pessoa). 1. Reserve sua cota no link. 2. Pague por Pix direto pra mim. 3. Acompanhe quem pagou, os jogos e a foto dos bilhetes. Prazo: [data/hora]. [LINK]. Organização: [Nome]. O app só organiza. O pagamento é direto comigo. Só participe se conhecer quem organiza." | `https://cotacerta.app/b/:codigo` (`C02` / `C04`) |
| **Cobrar no grupo / Lembrar quem falta** (`D05` · Etapa 5) | Grupo do WhatsApp | "[X] de [Y] cotas pagas no [Nome]. Faltam [Z] cotas e fecha em [data/hora]. [Opcional: lista de nomes curtos de quem já pagou — nunca expõe quem não pagou por padrão]. Reserve ou acompanhe: [LINK]." | `https://cotacerta.app/b/:codigo` (`C02`) |
| **Confirmar troca de chave Pix** (`D06` · Etapa 4–5) | Organizador (chat privado) | "Oi [Organizador], recebi no Cota Certa o aviso de que a chave Pix do [Nome] mudou para [chave mascarada]. Foi você mesmo quem trocou?" | Sem link obrigatório (chat direto) |
| **Avisar fechamento** (`A06`/`X14` · Etapa 7) | Grupo do WhatsApp | "O [Nome] fechou! Os jogos já foram montados. Vou confirmar os pagamentos até [hora]; só entra quem estiver confirmado. Acompanhe: [LINK]." | `https://cotacerta.app/b/:codigo` |
| **Avisar lista selada** (`E03` · Etapa 7) | Grupo do WhatsApp | "Lista selada no [Nome]! Montamos [N] jogos com as [X] cotas pagas (R$ [total]). Código público: [HASH]. Confira os jogos e a semente: [LINK]." | `https://cotacerta.app/b/:codigo` ou `/bolao/:id/transparencia` (`F04`) |
| **Compartilhar bilhete (imagem)** (`F02` · Etapa 3–12) | Status ou grupo | Imagem gerada localmente (sem fotos dos bilhetes oficiais, sem telefone/CPF) + link de verificação pública. | `https://cotacerta.app/v/:codigo` (`F05`) |
| **Avisar resultado no grupo** (`G02` · Etapa 10) | Grupo do WhatsApp | "Saiu o resultado do [Nome]! Dezenas: [04 10 17 29 44 55]. Conferimos os [N] jogos: [resumo das faixas]. Veja todos os detalhes no app: [LINK]." | `https://cotacerta.app/bolao/:id/resultado` (`G02`) |
| **Pedir chave Pix do prêmio** (`G04` · Etapa 12) | Participante (chat privado) | "Oi [Nome], o [Bolão] foi premiado e sua parte está pronta para repasse. Cadastre sua chave Pix no Cota Certa para eu fazer o Pix: [LINK]." | `https://cotacerta.app/bolao/:id/meu-premio` (`G05`) |

---

## 5. Estado do app e arquitetura Flutter sugerida

Base única em **Flutter** (Android, iOS e Web) conectada ao **Supabase** (`supabase_flutter`, projeto Pro na nuvem, região São Paulo, D-12). **Em 2026 só se publica o build Web** (`flutter build web`); builds Android/iOS e lojas ficam para depois da Virada (D-12). Código que só faz sentido no app instalado (FCM, RevenueCat, links universais, câmera nativa) fica atrás de interfaces com implementação Web, para não entrar no caminho crítico.

### 5.1 Estrutura de pastas por funcionalidade (`feature-first`)

```text
lib/
  main.dart
  app/
    app.dart                     # MaterialApp.router, tema, localização pt-BR
    router/
      app_router.dart            # GoRouter, guards de auth, deep links
      route_paths.dart           # Constantes de rotas (/b/:codigo, /v/:codigo...)
    theme/
      cc_colors.dart             # Tinta Floresta, Esmeralda, Menta, Ouro, Nuvem
      cc_typography.dart         # Clash Display + Satoshi, suporte a fonte grande
      cc_motion.dart             # Curvas ease-out, spring, respect disableAnimations
      cc_theme.dart              # ThemeData claro (dia a dia) e escuro (festa)
  core/
    supabase/
      supabase_client.dart       # URL e chave anon (públicas) via --dart-define vindos dos secrets do GitHub Actions (D-11); nunca service_role, chaves AbacatePay ou segredos de webhook no app
    storage/
      local_cache.dart           # Cache offline (Hive/Drift/SQLite ou IndexedDB na Web)
      offline_queue.dart         # Fila de ações offline (registro de jogos e upload de fotos)
    money/
      centavos.dart              # Tipo/helpers para dinheiro sempre em int (centavos)
    sharing/
      whatsapp_share.dart        # wa.me + share_plus + gerador de imagem do bilhete
    notifications/
      push_service.dart          # 2026: notificação do navegador (Web Push) onde houver + aba Avisos (D-04); firebase_messaging nativo depois da Virada
    widgets/
      cc_screen.dart             # Scaffold padrão (safe-top, header, body, foot/tabbar)
      cc_status_badge.dart       # Status sempre cor + texto
      cc_ball.dart               # Bola de dezena (normal, selecionada, acerto)
      cc_ticket_card.dart        # Cartão de bilhete com picote e estados
      cc_async_view.dart         # Padrão único para carregando, vazio, erro e offline
  features/
    auth/                        # A01, A02, A03, A04
      data/ domain/ presentation/
    inicio/                      # A05, modal entrar com código, Avisos
      data/ domain/ presentation/
    conta/                       # X01 (Perfil), X03 (termos e 18+), X04 (excluir conta)
      data/ domain/ presentation/
    criar_bolao/                 # B01, B02, B03, B04, B05, B06
      data/ domain/ presentation/
    convite_reserva/             # C02, C03, C04
      data/ domain/ presentation/
    passe/                       # C05 (desligado em 2026 pela configuração, D-08)
      data/ domain/ presentation/
    pagamentos/                  # D01, D02 (beta), D03, D04 (beta), D05, D06, X14, X15, Caixa do bolão
      data/ domain/ presentation/
    jogos_fechamento/            # E01, E02, E03 (selo manual e automático)
      data/ domain/ presentation/
    registro_loterica/           # E04, E05, E06 (volante, TTS/wakelock, PDF A4), X17
      data/ domain/ presentation/
    bilhetes_transparencia/      # F01, F02, F03, F04, F05, Histórico, X20 Denúncia
      data/ domain/ presentation/
    sorteio_premios/             # G01, G02, G03, G04, G05, G06
      data/ domain/ presentation/
```

### 5.2 Gerência de estado (`flutter_riverpod`)

- **Sessão e usuário:** `authSessionProvider` (`StreamProvider` ouvindo `auth.onAuthStateChange`) + `usuarioAtualProvider`.
- **Configuração dinâmica:** `configLoteriaProvider` (`FutureProvider` com cache local para preço da aposta simples, datas oficiais, IR, limites de faixas, janela de confirmação de 2h e horário limite do selo — D-01/D-02; por bolão, `conciliacao_ate` e `selo_limite_em`, fixados pelo `fechar_bolao` no `01` —, flag do Passe — desligada em 2026, D-08 — e flag do beta AbacatePay — D-07).
- **Estado por bolão (`.family` por `bolaoId`):**
  - `bolaoStreamProvider(bolaoId)`: escuta Realtime da tabela `boloes` para reagir instantaneamente a mudanças de estado (`rascunho` -> `aberto` -> `fechado` -> `montado` -> `registrado` -> `sorteado` -> `rateado` -> `encerrado`, mais `cancelado`; `montado` = montado e selado, D-02), janela de confirmação de 2h dentro de `fechado` (D-01), troca de chave Pix (sem pausa — D-13.27) e selo (manual ou automático).
  - `cotasBolaoProvider(bolaoId)`: stream Realtime de `cotas` (no participante, lê a view restrita por LGPD; no organizador, lê a tabela com RLS de organizador).
  - `minhaCotaProvider(cotaId)`: stream Realtime usado em `D01`, `D02`, `F02` e `G05` (dispara animação `M02` ao mudar para `pago`, com o texto conforme o modo, e `M06` em cada transição).
- **Fluxos multi-passo:** `criarBolaoNotifierProvider` (`NotifierProvider`) mantém o rascunho entre `B01`–`B05` em memória e limpa após sucesso em `B05`.
- **Ações assíncronas:** `AsyncNotifier` por caso de uso (reservar cota, confirmar Pix, selar lista, confirmar rateio), garantindo proteção contra duplo clique (botão travado enquanto `AsyncLoading`).

### 5.3 Estratégia de cache offline e resiliência

| Domínio | Comportamento offline | Mecanismo |
|---|---|---|
| **Bilhetes (`F01`, `F02`) e jogos selados** | Leitura completa garantida sem internet (ex.: na lotérica ou na virada com rede congestionada), desde que a página tenha sido aberta antes com rede. | Persistência local: IndexedDB no Flutter Web (2026) + cache do app pelo navegador; Drift/SQLite no app instalado depois da Virada. Atualizada a cada leitura bem-sucedida. |
| **Folha da lotérica (`E04`, `E05`, `E06`)** | Operacional offline **se a folha foi aberta antes com rede**: visualizar grade 1–60, ditar com TTS, marcar `Marquei no volante` / `Registrei este jogo`. A tela mostra "Abra a folha antes de sair de casa"; o **plano B oficial** é o PDF de `E06` baixado antes (D-13.9). | Jogos guardados no navegador (IndexedDB) + marcação salva localmente + `offline_queue` envia RPCs `marcar_registro_jogo` em ordem assim que a rede retornar (idempotente). |
| **Fotos dos bilhetes (`F03`)** | Permite fotografar na lotérica sem sinal e guarda a imagem + hash local na fila privada. **A fila só envia com a aba aberta** (D-13.9). | Ao recuperar rede, com a aba aberta, faz upload ao Storage e chama `publicar_evidencia`. Interface pede para manter a aba aberta e deixa claro que vale o horário de recebimento no servidor (D-13.8). |
| **Ações críticas de estado** (`reservar_cotas`, confirmação na janela de 2h, `selar_lista`, declaração de jogos não registrados, `registrar_devolucao`, `confirmar_rateio`, `Recebi`, pagamento do Passe quando ligado) | Bloqueadas offline com aviso claro. | Exigem lock transacional no Postgres; não podem ser simuladas localmente. |

### 5.4 Roteamento com deep links na Web e Mobile

- **Pacotes:** `go_router` (roteamento declarativo, URLs limpas com `usePathUrlStrategy()` na Web). `app_links` (captura de Android App Links e iOS Universal Links): depois da Virada (D-12).
- **Links:**
  - `https://cotacerta.app/b/:codigo`: em 2026, o servidor entrega a Edge Function `gerar_previa_convite` (com metatags Open Graph dinâmicas para WhatsApp) que carrega o Flutter Web já na rota `/b/:codigo`, sem passar por Splash/Onboarding. Depois da Virada, no celular com app instalado, abre direto em `C02`/`C04` no app.
  - `https://cotacerta.app/v/:codigo` e `/verificar`: sempre públicas, sem exigir login.
- **Redirecionamento pós-login:** se o usuário abre uma rota autenticada por link ou notificação (ex.: `/bolao/:id/meu-premio`) sem sessão ativa, `go_router` guarda `redirectTo` na query string de `/entrar`, realiza OTP (`A03` -> `A04`) e devolve o usuário diretamente à rota original.
- **Canal de monetização por plataforma (Passe desligado em 2026, D-08):** abstração `PassePagamentoService` (sem a palavra "checkout", proibida pelo plano), só ativa quando a flag do Passe for ligada, com duas implementações escolhidas por `kIsWeb`:
  - `kIsWeb == true`: Pix via Edge Function (conta AbacatePay do app).
  - Android / iOS (depois da Virada, D-12): `purchases_flutter` (RevenueCat / billing oficial das lojas).

### 5.4a Configuração, segredos e build (D-11)

- **Projeto pessoal, sem Infisical (D-11).** O app Flutter só recebe a **URL** e a **chave pública (anon)** do Supabase, via `--dart-define` (ex.: `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`), vindas dos secrets do GitHub Actions no build Web (ou da máquina de quem faz o build).
- **Nunca no app:** chave `service_role`, chave do AbacatePay, segredo dos webhooks, token das tarefas agendadas — ficam nos secrets das Edge Functions e no Supabase Vault; chaves dos organizadores no modo automático (beta), cifradas no Vault.
- **Desenvolvimento local:** Supabase local (`supabase start`) com chaves de teste; `.env` local nunca versionado (já no `.gitignore`). Nenhuma credencial real no código, em `.env` versionado ou em docker-compose.
- **Flags lidas do backend, não do build:** Passe (desligado em 2026, D-08), beta AbacatePay (D-07), janela de 2h e horário limite do selo (D-01/D-02; padrão fechamento + 4h — D-13.2). Cada bolão lê a versão da configuração congelada na publicação; o rascunho mostra a vigente (D-13.10). Sem tela `X08`: a equipe altera a configuração só pelas RPCs `propor_configuracao` e `publicar_configuracao`, no SQL, com usuário da equipe (D-13.17); o app nunca escreve configuração.

### 5.5 Pacotes Flutter previstos no plano

| Pacote | Uso no frontend |
|---|---|
| `supabase_flutter` | Auth por telefone (OTP), Postgres/RPCs, Storage (fotos/comprovantes), Realtime. |
| `go_router` + `app_links` | Navegação, guarda de rotas e URLs Web; `app_links` (links universais) depois da Virada. |
| `flutter_riverpod` | Gerência de estado reativa, streams e cache de providers. |
| `qr_flutter` | Renderização do QR Code do Pix (`D01`, `D02`) e do QR de verificação (`F02`, `E06`). |
| `camera` + `image_picker` + `crypto` | Captura dos bilhetes (`F03`), seleção de prints/comprovantes e hash SHA-256 local. Na Web de 2026, `image_picker` abre o seletor do navegador (câmera ou galeria, D-13.8); `camera` só onde o navegador permitir. |
| `pdf` + `printing` | Geração e impressão da folha A4 da lotérica (`E06`); dossiê (`G06`) depois da 1ª versão (D-10). |
| `flutter_tts` + `wakelock_plus` | Ditado em voz alta e tela sempre acesa no modo Digitação (`E05`). |
| `share_plus` + `url_launcher` | Envio de mensagens prontas e links no WhatsApp (`B06`, `D05`, `D06`, `E03`, `F02`, `G02`, `G04`). |
| `firebase_messaging` | Push nativo e roteamento por deep link — **depois da Virada (D-12)**. Em 2026, notificação do navegador onde houver (D-04). |
| `purchases_flutter` | Pagamento do Passe do Bolão nas lojas Android e iOS (RevenueCat) — **depois da Virada (D-12)**; Passe desligado em 2026 (D-08). |

---

## 6. Animações (`M01`–`M06`) e em que momento aparecem

Princípios de motion do manual da marca (`Main.dc.html`):

1. **Rápido e macio no dia a dia:** 200–600 ms, curva `Cubic(0.2, 0.8, 0.2, 1)` (`ease-out`). Entrada rápida e acomodação suave.
2. **Mola só em momentos de festa:** curva `Cubic(0.34, 1.56, 0.64, 1)` (`spring`) reservada para selo (`M03`), sorteio (`M04`) e prêmio (`M05`). No dia a dia nada quica.
3. **Toda animação explica mudança de estado:** confirmar, selar, sortear. Sem movimento decorativo sem função.
4. **Acessibilidade obrigatória:** quando `MediaQuery.of(context).disableAnimations` (ou `prefers-reduced-motion: reduce` na Web) está ativo, a tela renderiza diretamente no estado final sem perder nenhuma informação.

| Código | Nome | Quando e onde aparece | Sequência visual e parâmetros | Comportamento em "reduzir movimento" |
|---|---|---|---|---|
| **M01** | **Animação do logo ("da bola ao check")** | Na abertura do app (`A01` Splash), enquanto inicializa sessão e deep link. | Ponto de luz -> 30 partículas de dezenas girando em órbita -> anel desenhado -> esfera branca -> corte laser em Menta formando o check -> separação em 3 fatias (Ouro, Esmeralda, Menta) -> entrada letra a letra de "Cota Certa" com sublinhado em Menta e slogan. No protótipo: ciclo de 8 s; no app real: versão compacta (1,5–2,5 s) que libera a navegação assim que a sessão resolve. | Exibe logo final estático, wordmark e slogan imediatamente. |
| **M02** | **Pix recebido na conta do organizador** | Em `D02` (Modo automático, beta D-07, Etapa 4), no instante em que o Realtime entrega a confirmação do webhook AbacatePay (e opcionalmente em `F02` se o usuário estiver com o bilhete aberto quando o organizador confirmar no modo simples; nesse caso o texto é "Marcado como pago pelo organizador", nunca "Pix recebido na conta do organizador", porque o app não vê o Pix no modo simples). | Ícone circular amarelo pulsante ("Esperando seu Pix...") contrai e vira círculo Esmeralda com `spring`, traço branco de confirmação desenha em 0,6 s (`ease-out`), onda de anel Menta expande, card da cota muda de cinza para verde (`Aguardando` -> `Paga`) e a barra de cotas pagas avança suavemente. | Troca instantânea para o card verde confirmado com barra atualizada. |
| **M03** | **Selo da lista de jogos** | Na transição `E02` -> `E03` (Etapa 7), logo após a RPC `selar_lista` retornar sucesso e o código público (`A3F9-77C2`), inclusive no selo automático do horário limite (D-02) para quem estiver com a tela aberta. | Tela escura (Tinta Floresta): linhas dos jogos entram lateralmente e se empilham ao centro -> carimbo circular com código `A3F9-77C2` e data/hora cai de cima com impacto em 0,7 s (`spring`), leve vibração do conjunto + anel Menta + brilho diagonal no selo -> título troca de "Fechando a lista..." para "Lista selada". | Exibe diretamente "Lista selada" com o selo estático e código público. |
| **M04** | **Sorteio e conferência** | Na primeira abertura de `G02` (Etapa 10) após o resultado sair, e sob demanda ao tocar em `Repetir animação`. | Tela escura: 6 bolas douradas caem nos encaixes com gravidade e quique (0,5 s cada, intervalo de 280 ms entre bolas) -> cards dos jogos premiados sobem -> dezenas acertadas em cada jogo acendem em Ouro em sequência (120 ms) -> badges `Quina`/`Quadra` aparecem com `spring` -> resumo final ("1 quina · 3 quadras") sobe. | Exibe todas as 6 bolas, jogos com acertos em Ouro e resumo imediatamente. |
| **M05** | **Celebração de prêmio** | Em `G02` / `G05` (Etapas 10–12) somente quando o bolão foi premiado (logo após `M04` ou na primeira visita à tela de prêmio). | Tela escura: confetes discretos nas cores da marca caem no fundo -> título "O bolão foi premiado!" entra com `spring` (0,8 s) -> cartão dourado sobe com contagem rolante (odômetro em 1,8 s `ease-out`) das cotas pagas que dividem o prêmio + brilho diagonal -> nota fixa reforçando que o organizador paga por Pix direto. | Exibe cartão dourado final sem confetes e com números estáticos. |
| **M06** | **Transição de estados do bilhete** | Em `F02` (Meu bilhete) e `F01` (Carteira), sempre que o status da cota avança (`reservada` -> `paga` -> `registrada` -> `premiada` -> `recebido`) em tempo real. | Barra de progresso de etapas preenche o próximo passo -> cabeçalho do bilhete faz transição suave de cor (0,2 s `ease-out`: cinza -> Esmeralda -> Tinta Floresta -> Ouro -> Azul) -> ícone do status entra com leve rotação (`spring`) -> faixa diagonal "RESERVADA · AGUARDANDO PIX" desaparece ao pagar -> em `premiada`, brilho diagonal passa pelo cabeçalho e dezenas acertadas acendem em Ouro. | Aplica imediatamente cores, texto e ícone do novo estado sem transição. |

---

## 7. Lacunas e decisões

Itens encontrados no cruzamento entre o plano (`plano-cota-certa.md`) e o canvas (`telas-do-canvas.md`) que impactam diretamente o frontend. Todos estão fechados pelas decisões D-01 a D-14 (as recomendações restantes viraram regra pela D-14.1):

| # | Tema / Tela afetada | Pergunta | Decisão |
|---|---|---|---|
| 1 | **Telas da barra inferior e do Debate sem artboard** (`Avisos`, `Perfil`, `Caixa do bolão`, `Denúncia`, `Histórico completo` / `T39`, modal `Entrar com código`) | Essas 6 telas/modais entram no MVP da Virada 2026 com design derivado do kit (`cc-kit.css`) ou terão artboards próprios antes do desenvolvimento? | **Parcialmente decidido: D-10** — entram na 1ª versão `Perfil` (`X01`), `Denúncia` (`X20`), `X03`, `X04`, `X14`, `X17`, e `X15` mínima (detalhes em `04-fluxos-de-apoio.md`). Derivar diretamente do kit no Flutter usando os componentes já definidos (`cc-item`, `cc-card`, `cc-banner`). `Avisos`, `Caixa do bolão` (Debate #10), `Histórico completo` (`T39`) e o modal não estão na lista da D-10. **Decidido: D-13.7** — `Avisos` entra em versão mínima; `Caixa do bolão` e `Histórico completo` viram seções de `F04`. **Decidido: D-14.1** — o modal `Entrar com código` deriva do kit no Flutter, como as demais telas sem artboard, conforme descrito em `A05`. |
| 2 | **Modo padrão do bolão na criação** (`B05` / `T09`, `E06`, `G03`) | O padrão pré-selecionado em `B05` será **Bolão CAIXA oficial** (recomendado pelo jurídico e pelo roadmap para grupos presenciais) ou **Bolão entre amigos** (informal)? | **Decidido: D-03** — em 2026 o padrão é o bolão entre amigos; o Bolão CAIXA oficial sai do MVP e vira fluxo próprio em 2027. `B05` não mostra o seletor de tipo na Virada. |
| 3 | **Modelo de cobrança do Passe do Bolão** (`C05` / `T17`, `E02`) | Conflito aberto no plano: cobrar por **faixa de participantes** (R$ 4,90 a R$ 79, grátis até 3) ou **preço fixo por bolão** independente do número de participantes (Debate #2, 7 votos, menor risco jurídico)? E o aviso de preço aparece já na criação (`B05`) ou só ao encher (`C05`)? | **Decidido: D-06, D-08 e D-09** — preço fixo por bolão, grátis até N participantes (valores em configuração); bloqueia só o selo, nunca a reserva. Desligado na Virada 2026 (D-08). Quando ligado e não pago no limite, sela mesmo assim e vira pendência do organizador (D-09). |
| 4 | **AbacatePay automático na Virada 2026** (`B03`, `B04`, `D02`, `D04`) | Como o modo automático está em beta fechado sujeito a aceite escrito do AbacatePay, a opção "Automático" em `B03` ficará oculta atrás de feature flag no lançamento geral? | **Decidido: D-07** — primeira versão = modo simples; o automático com AbacatePay entra em teste (beta), dependendo do aceite escrito e de L-04/L-54. Esconder ou marcar como "Beta" via flag remota no Supabase. |
| 5 | **Teto de participantes no MVP** (`B02`, `C03`, `C05`) | O limite máximo no seletor de `B02` será **50** ou **100** participantes/cotas na Virada 2026? | **Decidido: D-14.1** — o teto vem de `config_loteria`: começa em 50 e sobe para 100 só se o teste de carga passar, sem publicar nova versão do app. |
| 6 | **Método de arredondamento do rateio** (`G03` / `T43`) | O plano cita "maior resto" na Etapa 11 e "truncamento" no documento jurídico. Qual regra única o app exibirá em `G03` e no Termo de Rateio? | **Decidido: D-13.21** — **maior resto** com desempate pelo número da cota, soma fechando exatamente no líquido (o canvas `G03` já mostra "maior resto"; L-46 decidida). **Decidido: D-13.26** — combinados (`B05`), `G03`/`T43` e o Termo de Rateio dizem "centavos pelo maior resto, desempate pelo número da cota". |
| 7 | **Reputação do organizador no convite e encerramento** (`C02`, `G06`) | O canvas `C02` e `G06` mostram "organizou 3 bolões · prêmios pagos", mas o Debate decidiu: em 2026 **só gravar os eventos, sem selo** (exibir fatos numéricos apenas em 2027). Qual regra prevalece na UI de 2026? | **Decidido: D-14.1** — vale a decisão do Debate: em 2026 `C02` exibe apenas **"celular verificado"**; contador e selo de reputação ficam ocultos até 2027, e os eventos são gravados no banco desde já. |
| 8 | **Alteração de regras após o 1º pagamento** (`A06`, `B05`) | O plano diz "Regras travam no primeiro pagamento. Mudar exige novo aceite de todos." Não há tela desenhada para fluxo de re-aceite. | **Decidido: D-14.4** — as regras não mudam depois do 1º pagamento: a edição fica **bloqueada** após a 1ª cota paga (só adicionar co-organizador, ligar aprovação de entrada ou trocar chave Pix — esta só até o fechamento, sem trava de 24h, D-13.24 e D-13.27). Antes do 1º pagamento, quem não aceita a mudança desiste com devolução. Depois do fechamento não existe reaceite; vale a D-13.30. |
| 9 | **Fluxo de desistência e transferência de cota** (`F02`, `D03`, `D04`) | O plano permite devolução até o fechamento e "depois só transferência da cota", mas não há tela de transferência de titularidade entre participantes no canvas. | **Decidido: D-13.30** — `Desistir da cota` até o fechamento (com devolução pelo organizador); depois do fechamento, desistir não devolve. Transferência até o sorteio só pelo organizador (`Transferir cota` em `D03`/`D04`, RPC `transferir_cota`): troca o titular, avisa os dois, registra no histórico; dinheiro entre eles fora do app; prêmio ao titular no sorteio. Sem fluxo de revenda entre usuários. |
| 10 | **Recuperação de conta segura** (`A03`, `Perfil`) | Debate #8 pede recuperação de conta que não passe pelo organizador (ex.: participante trocou de número de celular antes do sorteio). O fluxo de login atual (`A03`–`A04`) usa só telefone. | **Parcialmente decidido: D-10** — trocar telefone (`X02`) fica para depois da 1ª versão, por suporte/e-mail no começo. **Decidido: D-14.1** — a recuperação é assistida pelo suporte, com log auditado e sem passar pelo organizador (procedimento da L-62), também quando `X02` entrar; sem e-mail de recuperação em 2026, porque não há login por e-mail (D-13.19; o telefone é a identidade). |
| 11 | **Cadastro manual de quem não tem smartphone** (`D03`, `F02`) | Etapa 2 permite o organizador cadastrar participante sem smartphone (ex.: Dona Cida pagando em dinheiro). Como ela acessa o comprovante e confirma `Recebi` na Etapa 12? | **Decidido: D-14.1** — o organizador pode gerar/compartilhar um **bilhete PDF/imagem com QR `/v/:codigo`** para imprimir ou enviar a um familiar, e anexar comprovante/recibo de pagamento presencial em `G04` com marcação transparente ("pago presencialmente — sem app"). Em 2026 só há Web, então "sem smartphone" inclui quem não consegue usar o navegador (D-12). |
| 12 | **Papel e permissões do co-organizador** (`A06`, `F03`, `G05`) | O plano cita o co-organizador em `F03` (pode enviar fotos) e `G05` (contato se organizador sumir), mas não detalha quais telas ele acessa em `A06`. | **Decidido: D-13.7** — co-organizador mínimo: um convidado, que pode tirar fotos dos bilhetes (`F03`) e é contato de reserva; não mexe em pagamentos (`D03`/`D04`/`X14`) nem sela. Registrar jogos (`E04`–`E06`) não é citado pela D-13.7 (ver seção final). |
| 13 | **Correspondência fina de códigos `T05`–`T47`** | Alguns códigos `Txx` do plano (como `T08`, `T10`, `T15`–`T16`, `T19`, `T21`, `T24`, `T26`, `T28`, `T29`, `T35`, `T37`, `T39`, `T42`, `T47`) são estados, modais ou variações absorvidas nas 40 telas `A01`–`G06`. | **Decidido: D-14.1** — os códigos `A01`–`G06` são o mapa oficial de rotas/telas do Flutter; os `Txx` ficam apenas como rastreabilidade para `plano-cota-certa.md`. |
| 14 | **Nome do recebedor do Pix** (`B03`, `D01`, `D02`, `D06`) | O participante confere "Para: Carlos A. Silva" no banco antes de pagar. Esse nome é digitado pelo organizador ou vem de fonte confiável? Se for digitado, um golpista pode escrever qualquer nome. | **Decidido: D-13.28** — o app mostra o nome cadastrado pelo organizador e sempre o aviso "Confira no seu banco se o nome do recebedor é este antes de confirmar" (`D01`, `D02`, `D06`); a conferência real é a tela de confirmação do banco de quem paga. No automático (beta), o nome vem da conta AbacatePay. |
| 15 | **Pix por reserva ou por cota** (`D01`, `D02`, rota `/bolao/:id/pix/:cotaId`) | O canvas mostra um Pix de R$ 50,00 para 2 cotas com um identificador (`FIRMA26C07`). A rota e o `informar_pagamento(cota_id)` usam uma cota. | **Decidido: D-14.1** — o pagamento é endereçado pela reserva (`/bolao/:id/pix/:reservaId`, `informar_pagamento(reserva_id)`) e o número de cada cota fica só no bilhete, alinhado com `01-backend` (`gerar_pix_cota` recebe a reserva). |
| 16 | **Fechamento antecipado pelo organizador** (`A06`) | O canvas diz "Fechar e montar jogos (abre em 30/12 18:00)". O organizador pode fechar antes do horário marcado? | **Decidido: D-14.2** — não existe na 1ª versão (não no MVP): o botão só habilita no horário; o pg_cron fecha e monta sozinho (D-02), seguido da janela de 2h (D-01). |
| 17 | **Telefone dos participantes para o organizador** (`D03`, `D04`, `C04`) | O plano só cita o organizador vendo "nome e celular" no modo "aprovar cada participante". Em `D03`/`D04` ele vê o telefone de todos? | **Decidido: D-14.3** — o organizador vê o telefone completo dos participantes do próprio bolão (`D03`, `D04` e pedidos de aprovação em `C04`), porque precisa cobrar, devolver e pagar o prêmio; o co-organizador não vê; participantes nunca veem o telefone de outros. |
| 18 | **Como o código do bilhete é borrado** (`F03`, `F04`) | O servidor detecta a região do código sozinho ou o organizador marca a área na foto? | **Decidido: D-14.1** — no MVP, quem tira a foto (o organizador, ou o co-organizador — D-13.7) marca a área na própria tela `F03` antes de enviar; o servidor aplica o borrão na versão do grupo e guarda o original privado. |
| 19 | **Marco dos 5 dias de "prêmio pendente"** (`G05`, push) | O plano diz "depois de 5 dias", sem dizer a partir de quê. O `03` conta a partir do sorteio. Se o organizador nunca confirmar o rateio, o prazo a partir do rateio nunca começa. | **Decidido: D-13.29** — os 5 dias contam a partir do rateio confirmado (estado `rateado`); o co-organizador só recebe o aviso e serve de contato, não paga nem confirma prêmio. Organizador que nunca confirma o rateio: **Decidido: D-14.1** — recebe os lembretes de resgate da configuração (tarefa "Resgate e encerramento" do `01-backend` §6, L-38), e o atraso fica visível na transparência. |

Correspondência com o passo a passo (`03-passo-a-passo.md`, seção L): lacuna 1 ↔ L-21; 2 ↔ L-02; 3 ↔ L-01; 4 ↔ L-54; 5 ↔ L-53; 6 ↔ L-46; 7 ↔ L-51; 8 ↔ L-32; 9 ↔ L-30; 10 ↔ L-28; 11 ↔ L-21; 12 ↔ L-21; 13 ↔ L-44. Outras lacunas do `03` citadas nas telas acima: L-03, L-04, L-05, L-06, L-07, L-08, L-09, L-10, L-11, L-12, L-13, L-14, L-16, L-17, L-18, L-20, L-23, L-24, L-26, L-27, L-29, L-31, L-33, L-36, L-37, L-39, L-40, L-43, L-45, L-48, L-49, L-50, L-52.

**Decididas em 2026-12-02 (DECISOES.md):** L-01 → D-06 (e D-08/D-09); L-02 e L-03 → D-03 (Bolão CAIXA em 2027); L-10 → D-01; L-11 → D-02; L-14 → D-05; L-20 → D-04; L-55 → D-07; L-81 → D-08; L-82 → D-09. Aqui: lacunas 2, 3 e 4 decididas; 1 e 10 parcialmente (D-10). L-83 (custo do SMS de login) ficou em aberto na D-12 e foi decidida pela D-13.19.

**Decididas pela D-13 (2026-12-02):** L-11 (troca de formato em `E02`) → D-13.1; L-12 (zero jogos) e L-16 (cancelamento) → D-13.3; L-21 (telas de gestão) e lacunas 1 e 12 daqui → D-13.7; L-40 (galeria) → D-13.8; L-41 (fila offline) → D-13.9; L-46 na parte da devolução proporcional → D-13.5; L-69 (congelar configuração) → D-13.10; L-75 (informado e não confirmado) → D-13.11; L-83 (login por SMS) → D-13.19. Itens 25–30: lacuna 6 (texto do Termo) → D-13.26; L-29 (Pix na chave antiga) → D-13.27; lacuna 14 (nome do recebedor) → D-13.28; lacuna 19 (5 dias) → D-13.29; lacuna 9 e L-30 (desistência e transferência) → D-13.30.

**Decididas pela D-14 (2026-12-02):** lacunas 1 (modal), 5, 7, 10, 11, 13, 15, 18 e 19 (organizador que não confirma o rateio) → D-14.1; 16 (fechamento antecipado) → D-14.2; 17 (telefone) → D-14.3; 8 (reaceite) → D-14.4. As L-xx correspondentes estão no `03`, seção L.

---

## Revisão (Claude, 2026-12-02)

Revisão cética do mapeamento feito pelo agy/Gemini, conferida contra `BRIEF-MAPEAMENTO.md`, `plano-cota-certa.md`, `telas-do-canvas.md`, `03-passo-a-passo.md` e o catálogo de `01-backend.md`. Lista completa de achados em `docs/fluxo/revisao/revisao-frontend.md`.

### O que foi corrigido neste arquivo

- **Transição para `registrado`:** estava em `F03` (fotos). Agora é `concluir_registro` em `E04`, depois da conferência do valor pago na lotérica, como no `03` e no `01-backend`. Fotos têm trilha própria.
- **Rascunho do bolão:** o assistente `B01`–`B05` guardava o rascunho só na memória e criava o bolão direto em `aberto` (`criar_e_publicar_bolao`). Agora cria o rascunho no servidor em `B01` (`criar_bolao`/`editar_rascunho`) e publica em `B05` com `publicar_bolao`; `A05` retoma rascunhos.
- **Encerramento:** `G04` tinha botão manual "Encerrar bolão", contradizendo `G05` e o `03`. Agora o encerramento é automático quando todas as cotas premiadas estão em `recebido` (suposição L-17).
- **Palavra proibida:** `PasseCheckoutService` virou `PassePagamentoService`. Nota no `C05` reforçando que o Passe é pagamento ao app, sem "compre"/"checkout".
- **Devoluções:** `D03` (`cancelar_cota_com_devolucao`), `D02` e `D04` davam a entender que o app devolve dinheiro. Agora o organizador devolve pelo banco e só registra (`registrar_devolucao`); reembolso pelo app fica pós-MVP.
- **LGPD:** `C02` mostrava nomes de quem "está dentro" a visitantes como fato (vira L-52); `D03` dizia que o organizador vê o telefone de todos (vira lacuna 17); `D05` "ligado por padrão" virou "não definido"; nota sobre credenciais no `supabase_client.dart` (só URL e chave anon).
- **Texto do `M02`:** no modo simples não pode dizer "Pix recebido na conta do organizador".
- **Navegação (Mermaid):** `C03 --> C05` (participante caindo na tela do organizador) virou aresta pontilhada de push; acrescentadas `C03 --> C04`, `F02 --> D01/D02`, `D01/D02 --> D06`, `E02 --> C05`, `G03 --> G05`, `D04 --> B04`, `A06 --> E03/E04`. `B06` deixou de ser `T11`. Sintaxe conferida: rótulos entre aspas, ids sem acento.
- **Códigos T:** `B06` sem código T; `C04` sem código T; `D03`/`D04` = `T23`; `D05`, `G06`, `T47` e `T39` marcados como suposição.
- **Fatos inventados transformados em suposição ou lacuna:** teto da data de fechamento (L-13), taxa do AbacatePay (L-05), detecção de permissão de saque (L-04), saldo AbacatePay lido pela API, "estender prazo" no fechamento sem dinheiro (L-12), preço da aposta fixo em R$ 6,00 no texto (agora vem da configuração), selo vermelho antes do sorteio (L-39), print/galeria em `F03` (L-40), botão `Verificar agora` em `D02`, observação em `D01`, valores padrão de `B02`, opção "aprovar cada participante" em `B05`, "Repetir este bolão" como MVP, reputação em `G06` (L-51).
- **Ações e estados que faltavam:** aprovar/recusar pedidos, cadastro manual, cotas autodeclaradas, desfazer confirmação, Bolão CAIXA (recibos), fechamento só no horário, bloqueio do selo com pagamentos pendentes (L-10), conflito de formato (L-11), estados de `C02` para rascunho/fechado/cancelado (L-23), pausa por troca de chave sem tratar como erro, lista de espera (L-26), "Não recebi" (L-50).
- **Push:** nota de que só alguns horários vêm do plano; push de resultado só com resultado oficial (L-43); novos avisos "Bolão fechado/jogos prontos" e "Registro concluído"; marco dos 5 dias em aberto.
- **Lacunas:** recomendações 2 e 6 alinhadas ao `03` (L-02, L-46); novas lacunas 14 a 19; tabela de telas complementares com as telas de gestão não desenhadas.
- **Nomes de RPC:** `selar_lista_jogos` → `selar_lista`, `informar_pagamento_cota` → `informar_pagamento`; nota de que o catálogo do `01-backend` prevalece.

### O que ficou como lacuna (não decidido)

Modelo e preço do Passe (L-01); modo padrão do bolão (L-02); Bolão CAIXA elástico e recibos (L-03); permissões da chave AbacatePay (L-04); taxa do AbacatePay (L-05); pagamento tardio, a mais ou a menos (L-06, L-07); pendências no fechamento (L-10); formato na criação x revisão (L-11); registro incompleto (L-14); cancelamento (L-16); encerramento sem "Recebi" (L-17); avisos para quem usa só a Web (L-20); telas de gestão não desenhadas (L-21, L-30, L-37); nomes "Já estão dentro" (L-52); reputação (L-51); nome do recebedor (14); Pix por reserva (15); fechamento antecipado (16); telefone ao organizador (17); borrão do código (18); marco dos 5 dias (19).

Depois desta revisão, as decisões de 2026-12-02 fecharam L-01, L-02, L-03, L-10, L-11, L-14 e L-20 (ver seção 7 e a seção final).

Não verificado: as descrições das animações `M01`–`M06` e as cores do tema, porque `Main.dc.html` não está entre as fontes desta revisão.

---

## Atualização com as decisões (2026-12-02)

### O que mudou

- **Só Web em 2026 (D-12):** linha nova nas regras gerais; links universais, `app_links`, push nativo FCM (`firebase_messaging`), compra na loja (`purchases_flutter`/RevenueCat) e câmera nativa marcados "depois da Virada". Cada tela afetada diz o comportamento na Web: `A01` (rota pela URL), `A04` (sem token FCM; permissão de notificação do navegador), `B06` (compartilhar pelo navegador), `C01` (abre sempre a Web), `E04`/`E05` (offline exige abrir antes; wakelock e TTS conforme o navegador), `F03` (câmera pelo navegador com `image_picker`), cache offline em IndexedDB.
- **Avisos (D-04, L-20 decidida):** seção 4 reescrita: mensagens prontas no WhatsApp como canal principal, notificação do navegador onde houver, aba `Avisos`, página atualizada, convite para instalar o site após a reserva (`C03`), sem SMS de aviso. "Push" trocado por "aviso" em `C04`, `D03` (confirmação e pedido de entrada) e `F02`. Novos avisos: prazo de confirmação acabando, cota ficou de fora, jogos prontos para selar, jogos não registrados; nova mensagem pronta "Avisar fechamento".
- **Passe (D-06, D-08, D-09):** `C05` reescrita como desligada em 2026, com o modelo decidido (preço fixo, grátis até N, bloqueia só o selo) e a pendência da D-09; removido o bloqueio de reserva por plano cheio em `C02`/`C03`; aresta `C03 -.-> C05`, item do menu de `A06`, aviso de limite e `PassePagamentoService` marcados como desligados; nova pasta `features/passe/`.
- **Modo automático beta (D-07):** `B03`, `B04`, `D02`, `D04`, `M02`, rota `/config/abacatepay` e o mapa marcados como beta; chave do organizador no Supabase Vault (D-11).
- **Bolão CAIXA 2027 (D-03):** seletor de tipo removido de `B05` em 2026; validações e recibos em `B02`, `B05`, `E02`, `E04`, `E06`, `F02`, `G03`, `G05` e tabela complementar marcados "2027 — D-03".
- **Fechamento, 2h e selo automático (D-01, D-02):** `A06` (montagem automática, botão `Confirmar pagos`, linha do tempo), `B03` e `B05` (combinados e seletor de formato na criação), nova seção `X14`, `E02` reescrita com a linha do tempo candidata → corte das 2h → revisão → selo manual ou automático, `E03` com origem do selo, `M03` no selo automático, `F04` com o corte e a origem do selo, providers com a janela e o horário limite.
- **Registro incompleto (D-05):** nova seção `X17`; `E04` passa a abrir `X17` (L-14 decidida); `G01`, `G02`, `G03`, `F02` e `F04` mostram jogos fora do prêmio e devolução proporcional.
- **Telas X da D-10:** subgrafo novo no mapa (`X01`, `X03`, `X04`, `X14`, `X15`, `X17`, `X20`) com arestas; linhas novas na tabela de rotas; seções `X14`, `X15` (mínima) e `X17`; tabela complementar com `X01`, `X03`, `X04`, `X09` e `X06` (painel interno) e `X20`; telas adiadas (`X02`, `X05`, `X18`, `X19` etc.) marcadas, incluindo "Repetir este bolão" (`B01`, `G02`, `G06`) e o dossiê PDF (`G05`, `G06`). Mermaid validado (1 bloco, 0 falhas).
- **Credenciais e build (D-11):** comentário do `supabase_client.dart` sem Infisical; nova seção 5.4a com `--dart-define` (URL e chave anon dos secrets do GitHub Actions), segredos do servidor nos secrets das Edge Functions e no Vault, dev local com `supabase start`, flags lidas do backend.
- **Lacunas:** 2, 3 e 4 marcadas "Decidido"; 1 e 10 "Parcialmente decidido: D-10"; 16 ajustada à D-02; parágrafo com as L decididas; nota na revisão anterior.
- Exemplo de horário do selo em `E03` mudou de 30/12 18:04 para 20:04, porque com fechamento às 18:00 o selo só pode vir depois das 2h (D-01).

### Contradições e pontos não resolvidos pelas decisões

- **Troca de formato em `E02`:** a D-02 diz que o app monta com o formato escolhido na criação e o organizador revisa e sela, mas não diz se ele ainda pode trocar o formato (nem o que acontece com a aba `Manual` do canvas). O texto deixa a 1ª versão mostrando o formato escolhido. *Resolvido: D-13.1 (sem troca; `Manual` só no modo "Eu escolho").*
- **Rotas de `X03`, `X14`, `X15` e `X17`:** o `04-fluxos-de-apoio.md` não define URLs; `/conta/termos`, `/bolao/:id/conciliacao`, `/bolao/:id/devolucoes` e `/bolao/:id/registro/nao-registrados` são propostas. *Resolvido na checagem cruzada (2026-12-02): o `04` adotou estas rotas, ainda como propostas.*
- **"Convite para instalar o app" (D-04) sem app nas lojas em 2026 (D-12):** interpretado como instalar o site na tela inicial (o motivo da D-04 é a notificação da Web no iPhone). Confirmar. *Resolvido: D-13.6.*
- **Telas fora da lista da D-10:** `Avisos`, `Caixa do bolão`, `Histórico completo`, aprovar pedidos, cadastro manual, co-organizador, trocar chave Pix e cancelar bolão não são telas X, e a D-10 não diz se entram na 1ª versão. *Resolvido: D-13.7.*
- **Foto só pela câmera (L-40) na Web:** o seletor de arquivo do navegador também oferece a galeria, então "foto tirada pela câmera do app" não se garante na Web. *Resolvido: D-13.8.*
- **Offline na lotérica só com Web:** `E04`–`E06` e `F03` prometem funcionar sem rede; na Web isso depende de a página ter sido aberta antes e do armazenamento do navegador. Nenhuma decisão trata disso. *Resolvido: D-13.9.*
- **Login por SMS:** o custo do código de login segue em aberto (L-83); afeta `A03`/`A04` e a recuperação de conta (`X02` adiada). *Resolvido: D-13.19.*

### D-13 aplicada: pendências resolvidas (2026-12-02)

- **Formato (D-13.1):** `B05` diz que o formato é definitivo; `E02` só mostra e revisa, sem `simular_jogos` nem abas de troca; aba `Manual` só no modo "Eu escolho os números".
- **Selo automático (D-13.2, D-13.16):** `E02` mostra "Selo automático às HH:MM" (padrão fechamento + 4h, 22:00 no exemplo) e basta, com `X16` só quando o Passe for ligado; `A06`, `B03` (validação: depois de `conciliacao_ate` e antes da abertura das lotéricas em 31/12), aviso "Jogos prontos para selar" e flags (5.4a) ajustados. O exemplo de selo manual às 20:04 em `E03` continua válido.
- **Cancelamento (D-13.3):** ação `Cancelar bolão` em `A06`, `X14` e `E02` (até o selo; depois só sem aposta registrada; motivo obrigatório; devoluções em `X15`; todos avisados); estado vazio de `E02` passa a oferecer só o cancelamento quando o dinheiro não compra nenhum jogo; novo aviso "Bolão cancelado".
- **Bolão parado em `montado` (D-13.4):** aviso ao organizador e ao co-organizador a partir de 31/12 12:00 (`A06`, `E04`, seção 4.1) e alerta à equipe às 20:00; rateio bloqueado em `G03` e "Registro não declarado" em `F04` e `G01`.
- **Arredondamento (D-13.5):** `X15` e `X17` usam maior resto com desempate pelo número da cota.
- **Tela inicial (D-13.6):** `C03`, `X01`, regras gerais e seção 4 falam em adicionar o site à tela inicial.
- **Telas mínimas (D-13.7):** subgrafo novo no mapa (Avisos, aprovar pedidos, cadastro manual, trocar chave Pix com aresta para `D06`, cancelar, co-organizador) e rotas propostas; Caixa e Histórico viraram seções de `F04` (rotas viram deep links); co-organizador mínimo em `A06`, `D03`, `X14` (só organizador) e `F03`; lacunas 1 e 12 decididas.
- **Foto (D-13.8):** `F03` aceita câmera ou galeria, marca a origem quando o navegador informar e vale o horário de recebimento no servidor.
- **Sem internet (D-13.9):** `E04`–`E06` com "Abra a folha antes de sair de casa" e o PDF de `E06` como plano B oficial; `F03` e a tabela 5.3 dizem que a fila de fotos só envia com a aba aberta.
- **Configuração (D-13.10, D-13.17):** `B05` congela a configuração na publicação; rascunho mostra a vigente; equipe só altera por `propor_configuracao`/`publicar_configuracao`.
- **Pendência de verificação (D-13.11):** estado `verificacao_pendente`; `X14` (seção nova), `X15`, `A06`, `F02`, `E02` e novo aviso ao organizador.
- **Semente (D-13.12):** compromisso publicado em `publicar_bolao` (`B05`), candidata final remontada com a mesma semente em `finalizar_conciliacao` (`E02`); `F04` e `F05` dizem quando o hash foi publicado.
- **Passe (D-13.13, D-13.14):** `C05` com estado da `compra`, evento `passe_pendente` e alcance do bloqueio; `B05` não publica com Passe pendente (só com o Passe ligado).
- **Catálogo (D-13.15):** nota no início da seção 3. **X06 (D-13.18):** sem suspensão; `decidir_suspensao` no banco.
- **Login (D-13.19):** `A03`/`A04` com SMS pelo provedor do Supabase Auth, captcha antes do envio, limite por número e por IP, sessão longa (também em `A01` e `X01`), WhatsApp só se a comparação de preço antes de 10/12 aprovar, sem login por e-mail; lacuna 10 ajustada.
- **Fechamento (D-13.20):** `B03` com fechamento padrão 30/12 18:00 e máximo 30/12 20:00 e validação do selo limite contra a abertura das lotéricas da configuração (padrão 31/12 08:00); L-13 decidida.
- **Rateio (D-13.21):** `G03` mostra a regra (maior resto, desempate pelo número da cota); lacuna 6 decidida.
- **Co-organizador na lotérica (D-13.22):** rotas `E04`–`E06` só leitura para o co-organizador, `X17` só organizador; `A06`, `E04`, `X17` e a tela de co-organizador ajustados.
- **Rotas das telas mínimas (D-13.23):** as rotas propostas valem e estão registradas também no `04`.
- **Troca de chave Pix (D-13.24):** só até o fechamento, com `D06` a todos e registro no histórico (`A06`, `D06`, tela "Trocar chave Pix").
- **IR (D-13.25):** `G03` mostra IR e líquido como "estimativa" (bruto − 30% da configuração) até o organizador informar o líquido recebido, que é a base do rateio final; `G04` e `G05` partem desse líquido.
- **Texto do arredondamento (D-13.26):** combinados de `B05`, `G03`/`T43` e o modal do Termo de Rateio dizem "centavos pelo maior resto, desempate pelo número da cota"; lacuna 6 completa.
- **Sem pausa na troca de chave (D-13.27):** `A06`, `C02`, `C03`, `D01`, `D06`, tela "Trocar chave Pix" e aviso "Chave Pix alterada" sem pausa de 24h; Pix na chave antiga conferido em `X14` (L-29 decidida).
- **Nome do recebedor (D-13.28):** `D01`, `D02` e `D06` com o aviso "Confira no seu banco se o nome do recebedor é este antes de confirmar"; lacuna 14 decidida.
- **Prêmio pendente (D-13.29):** 5 dias contados do `rateado` em `G03`, `G04`, `G05` e no aviso "Prêmio pendente"; co-organizador só aviso e contato (`A06`, `G05`); lacuna 19 decidida.
- **Desistência e transferência (D-13.30):** combinados de `B05`; ação `Transferir cota` em `D03`/`D04` (organizador, até o sorteio, `transferir_cota`, aviso aos dois, histórico, dinheiro fora do app); novo aviso "Cota transferida"; `G03`/`G04` pagam o titular no sorteio; tabela complementar ajustada; lacuna 9 e L-30 decididas.
- Mermaid do mapa revalidado.

Pontos que a D-13 não fecha:

- **Co-organizador e registro na lotérica:** as rotas `E04`–`E06` dizem "organizador e co-organizador", mas a D-13.7 só cita fotos e contato de reserva. Mantido como estava; confirmar se o co-organizador marca registro. *Resolvido: D-13.22.*
- **Rotas das telas mínimas:** `/bolao/:id/pedidos`, `/pessoas/manual`, `/chave-pix`, `/cancelar` e `/co-organizador` são propostas deste documento; o `04` não as define. *Resolvido: D-13.23.*
- **Arredondamento do rateio (lacuna 6):** a D-13.5 decide só a devolução proporcional; o rateio segue na recomendação "maior resto", sem decisão formal. *Resolvido: D-13.21.*

### D-14 aplicada: lacunas restantes (2026-12-02)

- **Seção 7:** 12 lacunas marcadas — 1 (modal `Entrar com código`), 5, 7, 10, 11, 13, 15, 18 e 19 (organizador que não confirma o rateio) com **Decidido: D-14.1**; 16 com **D-14.2** (sem fechamento antecipado); 17 com **D-14.3** (telefone); 8 com **D-14.4** (reaceite). Título e colunas passam a "Lacunas e decisões", "Pergunta" e "Decisão"; novo parágrafo "Decididas pela D-14".
- **Rota do Pix por reserva (lacuna 15):** `/bolao/:id/pix/:reservaId` no mapa Mermaid, na tabela de rotas, em `D01`/`D02` e nos avisos "Reserva vencendo" e "Pagamento não encontrado"; `informar_pagamento(reserva_id)`.
- **Telefone (D-14.3):** `D03` diz que o organizador vê o telefone completo dos participantes do próprio bolão e o co-organizador não.
- **Fechamento antecipado (D-14.2):** `A06` sem "não definido".
- **Corpo alinhado às L-xx decididas (D-14.1):** `A05` (rascunho expira em 30 dias, L-18), `B03` (taxa em `B03`, provisória D-14.5, L-05), `B04` (declaração do organizador se a API não ler permissões, provisória D-14.5, L-04; Pix de teste pago pelo organizador), `B05` (votação opcional fora do MVP, L-47), `C02` (visitante vê só a contagem, L-52; estados, L-23), `C03` (reserva vence no que vier primeiro, L-08), `C04` (prazo de 6h da lista de espera, L-26), `D02` (Pix pago depois de expirar, L-06), `D03` ("Não encontrei" mantém o prazo, L-09; cotas autodeclaradas, L-36; desfazer confirmação, L-31), `D04` (saldo calculado, sem ler a conta), `E01` (sigilo das sugestões, L-33), `E04` e tabela complementar (conferência no fim de `E04`/`E05`, L-37), `F03` (quem fotografa marca o borrão, lacuna 18; selo amarelo/vermelho, L-39), `G03` (comprovante visível ao grupo com dados bancários mascarados, L-45), `G04` (encerramento após N dias sem "Recebi", L-17), `G05` (chave no bilhete, L-49; "Não recebi", L-50), `G06` (reputação só em 2027, L-51), `X03` (L-63), aviso de resultado (L-43); `B03` cita o nome do recebedor já decidido pela D-13.28 (lacuna 14).
- Mermaid do mapa revalidado.
