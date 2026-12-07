# F16 — AbacatePay (beta): plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** permitir, atrás de configuração e só para organizadores habilitados, que o Pix da cota seja uma cobrança na conta AbacatePay do próprio organizador, confirmada por webhook verificado e por reconciliação, sem tocar no caminho crítico do modo simples.

**Architecture:** a chave de API do organizador só trafega até a Edge `conectar_abacatepay` e fica cifrada no Supabase Vault; a tabela `conexao_abacatepay` guarda só a referência. A Edge `gerar_pix_cota` (F06) ganha o ramo automático, que cria a cobrança com a chave do organizador. A Edge `webhook_cota` verifica `webhookSecret` da URL e a assinatura HMAC sobre os bytes crus, persiste em `entrada_webhook` (idempotente), responde 200 e processa: reconsulta a cobrança no AbacatePay e só então chama `aplicar_pagamento_verificado`. Um job pg_cron chama `reconciliar_cobrancas` para cobranças sem webhook e envelopes com erro. O Passe (D-08) entra só como modelo de dados e chave de configuração desligada.

**Tech Stack:** Postgres (pgTAP, Vault, pg_cron, pg_net), Deno 2 (Edge Functions, `deno test`, Web Crypto HMAC), Flutter Web.

**Spec:** `docs/fluxo/01-backend.md` §5 "Pix de cotas e conciliação" (itens 1–7), §4 (linhas `conectar_abacatepay`, `gerar_pix_cota`, `webhook_cota`), §6 (Reconciliar Pix e compras), §7; `docs/fluxo/03-passo-a-passo.md` Etapa 1 (automático), Etapa 4 (passos 1–4 e casos de borda); `docs/fluxo/02-frontend.md` B03, B04, D02, D04; `docs/fluxo/04-fluxos-de-apoio.md` fluxo 4 (Passe, só modelo). Documentação oficial do AbacatePay (API v2): `POST /v2/transparents/create`, `GET /v2/transparents/check`, `POST /v2/webhooks/create`, evento `transparent.completed`, permissões de chave (`TRANSPARENT:CREATE`, `TRANSPARENT:READ`, `WEBHOOK:CREATE`, `WEBHOOK:DELETE`; proibidas `WITHDRAW:*`, `REFUND:CREATE`, `SUB_ACCOUNT:WITHDRAW`), segurança de webhook (`webhookSecret` na query + `X-Webhook-Signature` = HMAC-SHA256 base64 do corpo cru com a chave pública publicada na documentação).

## Cabeçalho da fase

- **Objetivo:** modo automático em beta (D-07), desligado por padrão, mais o modelo de dados do Passe desligado (D-08).
- **Depende de:** F06 (`pagamento`, `pagamento_cota`, `gerar_pix_cota`, `preparar_pagamento`, D01, D03), F02 (`config_loteria`, `registrar_evento`, `executar_idempotente`), F04 (B03, `criar_bolao`, `editar_rascunho`, `chave_pix_historico`), F08 (`conciliacao_ate`, `finalizar_conciliacao`), F14.1 (`interno.enfileirar_aviso`), F02 (`config_loteria.flags`, `interno.recurso_ligado(p_bolao_id uuid, p_flag text)`, papel `cota_equipe`), F15.1 e F15.2 (`operador_sql`, `interno.registrar_auditoria_equipe`, `interno.abrir_ocorrencia_sistema`).
- **Entrega:** migrações `1601`–`1610`, `_shared/infra/abacatepay.ts` com fake, Edges `conectar_abacatepay`, `desconectar_abacatepay`, `webhook_cota`, `reconciliar_cobrancas` e ramo automático de `gerar_pix_cota`, telas B04, D02 e D04, opção "Automático" em B03 atrás da chave.
- **Decisões aplicadas:** D-07 (beta, depende de aceite escrito), D-08 (Passe desligado), D-11 (Vault), D-13.27 (troca de chave sem pausa), D-13.28 (aviso do nome do recebedor), D-14.1 (Pix de teste R$ 0,01 pago pelo próprio organizador; L-06 pago fora do prazo; L-75 vale o evento autenticado recebido antes de `conciliacao_ate`), D-14.5 (L-04 chave sem saque: provisória; L-05 taxa; L-07 valor menor).
- **Telas:** B04 (`/config/abacatepay`), D02 (`/bolao/:id/pix/:reservaId` no modo automático), D04 (`/bolao/:id/pessoas` no modo automático), B03 (opção Automático).
- **Reconciliação (vale sobre o texto abaixo):** interruptores em `config_loteria.flags` lidos por `interno.recurso_ligado` (F02), sem coluna `recursos`; `cota_equipe` (F02) é o papel de banco da equipe; avisos só por `interno.enfileirar_aviso` (F14.1); funções `security definer` com `set search_path = ''`, e `ler_minha_conexao_abacatepay` e `meus_recursos` com o comentário `rpc:autenticado`; cenários de teste em `supabase/tests/database/_apoio/F16_cenarios.psql` (esquema `testes`); B04 é tela desta fase.

## Global Constraints

- Tudo atrás da flag `abacatepay_beta` de `config_loteria.flags` (lida por `interno.recurso_ligado`, F02) **e** organizador em `beta_abacatepay`. Com a chave desligada, nenhuma tela, rota ou RPC do automático responde (erro `recurso_desligado`), e o modo simples não muda em nada.
- A chave do organizador nunca é registrada em log, nunca volta ao cliente, nunca fica em tabela comum: só no Vault (D-11).
- O app não afirma "sem permissão de saque" como fato verificado: a API não expõe as permissões da chave; vale a declaração do organizador e o texto diz "Você declarou que esta chave não tem permissão de saque" (L-04, D-14.5).
- Webhook: rejeitar com 401 antes de qualquer `JSON.parse`; comparação em tempo constante; persistir antes de responder 200.
- Nunca confirmar cota só pelo webhook: reconsultar `GET /v2/transparents/check` com a chave do organizador e exigir `PAID`, valor igual e id igual.
- Taxa do AbacatePay nunca somada à cota (L-05).
- Dinheiro em centavos inteiros; nenhuma palavra "checkout" ou "compre" na interface.

## Review Focus

1. Webhook chega depois de `conciliacao_ate`: não confirma a cota; vira ocorrência `financeira` e `ajuste_cota` de devolução pendente (teste em F16.8).
2. Webhook repetido com mesmo `id` e corpo diferente: quarentena e ocorrência, sem efeito no pagamento (teste em F16.6).
3. Resposta da criação da cobrança perdida por timeout: a nova tentativa encontra a cobrança pela referência local antes de criar outra (teste em F16.5).
4. Organizador desconecta com cobranças em aberto: cobranças antigas continuam reconciliáveis com a chave guardada até vencerem; novas reservas caem no modo simples ou recebem erro claro (teste em F16.4).
5. AbacatePay fora do ar: D02 mostra "Verificando pagamento…" e orienta falar com o organizador; reconciliação com backoff; nenhuma cota confirmada sem consulta (teste em F16.9).

---

### Tarefa F16.1: Beta fechado do AbacatePay e modelo do Passe desligado

**Files:**
- Create: `supabase/migrations/1601_beta_e_passe.sql`
- Create: `supabase/tests/database/_apoio/F16_cenarios.psql` (perfis `carlos`, `bruno`, bolão `FIRMA26`, conexão e pagamentos de exemplo usados nos testes da F16)
- Modify: `supabase/seed.sql` (plano `passe-2026` v1; as flags já vêm desligadas no seed da F02)
- Test: `supabase/tests/database/F16_beta.test.sql`

**Interfaces:**
- Consumes (F02, **não recriar**): `config_loteria.flags` (`passe_ligado`, `abacatepay_beta`, `otp_whatsapp`, todas `false` no seed); `interno.recurso_ligado(p_bolao_id uuid, p_flag text) returns boolean` — com `p_bolao_id = null` lê a config vigente (uso desta fase para o interruptor global; a F02 aceita `null` — reconciliação, item 29); `config_vigente` (F02); `operador_sql`, `interno.registrar_auditoria_equipe` (F15.1); `propor_configuracao`/`publicar_configuracao` (F15.9, F15.10).
- Produces:
  - Tabela `public.beta_abacatepay(perfil_id uuid pk, habilitado_por uuid, habilitado_em timestamptz, revogado_em timestamptz null, motivo text)`.
  - `interno.habilitar_beta_abacatepay(p_perfil_id uuid, p_habilitar boolean, p_motivo text) returns void` — `EXECUTE` só `cota_equipe`, operador com papel `configuracao` (`operador_sql('configuracao')`); audita `beta_abacatepay_alterado`.
  - `public.no_beta_abacatepay(p_perfil_id uuid) returns boolean` = `interno.recurso_ligado(null, 'abacatepay_beta')` **e** perfil habilitado e não revogado.
  - Tabelas `public.plano` e `public.compra` com as colunas do 01 §2 (estado de `compra` com `check (estado in ('iniciada','pendente','aprovada','recusada','cancelada','expirada','estornada','pendente_organizador'))`), RLS ligado, sem nenhuma RPC de escrita nesta fase. Seed: plano `passe-2026` versão 1, `preco_ct` 990, `teto_participantes` 3 (valores do quadro do plano, só ilustrativos enquanto `flags.passe_ligado = false`).
  - Nenhuma coluna nova em `config_loteria` (a antiga `config_loteria.recursos` foi removida pela reconciliação, item 6).

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
\ir _apoio/F16_cenarios.psql
select plan(6);
select is(interno.recurso_ligado(null, 'abacatepay_beta'), false, 'beta desligado no seed');
select is(interno.recurso_ligado(null, 'passe_ligado'), false, 'Passe desligado (D-08)');
select is(public.no_beta_abacatepay(:'carlos'), false, 'sem recurso, ninguém está no beta');
-- liga a flag por proposta+publicação (dois operadores) e habilita :carlos
select is(interno.recurso_ligado(null, 'abacatepay_beta'), true, 'flag ligada pela configuração');
select is(public.no_beta_abacatepay(:'carlos'), true);
select lives_ok($$select public.criar_bolao(...)$$, 'Passe desligado não bloqueia criar_bolao');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.no_beta_abacatepay(uuid) does not exist`.

- [ ] **Step 3: Implementar `1601_beta_e_passe.sql`, os cenários e o seed**

Ligar e desligar a flag é sempre por `propor_configuracao('megasena', v, '{"flags": {"passe_ligado": false, "abacatepay_beta": true, "otp_whatsapp": false}}', …)` + `publicar_configuracao` (D-13.17); mudança em `flags` é sensível (F15.9). Funções com `set search_path = ''`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1601_beta_e_passe.sql supabase/seed.sql supabase/tests/database/_apoio/F16_cenarios.psql supabase/tests/database/F16_beta.test.sql
git commit -m "feat(f16): beta fechado do AbacatePay sobre flags e modelo do Passe desligado"
```

---

### Tarefa F16.2: `conexao_abacatepay` e segredos no Vault

**Files:**
- Create: `supabase/migrations/1602_conexao_abacatepay.sql`
- Test: `supabase/tests/database/F16_conexao.test.sql`

**Interfaces:**
- Consumes: `vault.create_secret`, `vault.update_secret`, `vault.decrypted_secrets` (Supabase Vault); `registrar_evento` (F02); `no_beta_abacatepay` (F16.1).
- Produces:
  - Tabela `public.conexao_abacatepay(id uuid pk, organizador_id uuid, ambiente text check (ambiente in ('producao','dev')), conta_ref text null, segredo_ref uuid not null, webhook_ref text null, webhook_segredo_ref uuid not null, saque_declarado_ausente bool not null, taxa_politica text check (taxa_politica in ('organizador','orcamento')), status text check (status in ('testando','ativa','desconectada','erro')), criada_em, ativada_em null, desconectada_em null, unique (organizador_id, ambiente) where status in ('testando','ativa'))`.
  - `interno.guardar_conexao_abacatepay(p_organizador_id uuid, p_ambiente text, p_chave text, p_webhook_segredo text, p_saque_declarado_ausente boolean, p_taxa_politica text) returns uuid` — `EXECUTE` só `service_role`; grava a chave e o segredo do webhook com `vault.create_secret(valor, 'abacatepay:'||conexao_id||':chave')`; status `testando`. Erros: `recurso_desligado` (fora do beta), `declaracao_saque_obrigatoria`.
  - `interno.ler_segredos_conexao(p_conexao_id uuid) returns table(chave text, webhook_segredo text)` — `EXECUTE` só `service_role`.
  - `interno.ativar_conexao_abacatepay(p_conexao_id uuid, p_conta_ref text, p_webhook_ref text) returns void` — `testando → ativa`, evento privado `abacatepay_conectado`.
  - `interno.desconectar_conexao_abacatepay(p_conexao_id uuid, p_motivo text) returns int` (nº de cobranças abertas mantidas) — `ativa → desconectada`; **não** apaga os segredos enquanto houver `pagamento` com `cobranca_ref` desta conexão e estado `aguardando`/`verificando`; evento `abacatepay_desconectado`.
  - `public.ler_minha_conexao_abacatepay() returns table(status text, ambiente text, saque_declarado_ausente bool, taxa_politica text, ativada_em timestamptz)` — só o próprio organizador; nunca a chave.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(6);
-- arrange: recurso ligado e :carlos no beta
select isnt(interno.guardar_conexao_abacatepay(:'carlos','dev','abc_dev_chave_falsa','seg_falso', true, 'organizador'), null);
select is((select count(*) from public.conexao_abacatepay where segredo_ref is not null), 1::bigint);
select ok((select row_to_json(c)::text from public.conexao_abacatepay c) !~ 'abc_dev_chave_falsa', 'chave fora da tabela');
select is((select chave from interno.ler_segredos_conexao((select id from public.conexao_abacatepay))), 'abc_dev_chave_falsa');
set local role authenticated; -- como :carlos
select throws_ok($$select * from interno.ler_segredos_conexao(gen_random_uuid())$$, '42501');
select is((select status from public.ler_minha_conexao_abacatepay()), 'testando');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function interno.guardar_conexao_abacatepay(...) does not exist`.

- [ ] **Step 3: Implementar `1602_conexao_abacatepay.sql`**

`conexao_abacatepay` fora da publicação `supabase_realtime` (01 §7). RLS ligado, sem leitura direta.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1602_conexao_abacatepay.sql supabase/tests/database/F16_conexao.test.sql
git commit -m "feat(f16): conexao_abacatepay com chave e segredo do webhook no Vault"
```

---

### Tarefa F16.3: Cliente AbacatePay e verificação de webhook (TS puro + fake)

**Files:**
- Create: `supabase/functions/_shared/infra/abacatepay.ts`
- Create: `supabase/functions/_shared/infra/abacatepay_falso.ts`
- Create: `supabase/functions/_shared/infra/webhook_abacatepay.ts`
- Test: `supabase/functions/_shared/infra/abacatepay_test.ts`, `supabase/functions/_shared/infra/webhook_abacatepay_test.ts`

**Interfaces:**
- Consumes: `fetch`, Web Crypto (`crypto.subtle.importKey`, `sign` HMAC SHA-256).
- Produces:
  - `type CobrancaPix = { id: string; valorCt: number; status: "PENDING" | "PAID" | "EXPIRED" | "CANCELLED"; brCode: string; brCodeBase64: string; expiraEm: string; taxaCt: number; metadata: Record<string, string> }`
  - `interface ClienteAbacatePay { criarCobrancaPix(e: { valorCt: number; descricao: string; expiraEmSegundos: number; referencia: string }): Promise<CobrancaPix>; consultarCobranca(id: string): Promise<CobrancaPix>; listarCobrancas(filtro: { referencia?: string }): Promise<CobrancaPix[]>; criarWebhook(e: { nome: string; endpoint: string; segredo: string; eventos: string[] }): Promise<{ id: string }>; removerWebhook(id: string): Promise<void>; }`
  - `function criarClienteAbacatePay(chave: string, base = "https://api.abacatepay.com/v2", f = fetch): ClienteAbacatePay` — `Authorization: Bearer <chave>`; `metadata.referencia` = id local do `pagamento`; erros HTTP viram `ErroAbacatePay(codigo: "indisponivel" | "nao_autorizado" | "sem_permissao" | "invalido", status: number)`; nunca inclui a chave em mensagens de erro.
  - `class ClienteAbacatePayFalso implements ClienteAbacatePay` (estado em memória, simula `PAID`, timeout e 5xx).
  - `async function verificarWebhook(e: { corpoCru: Uint8Array; segredoRecebido: string | null; segredoEsperado: string; assinatura: string | null; chavePublicaHmac: string }): Promise<"ok" | "segredo_invalido" | "assinatura_invalida">` — compara segredo e assinatura em tempo constante (`timingSafeEqual` sobre bytes de mesmo tamanho; tamanho diferente = inválido sem curto-circuito por conteúdo).
  - `const CHAVE_PUBLICA_HMAC_ABACATEPAY` — valor publicado na documentação oficial, lido do secret `ABACATEPAY_CHAVE_PUBLICA_HMAC` com o valor da documentação como padrão.

- [ ] **Step 1: Escrever os testes que falham**

```ts
Deno.test("assinatura correta passa", async () => {
  const corpo = new TextEncoder().encode('{"id":"log_1","event":"transparent.completed"}');
  const assinatura = await hmacBase64(CHAVE_TESTE, corpo); // helper do teste com Web Crypto
  assertEquals(await verificarWebhook({ corpoCru: corpo, segredoRecebido: "s1", segredoEsperado: "s1", assinatura, chavePublicaHmac: CHAVE_TESTE }), "ok");
});
Deno.test("um byte alterado no corpo falha", async () => { /* troca '1' por '2' -> "assinatura_invalida" */ });
Deno.test("segredo da URL errado falha antes da assinatura", async () => { /* -> "segredo_invalido" */ });
Deno.test("assinatura ausente falha", async () => { /* null -> "assinatura_invalida" */ });
Deno.test("criarCobrancaPix envia centavos e referência no metadata", async () => {
  const chamadas: Request[] = [];
  const c = criarClienteAbacatePay("chave_x", "https://x", fetchFalso(chamadas, { data: { id: "pix_char_1", amount: 5000, status: "PENDING", brCode: "000201", brCodeBase64: "data:", expiresAt: "2026-12-29T13:00:00Z", platformFee: 80, metadata: { referencia: "pag-1" } }, success: true, error: null }));
  const r = await c.criarCobrancaPix({ valorCt: 5000, descricao: "Cotas 07 e 08", expiraEmSegundos: 2880, referencia: "pag-1" });
  assertEquals(r.valorCt, 5000);
  assertEquals(JSON.parse(await chamadas[0].text()), { method: "PIX", data: { amount: 5000, description: "Cotas 07 e 08", expiresIn: 2880, metadata: { referencia: "pag-1" } } });
});
Deno.test("erro 401 não vaza a chave", async () => { /* mensagem não contém "chave_x" */ });
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `deno test supabase/functions/_shared/infra`
Expected: FAIL com `Module not found "abacatepay.ts"`.

- [ ] **Step 3: Implementar os três módulos**

Antes de codificar, conferir na documentação oficial (skill `research`) os caminhos v2, o formato do header e o valor da chave pública HMAC; registrar no topo de `abacatepay.ts` um comentário de uma linha com a URL e a data da consulta.

- [ ] **Step 4: Rodar e ver passar**

Run: `deno test supabase/functions/_shared/infra`
Expected: `ok | 6 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/_shared/infra/abacatepay*.ts supabase/functions/_shared/infra/webhook_abacatepay*.ts
git commit -m "feat(f16): cliente AbacatePay v2 e verificacao de webhook em tempo constante"
```

---

### Tarefa F16.4: Edges `conectar_abacatepay` e `desconectar_abacatepay`

**Files:**
- Create: `supabase/functions/conectar_abacatepay/index.ts`, `index_test.ts`
- Create: `supabase/functions/desconectar_abacatepay/index.ts`, `index_test.ts`
- Modify: `supabase/config.toml` (as duas com `verify_jwt = true`)

**Interfaces:**
- Consumes: `ClienteAbacatePay` (F16.3); `interno.guardar_conexao_abacatepay`, `ativar_conexao_abacatepay`, `desconectar_conexao_abacatepay`, `ler_segredos_conexao` (F16.2); `no_beta_abacatepay` (F16.1); secret `URL_WEBHOOK_COTA` (base pública de `webhook_cota`).
- Produces:
  - `conectar_abacatepay` `POST {chave: string, declaro_sem_saque: boolean, taxa_politica: "organizador" | "orcamento"}` → `200 {status: "testando", cobranca_teste: {br_code, br_code_base64, valor_ct: 1}}` ou `{status: "ativa"}` quando o Pix de teste já consta pago. Passos: exige sessão e `no_beta_abacatepay(auth.uid())` (`403 recurso_desligado`); exige `declaro_sem_saque = true` (`400 declaracao_saque_obrigatoria`); gera segredo do webhook (32 bytes aleatórios, base64url); `guardar_conexao_abacatepay`; `criarWebhook({endpoint: URL_WEBHOOK_COTA + "?conexao=<id>&webhookSecret=<segredo>", eventos: ["transparent.completed"]})` — falha `sem_permissao` vira `400 permissao_webhook_faltando`; cria cobrança de teste de 1 centavo com `referencia = "teste:<conexao_id>"` (paga pelo organizador para a própria conta, D-14.1). Falha de criação de cobrança vira `400 permissao_cobranca_faltando`.
  - Ativação: quando o webhook do Pix de teste chega (F16.7) ou a reconciliação o encontra pago, chama `ativar_conexao_abacatepay`.
  - `desconectar_abacatepay` `POST {}` → `200 {status: "desconectada", cobrancas_abertas: n}`; remove o webhook no provedor só quando `n = 0`; senão mantém até vencerem (reconciliação remove depois).
  - Funções puras exportadas para teste: `export async function conectar(entrada, deps): Promise<Resposta>`, `export async function desconectar(deps): Promise<Resposta>`.

- [ ] **Step 1: Escrever os testes que falham**

```ts
Deno.test("fora do beta responde 403 recurso_desligado", async () => { /* rpc no_beta = false */ });
Deno.test("sem declaração de saque responde 400", async () => { /* declaro_sem_saque false */ });
Deno.test("conecta: guarda no Vault, cria webhook com segredo na URL e Pix de teste de 1 centavo", async () => {
  const ap = new ClienteAbacatePayFalso();
  const r = await conectar({ chave: "k", declaro_sem_saque: true, taxa_politica: "organizador" }, depsFalsas({ ap }));
  assertEquals(r.status, 200);
  assertEquals(ap.cobrancas[0].valorCt, 1);
  assert(ap.webhooks[0].endpoint.includes("webhookSecret="));
  assert(!JSON.stringify(r.corpo).includes('"k"'), "chave não volta ao cliente");
});
Deno.test("chave sem WEBHOOK:CREATE responde permissao_webhook_faltando", async () => { /* ap lança ErroAbacatePay sem_permissao */ });
Deno.test("desconectar com cobranças abertas mantém webhook", async () => { /* n=2 -> removerWebhook não chamado */ });
Deno.test("nenhum console.log contém a chave", async () => { /* captura console e procura "k" */ });
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `deno test supabase/functions/conectar_abacatepay supabase/functions/desconectar_abacatepay`
Expected: FAIL com `conectar` não exportada.

- [ ] **Step 3: Implementar as duas Edges**

`Deno.serve` só monta `deps` reais (cliente supabase de serviço de `_shared/infra`, cliente AbacatePay com a chave lida de `ler_segredos_conexao`).

- [ ] **Step 4: Rodar e ver passar**

Run: `deno test supabase/functions/conectar_abacatepay supabase/functions/desconectar_abacatepay`
Expected: `ok | 6 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/conectar_abacatepay supabase/functions/desconectar_abacatepay supabase/config.toml
git commit -m "feat(f16): conectar e desconectar AbacatePay com Pix de teste e webhook do organizador"
```

---

### Tarefa F16.5: Cobrança automática na conta do organizador (`gerar_pix_cota`)

**Files:**
- Modify: `supabase/functions/gerar_pix_cota/index.ts` (F06) — ramo `modo_pix = 'automatico'`
- Create: `supabase/functions/gerar_pix_cota/automatico.ts`, `automatico_test.ts`
- Create: `supabase/migrations/1605_cobranca_automatica.sql`
- Test: `supabase/tests/database/F16_cobranca.test.sql`

**Interfaces:**
- Consumes: `interno.preparar_pagamento` (F06; devolve o `pagamento` local com `id`, `valor_esperado_ct`, `expira_em`, `recebedor_versao_id`); `ClienteAbacatePay` (F16.3); `ler_segredos_conexao` (F16.2); `chave_pix_historico.conexao_id` (F04).
- Produces:
  - `interno.registrar_cobranca_externa(p_pagamento_id uuid, p_cobranca_ref text, p_conta_ref text, p_expira_em timestamptz, p_taxa_ct bigint) returns void` — idempotente; erro `cobranca_ja_registrada` se o pagamento já tem outra `cobranca_ref`.
  - `interno.pagamentos_sem_cobranca(p_desde timestamptz) returns setof public.pagamento` — tentativas automáticas sem `cobranca_ref` (resposta perdida).
  - `export async function gerarCobrancaAutomatica(pagamento: PagamentoLocal, deps: DepsCobranca): Promise<{ brCode: string; brCodeBase64: string; expiraEm: string; recebedor: string; aviso: string }>` — antes de criar, `listarCobrancas({referencia: pagamento.id})`; se já existir, reusa (resposta perdida); `expiraEmSegundos` = segundos até `pagamento.expira_em`; `aviso` = "Confira no seu banco se o nome do recebedor é este antes de confirmar" (D-13.28). Erros: `recurso_desligado`, `conexao_inativa` (o organizador desconectou: D02 orienta falar com ele), `abacatepay_indisponivel`.

- [ ] **Step 1: Escrever os testes que falham**

```ts
Deno.test("cria cobrança com valor da reserva e validade da reserva", async () => {
  // pagamento valor 5000, expira em 48 min -> criarCobrancaPix({valorCt: 5000, expiraEmSegundos: 2880, referencia: "pag-1"})
});
Deno.test("timeout na criação: retry acha a cobrança pela referência e não cria outra", async () => {
  // falso: primeira criação cria e lança timeout; segunda chamada -> listarCobrancas devolve 1; criarCobrancaPix chamado 1 vez
});
Deno.test("conexão desconectada responde conexao_inativa", async () => { /* ... */ });
```

```sql
select lives_ok($$select interno.registrar_cobranca_externa(:'pag', 'pix_char_1', 'conta_1', now() + interval '48 min', 80)$$);
select lives_ok($$select interno.registrar_cobranca_externa(:'pag', 'pix_char_1', 'conta_1', now() + interval '48 min', 80)$$, 'idempotente');
select throws_ok($$select interno.registrar_cobranca_externa(:'pag', 'pix_char_2', 'conta_1', now(), 80)$$, 'P0001', 'cobranca_ja_registrada');
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db && deno test supabase/functions/gerar_pix_cota`
Expected: FAIL com `gerarCobrancaAutomatica` não definida.

- [ ] **Step 3: Implementar**

O ramo do `index.ts` só delega para `automatico.ts` quando `bolao.modo_pix = 'automatico'` e `no_beta_abacatepay(organizador)`; senão segue o fluxo simples da F06 sem alteração.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db && deno test supabase/functions/gerar_pix_cota`
Expected: `All tests successful` e `0 failed`.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/gerar_pix_cota supabase/migrations/1605_cobranca_automatica.sql supabase/tests/database/F16_cobranca.test.sql
git commit -m "feat(f16): cobranca Pix na conta AbacatePay do organizador com retry pela referencia"
```

---

### Tarefa F16.6: `entrada_webhook` idempotente com quarentena

**Files:**
- Create: `supabase/migrations/1606_entrada_webhook.sql`
- Test: `supabase/tests/database/F16_entrada_webhook.test.sql`

**Interfaces:**
- Consumes: `interno.abrir_ocorrencia_sistema` (F15.2).
- Produces:
  - Tabela `public.entrada_webhook(id uuid pk, provedor text, ambiente text, conta_ref text, evento_ref text, digest bytea, tipo text, cobranca_ref text null, estado text check (estado in ('recebida','processando','processada','erro','quarentena','ignorada')), tentativas int default 0, proxima_tentativa_em timestamptz null, erro text null, payload_min jsonb, recebida_em, processada_em null, unique (provedor, ambiente, conta_ref, evento_ref))`. `payload_min` só com `{event, transparent: {id, amount, status}}`; nada de nome, CPF ou e-mail do pagador.
  - `interno.registrar_entrada_webhook(p_provedor text, p_ambiente text, p_conta_ref text, p_evento_ref text, p_digest bytea, p_tipo text, p_cobranca_ref text, p_payload_min jsonb) returns table(id uuid, nova boolean, estado text)` — primeira vez: `recebida`, `nova = true`; mesmo evento e mesmo digest: devolve a existente, `nova = false`; mesmo evento e digest diferente: grava nova linha com `evento_ref || ':conflito:' || n`, estado `quarentena`, abre ocorrência `webhook_quarentena`.
  - `interno.marcar_entrada_webhook(p_id uuid, p_estado text, p_erro text) returns void` — `erro` agenda `proxima_tentativa_em = now() + least(2^tentativas, 60) minutos`.
  - `interno.entradas_para_reprocessar(p_limite int) returns setof public.entrada_webhook` — `recebida` com mais de 2 min ou `erro` vencida, `for update skip locked`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(6);
select is((select nova from interno.registrar_entrada_webhook('abacatepay','producao','conta_1','log_1', digest('a','sha256'), 'transparent.completed', 'pix_char_1', '{}')), true);
select is((select nova from interno.registrar_entrada_webhook('abacatepay','producao','conta_1','log_1', digest('a','sha256'), 'transparent.completed', 'pix_char_1', '{}')), false, 'repetido não duplica');
select is((select estado from interno.registrar_entrada_webhook('abacatepay','producao','conta_1','log_1', digest('b','sha256'), 'transparent.completed', 'pix_char_1', '{}')), 'quarentena');
select is((select count(*) from public.ocorrencia where tipo = 'webhook_quarentena'), 1::bigint);
select lives_ok($$select interno.marcar_entrada_webhook((select id from public.entrada_webhook where evento_ref = 'log_1'), 'erro', 'timeout')$$);
select ok((select proxima_tentativa_em > now() from public.entrada_webhook where evento_ref = 'log_1'));
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function interno.registrar_entrada_webhook(...) does not exist`.

- [ ] **Step 3: Implementar `1606_entrada_webhook.sql`**

RLS ligado, sem acesso de `anon`/`authenticated`; fora do Realtime. Índice `(estado, proxima_tentativa_em)`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1606_entrada_webhook.sql supabase/tests/database/F16_entrada_webhook.test.sql
git commit -m "feat(f16): entrada_webhook idempotente com quarentena por digest divergente"
```

---

### Tarefa F16.7: Edge `webhook_cota`

**Files:**
- Create: `supabase/functions/webhook_cota/index.ts`, `processar.ts`, `index_test.ts`
- Modify: `supabase/config.toml` (`[functions.webhook_cota] verify_jwt = false`)

**Interfaces:**
- Consumes: `verificarWebhook`, `ClienteAbacatePay` (F16.3); `ler_segredos_conexao`, `ativar_conexao_abacatepay` (F16.2); `registrar_entrada_webhook`, `marcar_entrada_webhook` (F16.6); `interno.aplicar_pagamento_verificado` (F16.8).
- Produces:
  - `POST /webhook_cota?conexao=<uuid>&webhookSecret=<s>`: (1) lê o corpo cru como bytes; (2) carrega o segredo da conexão; conexão inexistente → 401; (3) `verificarWebhook`; diferente de `ok` → 401 sem `JSON.parse`; (4) `JSON.parse`; `devMode = true` em conexão `producao` → 200 `ignorada`; (5) `registrar_entrada_webhook` com `digest = sha256(corpoCru)`; (6) responde 200 `{ok: true}` depois da persistência; (7) processa em `EdgeRuntime.waitUntil(processarEntrada(id))`.
  - `export async function processarEntrada(entradaId: string, deps): Promise<"processada" | "erro" | "ignorada">` — só `transparent.completed`; referência `teste:<conexao>` → `ativar_conexao_abacatepay`; senão `consultarCobranca(cobranca_ref)`: só segue com `status === "PAID"` e `valorCt` igual ao `valor_esperado_ct`; chama `aplicar_pagamento_verificado(p_cobranca_ref, p_valor_ct, p_taxa_ct, p_pago_em, p_entrada_id)` com `p_pago_em` = `recebida_em` da entrada (L-75: vale o evento autenticado recebido); falha de rede → `marcar_entrada_webhook('erro')`.

- [ ] **Step 1: Escrever os testes que falham**

```ts
Deno.test("segredo errado: 401 e corpo não é interpretado", async () => {
  const r = await handler(req({ query: "conexao=c1&webhookSecret=errado", corpo: "{não é json" }), deps());
  assertEquals(r.status, 401);
});
Deno.test("assinatura inválida: 401", async () => { /* ... */ });
Deno.test("válido: persiste antes de responder 200", async () => {
  const ordem: string[] = [];
  const r = await handler(reqValida(), deps({ aoRegistrar: () => ordem.push("persistiu") }));
  ordem.push("respondeu");
  assertEquals(r.status, 200);
  assertEquals(ordem, ["persistiu", "respondeu"]);
});
Deno.test("processar: cobrança não PAID na reconsulta não confirma", async () => { /* consultarCobranca -> PENDING; aplicar não chamado; estado 'erro' */ });
Deno.test("processar: valor diferente não confirma e vai para divergente", async () => { /* PAID 4000 vs esperado 5000 -> aplicar chamado com p_valor_ct 4000, que marca divergente (F16.8) */ });
Deno.test("processar: Pix de teste ativa a conexão", async () => { /* referencia teste:c1 -> ativar_conexao chamado */ });
Deno.test("devMode em produção é ignorado", async () => { /* ... */ });
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `deno test supabase/functions/webhook_cota`
Expected: FAIL com `handler` não exportado.

- [ ] **Step 3: Implementar `webhook_cota`**

Logs só com `conexao`, `evento_ref` e estado; nunca corpo, segredo ou query string completa.

- [ ] **Step 4: Rodar e ver passar**

Run: `deno test supabase/functions/webhook_cota`
Expected: `ok | 7 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/webhook_cota supabase/config.toml
git commit -m "feat(f16): webhook_cota verificado, persistido antes do 200 e reconsultado"
```

---

### Tarefa F16.8: RPC interna `aplicar_pagamento_verificado`

**Files:**
- Create: `supabase/migrations/1608_aplicar_pagamento_verificado.sql`
- Test: `supabase/tests/database/F16_aplicar_pagamento.test.sql`

**Interfaces:**
- Consumes: `travar_bolao`, `registrar_evento`, `executar_idempotente` (F02); `pagamento`, `pagamento_cota`, `cota`, `reserva`, `ajuste_cota` (F05/F06); `conciliacao_ate` (F08); `interno.abrir_ocorrencia_sistema` (F15.2); `interno.enfileirar_aviso` (F14.1). Mesma ordem de locks de `conciliar_pagamentos_manuais` (bolão → reserva → cotas → auditoria).
- Produces:
  - `interno.aplicar_pagamento_verificado(p_cobranca_ref text, p_valor_ct bigint, p_taxa_ct bigint, p_pago_em timestamptz, p_entrada_id uuid) returns text` — resultado: `confirmado`, `ja_confirmado`, `divergente`, `fora_do_prazo`, `cobranca_desconhecida`. `EXECUTE` só `service_role`. Regras:
    - pagamento já `confirmado` → `ja_confirmado`, sem novo evento nem aviso;
    - `p_valor_ct <> valor_esperado_ct` → pagamento `divergente`, evento `pagamento_divergente`, avisos por `interno.enfileirar_aviso`: `pagamento_divergente` ao titular (catálogo da F14) e `pix_automatico_divergente` ao organizador (tipo novo); nada alocado;
    - bolão `aberto`, ou `fechado` com `p_pago_em < conciliacao_ate` e `finalizar_conciliacao` ainda não rodou, e reserva ainda ativa (ou vencida mas cotas ainda livres) → pagamento `confirmado` com `meio = 'abacatepay'`, `valor_recebido_ct`, `taxa_ct`, `pago_em`; cotas `paga`; `pagamento_cota` ativo; eventos `pagamento_confirmado` (origem `automatica`) e `cotas_pagas`; trava os combinados na primeira confirmação (`regras_travadas`, como a F06); Broadcast mínimo para o titular;
    - reserva vencida com cotas já realocadas, base final congelada ou `p_pago_em >= conciliacao_ate` → `fora_do_prazo`: pagamento `confirmado` fica **sem** alocação, `ajuste_cota` tipo `devolucao` estado `pendente`, ocorrência `financeira`, evento `devolucao_pendente`, aviso `pix_fora_do_prazo` ao organizador por `interno.enfileirar_aviso` ("Pix recebido fora do prazo. Devolva pelo banco e registre."; tipo novo) (L-06, D-01).
  - Os tipos novos `pix_automatico_divergente` e `pix_fora_do_prazo` entram em `modelo_aviso` nesta migração (`insert ... on conflict do nothing`).
  - Idempotência por `executar_idempotente('apv:'||p_cobranca_ref, 'aplicar_pagamento_verificado')`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(9);
-- arrange (exemplo do 03): bolão FIRMA26 aberto, cota R$ 25, :bruno reserva cotas 07 e 08, pagamento :pg valor_esperado 5000, cobranca_ref 'pix_char_1'
select is(interno.aplicar_pagamento_verificado('pix_char_1', 5000, 80, now(), :'e1'), 'confirmado');
select is((select count(*) from public.cota where reserva_id = :'r' and estado = 'paga'), 2::bigint);
select is(interno.aplicar_pagamento_verificado('pix_char_1', 5000, 80, now(), :'e2'), 'ja_confirmado');
select is((select count(*) from public.evento_auditoria where tipo = 'pagamento_confirmado'), 1::bigint, 'sem evento duplicado');
-- divergente
select is(interno.aplicar_pagamento_verificado('pix_char_2', 4000, 80, now(), :'e3'), 'divergente');
-- fechado: dentro das 2 h confirma
select is(interno.aplicar_pagamento_verificado('pix_char_3', 2500, 80, :'fechamento'::timestamptz + interval '1 hour 59 minutes', :'e4'), 'confirmado');
-- recebido depois de conciliacao_ate
select is(interno.aplicar_pagamento_verificado('pix_char_4', 2500, 80, :'fechamento'::timestamptz + interval '2 hours 1 minute', :'e5'), 'fora_do_prazo');
select is((select estado from public.ajuste_cota where pagamento_id = :'pg4'), 'pendente');
select is(interno.aplicar_pagamento_verificado('nao_existe', 2500, 0, now(), :'e6'), 'cobranca_desconhecida');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function interno.aplicar_pagamento_verificado(...) does not exist`.

- [ ] **Step 3: Implementar `aplicar_pagamento_verificado`**

Reusar as funções internas de alocação de cotas da F06 em vez de duplicar a lógica; se a F06 não tiver uma função interna de alocação, extraí-la nesta migração e fazer `conciliar_pagamentos_manuais` usar a mesma (rodar os testes da F06).

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1608_aplicar_pagamento_verificado.sql supabase/tests/database/F16_aplicar_pagamento.test.sql
git commit -m "feat(f16): aplicar_pagamento_verificado com janela da D-01 e pago fora do prazo"
```

---

### Tarefa F16.9: `reconciliar_cobrancas` por pg_cron

**Files:**
- Create: `supabase/functions/reconciliar_cobrancas/index.ts`, `index_test.ts`
- Create: `supabase/migrations/1609_cron_reconciliar.sql`
- Test: `supabase/tests/database/F16_cron_reconciliar.test.sql`

**Interfaces:**
- Consumes: `entradas_para_reprocessar`, `marcar_entrada_webhook` (F16.6); `processarEntrada` (F16.7); `pagamentos_sem_cobranca` (F16.5); `aplicar_pagamento_verificado` (F16.8); `ler_segredos_conexao` (F16.2); `pg_cron`, `pg_net`, Vault (token de serviço `cron_token_servico`).
- Produces:
  - `interno.cobrancas_para_reconciliar(p_limite int) returns table(pagamento_id uuid, cobranca_ref text, conexao_id uuid, expira_em timestamptz)` — pagamentos automáticos `aguardando`/`verificando` com cobrança e `expira_em + 30 min > now()`, mais antigos primeiro.
  - Edge `reconciliar_cobrancas` `POST {}` (JWT de serviço): reprocessa até 50 entradas; consulta até 100 cobranças (`consultarCobranca`; `PAID` → `aplicar_pagamento_verificado` com `p_pago_em = now()` só se não houver entrada anterior; senão usa o `recebida_em` dela); trata `pagamentos_sem_cobranca` buscando pela referência; remove webhooks de conexões `desconectada` sem cobrança aberta. Devolve `{entradas, cobrancas, confirmadas, erros}`. Erro `indisponivel` do provedor interrompe o lote e devolve `{adiado: true}`.
  - Job `reconciliar_cobrancas` a cada 2 minutos: só chama a Edge quando `interno.recurso_ligado(null, 'abacatepay_beta')`; token lido de `vault.decrypted_secrets` no momento da chamada; o texto em `cron.job` não contém token.

- [ ] **Step 1: Escrever os testes que falham**

```sql
select ok(exists(select 1 from cron.job where jobname = 'reconciliar_cobrancas' and schedule = '*/2 * * * *'));
select ok((select command from cron.job where jobname = 'reconciliar_cobrancas') !~* '(eyJ|service_role|Bearer [A-Za-z0-9])', 'sem token no comando');
select is((select count(*) from interno.cobrancas_para_reconciliar(100)), 1::bigint); -- arrange: 1 aguardando, 1 vencida há 1 h
```

```ts
Deno.test("cobrança PAID sem webhook confirma pela reconciliação", async () => { /* ... */ });
Deno.test("provedor indisponível adia sem marcar nada como pago", async () => { /* consultar lança indisponivel -> {adiado:true}, aplicar não chamado */ });
Deno.test("pagamento sem cobranca_ref acha cobrança pela referência e registra", async () => { /* ... */ });
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db && deno test supabase/functions/reconciliar_cobrancas`
Expected: FAIL com `jobname reconciliar_cobrancas` inexistente.

- [ ] **Step 3: Implementar a função, a Edge e o job**

O job usa `net.http_post(url := <url da função lida de vault 'url_funcoes'>, headers := jsonb_build_object('Authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets where name = 'cron_token_servico')))` dentro de uma função `interno.disparar_reconciliacao()`; o `cron.schedule` só chama `select interno.disparar_reconciliacao()`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db && deno test supabase/functions/reconciliar_cobrancas`
Expected: `All tests successful` e `0 failed`.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/reconciliar_cobrancas supabase/migrations/1609_cron_reconciliar.sql supabase/tests/database/F16_cron_reconciliar.test.sql
git commit -m "feat(f16): reconciliar_cobrancas a cada 2 minutos com token no Vault"
```

---

### Tarefa F16.10: Telas B04 e opção Automático em B03

**Files:**
- Create: `app/lib/funcionalidades/abacatepay/dados/abacatepay_repositorio.dart`
- Create: `app/lib/funcionalidades/abacatepay/estado/abacatepay_providers.dart`
- Create: `app/lib/funcionalidades/abacatepay/telas/tela_conectar_abacatepay.dart`
- Modify: `app/lib/funcionalidades/criar_bolao/telas/` (B03 da F04: opção Automático e campo da taxa), `app/lib/rotas.dart` (`/config/abacatepay`)
- Test: `app/test/funcionalidades/abacatepay/tela_conectar_test.dart`, `app/test/funcionalidades/criar_bolao/b03_automatico_test.dart`

**Interfaces:**
- Consumes: Edges `conectar_abacatepay`, `desconectar_abacatepay` (F16.4); RPC `ler_minha_conexao_abacatepay` (F16.2); RPC de leitura de recurso para o cliente: `public.meus_recursos() returns jsonb` (produzida aqui na migração `1610_meus_recursos.sql`: `{"abacatepay_beta": no_beta_abacatepay(auth.uid())}`).
- Produces:
  - `final abacatepayBetaProvider = FutureProvider<bool>`; `final minhaConexaoProvider = FutureProvider<ConexaoAbacatePay?>`; `class ConexaoAbacatePay { final String status; final bool saqueDeclaradoAusente; final String taxaPolitica; }`.
  - `TelaConectarAbacatePay` com os textos de B04: badge "Beta", passos "1. Crie a conta com seu CPF. 2. Gere uma chave marcando só criar e ler cobrança Pix e criar webhook. 3. Cole a chave.", caixa de seleção obrigatória "Esta chave não tem permissão de saque nem de envio de Pix", estado "Testando conexão… Pague o Pix de teste de R$ 0,01 para você mesmo." e "Conexão ok". Nunca o texto "Sem permissão de saque" como fato verificado.
  - B03: com `abacatepayBetaProvider = false`, só o modo Simples aparece (rota `/config/abacatepay` redireciona para `/`). Com `true`, "Automático · Beta" e, se escolhido, o campo "Taxa do AbacatePay: pago eu / desconta do orçamento dos jogos" (L-05).

- [ ] **Step 1: Escrever os testes que falham**

```dart
testWidgets('sem beta B03 não mostra Automático', (tester) async { /* override false -> find.text('Automático') findsNothing */ });
testWidgets('B04 exige a declaração antes de conectar', (tester) async { /* botão 'Conectar e testar' desabilitado sem checkbox */ });
testWidgets('B04 mostra o Pix de teste e depois Conexão ok', (tester) async { /* repo falso: testando -> ativa */ });
testWidgets('campo da chave é mascarado e limpo depois do envio', (tester) async { /* obscureText true; controller vazio após sucesso */ });
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/funcionalidades/abacatepay test/funcionalidades/criar_bolao`
Expected: FAIL com `TelaConectarAbacatePay` não definida.

- [ ] **Step 3: Implementar**

Estado "Testando…" faz polling de `ler_minha_conexao_abacatepay` a cada 5 s por até 10 min.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db && cd app && flutter analyze && flutter test`
Expected: `All tests successful`, `No issues found!`, `All tests passed!`.

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/abacatepay app/lib/funcionalidades/criar_bolao app/lib/rotas.dart app/test supabase/migrations/1610_meus_recursos.sql
git commit -m "feat(f16): B04 conectar AbacatePay e opcao Automatico beta em B03"
```

---

### Tarefa F16.11: Telas D02 e D04 do modo automático

**Files:**
- Create: `app/lib/funcionalidades/pagamento/telas/tela_pix_automatico.dart`
- Modify: `app/lib/funcionalidades/pagamento/telas/` (roteia D01 ou D02 por `modo_pix`), `app/lib/funcionalidades/pessoas/telas/` (D04: faixa e card de saldo)
- Test: `app/test/funcionalidades/pagamento/tela_pix_automatico_test.dart`, `app/test/funcionalidades/pessoas/d04_test.dart`

**Interfaces:**
- Consumes: `gerar_pix_cota` com ramo automático (F16.5); Broadcast do bolão (F06) com `{tipo: 'pagamento_atualizado', pagamento_id}`; `listar_pessoas` (F06).
- Produces:
  - `TelaPixAutomatico(bolaoId, reservaId)`: selo "Automático", contagem regressiva até `expiraEm`, valor e cotas, "Para: <nome> via AbacatePay" com o aviso da D-13.28, QR de `brCodeBase64`, botão copiar `brCode`, status "Esperando seu Pix…" / "Verificando pagamento…" (após 2 min sem confirmação) / "Pix recebido na conta do organizador · confirmado às HH:MM". Sem botão "Já paguei". Erro `conexao_inativa` ou `abacatepay_indisponivel`: "Não foi possível gerar o Pix agora. Fale com o organizador."
  - D04: faixa "Pagamentos confirmados automaticamente pelo seu AbacatePay"; card "Recebido pelo AbacatePay: R$ X − taxas R$ Y" = soma dos confirmados menos `taxa_ct` (não lê saldo real, 01 §9); alerta "Webhook sem resposta há N min" quando a última entrada processada do bolão tem mais de 15 min com cobranças `aguardando` pagas na reconciliação.

- [ ] **Step 1: Escrever os testes que falham**

```dart
testWidgets('D02 muda para confirmado quando chega o Broadcast', (tester) async { /* ... */ });
testWidgets('D02 não tem botão Já paguei', (tester) async { /* find.text('Já paguei') findsNothing */ });
testWidgets('D02 mostra o aviso do nome do recebedor', (tester) async {
  // 'Confira no seu banco se o nome do recebedor é este antes de confirmar'
});
testWidgets('D04 soma confirmados menos taxas', (tester) async {
  // 31 cotas de R$ 25 = R$ 775,00; taxas 31 x 80 = R$ 24,80 -> 'Recebido pelo AbacatePay: R$ 775,00 − taxas R$ 24,80'
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/funcionalidades/pagamento test/funcionalidades/pessoas`
Expected: FAIL com `TelaPixAutomatico` não definida.

- [ ] **Step 3: Implementar**

Usar `formatarCentavos` da F00; nenhum `double` para dinheiro.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`.

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/pagamento app/lib/funcionalidades/pessoas app/test
git commit -m "feat(f16): D02 Pix automatico em tempo real e D04 com recebido menos taxas"
```

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful`, incluindo `F16_beta`, `F16_conexao`, `F16_cobranca`, `F16_entrada_webhook`, `F16_aplicar_pagamento`, `F16_cron_reconciliar`.
- `deno test supabase/functions` → `0 failed` (inclui `_shared/infra`, `conectar_abacatepay`, `desconectar_abacatepay`, `gerar_pix_cota`, `webhook_cota`, `reconciliar_cobrancas`).
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`.
- Teste ponta a ponta manual em `devMode` do AbacatePay, com `abacatepay_beta` ligado só no ambiente local: conectar, Pix de teste, reservar 2 cotas, `POST /v2/transparents/simulate-payment`, ver D02 virar "confirmado" e D04 somar; repetir o webhook (sem efeito); desligar o recurso e ver B03 voltar a só Simples.
- Com o seed padrão (`abacatepay_beta = false`), toda a suíte das fases F04–F08 continua verde.

## Riscos e pontos de atenção

- **Aceite escrito do AbacatePay (L-54) é pré-requisito** para ligar o recurso em produção (D-07). A F17 tem o portão; sem o aceite, a fase pode ficar pronta e desligada.
- **Permissões da chave não são legíveis pela API** (pela documentação consultada, as permissões são marcadas na criação da chave e não há rota de leitura): vale a declaração do organizador (L-04, D-14.5). Confirmar com o AbacatePay se existe rota de introspecção; se existir, acrescentar a recusa automática em F16.4.
- **Pix de teste de R$ 0,01:** confirmar o valor mínimo aceito em `transparents/create`; se for maior, usar o mínimo e ajustar o texto de B04.
- **Webhook por organizador:** cada conexão cria um webhook na conta do organizador apontando para a mesma Edge com `conexao` e `webhookSecret` na URL; o segredo da URL é a prova de origem e a assinatura HMAC (chave pública e global) só prova integridade.
- **Ordem de chegada:** webhook antes do `registrar_cobranca_externa` (resposta lenta) cai em `cobranca_desconhecida`; a entrada fica `erro` e a reconciliação reprocessa.
- **Divergência de nomes com a F06:** `preparar_pagamento` e a alocação de cotas são da F06; F16.8 depende de uma função interna de alocação reutilizável.

## Desvios registrados na execução (branch `f16-abacatepay-gava`)

- **Numeração 18xx** (`1801`–`1811`), não 16xx: as migrações entram depois das 17xx da F17 já aplicadas. `1610_meus_recursos.sql` virou `1810_meus_recursos_modo_automatico.sql`.
- **`pagamento.conta_ref` = `conexao_abacatepay.id::text`**: a conexão é a conta do provedor para o Cota Certa. Webhook e reconciliação acham a conexão por ele.
- **Pix de teste da conexão de R$ 1,00** (mínimo da API v2), não R$ 0,01 como na D-14.1. O texto da B04 usa o valor que a Edge devolve. **Pendente: revisão do Gava na D-14.1.**
- **Token do cron**: o job `reconciliar_cobrancas` usa os segredos do Vault `url_funcoes` e `token_servico`, os mesmos dos outros jobs, e não `cron_token_servico`.
- **Conciliação manual**: `interno.conciliar_confirmar` (F06/F08) não passou a usar `interno.efetivar_pagamento_confirmado`, porque o caminho manual é crítico no lançamento. Unificar fica como pendência depois de 10/12.
- **Troca de chave depois de publicar** (`alterar_recebedor_pix`): cria versão sem `conexao_id`, então os pagamentos novos voltam ao modo simples. É o lado seguro.
- **Regra do automático por gatilho**: `editar_rascunho` e `publicar_bolao` não mudaram. O gatilho `bolao_modo_automatico` exige o beta ao escolher e a conexão ativa ao publicar.
- **B03 → B04 por `push`**: assim o Voltar da B04 volta ao assistente. Sem o beta, `/config/abacatepay` redireciona para `/inicio`.
- **D02 na mesma rota da D01** (`/bolao/:id/pix/:reservaId`): abre quando a Edge responde `modo: automatico`.
  - O QR é gerado do `br_code`, que tem o mesmo conteúdo do `br_code_base64`. Assim o app não decodifica imagem do provedor.
  - O estado vem da RPC `estado_pagamento_reserva` (1811). O Broadcast `pagamento_atualizado` vai no canal privado `bolao:<id>` e leva só `pagamento_id` e `estado`.
  - Sem confirmação em 2 minutos, a tela relê o estado a cada 30 s.
- **Resumo da D04**: vem da RPC `resumo_abacatepay_bolao` (1811), e não de `listar_pessoas`.
  - Mostra a soma dos confirmados e das taxas, sem ler o saldo real (01 §9).
  - O alerta "Webhook sem resposta há N min" aparece quando existem confirmações só pela reconciliação e nenhum webhook processado do bolão há 15 min ou mais.
- **TDD**: o teste SQL da F16.5 e os testes de modelo da F16.11 (`modelos_automatico_test.dart`) não foram vistos vermelhos antes da implementação. Os demais foram.
- **Branch paralela**: existe `origin/f16-abacatepay`, do Pedro, com F16.1–F16.7 em outro desenho (16xx, RPCs de serviço). Esta branch não a toca. Falta decidir qual das duas vira o PR.
- **Pendente manual**: teste ponta a ponta em `devMode` do AbacatePay, com chave real do organizador fora do código.
