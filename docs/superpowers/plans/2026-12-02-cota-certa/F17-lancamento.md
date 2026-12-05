# F17 — Lançamento: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** colocar o Cota Certa no ar em `cotacerta.app` para a Virada 2026, com Supabase Pro em São Paulo, deploy automático da Web, rotas `/b` e `/v` com prévia, carga e ensaio provados, backup e rollback prontos e as confirmações externas registradas antes de ligar o que depende delas.

**Architecture:** dois projetos Supabase Pro em `sa-east-1`: `cota-certa` (produção) e `cota-certa-ensaio` (carga e ensaio, pausável depois de 01/01). Migrações aplicadas por `supabase db push` a partir da `main`, sempre depois de um dump. Edge Functions publicadas por `supabase functions deploy`. A Web (app e painel) é estática, construída no GitHub Actions com `--dart-define` só de URL e chave pública, e servida pelo Cloudflare Pages com uma função de borda que injeta as metatags Open Graph em `/b/*` e `/v/*` lendo as Edge Functions do Supabase. Tudo que é manual (painel do Supabase, DNS, provedor de SMS) vira runbook com uma verificação automatizável.

**Tech Stack:** Supabase CLI, GitHub Actions, Flutter Web, Cloudflare Pages (+ Pages Functions, `wrangler`), k6 (teste de carga), `psql`/`pg_dump`.

**Spec:** `DECISOES.md` D-04, D-07, D-08, D-11, D-12, D-13.19, D-14.5; `docs/fluxo/01-backend.md` §1 (hospedagem e segredos), §6 (pg_cron), §7 (credenciais); `docs/fluxo/02-frontend.md` §2 (rotas `/b/:codigo`, `/v/:codigo`, Open Graph); `docs/fluxo/03-passo-a-passo.md` (cronograma da Virada, L-53 teto 50/100 conforme o ensaio de pico, L-54); `docs/fluxo/04-fluxos-de-apoio.md` L-83.

## Cabeçalho da fase

- **Objetivo:** produção no ar, provada em carga e em ensaio ponta a ponta, com plano de volta.
- **Depende de:** todas as fases. F17.1–F17.3 podem começar por volta de 10/12 com o que estiver pronto (D-12); F17.8 e F17.10 exigem F00–F14 prontas; F15 e F16 entram quando prontas (F16 desligada sem o aceite).
- **Entrega:** `docs/lancamento/` (runbooks e checklist), `scripts/lancamento/` (verificações), `.github/workflows/deploy.yml`, `hospedagem/` (Cloudflare Pages Functions e cabeçalhos), `carga/` (k6), `supabase/migrations/1701_saude_operacao.sql`, `supabase/seed_producao.sql`.
- **Decisões aplicadas:** D-11 (segredos só nos secrets e no Vault; build só com URL e chave pública), D-12 (Supabase Pro, sa-east-1, só Web), D-13.19 (SMS com limites, captcha, alerta de gasto; WhatsApp comparado antes de 10/12), D-14.1/L-53 (teto 50, 100 só se a carga passar), D-07 e D-14.5 (portões externos), D-08 (Passe desligado).
- **Datas-alvo:** 10/12 projetos Pro e SMS decidido; 12/12 deploy contínuo e domínio; 15/12 carga; 17–19/12 ensaio comprimido; 22/12 congelamento de funcionalidades; 28/12 lembretes no ar; 30/12–01/01 plantão (sorteio em 31/12/2026, à noite).
- **Reconciliação (vale sobre o texto abaixo):** repositório já existe em `https://github.com/V-G-Devs/cota-certa` (privado; CI da F00 nele); interruptores em `config_loteria.flags` (`passe_ligado`, `abacatepay_beta`, `otp_whatsapp`) lidos por `interno.recurso_ligado` (F02); papel de banco da equipe `cota_equipe` (F02); avisos só por `interno.enfileirar_aviso` (F14.1); o sorteio da Virada é em 31/12/2026, e número do concurso e horário são confirmados nesta fase (F17.11); limites iniciais `total_cotas_max` 100, `cota_min_ct` 100, `dezenas_max` 15, `participantes_max` 50; hospedagem Cloudflare Pages com Pages Functions para `/b` e `/v` e painel em `equipe.cotacerta.app` atrás do Cloudflare Access (proposta a confirmar com o Gava); funções com `set search_path = ''`; cenários de teste em `supabase/tests/database/_apoio/F17_cenarios.psql`.

## Global Constraints

- Nenhum valor de segredo em arquivo versionado, log de CI ou comando de `cron.job`. Arquivos deste plano citam só **nomes** de segredos.
- O bundle da Web nunca contém `service_role` nem segredo de Edge.
- Toda migração em produção é precedida por dump verificado (F17.9).
- A flag `abacatepay_beta` (`config_loteria.flags`, F02) só liga em produção com o aceite escrito do AbacatePay registrado; a flag `passe_ligado` fica desligada em 2026 (F17.11).
- Teste de carga e ensaio nunca rodam contra a produção com dados reais; usam `cota-certa-ensaio`.
- Mudanças de configuração em produção só por `propor_configuracao`/`publicar_configuracao` (D-13.17).

## Review Focus

1. Abrir `cotacerta.app/b/FIRMA26` pelo WhatsApp: a prévia mostra nome, valor e contagem; o navegador abre o app na tela C02, não um 404 (teste em F17.6).
2. Atualizar a página em qualquer rota profunda (`/bolao/:id/pessoas`) não dá 404 (teste em F17.6).
3. Pico de 30/12 17:50–18:10 com centenas de bolões fechando no mesmo minuto: `fechar_bolao` e `montar_jogos` terminam para todos antes das 18:10 e as RPCs de conciliação respondem (teste em F17.8).
4. Job do pg_cron falhando em silêncio na noite de 30/12: o painel de saúde acusa em até 5 min (teste em F17.7).
5. Migração ruim em 29/12: volta em menos de 30 min sem perda de pagamentos confirmados (ensaio em F17.9).

---

### Tarefa F17.1: Projetos Supabase Pro em São Paulo

**Files:**
- Create: `docs/lancamento/runbook-projeto-supabase.md`
- Create: `scripts/lancamento/verificar_projeto.sh`

**Interfaces:**
- Consumes: `supabase/config.toml` (F00), lista de extensões usadas (`pg_cron`, `pg_net`, `pgcrypto`, `supabase_vault`).
- Produces:
  - Projetos `cota-certa` e `cota-certa-ensaio`, plano Pro, região `sa-east-1`, computação inicial `Small` (subir para `Medium` se F17.8 pedir).
  - Configuração do Auth registrada no runbook: provedor de telefone ligado (F17.4), MFA TOTP ligado (painel da F15), sessão longa (refresh token sem expiração por inatividade curta; tempo de JWT 1 h), URLs de redirecionamento `https://cotacerta.app/**` e `https://equipe.cotacerta.app/**`.
  - `scripts/lancamento/verificar_projeto.sh <project-ref>`: usa `supabase projects list -o json` e `supabase db remote` (via `psql` com `PGSERVICE`) para conferir região `sa-east-1`, extensões instaladas e `select setting from pg_settings where name = 'timezone'`; sai com código 1 se algo divergir.

- [ ] **Step 1: Escrever a verificação que falha**

`verificar_projeto.sh` com as conferências acima e saída `OK região`, `OK extensões`, `OK fuso`.

- [ ] **Step 2: Rodar e ver falhar**

Run: `scripts/lancamento/verificar_projeto.sh <ref-producao>`
Expected: `FALHA projeto não encontrado` (projeto ainda não criado).

- [ ] **Step 3: Criar os projetos pelo painel seguindo o runbook**

Sem senha do banco no runbook: gerar, guardar no gerenciador de senhas pessoal e configurar `~/.pg_service.conf` local.

- [ ] **Step 4: Rodar e ver passar**

Run: `scripts/lancamento/verificar_projeto.sh <ref-producao> && scripts/lancamento/verificar_projeto.sh <ref-ensaio>`
Expected: três linhas `OK` para cada projeto.

- [ ] **Step 5: Commit**

```bash
git add docs/lancamento/runbook-projeto-supabase.md scripts/lancamento/verificar_projeto.sh
git commit -m "chore(f17): projetos Supabase Pro em sa-east-1 e verificacao"
```

---

### Tarefa F17.2: Migrações e configuração inicial em produção

**Files:**
- Create: `supabase/seed_producao.sql` (só `config_loteria` da Virada 2026, `concurso` da Mega da Virada 2026 com número e horário confirmados no checklist da F17.11 e sorteio em 31/12/2026, e `plano` desligado; nenhum dado de exemplo)
- Create: `scripts/lancamento/fumaca.sql`
- Create: `docs/lancamento/runbook-migracoes.md`

**Interfaces:**
- Consumes: todas as migrações `supabase/migrations/*.sql`; `config_vigente`, `interno.recurso_ligado(p_bolao_id uuid, p_flag text)` (F02; `p_bolao_id = null` lê a config vigente).
- Produces:
  - `fumaca.sql` (roda com `psql -v ON_ERROR_STOP=1`): confere `count(*)` de `config_loteria` = 1, `interno.recurso_ligado(null, 'abacatepay_beta') = false`, `interno.recurso_ligado(null, 'passe_ligado') = false`, concurso da Virada com `sorteio_previsto_em` em 31/12/2026 no fuso `America/Sao_Paulo` (nunca 01/01) e número diferente de 0 (o 0 é só do seed de desenvolvimento), valores padrão de prazo (fechamento 30/12 18:00, máximo 20:00, conciliação 2 h, selo + 4 h, abertura das lotéricas 31/12 08:00, `encerra_apostas_em` e `limite_registro` iguais (padrão 31/12 17:00), `aviso_registro_desde` 31/12 12:00, `alerta_equipe_registro` 31/12 15:00, todos antes de `sorteio_previsto_em` (D-15), `politicas_prazo.encerrar_sem_recebi_dias` = 15, `prazo_repasse_dias` = 5), limites iniciais da reconciliação (`total_cotas_max` 100, `cota_min_ct` 100, `dezenas_max` 15, `participantes_max` 50) ou o valor decidido na F17.8 (L-53), RLS ligado em todas as tabelas de `public` (`select relname from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity` vazio), nenhuma função `security definer` de `interno` com `EXECUTE` para `anon`/`authenticated`, jobs do pg_cron esperados presentes. Imprime `FUMACA OK`.
  - Runbook: `supabase link --project-ref`, dump (F17.9), `supabase db push`, `psql -f supabase/seed_producao.sql` só na primeira vez, `psql -f scripts/lancamento/fumaca.sql`.

- [ ] **Step 1: Escrever `fumaca.sql`, ver falhar com seed de desenvolvimento e passar após seed de produção local**

Run: `COTA_F17_LOCAL=1 bash scripts/testes/lancamento_fumaca_test.sh` (Supabase local descartável e pgpass fora do repositório; ver runbook).
Expected: rejeição `fumaca_concurso` com o concurso 0 do seed de desenvolvimento; `FUMACA OK` depois de `seed_producao.sql` com o fixture exclusivamente local 9999; `TESTES F17 OK` somente após as regressões e o reset final. O fixture não confirma o calendário da CAIXA.

- [ ] **Step 2: Rodar contra o ensaio e ver falhar**

Run: `psql service=cota-certa-ensaio -v ON_ERROR_STOP=1 -f scripts/lancamento/fumaca.sql`
Expected: erro `relation "public.config_loteria" does not exist`.

- [ ] **Step 3: Aplicar no ensaio e na produção pelo runbook**

`supabase db push` em cada projeto; seed de produção nos dois.

- [ ] **Step 4: Rodar e ver passar**

Run: `psql service=cota-certa-ensaio -v ON_ERROR_STOP=1 -f scripts/lancamento/fumaca.sql && psql service=cota-certa -v ON_ERROR_STOP=1 -f scripts/lancamento/fumaca.sql`
Expected: `FUMACA OK` duas vezes.

- [ ] **Step 5: Commit**

```bash
git add supabase/seed_producao.sql scripts/lancamento/fumaca.sql docs/lancamento/runbook-migracoes.md
git commit -m "chore(f17): seed de producao e teste de fumaca das migracoes"
```

---

### Tarefa F17.3: Secrets das Edge Functions, Vault e deploy das funções

**Files:**
- Create: `docs/lancamento/segredos.md` (tabela: nome, onde fica, quem lê, como rotacionar; sem valores)
- Create: `scripts/lancamento/verificar_segredos.sh`

**Interfaces:**
- Consumes: Edge Functions de F05–F16; jobs do pg_cron que leem do Vault (F08, F09, F11, F14, F15.12, F16.9).
- Produces:
  - Secrets das Edge (`supabase secrets set`): `SUPABASE_SERVICE_ROLE_KEY` (já injetado pela plataforma), `URL_WEBHOOK_COTA`, `ABACATEPAY_CHAVE_PUBLICA_HMAC`, `CHAVE_CIFRA_CAMPOS` (campos `*_cifrado`), `CARIMBO_TEMPO_URL` e credencial do carimbo (F10), `RESULTADOS_API_URL` (F11), `TAREFAS_TOKEN`, `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT` (F14.4; mesmos nomes da F14).
  - Vault: `cron_token_servico` (F16.9), `token_tarefas` e `url_funcoes` (F14.4), `cifra_dispositivo` (F14.3) e os demais nomes que as fases leem de `vault.decrypted_secrets` (conferir com `grep -r decrypted_secrets supabase/migrations`).
  - `verificar_segredos.sh <ref>`: `supabase secrets list --project-ref <ref>` contém todos os nomes da tabela; `psql` confere `select name from vault.secrets` com os nomes do Vault; `select count(*) from cron.job where command ~* '(eyJ|Bearer [A-Za-z0-9]|service_role)'` = 0. Imprime `SEGREDOS OK`.
  - Deploy: `supabase functions deploy --project-ref <ref>` de todas as funções; `webhook_cota` com `--no-verify-jwt`.

- [ ] **Step 1: Escrever `verificar_segredos.sh`**

- [ ] **Step 2: Rodar e ver falhar**

Run: `scripts/lancamento/verificar_segredos.sh <ref-ensaio>`
Expected: `FALTA URL_WEBHOOK_COTA` (e os demais).

- [ ] **Step 3: Gravar os segredos e publicar as funções**

Valores digitados no terminal (`supabase secrets set NOME` lê do stdin) ou colados no painel; nunca em arquivo. Gerar `CHAVE_CIFRA_CAMPOS` com `openssl rand -base64 32` direto no comando com pipe.

- [ ] **Step 4: Rodar e ver passar**

Run: `scripts/lancamento/verificar_segredos.sh <ref-ensaio> && scripts/lancamento/verificar_segredos.sh <ref-producao>`
Expected: `SEGREDOS OK` duas vezes.

- [ ] **Step 5: Commit**

```bash
git add docs/lancamento/segredos.md scripts/lancamento/verificar_segredos.sh
git commit -m "chore(f17): inventario de segredos e verificacao sem valores"
```

---

### Tarefa F17.4: Provedor de SMS, captcha, limites e alerta de gasto

Desvios registrados (PGX-245): Supabase CLI 3.x usa `supabase/config.jsonc`;
o aceite exige HTTP 4xx com `over_sms_send_rate_limit`, pois 429 isolado pode
ser limite de IP/projeto/proxy. Configuração hospedada e provas reais seguem
pendentes do Gava conforme `docs/lancamento/sms-e-login.md`.

**Files:**
- Create: `docs/lancamento/sms-e-login.md` (decisão SMS × WhatsApp, configuração, alerta)
- Modify: `supabase/config.jsonc` (`auth.sms`, `auth.captcha`, limites, para o ambiente local espelhar a produção)
- Create: `scripts/lancamento/teste_otp.sh`

**Interfaces:**
- Consumes: tela A03/A04 e `captcha` da F03.
- Produces:
  - Comparação de preço registrada até 10/12 (D-13.19): custo por código no Brasil do SMS (Twilio Verify ou Messaging) e do WhatsApp (Twilio Verify canal WhatsApp ou Meta Cloud API), e se o Supabase Auth suporta o canal WhatsApp com o provedor. Regra: WhatsApp vira padrão com SMS de reserva só se for mais barato **e** suportado; senão SMS.
  - Supabase Auth: provedor configurado (credenciais só no painel do Supabase), captcha ligado (Cloudflare Turnstile ou hCaptcha, chave secreta só no painel; chave pública por `--dart-define=CAPTCHA_SITE_KEY`), limite de envio por hora do projeto, limite por número (60 s entre envios) e por IP; números de teste para carga e ensaio (`auth.sms.test_otp`) **só** no projeto de ensaio.
  - Alerta de gasto no provedor: orçamento mensal e alerta em 50%, 80% e 100% para o e-mail do Gava; limite de países só Brasil (geo-permissions).
  - `teste_otp.sh <ref>`: envia 2 pedidos de código para o mesmo número de teste em menos de 60 s e espera o segundo recusado (HTTP 4xx com `over_sms_send_rate_limit`).

- [ ] **Step 1: Escrever `teste_otp.sh`**

- [ ] **Step 2: Rodar e ver falhar**

Run: `scripts/lancamento/teste_otp.sh <ref-ensaio>`
Expected: `FALHA provedor de telefone desligado`.

- [ ] **Step 3: Configurar provedor, captcha, limites e alerta**

Documentar no `sms-e-login.md` os números (preço, orçamento, limites) e a data da comparação.

- [ ] **Step 4: Rodar e ver passar**

Run: `scripts/lancamento/teste_otp.sh <ref-ensaio>`
Expected: `OK primeiro enviado` e `OK segundo recusado pelo limite`. Conferir manualmente: login real com um celular na produção recebe o código e a sessão persiste depois de fechar o navegador.

- [ ] **Step 5: Commit**

```bash
git add docs/lancamento/sms-e-login.md supabase/config.jsonc scripts/lancamento/teste_otp.sh scripts/testes/teste_otp_test.sh
git commit -m "chore(f17): login por codigo com captcha, limites e alerta de gasto"
```

---

### Tarefa F17.5: Deploy da Web pelo GitHub Actions

Implementacao PGX-263: o deploy fica em `deploy-ensaio.yml` e
`deploy-producao.yml`, sem workflow `deploy.yml` adicional. Contratos atualizados,
fonte unica dos defines/fumaca (secrets via D-17) e pendencias externas:
[runbook de deploy Web](../../../lancamento/deploy-web.md). Esta nota substitui
as referencias abaixo a `deploy.yml` e ao cadastro manual de secrets. O scanner
aceita literais do SDK; rejeita `sb_secret_` com corpo de 20+ caracteres, claim
JSON `role: service_role` e JWT privilegiado decodificado.
Rodada 3: noturno alinhado aos secrets de `producao-leitura`, com regressao
vermelha/verde para todos os workflows. Build app/painel com fixtures e
`BUILD LIMPO` registrado no runbook; portao local bloqueado por permissao
do Deno. Commit pendente por `.git` somente leitura neste ambiente.

**Files:**
- Modify: `.github/workflows/deploy-ensaio.yml` e `.github/workflows/deploy-producao.yml`
- Create: `scripts/lancamento/verificar_build.sh`
- Modify: `app/lib/nucleo/supabase.dart` (ler `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `CAPTCHA_SITE_KEY` por `String.fromEnvironment`; falhar na inicialização se vazias) — só se a F00 não fez assim

**Interfaces:**
- Consumes: `ci.yml` (F00) no repositório existente `https://github.com/V-G-Devs/cota-certa` (privado; reconciliação, item 26); `main.dart` (F00) e `lib/painel/main_painel.dart` (F11.10, F15.6).
- Produces:
  - `deploy-ensaio.yml`: depois do `ci.yml` verde em push na `main`, ou `workflow_dispatch` na main. `deploy-producao.yml`: tag `v*` da main com `ci-ok` verde, ou dispatch dessa tag; aprovacao pelo Environment `producao`. Job `web`: `flutter build web --release --dart-define=SUPABASE_URL=${{ secrets.SUPABASE_URL }} --dart-define=SUPABASE_ANON_KEY=${{ secrets.SUPABASE_ANON_KEY }} --dart-define=CAPTCHA_SITE_KEY=${{ secrets.CAPTCHA_SITE_KEY }} --dart-define=VAPID_PUBLIC_KEY=${{ secrets.VAPID_PUBLIC_KEY }}` (a chave pública VAPID da F14.8 não é segredo); mesmo para o painel com `-t lib/painel/main_painel.dart --output build/painel`; `scripts/lancamento/verificar_build.sh build/web build/painel`; `wrangler pages deploy build/web --project-name cota-certa` (e `cota-certa-equipe`) com `CLOUDFLARE_API_TOKEN` dos secrets. Ambientes do GitHub `ensaio` e `producao` com secrets separados; `producao` exige aprovação manual.
  - `verificar_build.sh`: falha se algum arquivo do build contém `service_role`, `sb_secret_`, um JWT cujo payload decodificado tenha `"role":"service_role"`, ou os nomes `CHAVE_CIFRA_CAMPOS`/`VAPID_PRIVATE_KEY`/`TAREFAS_TOKEN`; imprime `BUILD LIMPO`.

- [ ] **Step 1: Escrever `verificar_build.sh` e um caso que falha**

Run: `mkdir -p /tmp/b && echo 'x="role\":\"service_role"' > /tmp/b/main.dart.js && scripts/lancamento/verificar_build.sh /tmp/b`
Expected: `FALHA segredo no build: /tmp/b/main.dart.js` e código 1.

- [ ] **Step 2: Rodar contra o build real antes do workflow**

Run: `cd app && flutter build web --release --dart-define=SUPABASE_URL=http://127.0.0.1:54321 --dart-define=SUPABASE_ANON_KEY=<anon local> && cd .. && scripts/lancamento/verificar_build.sh app/build/web`
Expected: `BUILD LIMPO`.

- [ ] **Step 3: Estender os workflows de ensaio/producao e sincronizar secrets pelo Infisical**

Secrets no repositório `V-G-Devs/cota-certa` (ambientes `ensaio` e `producao`): `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `CAPTCHA_SITE_KEY`, `VAPID_PUBLIC_KEY`, `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, por ambiente, via Secret Sync do Infisical Cloud proprio (D-17), sem `gh secret set` nem cadastro manual no GitHub.

- [ ] **Step 4: Rodar o workflow e ver passar**

Run: `gh workflow run deploy-ensaio.yml --ref main && gh run watch`
Expected: jobs `web` concluídos com `BUILD LIMPO` no log e URL `*.pages.dev` publicada.

- [ ] **Step 5: Commit**

```bash
git add .github/workflows/deploy-ensaio.yml .github/workflows/deploy-producao.yml scripts/lancamento/build_web.sh scripts/lancamento/verificar_build.sh scripts/lancamento/verificar_build.py
git commit -m "ci(f17): deploy da Web e do painel com dart-define e verificacao de segredos"
```

---

### Tarefa F17.6: Domínio `cotacerta.app` e rotas `/b` e `/v` pela borda

Integracao PGX-263: estender `deploy-ensaio.yml` e `deploy-producao.yml`
para os artefatos da borda; ver [runbook de deploy Web](../../../lancamento/deploy-web.md).

**Files:**
- Create: `hospedagem/functions/b/[codigo].ts`
- Create: `hospedagem/functions/v/[codigo].ts`
- Create: `hospedagem/functions/_metatags.ts`
- Create: `hospedagem/_headers`, `hospedagem/_redirects`
- Test: `hospedagem/functions/_metatags_test.ts`
- Create: `docs/lancamento/runbook-dominio.md`

**Interfaces:**
- Consumes: Edge `gerar_previa_convite` (F05) e prévia da verificação `verificar_cota?formato=previa` (F13.9). Contrato: `GET <SUPABASE_URL>/functions/v1/gerar_previa_convite?codigo=FIRMA26` → `200 {titulo: string, descricao: string, imagem_url: string}` ou `404`; para `/v`, `GET <SUPABASE_URL>/functions/v1/verificar_cota?codigo=<token>&formato=previa` → `200` com o mesmo formato. Se as fases donas fixaram outro formato, adaptar `_metatags.ts`.
- Produces:
  - `export function injetarMetatags(html: string, m: { titulo: string; descricao: string; imagemUrl: string; url: string }): string` — insere `og:title`, `og:description`, `og:image`, `og:url`, `og:type=website`, `twitter:card=summary_large_image` e `<title>` antes de `</head>`, com escape HTML de todos os valores.
  - Pages Functions `b/[codigo]` e `v/[codigo]`: buscam o `index.html` estático (`env.ASSETS.fetch`), pedem a prévia à Edge com timeout de 1,5 s, e devolvem o HTML com metatags; falha ou 404 da prévia → HTML com metatags genéricas ("Cota Certa · bolão entre amigos"), nunca erro. Cabeçalho `Cache-Control: public, max-age=60`.
  - `_redirects`: `/* /index.html 200` (fallback de SPA para rotas profundas). `_headers`: `index.html` e `flutter_service_worker.js` sem cache; `/assets/*` e `*.js` com hash com cache longo; `Content-Security-Policy` com `connect-src` para o domínio do Supabase.
  - DNS: `cotacerta.app` e `www` → Pages `cota-certa`; `equipe.cotacerta.app` → Pages `cota-certa-equipe` com Cloudflare Access (e-mails da equipe) na frente, além do MFA do Supabase.

- [ ] **Step 1: Escrever o teste que falha**

```ts
Deno.test("injeta og:title escapado antes de </head>", () => {
  const out = injetarMetatags("<html><head></head><body></body></html>", { titulo: 'Bolão "da Firma" <2026>', descricao: "28 de 40 cotas reservadas", imagemUrl: "https://x/og.png", url: "https://cotacerta.app/b/FIRMA26" });
  assert(out.includes('<meta property="og:title" content="Bolão &quot;da Firma&quot; &lt;2026&gt;">'));
  assert(out.indexOf("og:title") < out.indexOf("</head>"));
});
Deno.test("prévia indisponível devolve metatags genéricas", async () => { /* fetch da Edge lança -> 'Cota Certa · bolão entre amigos' */ });
Deno.test("prévia não contém telefone nem nome completo", async () => { /* Edge falsa devolve só titulo/descricao/imagem; saída não tem dígitos de telefone */ });
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `deno test hospedagem/functions`
Expected: FAIL com `injetarMetatags` não definida.

- [ ] **Step 3: Implementar as funções e configurar o domínio**

O workflow da F17.5 copia `hospedagem/functions`, `_headers` e `_redirects` para `build/web` antes do `wrangler pages deploy`.

- [ ] **Step 4: Rodar e ver passar**

Run: `deno test hospedagem/functions && curl -s -A "WhatsApp/2.23" https://cotacerta.app/b/TESTE26 | grep -c 'og:title' && curl -s -o /dev/null -w "%{http_code}" https://cotacerta.app/bolao/abc/pessoas`
Expected: `0 failed`, `1` e `200`. Conferir manualmente colando o link num chat de WhatsApp de teste.

- [ ] **Step 5: Commit**

```bash
git add hospedagem docs/lancamento/runbook-dominio.md .github/workflows/deploy.yml
git commit -m "feat(f17): dominio cotacerta.app com previa Open Graph em /b e /v"
```

---

### Tarefa F17.7: Painel de saúde da operação

**Files:**
- Create: `supabase/migrations/1701_saude_operacao.sql`
- Create: `scripts/lancamento/saude.sh` (roda `select interno.saude_operacao()` e formata)
- Create: `supabase/tests/database/_apoio/F17_cenarios.psql` (bolão atrasado e falha de job para os testes)
- Test: `supabase/tests/database/F17_saude.test.sql`

**Interfaces:**
- Consumes: `cron.job`, `cron.job_run_details`; `entrada_webhook` (F16.6); `notificacao` só leitura e `interno.enfileirar_aviso` (F14.1); `bolao`, `equipe_papel` (F02); `ocorrencia` (F15.2).
- Produces:
  - `interno.saude_operacao() returns jsonb` — `EXECUTE` só `cota_equipe` e `service_role`. Campos: `cron_falhas_1h` (execuções `failed` na última hora, por job), `cron_atrasados` (jobs de minuto sem execução bem-sucedida há mais de 5 min), `fechamentos_atrasados` (bolões `aberto` com `fecha_em < now() - 5 min`), `conciliacoes_atrasadas` (`fechado` com `conciliacao_ate < now() - 5 min` sem finalização), `selos_atrasados` (`fechado` com `selo_limite_em < now() - 5 min`), `montados_31_12` (bolões `montado` depois de 31/12 12:00), `webhooks_erro` e `webhooks_quarentena`, `avisos_atrasados` (`notificacao` pendente há mais de 10 min), `ocorrencias_criticas_abertas`. Campo `ok` = todos zerados.
  - Job `alerta_saude` a cada 5 min: se `ok = false`, abre `interno.abrir_ocorrencia_sistema(null, 'alerta_montado' ou 'financeira', 'critica', <resumo>)` uma vez por tipo enquanto aberta, e avisa cada perfil com `equipe_papel` vigente por `interno.enfileirar_aviso(perfil, 'alerta_saude', null, 'saude:<tipo>:<AAAA-MM-DD-HH>')` (tipo novo `alerta_saude` em `modelo_aviso` nesta migração; sai como notificação do navegador da F14).

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
\ir _apoio/F17_cenarios.psql
select plan(4);
select is((interno.saude_operacao()->>'ok')::bool, true, 'banco limpo está ok');
-- arrange: bolão aberto com fecha_em = now() - interval '10 min'
select is((interno.saude_operacao()->>'fechamentos_atrasados')::int, 1);
select is((interno.saude_operacao()->>'ok')::bool, false);
-- arrange: falha registrada em cron.job_run_details para 'fechar_boloes'
select ok((interno.saude_operacao()->'cron_falhas_1h') ? 'fechar_boloes');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function interno.saude_operacao() does not exist`.

- [ ] **Step 3: Implementar a função, o job e o script**

Nomes de jobs lidos de `cron.job`; não fixar a lista no código além do filtro "roda a cada minuto".

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1701_saude_operacao.sql supabase/tests/database/_apoio/F17_cenarios.psql supabase/tests/database/F17_saude.test.sql scripts/lancamento/saude.sh
git commit -m "feat(f17): saude_operacao e alerta a cada 5 minutos"
```

---

### Tarefa F17.8: Teste de carga do pico de 30/12

**Files:**
- Create: `carga/preparar_carga.sql` (gera N bolões no projeto de ensaio com `fecha_em` no mesmo minuto)
- Create: `carga/pico_30_12.js` (k6)
- Create: `docs/lancamento/resultado-carga.md`

**Interfaces:**
- Consumes: projeto `cota-certa-ensaio` com números de teste do Auth (F17.4); RPCs `obter_convite`, `reservar_cotas`, `informar_pagamento`, `conciliar_pagamentos_manuais`, `ler_painel`, `ler_transparencia`; Edge `verificar_lista`; jobs de fechamento e montagem (F08).
- Produces:
  - `preparar_carga.sql` com variáveis `:boloes` (padrão 500), `:cotas` (40 e, numa segunda rodada, 100), `:fecha_em`.
  - Cenários k6 (taxas de chegada, `ramping-arrival-rate`):
    - `convite_e_reserva`: 17:00–17:55, 2.000 usuários virtuais abrindo `/b/:codigo` (estático + prévia) e reservando;
    - `conciliacao`: 500 organizadores marcando pagos em lote a cada 30 s entre 17:30 e 20:00;
    - `fechamento`: os 500 bolões com `fecha_em` às 18:00, observando `bolao.estado` até todos `fechado` com candidata;
    - `leitura`: 3.000 usuários virtuais em `ler_painel`/`ler_transparencia` e `/v/:codigo` entre 18:00 e 18:30.
  - Limites (`thresholds`): RPCs p95 < 800 ms e p99 < 2 s; erros HTTP < 0,5%; zero 5xx em `reservar_cotas`; todos os 500 bolões `fechado` com candidata até 18:05 (medido por `carga/preparar_carga.sql` em modo verificação); nenhuma cota vendida duas vezes (`select count(*) from cota group by bolao_id, numero having count(*) > 1` vazio).
  - Decisão do teto (L-53): se a rodada com 100 cotas passa em todos os limites, manter `total_cotas_max` 100 (limite inicial da reconciliação, item 24); senão propor `total_cotas_max` 50 por `propor_configuracao`/`publicar_configuracao`. Registrar em `resultado-carga.md` com os números.

- [ ] **Step 1: Escrever o script k6 com os limites e rodar num tamanho pequeno**

Run: `k6 run -e BOLOES=10 -e BASE=https://<ensaio>.pages.dev carga/pico_30_12.js`
Expected: os limites passam (aquecimento do script).

- [ ] **Step 2: Rodar no tamanho alvo e ver o resultado**

Run: `psql service=cota-certa-ensaio -v boloes=500 -v cotas=40 -f carga/preparar_carga.sql && k6 run -e BOLOES=500 carga/pico_30_12.js`
Expected esperado no primeiro ensaio: pode falhar algum limite; anotar qual.

- [ ] **Step 3: Corrigir os gargalos**

Opções na ordem: índices que faltam (ver `pg_stat_statements`), lotes menores no job de fechamento, subir a computação para `Medium`. Cada correção de código entra como tarefa na fase dona.

- [ ] **Step 4: Rodar de novo e ver passar**

Run: `k6 run -e BOLOES=500 carga/pico_30_12.js`
Expected: `✓` em todos os `thresholds` e verificação de fechamento `500 de 500 fechados até 18:05`. Repetir com `cotas=100` para a decisão do teto.

- [ ] **Step 5: Commit**

```bash
git add carga docs/lancamento/resultado-carga.md
git commit -m "test(f17): teste de carga do pico de 30/12 e decisao do teto de cotas"
```

---

### Tarefa F17.9: Backup, restauração testada e plano de rollback

Desvios registrados (PGX-376): o dump inclui também o esquema `auth`, com dados só
de `users`, `identities` e `mfa_factors` (lista branca por `--exclude-table-data` das
demais tabelas do `auth` da origem; `-t` anularia os `-n`), pois `public.perfil`
referencia `auth.users`; o arquivo cifrado é
`AAAA-MM-DD-HHMM.dump.age` (só `age`, sem `gpg`). `restaurar_local.sh` gera o SQL
dos dados em arquivo antes do reset e restaura só dados (`--data-only`) após
`db reset --no-seed`, com `TRUNCATE` e
`session_replication_role = replica` numa transação, e confere a cadeia de
auditoria. Sem `age` na máquina, a integração usa `COTA_DUMP_SEM_CIFRA_TESTE=1`
(aceito só no service `local`). Ver `docs/lancamento/rollback.md`.

**Files:**
- Create: `scripts/lancamento/dump.sh`
- Create: `scripts/lancamento/restaurar_local.sh`
- Create: `docs/lancamento/rollback.md`

**Interfaces:**
- Consumes: `fumaca.sql` (F17.2); deploys do Cloudflare Pages (F17.5); tags git.
- Produces:
  - `dump.sh <service>`: `pg_dump -Fc` do esquema `public` e `interno` (dados e estrutura) para um diretório **fora do repositório** (`~/cota-certa-backups/AAAA-MM-DD-HHMM.dump`), cifrado com `age` ou `gpg` para a chave pública do Gava, e `pg_restore --list` para conferir que abre.
  - `restaurar_local.sh <arquivo>`: `supabase db reset` local sem seed, `pg_restore` e `fumaca.sql`; imprime `RESTAURACAO OK`.
  - `rollback.md`, por camada:
    - Web: `wrangler pages deployment list` e promover o deploy anterior (menos de 2 min).
    - Edge Functions: `git checkout <tag-anterior> -- supabase/functions/<nome> && supabase functions deploy <nome>`.
    - Banco: só correção para frente (nova migração); restauração do backup diário do Pro ou do dump só se houver perda de dados, porque restaurar descarta pagamentos confirmados depois do ponto. Antes de restaurar: exportar `evento_auditoria`, `pagamento` e `ajuste_cota` posteriores ao ponto para reaplicar à mão.
    - Configuração: nova versão por `propor_configuracao`/`publicar_configuracao` com os valores anteriores.
    - Tags: `git tag lancamento-AAAAMMDD-HHMM` a cada deploy de produção.
  - Congelamento: depois de 22/12, só correções; depois de 29/12 12:00, nenhuma migração sem as duas pessoas da equipe.

- [ ] **Step 1: Escrever os scripts**

- [ ] **Step 2: Rodar a restauração sem dump e ver falhar**

Run: `scripts/lancamento/restaurar_local.sh /nao/existe.dump`
Expected: `FALHA arquivo inexistente`.

- [ ] **Step 3: Gerar dump do ensaio e restaurar no local**

Run: `scripts/lancamento/dump.sh cota-certa-ensaio && scripts/lancamento/restaurar_local.sh ~/cota-certa-backups/<ultimo>.dump`

- [ ] **Step 4: Ver passar e cronometrar**

Expected: `RESTAURACAO OK`. Ensaiar também o rollback da Web promovendo um deploy anterior no ensaio. Anotar os tempos no `rollback.md`.

- [ ] **Step 5: Commit**

```bash
git add scripts/lancamento/dump.sh scripts/lancamento/restaurar_local.sh docs/lancamento/rollback.md
git commit -m "chore(f17): backup cifrado fora do repositorio, restauracao testada e rollback"
```

---

### Tarefa F17.10: Ensaio geral ponta a ponta (30/12 a 01/01 comprimido) e plantão

**Files:**
- Create: `docs/lancamento/ensaio-geral.md` (roteiro com caixas de verificação e resultado)
- Create: `docs/lancamento/plantao-virada.md` (escala e roteiro de 30/12 08:00 a 02/01)
- Create: `carga/preparar_ensaio.sql`

**Interfaces:**
- Consumes: todas as telas A–G e X da 1ª versão; `propor_configuracao`/`publicar_configuracao` (F15) para comprimir prazos no projeto de ensaio; X09 (F11) com duas pessoas; `saude_operacao` (F17.7).
- Produces:
  - `preparar_ensaio.sql`: no projeto `cota-certa-ensaio`, concurso fictício `9999` com `sorteio_previsto_em` no dia seguinte ao ensaio, e nova versão de configuração com conciliação de 30 min e selo limite + 60 min (só no ensaio).
  - Roteiro do ensaio (em celulares reais, Android e iPhone, pelo navegador do WhatsApp), com um bolão `ENSAIO26` de 10 cotas e 4 pessoas: criar e publicar (B01–B06); convite e prévia no WhatsApp (C01–C02); reservas e login por código (C03, A04); Pix simples e "Já paguei" (D01); conciliação (D03); uma pessoa sem pagar; fechamento automático; X14 dentro do prazo e um Pix depois do prazo (X15); E02 com "Selo automático às HH:MM"; deixar o selo automático acontecer; verificação pública e "Refaça o sorteio" (F05) num aparelho sem conta; folha e PDF (E04–E06); registro com um jogo não registrado (X17) e devolução proporcional; fotos de bilhetes de papel (F03) pela câmera e pela galeria; resultado manual X09 com duas pessoas; conferência (G02); rateio com líquido informado (G03); repasses e "Recebi" (G04–G05); encerramento (G06); denúncia X20 e triagem X06; suspensão e revogação pelo SQL; avisos do navegador e mensagens prontas. Cada passo com resultado esperado, horário e quem fez.
  - Segundo ensaio na produção, em 28/12, com um bolão real pequeno da equipe no concurso da Virada (canário), cancelado com devolução depois de validar até o selo (D-13.3).
  - `plantao-virada.md`: escala de duas pessoas; checagens de `scripts/lancamento/saude.sh` em 30/12 17:45, 18:05, 20:05, 22:05, 31/12 08:00, 12:00 (aviso de registro pendente), 15:00 (alerta à equipe), 17:00 (encerramento das apostas e limite do registro), 20:00 (sorteio) e depois do resultado (horários da configuração, D-15); quem confirma o resultado manual (X09) se a API falhar; contatos (Supabase suporte Pro, provedor de SMS, AbacatePay); critérios para acionar o rollback.

- [ ] **Step 1: Escrever o roteiro com todos os passos e resultados esperados**

- [ ] **Step 2: Rodar o ensaio no projeto de ensaio**

Run: `psql service=cota-certa-ensaio -f carga/preparar_ensaio.sql` e seguir o roteiro.
Expected na primeira passada: anotar cada falha como issue na fase dona.

- [ ] **Step 3: Corrigir e repetir até o roteiro passar inteiro**

- [ ] **Step 4: Ver passar**

Expected: todas as caixas do `ensaio-geral.md` marcadas, `scripts/lancamento/saude.sh` com `ok: true` no fim, cadeia de auditoria do `ENSAIO26` verificável (`select public.verificar_cadeia(...)` = `true`), e o canário de 28/12 selado em produção.

- [ ] **Step 5: Commit**

```bash
git add docs/lancamento/ensaio-geral.md docs/lancamento/plantao-virada.md carga/preparar_ensaio.sql
git commit -m "test(f17): ensaio geral ponta a ponta e roteiro do plantao da Virada"
```

---

### Tarefa F17.11: Checklist de confirmações externas e portão de lançamento

**Files:**
- Create: `docs/lancamento/checklist-confirmacoes.md`
- Create: `scripts/lancamento/portao.sql`

**Interfaces:**
- Consumes: `interno.recurso_ligado` (F02) e as flags de `config_loteria.flags`; `fumaca.sql` (F17.2); resultados de F17.4, F17.8, F17.9, F17.10.
- Produces:
  - Checklist com responsável, prazo, situação e evidência (arquivo ou e-mail citado, guardado fora do repositório quando tiver dado pessoal):
    - Preço do código por SMS × WhatsApp e suporte do Supabase Auth — até 10/12 (D-13.19, L-83).
    - Aceite escrito do AbacatePay para o modo automático e confirmação sobre permissões da chave e valor mínimo — sem ele, `abacatepay_beta` fica desligado (D-07, L-04, L-54).
    - Advogado LGPD: termos de uso e privacidade, X03, papéis (organizador controlador), retenção, prazos de exclusão e exportação (30/15/7 dias), texto da denúncia (D-14.5, L-63, L-65, L-66, L-67).
    - Contador: IR no rateio (líquido informado, estimativa de 30%), sem bloquear o app (D-13.25, D-14.5).
    - Supabase Pro ativo com cobrança e alerta de gasto; Cloudflare e domínio renovados até 2027.
    - Número do concurso da Mega da Virada 2026 e horário do sorteio em 31/12/2026, conferidos na fonte oficial da CAIXA e gravados no `seed_producao.sql` (reconciliação, item 17; o seed de desenvolvimento usa número 0 e 31/12 20:00); junto, o encerramento das apostas (`encerra_apostas_em`, padrão 31/12 17:00) e os horários de 31/12 em `politicas_prazo` (`aviso_registro_desde` 12:00, `alerta_equipe_registro` 15:00, `limite_registro` = encerramento das apostas), conferidos no calendário oficial (D-15, reconciliação, item 27).
    - Hospedagem: Cloudflare Pages com Pages Functions para `/b` e `/v` e painel `equipe.cotacerta.app` atrás do Cloudflare Access, confirmada pelo Gava (reconciliação, item 25).
    - Carga (F17.8), restauração (F17.9) e ensaio (F17.10) concluídos.
  - `portao.sql`: falha (`raise exception`) se `interno.recurso_ligado(null, 'passe_ligado')`; falha se `interno.recurso_ligado(null, 'abacatepay_beta')` e a variável `-v aceite_abacatepay=sim` não foi passada; roda as conferências de `fumaca.sql`; imprime `PORTAO ABERTO`.

- [ ] **Step 1: Escrever `portao.sql`**

- [ ] **Step 2: Rodar com o beta ligado no ensaio sem aceite e ver falhar**

Run: `psql service=cota-certa-ensaio -v ON_ERROR_STOP=1 -f scripts/lancamento/portao.sql`
Expected (com `abacatepay_beta` ligado no ensaio): `ERROR: abacatepay_beta ligado sem aceite registrado`.

- [ ] **Step 3: Preencher o checklist com as evidências**

- [ ] Gava: ao publicar uma nova configuração (inclusive F17.8/L-53), atualizar
  `scripts/lancamento/fumaca.sql` junto: retirar o contrato de bootstrap
  `count(config_loteria) = 1`/`versao = 1`, validar a configuração vigente e os
  limites aprovados, e testar versões históricas e a referência do concurso.
  Antes de abrir o portão, executar
  `COTA_F17_LOCAL=1 bash scripts/testes/lancamento_fumaca_test.sh`,
  `supabase db lint` e `supabase test db`; depois, no ambiente autorizado,
  `psql service=cota-certa -v ON_ERROR_STOP=1 -f scripts/lancamento/fumaca.sql`.
  Pendência da F17.11: a fumaça atual só cobre o bootstrap v1 (PGX-222, rodada 2).

- [ ] **Step 4: Rodar na produção e ver passar**

Run: `psql service=cota-certa -v ON_ERROR_STOP=1 -f scripts/lancamento/portao.sql`
Expected: `PORTAO ABERTO`, e todas as linhas do checklist com situação "confirmado" ou "regra provisória aceita pelo Gava" com data.

- [ ] **Step 5: Commit**

```bash
git add docs/lancamento/checklist-confirmacoes.md scripts/lancamento/portao.sql
git commit -m "chore(f17): checklist de confirmacoes externas e portao de lancamento"
```

---

## Critério de pronto da fase

- `scripts/lancamento/verificar_projeto.sh`, `verificar_segredos.sh` e `fumaca.sql` → `OK`, `SEGREDOS OK` e `FUMACA OK` na produção.
- `gh run list --workflow deploy-producao.yml` mostra o último deploy de produção verde com `BUILD LIMPO` no log.
- `curl -s -A "WhatsApp/2.23" https://cotacerta.app/b/<codigo-canario>` contém `og:title` com o nome do bolão; `https://cotacerta.app/bolao/x/pessoas` responde `200`.
- `docs/lancamento/resultado-carga.md` registra todos os `thresholds` aprovados e a decisão do teto (50 ou 100).
- `restaurar_local.sh` → `RESTAURACAO OK` com dump de produção de até 24 h.
- `ensaio-geral.md` com todas as caixas marcadas; canário de 28/12 selado e cancelado com devolução registrada.
- `portao.sql` → `PORTAO ABERTO` na produção; checklist completo.

## Riscos e pontos de atenção

- **Hospedagem da Web:** o 01/02 não fixam onde a Web estática fica. Este plano usa Cloudflare Pages (gratuito para uso comercial, borda no Brasil, Pages Functions para `/b` e `/v`). Se o Gava preferir outro (Vercel, Netlify, Firebase Hosting), mudam F17.5 e F17.6; o restante não.
- **Contrato de `gerar_previa_convite`:** assumido como JSON com `titulo`, `descricao`, `imagem_url`. Se a F05 devolver HTML pronto, a Pages Function só repassa o `<head>` dela.
- **Prazos curtos:** Pro e SMS até 10/12; se o SMS atrasar, não há login, e nada mais funciona. Fazer F17.4 primeiro entre as tarefas manuais.
- **Números de teste do Auth** só no projeto de ensaio; esquecê-los na produção abre login sem SMS.
- **Logins da equipe pelo pooler (F15):** conferir em produção que `session_user` chega com o login próprio na porta de sessão; senão `decidir_suspensao` e `publicar_configuracao` não identificam o operador.
- **Custo:** dois projetos Pro durante dezembro (cerca de US$ 50 + computação); pausar ou apagar o de ensaio depois de 02/01.
- **Sem confirmação do advogado até o lançamento**, os textos de X03, X04 e X20 saem como regra provisória (D-14.5); registrar no checklist que o Gava aceitou esse risco.
