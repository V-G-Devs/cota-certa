# F03 — Login e conta: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Objetivo da fase:** a pessoa entra com o celular (código por SMS com captcha e limites), fica conectada até sair, aceita os termos e declara 18+, vê e edita a própria conta, vê a lista dos seus bolões e consegue pedir a exclusão da conta, com protocolo e execução agendada quando houver obrigação aberta.

**Depende de:** F02 (`perfil`, `bolao`, `bolao_papel`, `concurso`, `config_loteria.flags`, helpers, `testes.*`, convenção de erros e de RPC). Na ordem de execução do plano mestre roda depois da F14.1 e da F15.1–F15.2. F00 (app com tema, `rotasProvider`, `chamarRpc`, `ErroApp`).

**Entrega:** Supabase Auth por telefone configurado e testado localmente; migrações `0301`–`0306`; telas A01, A02, A03, A04, A05, X01, X03 e X04 no Flutter Web com redirecionamento pós-login do `go_router`; job do pg_cron que executa as exclusões.

**Decisões aplicadas:** D-04 (SMS só para o código), D-10 (X01, X03, X04 na 1ª versão; X02 e X05 por suporte), D-11 (segredos do provedor de SMS e do captcha fora do código), D-12 (só Web em 2026), D-13.15 (operações de conta no catálogo), D-13.19 (SMS com sessão longa, limite por número e por IP, captcha antes do envio, WhatsApp só se a comparação aprovar, sem e-mail), D-14.1 (L-62 a L-65: aceite versionado, pedido de exclusão nunca recusado, 30 dias, data visível), D-14.5 (textos legais provisórios), D-14.7 e D-14.3 (LGPD).

**Telas:** A01 Splash (`/`), A02 Onboarding (`/onboarding`), A03 Entrar com celular (`/entrar`), A04 Código (`/entrar/codigo`), A05 Início (`/inicio`), X01 Minha conta (`/perfil`), X03 Termos, privacidade e 18+ (`/conta/termos`), X04 Excluir conta (`/privacidade/excluir-conta`).

**Architecture:** o Supabase Auth faz o OTP (provedor Twilio integrado, captcha Turnstile, limites nativos do GoTrue) e a sessão longa (refresh token sem `timebox` nem `inactivity_timeout`). Um trigger em `auth.users` cria o `perfil`. Aceites, conta, lista de bolões e privacidade são RPCs `security definer` testadas em pgTAP. A exclusão roda no banco por `pg_cron` (sem Edge Function: apagar a linha de `auth.users` como dono do esquema revoga sessões e identidades). No app, um redirecionamento puro e testável decide para onde o `go_router` manda cada rota.

**Tech Stack:** Supabase CLI (Auth, pg_cron, pgTAP), Deno 2 (`deno test` contra o Auth local), Flutter Web, `supabase_flutter`, `flutter_riverpod`, `go_router`, `shared_preferences`, `cloudflare_turnstile`.

**Spec:** `docs/fluxo/02-frontend.md` §2 (rotas), §3 A01–A05, tabela de telas complementares (X01, X03, X04), §5.4 (redirecionamento); `docs/fluxo/04-fluxos-de-apoio.md` fluxos 1 e 2; `docs/fluxo/01-backend.md` §4 (Auth, conta, exclusão) e §7; `docs/fluxo/03-passo-a-passo.md` Etapa 1 e casos de borda do login.

## Global Constraints

Valem as do plano mestre e da F02. Em especial:
- Sem login por e-mail e sem usuário anônimo em 2026 (D-13.19). O telefone é a identidade.
- Nenhuma credencial em código, `config.toml` ou `.env` versionado: o `config.toml` só referencia `env(...)`; valores locais ficam em `supabase/.env` (no `.gitignore`); no projeto Pro, nos ajustes do Auth (F17).
- O app recebe por `--dart-define` só `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `CAPTCHA_SITE_KEY` (chave pública do Turnstile) e `SUPORTE_EMAIL`.
- Textos de interface: português do Brasil, frases curtas, sem emojis; nunca "checkout" nem "compre".
- Eventos e dados encadeados nunca levam telefone ou nome (F02, `dados_pessoais_no_evento`).
- Funções `security definer` com `set search_path = ''` e todos os objetos qualificados (`public.`, `interno.`, `auth.`, `extensions.`, `cron.`); funções chamáveis pelo app levam o comentário `rpc:anon` ou `rpc:autenticado` (varredura `F02_zz_*`). Papel do bolão sempre `coorganizador`.
- Testes de banco: apoio comum no esquema `testes` (F02, `supabase/tests/database/F02_00_apoio.test.sql`); os cenários da F03 ficam em `supabase/tests/database/_apoio/F03_cenarios.psql` e entram nos testes com `\ir _apoio/F03_cenarios.psql`. Migrações `supabase/migrations/03NN_<assunto>.sql`.
- Conta apta: a F03 entrega `interno.conta_apta(p_perfil_id uuid)` e `interno.exigir_conta_apta(p_perfil_id uuid)` (F03.3); F04 e F05 chamam `interno.exigir_conta_apta(interno.perfil_atual())` nas RPCs de criar, publicar, reservar e entrar na fila.
- Avisos: a F03 não gera avisos nesta versão. Se algum for acrescentado, só por `interno.enfileirar_aviso(...)` da F14.1 (que roda antes da F03 na ordem de execução); nunca `insert` direto em `notificacao`.
- Recursos ligados por configuração: OTP por WhatsApp só quando `config_loteria.flags.otp_whatsapp` (F02) for verdadeiro, lido por `public.ler_recursos_login()` (F03.4).

## Review Focus

1. Redirecionamento aberto: `redirectTo=https://golpe.com` ou `//golpe.com` depois do login. Só caminhos internos começando com uma `/` são aceitos; o resto vira `/inicio` (F03.8).
2. Telefone digitado com máscara, espaços, `+55`, zero do DDD ou só 10 dígitos: normalizar para E.164 com 11 dígitos ou recusar antes de gastar SMS (F03.8, F03.10).
3. Sair sem internet: a sessão local tem de sumir mesmo com falha de rede (04, fluxo 1, caso de borda) (F03.13).
4. Pedido de exclusão repetido (duplo toque ou nova aba) não pode gerar dois protocolos (04, fluxo 2) (F03.6).
5. Termos atualizados enquanto a pessoa lê X03: aceitar a versão velha falha com `versao_desatualizada` e a tela recarrega o texto novo (04, fluxo 1) (F03.3, F03.11).

---

### Tarefa F03.1: Supabase Auth por telefone com captcha, limites e sessão longa

**Files:**
- Modify: `supabase/config.toml` (seções `[auth]`, `[auth.rate_limit]`, `[auth.captcha]`, `[auth.sms]`, `[auth.sms.twilio]`, `[auth.sms.test_otp]`, `[auth.email]`, `[auth.sessions]`)
- Create: `supabase/.env.example` (só nomes das variáveis, sem valores)
- Create: `supabase/tests/auth/otp_test.ts`
- Create: `supabase/tests/auth/otp_limite_ip_test.ts`

**Interfaces:**
- Consumes: Supabase local (F00).
- Produces (comportamento do Auth que o app da F03.10 e a F05 usam):
  - `[auth] enable_signup = true`, `enable_anonymous_sign_ins = false`, `jwt_expiry = 3600`, `enable_refresh_token_rotation = true`, `refresh_token_reuse_interval = 10`.
  - `[auth.sessions]` sem `timebox` e sem `inactivity_timeout` (comentário: "D-13.19: sessão longa, uma entrada por aparelho até sair").
  - `[auth.email] enable_signup = false`.
  - `[auth.sms] enable_signup = true`, `enable_confirmations = true`, `max_frequency = "60s"` (limite por número), `template = "Seu código do Cota Certa: {{ .Code }}. Ninguém do Cota Certa pede este código, nem o organizador."`.
  - `[auth.sms.twilio] enabled = true`, `account_sid = "env(SUPABASE_AUTH_SMS_TWILIO_ACCOUNT_SID)"`, `message_service_sid = "env(SUPABASE_AUTH_SMS_TWILIO_MESSAGE_SERVICE_SID)"`, `auth_token = "env(SUPABASE_AUTH_SMS_TWILIO_AUTH_TOKEN)"`.
  - `[auth.sms.test_otp]` `5569999990001 = "123456"`, `5569999990002 = "123456"`, `5569999990003 = "123456"` (só local; o projeto Pro não terá esta seção).
  - `[auth.captcha] enabled = true`, `provider = "turnstile"`, `secret = "env(SUPABASE_AUTH_CAPTCHA_SECRET)"`. Local: segredo de teste público da Cloudflare `1x0000000000000000000000000000000AA` (sempre aprova) em `supabase/.env`.
  - `[auth.rate_limit] sms_sent = 300` (por hora, projeto), `sign_in_sign_ups = 30` (por 5 min, por IP), `token_verifications = 30` (por 5 min, por IP), `token_refresh = 150`.
  - Códigos de erro do GoTrue que o app traduz: `captcha_failed`, `over_sms_send_rate_limit` (mensagem com "after N seconds"), `otp_expired` (código errado ou vencido), `over_request_rate_limit`, `sms_send_failed`, `validation_failed`.

- [ ] **Step 1: Escrever os testes que falham**

`otp_test.ts` (usa `npm:@supabase/supabase-js@2`; `SUPABASE_URL` e `SUPABASE_ANON_KEY` vêm de `supabase status -o env`):
```ts
const captcha = "XXXX.DUMMY.TOKEN.XXXX"; // token de teste aceito pelo segredo de teste do Turnstile
Deno.test("sem captcha o código não é enviado", async () => {
  const { error } = await novo().auth.signInWithOtp({ phone: "+5569999990001" });
  assertEquals(error?.code, "captcha_failed");
});
Deno.test("com captcha envia; reenvio imediato é barrado pelo limite por número", async () => {
  const c = novo();
  assertEquals((await c.auth.signInWithOtp({ phone: "+5569999990001", options: { captchaToken: captcha } })).error, null);
  const { error } = await c.auth.signInWithOtp({ phone: "+5569999990001", options: { captchaToken: captcha } });
  assertEquals(error?.status, 429);
  assertEquals(error?.code, "over_sms_send_rate_limit");
});
Deno.test("código certo abre sessão com refresh token; refresh renova", async () => {
  const c = novo();
  const { data, error } = await c.auth.verifyOtp({ phone: "+5569999990001", token: "123456", type: "sms" });
  assertEquals(error, null);
  assert(data.session?.refresh_token);
  const r = await c.auth.refreshSession();
  assertEquals(r.error, null);
  assertNotEquals(r.data.session?.access_token, data.session?.access_token);
});
Deno.test("código errado devolve otp_expired", async () => {
  const c = novo();
  await c.auth.signInWithOtp({ phone: "+5569999990002", options: { captchaToken: captcha } });
  const { error } = await c.auth.verifyOtp({ phone: "+5569999990002", token: "000000", type: "sms" });
  assertEquals(error?.code, "otp_expired");
});
Deno.test("login por e-mail desligado", async () => {
  const { error } = await novo().auth.signInWithOtp({ email: "a@b.com", options: { captchaToken: captcha } });
  assert(error);
});
```

`otp_limite_ip_test.ts` (roda só logo após `supabase stop && supabase start`, pois o limitador por IP fica em memória):
```ts
Deno.test("31ª verificação do mesmo IP em 5 min é barrada", async () => {
  let ultimo;
  for (let i = 0; i < 31; i++) ultimo = await novo().auth.verifyOtp({ phone: "+5569999990003", token: "000000", type: "sms" });
  assertEquals(ultimo?.error?.code, "over_request_rate_limit");
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && deno test --allow-net --allow-env supabase/tests/auth/otp_test.ts`
Expected: FAIL (sem a configuração, o envio sem captcha não devolve `captcha_failed` e o login por telefone não está habilitado).

- [ ] **Step 3: Configurar `config.toml`, `supabase/.env` local e `.env.example`**

`.env.example` lista `SUPABASE_AUTH_SMS_TWILIO_ACCOUNT_SID=`, `SUPABASE_AUTH_SMS_TWILIO_MESSAGE_SERVICE_SID=`, `SUPABASE_AUTH_SMS_TWILIO_AUTH_TOKEN=`, `SUPABASE_AUTH_CAPTCHA_SECRET=` sem valores. Localmente, valores fictícios para o Twilio (os números de `test_otp` não enviam SMS) e o segredo de teste do Turnstile. Conferir que `supabase/.env` está no `.gitignore`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase stop && supabase start && supabase db reset && deno test --allow-net --allow-env supabase/tests/auth/`
Expected: `ok | 6 passed | 0 failed`

- [ ] **Step 5: Commit**

```bash
git add supabase/config.toml supabase/.env.example supabase/tests/auth/otp_test.ts supabase/tests/auth/otp_limite_ip_test.ts
git commit -m "feat(F03): auth por telefone com captcha, limites e sessao longa"
```

---

### Tarefa F03.2: Perfil criado a partir do Auth

**Files:**
- Create: `supabase/migrations/0301_auth_perfil.sql`
- Modify: `supabase/tests/database/F02_00_apoio.test.sql` (`testes.criar_usuario` passa a atualizar o perfil criado pelo trigger)
- Test: `supabase/tests/database/F03_auth_perfil.test.sql`

**Interfaces:**
- Consumes: `public.perfil` (F02).
- Produces:
  - `interno.sincronizar_perfil_auth() returns trigger` — `after insert or update of phone_confirmed_at on auth.users`: no `insert` cria `perfil (auth_id = new.id, verificado_em = new.phone_confirmed_at)` com `on conflict (auth_id) do nothing`; no `update` grava `perfil.verificado_em = new.phone_confirmed_at`.
  - `interno.nome_curto_de(p_nome text) returns text` — primeiro nome + inicial do último nome + ".", espaços normalizados, até 20 caracteres; nome de uma palavra fica como está.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(5);
insert into auth.users (id, aud, role, phone) values ('00000000-0000-0000-0000-0000000000f1', 'authenticated', 'authenticated', '5569999990009');
select is((select count(*) from public.perfil where auth_id = '00000000-0000-0000-0000-0000000000f1')::int, 1, 'perfil criado com o usuário');
select is((select verificado_em from public.perfil where auth_id = '00000000-0000-0000-0000-0000000000f1'), null);
update auth.users set phone_confirmed_at = '2026-12-26 10:00-03' where id = '00000000-0000-0000-0000-0000000000f1';
select is((select verificado_em from public.perfil where auth_id = '00000000-0000-0000-0000-0000000000f1'), '2026-12-26 10:00-03'::timestamptz);
select is(interno.nome_curto_de('  Carlos   A.  Silva '), 'Carlos S.');
select is(interno.nome_curto_de('Bruno'), 'Bruno');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F03_auth_perfil.test.sql`
Expected: FAIL no primeiro `is` (0 perfis).

- [ ] **Step 3: Implementar o trigger e `interno.nome_curto_de`**

Função do trigger `security definer`, `set search_path = ''` (insere em `public.perfil`, qualificado), dono `postgres`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.` (inclui os testes da F02 com o apoio ajustado).

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0301_auth_perfil.sql supabase/tests/database/F02_00_apoio.test.sql supabase/tests/database/F03_auth_perfil.test.sql
git commit -m "feat(F03): perfil criado e verificado a partir do auth"
```

---

### Tarefa F03.3: Documentos legais, aceite, declaração 18+ e conta apta

**Files:**
- Create: `supabase/migrations/0302_documentos_legais.sql`
- Create: `supabase/tests/database/_apoio/F03_cenarios.psql`
- Test: `supabase/tests/database/F03_aceites.test.sql`

**Interfaces:**
- Consumes: `interno.perfil_atual`, `interno.falhar`, `public.perfil`, apoio `testes.*` (F02).
- Produces:
  - Tabela `public.documento_legal`: `id uuid pk`, `tipo text check (tipo in ('termos_uso','politica_privacidade'))`, `versao int`, `titulo text`, `conteudo text` (Markdown), `hash bytea not null` (= `sha256(conteudo)`), `obrigatorio boolean not null default true`, `publicado_em timestamptz not null`; `unique (tipo, versao)`. Vigente = maior `versao` por `tipo` com `publicado_em <= now()`. RLS: `select` para `anon`, `authenticated`. Imutável depois de publicado (trigger `documento_imutavel`).
  - Tabela `public.aceite_conta`: `id uuid pk`, `perfil_id uuid references public.perfil(id) on delete restrict`, `documento_id uuid references public.documento_legal(id) on delete restrict`, `declarou_18 boolean not null`, `aceito_em timestamptz not null default now()`, `origem text not null check (origem in ('web','app'))`, `hash_documento bytea not null`; `unique (perfil_id, documento_id)`. Append-only (trigger `aceite_imutavel`). RLS: `select` da própria linha.
  - Seed v1 dos dois documentos (texto provisório, D-14.5) com estes pontos obrigatórios: o app não recebe nem movimenta o dinheiro do bolão; não registra aposta nem paga prêmio; uso só por maiores de 18 anos; o telefone é a identidade; o organizador é o controlador dos dados do bolão e vê o telefone dos participantes do próprio bolão (D-14.3); participantes veem só nome curto e contagem de pagos; histórico do bolão é preservado e a identidade é removida na exclusão; exclusão pela página `/privacidade/excluir-conta`; exportação por suporte.
  - `public.ler_documentos_vigentes() returns table(tipo text, versao int, titulo text, conteudo text, hash_hex text, aceito boolean)` — `aceito` falso sem sessão. `rpc:anon`.
  - `public.registrar_aceites_conta(p_versoes jsonb, p_declarou_18 boolean) returns jsonb` — `p_versoes` = `{"termos_uso": 1, "politica_privacidade": 1}`; devolve `{"aceites": [{"tipo", "versao", "aceito_em"}]}`; idempotente (aceite repetido devolve o existente). Erros: `nao_autenticado`, `telefone_nao_verificado`, `conta_em_exclusao`, `maioridade_nao_declarada`, `aceite_incompleto` (falta documento obrigatório vigente), `versao_desatualizada` (versão diferente da vigente). Origem `'web'`. `rpc:autenticado`.
  - `interno.aceites_pendentes(p_perfil_id uuid) returns boolean` — falta aceite de algum documento obrigatório vigente ou da declaração 18+.
  - `interno.conta_apta(p_perfil_id uuid) returns boolean` — verdadeiro quando o perfil existe, tem telefone verificado (`perfil.verificado_em` não nulo), `status = 'ativo'` e `not interno.aceites_pendentes(p_perfil_id)`. Não lança erro (perfil nulo ou inexistente → `false`). `stable`, sem `EXECUTE` para o cliente.
  - `interno.exigir_conta_apta(p_perfil_id uuid) returns void` — trava o perfil `for share` e confere na ordem: perfil inexistente → `perfil_inexistente`; telefone não verificado → `telefone_nao_verificado`; status diferente de `ativo` → `conta_em_exclusao`; aceite faltando → `aceite_pendente`. Sem `EXECUTE` para o cliente. Usada por `criar_bolao`, `publicar_bolao` (F04) e `reservar_cotas`, `entrar_fila` (F05) como `interno.exigir_conta_apta(interno.perfil_atual())` — 04, fluxo 1, passo 5.
  - Cenários de teste (em `_apoio/F03_cenarios.psql`, incluído com `\ir` dentro da transação do teste): `testes.aceitar_documentos(p_perfil_id uuid) returns void` (aceita todos os vigentes com 18+).

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
\ir _apoio/F03_cenarios.psql
select plan(14);
select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
select is(interno.conta_apta(:'bruno'), false, 'sem aceite não está apta');
select testes.entrar_anonimo();
select is((select count(*) from public.ler_documentos_vigentes() where not aceito)::int, 2, 'visitante lê os dois documentos');
select testes.entrar_como(:'bruno');
select throws_ok($$ select public.registrar_aceites_conta('{"termos_uso":1,"politica_privacidade":1}', false) $$, 'P0001', 'maioridade_nao_declarada');
select throws_ok($$ select public.registrar_aceites_conta('{"termos_uso":1}', true) $$, 'P0001', 'aceite_incompleto');
select throws_ok($$ select public.registrar_aceites_conta('{"termos_uso":0,"politica_privacidade":1}', true) $$, 'P0001', 'versao_desatualizada');
select lives_ok($$ select public.registrar_aceites_conta('{"termos_uso":1,"politica_privacidade":1}', true) $$);
select lives_ok($$ select public.registrar_aceites_conta('{"termos_uso":1,"politica_privacidade":1}', true) $$, 'repetir é idempotente');
select testes.sair();
select is(interno.conta_apta(:'bruno'), true, 'aceite com 18+ deixa apta');
select lives_ok(format($$ select interno.exigir_conta_apta(%L) $$, :'bruno'));
-- pedido de exclusão: deixa de estar apta
update public.perfil set status = 'exclusao_solicitada' where id = :'bruno';
select throws_ok(format($$ select interno.exigir_conta_apta(%L) $$, :'bruno'), 'P0001', 'conta_em_exclusao');
update public.perfil set status = 'ativo' where id = :'bruno';
-- nova versão dos termos publicada: volta a ficar pendente
insert into public.documento_legal (tipo, versao, titulo, conteudo, hash, publicado_em) values ('termos_uso', 2, 'Termos de uso', 'texto v2', extensions.digest('texto v2', 'sha256'), now());
select is(interno.conta_apta(:'bruno'), false, 'termos novos pendentes');
select throws_ok(format($$ select interno.exigir_conta_apta(%L) $$, :'bruno'), 'P0001', 'aceite_pendente');
select throws_ok($$ update public.aceite_conta set declarou_18 = false $$, 'P0001', 'aceite_imutavel');
update auth.users set phone_confirmed_at = null where id = (select auth_id from public.perfil where id = :'bruno');
select throws_ok(format($$ select interno.exigir_conta_apta(%L) $$, :'bruno'), 'P0001', 'telefone_nao_verificado');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F03_aceites.test.sql`
Expected: FAIL com `function public.ler_documentos_vigentes() does not exist`.

- [ ] **Step 3: Implementar tabelas, seed v1, funções, grants e o apoio de teste**

`registrar_aceites_conta` grava um `aceite_conta` por documento obrigatório vigente, com `declarou_18 = p_declarou_18` e `hash_documento` do documento. Todas as funções `security definer` com `set search_path = ''` e objetos qualificados. `comment on function` com `rpc:anon` e `rpc:autenticado` conforme acima; `revoke execute ... from public, anon, authenticated` em `interno.conta_apta`, `interno.exigir_conta_apta` e `interno.aceites_pendentes`. `interno.exigir_conta_apta` reaproveita `interno.aceites_pendentes` (mesma regra de `interno.conta_apta`, com o código do primeiro motivo). `_apoio/F03_cenarios.psql` cria `testes.aceitar_documentos` com `create or replace` (o arquivo pode ser incluído por mais de um teste).

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.` (a varredura `F02_zz_*` continua verde).

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0302_documentos_legais.sql supabase/tests/database/_apoio/F03_cenarios.psql supabase/tests/database/F03_aceites.test.sql
git commit -m "feat(F03): documentos legais versionados, aceite, 18+ e conta apta"
```

---

### Tarefa F03.4: Minha conta no banco

**Files:**
- Create: `supabase/migrations/0303_minha_conta.sql`
- Test: `supabase/tests/database/F03_minha_conta.test.sql`

**Interfaces:**
- Consumes: `interno.perfil_atual`, `interno.aceites_pendentes`, `interno.nome_curto_de`, `public.pedido_privacidade` (F03.6 acrescenta o campo `pedido_privacidade` ao retorno; nesta tarefa ele sai `null`).
- Produces:
  - `public.ler_minha_conta() returns jsonb` — `{"perfil_id", "nome", "nome_curto", "telefone" (E.164 com "+", de auth.users.phone), "verificado_em", "revisao", "status", "aceites_pendentes" (bool), "ja_aceitou" (bool: existe algum aceite_conta), "pedido_privacidade": null | {"protocolo", "estado", "prazo_em", "liberacao_prevista"}}`. Erros `nao_autenticado`, `perfil_inexistente`. `rpc:autenticado`.
  - `public.atualizar_perfil(p_nome text, p_nome_curto text, p_revisao int) returns jsonb` — mesmo formato de `ler_minha_conta`. Regras: espaços normalizados; `nome` com 3 a 60 caracteres (`nome_invalido`); `p_nome_curto` nulo → `interno.nome_curto_de(p_nome)`, senão 2 a 20 caracteres (`nome_curto_invalido`); `p_revisao` diferente de `perfil.revisao` → `revisao_conflito`; status diferente de `ativo` → `conta_em_exclusao`; incrementa `revisao`. `rpc:autenticado`.
  - `public.ler_recursos_login() returns jsonb` — `{"otp_whatsapp": bool}` lido de `(interno.config_atual('megasena')).flags->'otp_whatsapp'` (F02); sem configuração vigente → `false`. Só expõe essa chave (nada de preço ou prazo). `rpc:anon` (A04 é antes do login).

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(8);
select testes.criar_usuario('+5569999990002') as bruno \gset
select testes.entrar_como(:'bruno');
select is(public.ler_minha_conta()->>'telefone', '+5569999990002');
select is((public.ler_minha_conta()->>'aceites_pendentes')::boolean, true);
select is(public.atualizar_perfil('  Bruno   Lima ', null, 1)->>'nome_curto', 'Bruno L.');
select is((public.ler_minha_conta()->>'revisao')::int, 2);
select throws_ok($$ select public.atualizar_perfil('Bruno Lima', null, 1) $$, 'P0001', 'revisao_conflito');
select throws_ok($$ select public.atualizar_perfil('Bo', null, 2) $$, 'P0001', 'nome_invalido');
select throws_ok($$ select public.atualizar_perfil('Bruno Lima', 'B', 2) $$, 'P0001', 'nome_curto_invalido');
select testes.entrar_anonimo();
select is(public.ler_recursos_login(), '{"otp_whatsapp": false}'::jsonb, 'WhatsApp desligado no seed (flags da F02)');
select testes.sair();
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F03_minha_conta.test.sql`
Expected: FAIL com `function public.ler_minha_conta() does not exist`.

- [ ] **Step 3: Implementar as três RPCs**

`atualizar_perfil` trava o perfil `for update` antes de comparar a revisão. As três com `security definer`, `set search_path = ''` e o comentário `rpc:` indicado.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0303_minha_conta.sql supabase/tests/database/F03_minha_conta.test.sql
git commit -m "feat(F03): ler_minha_conta, atualizar_perfil com revisao e recursos do login"
```

---

### Tarefa F03.5: `listar_meus_boloes`

**Files:**
- Create: `supabase/migrations/0304_meus_boloes.sql`
- Test: `supabase/tests/database/F03_meus_boloes.test.sql`

**Interfaces:**
- Consumes: `public.bolao`, `public.bolao_papel`, `public.concurso`, `interno.perfil_atual`.
- Produces (versão mínima; a F04.7 estende com `create or replace` e a mesma assinatura): `public.listar_meus_boloes(p_cursor text default null, p_limite int default 30) returns jsonb` → `{"itens": [{"bolao_id", "nome", "cor", "estado", "papel", "concurso_nome", "fecha_em", "sorteio_previsto_em", "total_cotas", "atualizado_em", "contagens", "passo_rascunho"}], "proximo_cursor"}` — bolões com papel ativo do usuário; `rascunho` só para o organizador; papel exibido por prioridade `organizador` > `coorganizador` > `participante`; ordem: estados ativos (`aberto`…`rateado`) por `fecha_em` crescente, depois `rascunho` por `atualizado_em` decrescente, depois `encerrado` e `cancelado` por `atualizado_em` decrescente. Nesta fase: `contagens` e `passo_rascunho` saem `null`, devolve até `p_limite` itens e `proximo_cursor` sai `null`. A F04.7 preenche `contagens` (de `interno.contagens_cotas`) e `passo_rascunho` e implementa o cursor, mantendo as chaves e a ordem testadas aqui. `rpc:autenticado`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(7);
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
select testes.criar_bolao(:'bruno', 'aberto', 'Bolão do Bruno') as x \gset
select testes.criar_bolao(:'carlos', 'fechado', 'Bolão da Firma 2026') as y \gset
select testes.criar_bolao(:'carlos', 'encerrado', 'Bolão Antigo') as z \gset
select testes.criar_bolao(:'carlos', 'rascunho', 'Rascunho do Carlos') as r \gset
select testes.dar_papel(:'y', :'bruno', 'participante');
select testes.dar_papel(:'z', :'bruno', 'participante');
select testes.dar_papel(:'r', :'bruno', 'participante');
select testes.entrar_como(:'bruno');
select is(jsonb_array_length(public.listar_meus_boloes()->'itens'), 3, 'não vê rascunho de outro organizador');
select is((select i->>'papel' from jsonb_array_elements(public.listar_meus_boloes()->'itens') i where i->>'bolao_id' = :'x'), 'organizador');
select is((select i->>'papel' from jsonb_array_elements(public.listar_meus_boloes()->'itens') i where i->>'bolao_id' = :'y'), 'participante');
select is(public.listar_meus_boloes()->'itens'->2->>'bolao_id', :'z', 'encerrado por último');
select is(public.listar_meus_boloes()->'itens'->0->>'concurso_nome', 'Mega da Virada 2026');
select is(jsonb_array_length(public.listar_meus_boloes(null, 1)->'itens'), 1, 'respeita p_limite');
select is(public.listar_meus_boloes()->>'proximo_cursor', null, 'cursor fica para a F04.7');
select testes.sair();
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F03_meus_boloes.test.sql`
Expected: FAIL com `function public.listar_meus_boloes() does not exist`.

- [ ] **Step 3: Implementar `public.listar_meus_boloes`**

`security definer`, `set search_path = ''`, `stable`, lê `public.bolao`, `public.bolao_papel` e `public.concurso` com o perfil de `interno.perfil_atual()`; `comment on function ... is 'rpc:autenticado'`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0304_meus_boloes.sql supabase/tests/database/F03_meus_boloes.test.sql
git commit -m "feat(F03): listar_meus_boloes por papel e urgencia"
```

---

### Tarefa F03.6: Pedido de exclusão (impedimentos, protocolo e consulta)

**Files:**
- Create: `supabase/migrations/0305_pedido_privacidade.sql`
- Test: `supabase/tests/database/F03_pedido_exclusao.test.sql`

**Interfaces:**
- Consumes: `interno.perfil_atual`, `public.executar_idempotente`, `interno.cfg_intervalo`, `interno.config_atual`, `public.config_vigente`, `public.bolao_papel`, `public.concurso`.
- Produces:
  - Tabela `public.pedido_privacidade`: `id uuid pk`, `perfil_id uuid null references public.perfil(id) on delete set null`, `tipo text not null check (tipo = 'exclusao')`, `protocolo text unique not null` (formato `PRV-XXXX-XXXX`, base32 Crockford, aleatório), `recibo_hash bytea not null` (sha256 do recibo de consulta, mostrado uma vez), `estado text not null check (estado in ('solicitado','agendado','concluido'))`, `confirmado_em timestamptz not null`, `prazo_em timestamptz not null` (= confirmação + `exclusao_prazo`, 30 dias, L-65), `liberacao_prevista timestamptz null`, `impedimentos jsonb not null default '[]'`, `retido jsonb null`, `concluido_em timestamptz null`, `falhas_consulta int not null default 0`, `ultima_falha_consulta_em timestamptz null`, `ultima_falha text null`, `ultima_falha_em timestamptz null`; índice único parcial `(perfil_id) where estado in ('solicitado','agendado')`. RLS: `select` do próprio pedido.
  - `interno.impedimentos_exclusao(p_perfil_id uuid) returns table(bolao_id uuid, bolao_nome text, motivo text, liberacao_prevista timestamptz)` — papel ativo `organizador` (motivo `organiza_bolao_em_andamento`) ou `participante` (motivo `participa_bolao_em_andamento`) em bolão fora de `rascunho`, `encerrado` e `cancelado`; `liberacao_prevista = concurso.sorteio_previsto_em + config_vigente(bolao).prazo_resgate_dias` dias. Versão conservadora: F06 e F12 substituem o corpo (mesma assinatura) para considerar só cota paga, devolução, rateio ou repasse aberto, inclusive em bolão cancelado com devolução pendente.
  - `public.consultar_impedimentos_exclusao() returns jsonb` — `{"impedimentos": [{"bolao_id", "bolao_nome", "motivo", "liberacao_prevista"}], "apaga_agora": ["nome", "nome_curto", "telefone", "sessoes"], "retido": ["aceites_de_documentos", "historico_dos_boloes"], "pedido_ativo": null | {"protocolo", "estado"}}`. `rpc:autenticado`.
  - `public.solicitar_exclusao(p_confirmacao text, p_chave text) returns jsonb` — `{"protocolo", "recibo" (só na criação; null na repetição), "estado", "prazo_em", "liberacao_prevista"}`. Regras: `p_confirmacao <> 'EXCLUIR'` → `confirmacao_invalida`; autenticação por OTP há mais de 10 minutos (claim `amr`, método `otp`) → `reautenticacao_necessaria`; pedido ativo existente ou mesma `p_chave` (`executar_idempotente(p_chave, 'solicitar_exclusao')`) → devolve o mesmo protocolo, sem recibo; perfil travado `for update`; `perfil.status = 'exclusao_solicitada'` (bloqueia novos vínculos por `exigir_conta_apta`). O pedido nunca é recusado por impedimento (L-65). `rpc:autenticado`.
  - `public.consultar_pedido_privacidade(p_protocolo text, p_recibo text) returns jsonb` — `{"protocolo", "estado", "confirmado_em", "prazo_em", "liberacao_prevista", "concluido_em"}`; protocolo inexistente ou recibo errado → `pedido_nao_encontrado` (mesma resposta, sem revelar existência); 5 recibos errados na última hora para o protocolo → `muitas_tentativas`. `rpc:anon`.
  - `ler_minha_conta` (F03.4) passa a preencher `pedido_privacidade`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(10);
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
select testes.criar_bolao(:'carlos', 'aberto') as b \gset
select testes.entrar_como(:'carlos');
select is(jsonb_array_length(public.consultar_impedimentos_exclusao()->'impedimentos'), 1);
select is((public.consultar_impedimentos_exclusao()->'impedimentos'->0->>'liberacao_prevista')::timestamptz, '2027-03-31 20:00-03'::timestamptz, 'sorteio 31/12 20:00 + 90 dias');
select throws_ok($$ select public.solicitar_exclusao('excluir', 'chave-exclusao-1') $$, 'P0001', 'confirmacao_invalida');
select public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-1') as p \gset
select ok((:'p'::jsonb)->>'protocolo' ~ '^PRV-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$');
select ok((:'p'::jsonb)->>'recibo' is not null);
select is(public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-2')->>'protocolo', (:'p'::jsonb)->>'protocolo', 'pedido ativo reaproveita o protocolo');
select is(public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-2')->>'recibo', null);
select testes.entrar_anonimo();
select is(public.consultar_pedido_privacidade((:'p'::jsonb)->>'protocolo', (:'p'::jsonb)->>'recibo')->>'estado', 'solicitado');
select throws_ok(format($$ select public.consultar_pedido_privacidade(%L, 'errado') $$, (:'p'::jsonb)->>'protocolo'), 'P0001', 'pedido_nao_encontrado');
select testes.entrar_como(:'carlos', interval '20 minutes');
select throws_ok($$ select public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-3') $$, 'P0001', 'reautenticacao_necessaria');
select testes.sair();
select * from finish();
rollback;
```
(O último caso é de outra sessão do mesmo usuário com login antigo: a checagem de reautenticação vem antes da busca por pedido ativo.)

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F03_pedido_exclusao.test.sql`
Expected: FAIL com `function public.consultar_impedimentos_exclusao() does not exist`.

- [ ] **Step 3: Implementar tabela e funções**

Protocolo e recibo com `extensions.gen_random_bytes` codificados em base32 Crockford (recibo com 24 caracteres). Funções `security definer` com `set search_path = ''` e objetos qualificados; `comment on function` com `rpc:autenticado` (`consultar_impedimentos_exclusao`, `solicitar_exclusao`) e `rpc:anon` (`consultar_pedido_privacidade`); `interno.impedimentos_exclusao` sem `EXECUTE` para o cliente. Falha de recibo incrementa `falhas_consulta` numa subtransação que não é desfeita pelo erro (gravar antes de lançar, com `exception` capturada só para o incremento).

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0305_pedido_privacidade.sql supabase/migrations/0303_minha_conta.sql supabase/tests/database/F03_pedido_exclusao.test.sql
git commit -m "feat(F03): pedido de exclusao com impedimentos, protocolo e consulta"
```

---

### Tarefa F03.7: Execução da exclusão (desvincular titular e pg_cron)

**Files:**
- Create: `supabase/migrations/0306_execucao_exclusao.sql`
- Test: `supabase/tests/database/F03_execucao_exclusao.test.sql`

**Interfaces:**
- Consumes: `public.pedido_privacidade`, `interno.impedimentos_exclusao`, `public.registrar_evento`, `public.travar_bolao`.
- Produces:
  - `interno.desvincular_titular(p_perfil_id uuid) returns void` — trava o perfil; desativa papel `coorganizador`; cancela os `rascunho` que o titular organiza (`estado = 'cancelado'`, `cancelado_motivo = 'conta_excluida'`, evento `bolao_cancelado` com `{"motivo": "conta_excluida"}`); grava no perfil `nome = null`, `nome_curto = 'Participante removido'`, `status = 'excluido'`; apaga a linha de `auth.users` (o Auth apaga identidades, sessões e refresh tokens; `perfil.auth_id` vira `null` pela FK). Preserva `aceite_conta`, `evento_auditoria`, papéis e FKs históricas. F05 (participante e participante_privado) e F12 (chave de prêmio) substituem o corpo acrescentando os seus passos, mantendo estes.
  - `interno.executar_exclusao(p_pedido_id uuid) returns text` — trava o pedido e o perfil; sem impedimentos → `desvincular_titular`, `estado = 'concluido'`, `concluido_em`, `retido = ["aceites_de_documentos","historico_dos_boloes"]`; com impedimentos → `estado = 'agendado'`, `impedimentos` e `liberacao_prevista` = maior data. Devolve o novo estado.
  - `interno.processar_pedidos_privacidade(p_limite int default 50) returns int` — pedidos `solicitado` e `agendado`, `for update skip locked`; erro num pedido grava `ultima_falha`/`ultima_falha_em` e segue para o próximo (a parte já apagada continua apagada — 04, fluxo 2). Devolve quantos concluíram.
  - Job `pg_cron` `processar_pedidos_privacidade`, `*/15 * * * *`, chamando `select interno.processar_pedidos_privacidade()` (sem segredo no texto do job).

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
\ir _apoio/F03_cenarios.psql
select plan(9);
select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
select testes.aceitar_documentos(:'bruno');
select testes.criar_bolao(:'carlos', 'aberto') as b \gset
select testes.criar_bolao(:'bruno', 'rascunho') as rasc \gset
select (select auth_id from public.perfil where id = :'bruno') as bruno_auth \gset
select testes.entrar_como(:'bruno');
select public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-b') as pb \gset
select testes.entrar_como(:'carlos');
select public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-c') as pc \gset
select testes.sair();
select is(interno.processar_pedidos_privacidade(), 1, 'só Bruno conclui');
select is((select status from public.perfil where id = :'bruno'), 'excluido');
select is((select nome_curto from public.perfil where id = :'bruno'), 'Participante removido');
select is((select count(*) from auth.users where id = :'bruno_auth')::int, 0, 'usuário do Auth apagado');
select is((select count(*) from public.aceite_conta where perfil_id = :'bruno')::int, 2, 'prova de aceite retida');
select is((select estado from public.bolao where id = :'rasc'), 'cancelado');
select is((select estado from public.pedido_privacidade where protocolo = (:'pc'::jsonb)->>'protocolo'), 'agendado', 'Carlos organiza bolão aberto');
update public.bolao set estado = 'encerrado' where id = :'b';
select is(interno.processar_pedidos_privacidade(), 1, 'obrigação encerrada libera');
select ok(exists(select 1 from cron.job where jobname = 'processar_pedidos_privacidade' and schedule = '*/15 * * * *'));
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F03_execucao_exclusao.test.sql`
Expected: FAIL com `function interno.processar_pedidos_privacidade() does not exist`.

- [ ] **Step 3: Implementar funções e agendar o job**

`create extension if not exists pg_cron` se a F00 não tiver criado. Funções `interno.*` com `security definer`, `set search_path = ''`, objetos qualificados (`public.`, `auth.users`, `cron.schedule`) e sem `EXECUTE` para o cliente. O cancelamento do rascunho grava o evento por `public.registrar_evento` (cadeia com `interno.evento_canonico`, F02). Ordem de locks: pedido → perfil → bolão (só no cancelamento do rascunho, via `travar_bolao`).

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0306_execucao_exclusao.sql supabase/tests/database/F03_execucao_exclusao.test.sql
git commit -m "feat(F03): execucao da exclusao com desvinculo do titular e pg_cron"
```

---

### Tarefa F03.8: App — sessão, repositórios e redirecionamento do go_router

**Files:**
- Create: `app/lib/funcionalidades/auth/dados/telefone.dart`
- Create: `app/lib/funcionalidades/auth/dados/erros_auth.dart`
- Create: `app/lib/funcionalidades/auth/dados/autenticacao_repositorio.dart`
- Create: `app/lib/funcionalidades/auth/estado/sessao.dart`
- Create: `app/lib/funcionalidades/auth/estado/redirecionamento.dart`
- Create: `app/lib/funcionalidades/conta/dados/modelos.dart`
- Create: `app/lib/funcionalidades/conta/dados/conta_repositorio.dart`
- Create: `app/lib/funcionalidades/conta/estado/minha_conta.dart`
- Modify: `app/lib/rotas.dart` (redirect e rotas da F03), `app/lib/nucleo/erros.dart` (mensagens da F03)
- Test: `app/test/funcionalidades/auth/telefone_test.dart`, `app/test/funcionalidades/auth/erros_auth_test.dart`, `app/test/funcionalidades/auth/redirecionamento_test.dart`, `app/test/funcionalidades/conta/conta_repositorio_test.dart`

**Interfaces:**
- Consumes: `supabaseProvider`, `chamarRpc`, `ErroApp`, `mensagemDoCodigo` (F00); RPCs das F03.3–F03.6.
- Produces:
  - `String? normalizarTelefoneBr(String entrada)` → `+55` + 11 dígitos (DDD sem zero + celular começando com 9) ou `null`; `String formatarTelefoneBr(String e164)` → `(69) 99999-0002`.
  - `class ErroLimiteEnvio extends ErroApp { final int segundos; }`; `ErroApp traduzirErroAuth(AuthException e)` — `captcha_failed` → `captcha_recusado`; `over_sms_send_rate_limit` → `ErroLimiteEnvio` (`otp_limite_envio`, segundos lidos de "after N seconds", padrão 60); `otp_expired` → `codigo_invalido_ou_expirado`; `over_request_rate_limit` → `tentativas_excedidas`; `sms_send_failed` → `falha_envio_sms`; `validation_failed` → `telefone_invalido`; outros → `erro_login`.
  - `class AutenticacaoRepositorio { Future<void> enviarCodigo({required String telefoneE164, required String captchaToken}); Future<void> confirmarCodigo({required String telefoneE164, required String codigo}); Future<void> sair(); }` — `sair` chama `signOut(scope: SignOutScope.local)` e, se a rede falhar, remove a sessão local mesmo assim.
  - `final sessaoProvider = StreamProvider<Session?>` (de `onAuthStateChange`, com o valor inicial de `currentSession`); `final autenticacaoRepositorioProvider = Provider<AutenticacaoRepositorio>`; `class FluxoLogin { final String telefoneE164; final String? redirectTo; final bool reautenticar; }` e `final fluxoLoginProvider = NotifierProvider<FluxoLoginNotifier, FluxoLogin?>`.
  - Modelos: `MinhaConta { perfilId, nome, nomeCurto, telefoneE164, revisao, status, aceitesPendentes, jaAceitou, PedidoResumo? pedidoPrivacidade }`, `DocumentoVigente { tipo, versao, titulo, conteudo, aceito }`, `ImpedimentosExclusao { List<Impedimento> impedimentos; PedidoResumo? pedidoAtivo }`, `Impedimento { bolaoId, bolaoNome, motivo, liberacaoPrevista }`, `PedidoExclusao { protocolo, String? recibo, estado, prazoEm, liberacaoPrevista }`, `PedidoResumo { protocolo, estado, prazoEm, liberacaoPrevista, concluidoEm }`.
  - `class ContaRepositorio { Future<MinhaConta> lerMinhaConta(); Future<MinhaConta> atualizarPerfil({required String nome, String? nomeCurto, required int revisao}); Future<List<DocumentoVigente>> lerDocumentosVigentes(); Future<void> registrarAceites({required Map<String, int> versoes, required bool declarou18}); Future<ImpedimentosExclusao> consultarImpedimentos(); Future<PedidoExclusao> solicitarExclusao({required String chave}); Future<PedidoResumo> consultarPedido({required String protocolo, required String recibo}); Future<RecursosLogin> lerRecursosLogin(); }`; `class RecursosLogin { final bool otpWhatsapp; }` (de `ler_recursos_login`); `final recursosLoginProvider = FutureProvider<RecursosLogin>` (falha de rede → `otpWhatsapp: false`); `final contaRepositorioProvider`; `final minhaContaProvider = FutureProvider<MinhaConta?>` (null sem sessão; recarrega quando a sessão muda).
  - `const rotasPublicas` = `/`, `/onboarding`, `/entrar`, `/entrar/codigo`, `/verificar`, `/privacidade/excluir-conta` e os prefixos `/b/` e `/v/`; `bool ehRotaPublica(String caminho)` (outras fases com rota pública acrescentam aqui).
  - `String destinoSeguro(String? redirectTo)` — só caminho interno começando com uma `/`, sem `//`, sem esquema e diferente de `/entrar…`; senão `/inicio`.
  - `String? decidirRedirecionamento({required Uri destino, required bool logado, required bool? nuncaAceitou})` — regras na ordem: sem sessão e rota protegida → `/entrar?redirectTo=<destino codificado>`; com sessão em `/entrar` ou `/entrar/codigo` sem `reautenticar=1` → `destinoSeguro(redirectTo)`; com sessão, `nuncaAceitou == true` e rota fora de `/conta/termos`, `/perfil`, `/privacidade/…` e das públicas → `/conta/termos?redirectTo=<destino>`; senão `null`. `nuncaAceitou == null` (conta carregando) não redireciona por aceite.
  - `rotasProvider` (F00) ganha `redirect` com `decidirRedirecionamento` e `refreshListenable` ligado a `sessaoProvider` e `minhaContaProvider`; registra `/`, `/onboarding`, `/entrar`, `/entrar/codigo`, `/inicio`, `/perfil`, `/conta/termos`, `/privacidade/excluir-conta` (telas das F03.9–F03.14).
  - Mensagens novas em `mensagemDoCodigo`: `captcha_recusado` "Confirme que você não é um robô e tente de novo."; `otp_limite_envio` "Aguarde para pedir outro código."; `codigo_invalido_ou_expirado` "Código errado ou vencido. Confira ou peça outro."; `tentativas_excedidas` "Muitas tentativas. Espere alguns minutos."; `falha_envio_sms` "Não conseguimos enviar o SMS. Tente de novo em instantes."; `telefone_invalido` "Confira o número com DDD."; `erro_login` "Não foi possível entrar. Tente de novo."; `aceite_pendente` "Aceite os termos atualizados para continuar."; `conta_em_exclusao` "Sua conta está em exclusão."; `telefone_nao_verificado` "Confirme seu celular para continuar."; `maioridade_nao_declarada` "O Cota Certa é só para maiores de 18 anos."; `versao_desatualizada` "Os termos mudaram. Leia a versão nova."; `aceite_incompleto` "Aceite os dois documentos para continuar."; `nome_invalido` "Use de 3 a 60 caracteres no nome."; `nome_curto_invalido` "Use de 2 a 20 caracteres no nome curto."; `revisao_conflito` "Seus dados mudaram em outro aparelho. Confira e salve de novo."; `confirmacao_invalida` "Digite EXCLUIR para confirmar."; `reautenticacao_necessaria` "Confirme seu celular de novo para pedir a exclusão."; `pedido_nao_encontrado` "Protocolo ou recibo não confere."; `muitas_tentativas` "Muitas tentativas. Tente de novo em uma hora."

- [ ] **Step 1: Escrever os testes que falham**

```dart
// telefone_test.dart
test('normaliza formatos brasileiros', () {
  expect(normalizarTelefoneBr('(69) 99999-0002'), '+5569999990002');
  expect(normalizarTelefoneBr('+55 69 99999 0002'), '+5569999990002');
  expect(normalizarTelefoneBr('069999990002'), '+5569999990002');
  expect(normalizarTelefoneBr('6933330002'), isNull); // 10 dígitos
  expect(normalizarTelefoneBr('69899990002'), isNull); // não começa com 9
  expect(formatarTelefoneBr('+5569999990002'), '(69) 99999-0002');
});
// erros_auth_test.dart
test('limite de envio traz os segundos', () {
  final e = traduzirErroAuth(AuthException('For security purposes, you can only request this after 42 seconds.', statusCode: '429', code: 'over_sms_send_rate_limit'));
  expect(e, isA<ErroLimiteEnvio>().having((x) => x.segundos, 'segundos', 42));
  expect(traduzirErroAuth(AuthException('x', code: 'otp_expired')).codigo, 'codigo_invalido_ou_expirado');
  expect(traduzirErroAuth(AuthException('x', code: 'captcha_failed')).codigo, 'captcha_recusado');
});
// redirecionamento_test.dart
test('sem sessão em rota protegida vai para /entrar com redirectTo', () {
  expect(decidirRedirecionamento(destino: Uri.parse('/bolao/abc/meu-premio'), logado: false, nuncaAceitou: null), '/entrar?redirectTo=%2Fbolao%2Fabc%2Fmeu-premio');
});
test('rotas públicas passam sem sessão', () {
  for (final r in ['/b/FIRMA26', '/v/K7Q2', '/verificar', '/privacidade/excluir-conta', '/onboarding']) {
    expect(decidirRedirecionamento(destino: Uri.parse(r), logado: false, nuncaAceitou: null), isNull);
  }
});
test('logado em /entrar volta ao destino seguro', () {
  expect(decidirRedirecionamento(destino: Uri.parse('/entrar?redirectTo=%2Fbolao%2Fabc'), logado: true, nuncaAceitou: false), '/bolao/abc');
  expect(decidirRedirecionamento(destino: Uri.parse('/entrar?reautenticar=1&redirectTo=%2Fprivacidade%2Fexcluir-conta'), logado: true, nuncaAceitou: false), isNull);
});
test('nunca aceitou os termos vai para X03, mas pode ver perfil e privacidade', () {
  expect(decidirRedirecionamento(destino: Uri.parse('/inicio'), logado: true, nuncaAceitou: true), '/conta/termos?redirectTo=%2Finicio');
  expect(decidirRedirecionamento(destino: Uri.parse('/perfil'), logado: true, nuncaAceitou: true), isNull);
});
test('redirectTo externo é descartado', () {
  expect(destinoSeguro('https://golpe.com'), '/inicio');
  expect(destinoSeguro('//golpe.com'), '/inicio');
  expect(destinoSeguro('/entrar/codigo'), '/inicio');
  expect(destinoSeguro('/bolao/abc'), '/bolao/abc');
});
```
`conta_repositorio_test.dart`: com um `SupabaseClient` falso (ou `chamarRpc` substituído por override), `lerMinhaConta` converte o JSON de `ler_minha_conta` da F03.4 (`telefone` → `telefoneE164`, `aceites_pendentes` → `aceitesPendentes`), e um erro `P0001 revisao_conflito` vira `ErroApp('revisao_conflito', …)`.

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/funcionalidades/auth test/funcionalidades/conta`
Expected: FAIL com erros de compilação (`normalizarTelefoneBr` não definido).

- [ ] **Step 3: Implementar os arquivos e ligar o `redirect` no `rotasProvider`**

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/auth app/lib/funcionalidades/conta app/lib/rotas.dart app/lib/nucleo/erros.dart app/test/funcionalidades
git commit -m "feat(F03): sessao, repositorios de conta e redirecionamento pos-login"
```

---

### Tarefa F03.9: App — A01 Splash e A02 Onboarding

**Files:**
- Create: `app/lib/funcionalidades/auth/estado/onboarding.dart`
- Create: `app/lib/funcionalidades/auth/telas/splash_tela.dart`
- Create: `app/lib/funcionalidades/auth/telas/onboarding_tela.dart`
- Test: `app/test/funcionalidades/auth/splash_tela_test.dart`, `app/test/funcionalidades/auth/onboarding_tela_test.dart`

**Interfaces:**
- Consumes: `sessaoProvider`, `temaCotaCerta()`, `rotasProvider`.
- Produces:
  - `final onboardingVistoProvider = AsyncNotifierProvider<OnboardingVisto, bool>` (chave `onboarding_visto` no `SharedPreferences`; `marcarVisto()`).
  - `String destinoInicial({required bool logado, required bool onboardingVisto})` → `/inicio` | `/entrar` | `/onboarding`.
  - `SplashTela` (A01): logo, wordmark "Cota Certa", slogan "Bolão entre amigos, tudo certinho.", selo "Mega da Virada 2026"; animação compacta (até 2 s, respeita `disableAnimations`) que libera a navegação assim que a sessão resolve; toque avança se a animação acabou.
  - `OnboardingTela` (A02): três slides com os textos "Organize o bolão da galera", "O dinheiro vai direto para quem organiza", "Tudo selado e conferido"; botões "Pular", "Continuar" e "Começar"; grava `onboarding_visto` e vai para `/entrar`.

- [ ] **Step 1: Escrever os testes que falham**

```dart
test('destino inicial', () {
  expect(destinoInicial(logado: true, onboardingVisto: false), '/inicio');
  expect(destinoInicial(logado: false, onboardingVisto: true), '/entrar');
  expect(destinoInicial(logado: false, onboardingVisto: false), '/onboarding');
});
testWidgets('A01 mostra wordmark e slogan e navega quando a sessão resolve', (t) async {
  // ProviderScope com sessaoProvider = Stream.value(null) e onboardingVisto = true; GoRouter com /entrar de teste
  await t.pumpWidget(app);
  expect(find.text('Cota Certa'), findsOneWidget);
  expect(find.text('Bolão entre amigos, tudo certinho.'), findsOneWidget);
  await t.pumpAndSettle(const Duration(seconds: 3));
  expect(find.byKey(const Key('rota-entrar')), findsOneWidget);
});
testWidgets('A02 "Pular" grava onboarding_visto e abre /entrar', (t) async {
  SharedPreferences.setMockInitialValues({});
  await t.pumpWidget(app);
  await t.tap(find.text('Pular'));
  await t.pumpAndSettle();
  expect((await SharedPreferences.getInstance()).getBool('onboarding_visto'), isTrue);
  expect(find.byKey(const Key('rota-entrar')), findsOneWidget);
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/funcionalidades/auth/splash_tela_test.dart test/funcionalidades/auth/onboarding_tela_test.dart`
Expected: FAIL de compilação (`destinoInicial` não definido).

- [ ] **Step 3: Implementar as duas telas e o provider**

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/auth app/test/funcionalidades/auth
git commit -m "feat(F03): telas A01 splash e A02 onboarding"
```

---

### Tarefa F03.10: App — A03 Entrar com celular e A04 Código

**Files:**
- Modify: `app/pubspec.yaml` (`cloudflare_turnstile`)
- Create: `app/lib/funcionalidades/auth/dados/captcha.dart`
- Create: `app/lib/funcionalidades/auth/telas/entrar_tela.dart`
- Create: `app/lib/funcionalidades/auth/telas/codigo_tela.dart`
- Test: `app/test/funcionalidades/auth/entrar_tela_test.dart`, `app/test/funcionalidades/auth/codigo_tela_test.dart`

**Interfaces:**
- Consumes: `AutenticacaoRepositorio`, `fluxoLoginProvider`, `normalizarTelefoneBr`, `formatarTelefoneBr`, `traduzirErroAuth`, `ErroLimiteEnvio`, `minhaContaProvider`, `destinoSeguro`, `lerDocumentosVigentes` (links dos documentos), `recursosLoginProvider` (F03.8; espelha `config_loteria.flags.otp_whatsapp` da F02 por `public.ler_recursos_login()`; desligado se a leitura falhar).
- Produces:
  - `abstract interface class Captcha { Widget construir({required void Function(String token) aoResolver}); void reiniciar(); }`; `CaptchaTurnstile` (site key de `String.fromEnvironment('CAPTCHA_SITE_KEY')`); `final captchaProvider = Provider<Captcha>`.
  - `EntrarTela` (A03, `/entrar`, lê `redirectTo` e `reautenticar` da URL): campo de celular com +55; captcha; botão "Receber código" desabilitado até telefone válido e captcha resolvido; links "Termos de uso" e "Política de privacidade" abrem folha com o texto vigente; aviso "Só para maiores de 18 anos."; erros: telefone inválido, captcha recusado (reinicia o captcha), limite de envio com contagem "Tente de novo em 0:42", falha do SMS; sem rede: "Sem internet. Conecte-se para receber o código."; sucesso grava `FluxoLogin` e vai para `/entrar/codigo`.
  - `CodigoTela` (A04, `/entrar/codigo`): sem `FluxoLogin` volta para `/entrar`; mostra o número formatado e "Trocar número"; 6 caixas com envio automático no 6º dígito; "Reenviar código" habilitado após 60 s, pede novo captcha; aviso fixo "Ninguém do Cota Certa pede este código, nem o organizador."; "Receber pelo WhatsApp" só quando `recursosLoginProvider` traz `otpWhatsapp: true` (reenvio com `channel: OtpChannel.whatsapp`); erros: código errado ou vencido (limpa as caixas), tentativas excedidas; sem rede mantém os dígitos e mostra "Tentar novamente". Sucesso: recarrega `minhaContaProvider`; se `aceitesPendentes` → `/conta/termos?redirectTo=<destinoSeguro(fluxo.redirectTo)>`; senão → `destinoSeguro(fluxo.redirectTo)`; limpa o `FluxoLogin`.

- [ ] **Step 1: Escrever os testes que falham**

```dart
testWidgets('A03: botão só habilita com telefone válido e captcha resolvido', (t) async {
  await t.pumpWidget(appCom(captcha: CaptchaFalso(resolveCom: null)));
  await t.enterText(find.byKey(const Key('campo-celular')), '69 99999-0002');
  await t.pump();
  expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Receber código')).onPressed, isNull);
  captchaFalso.resolver('tok');
  await t.pump();
  expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Receber código')).onPressed, isNotNull);
});
testWidgets('A03: envia E.164 e vai para o código', (t) async {
  final repo = RepoAuthFalso();
  // ... preencher, resolver captcha, tocar
  await t.tap(find.text('Receber código'));
  await t.pumpAndSettle();
  expect(repo.enviados.single, ('+5569999990002', 'tok'));
  expect(find.byKey(const Key('rota-codigo')), findsOneWidget);
});
testWidgets('A03: limite de envio mostra contagem regressiva', (t) async {
  final repo = RepoAuthFalso(erroNoEnvio: ErroLimiteEnvio(42));
  // ... tocar em Receber código
  expect(find.text('Tente de novo em 0:42'), findsOneWidget);
  await t.pump(const Duration(seconds: 2));
  expect(find.text('Tente de novo em 0:40'), findsOneWidget);
});
testWidgets('A04: 6º dígito confirma; aceite pendente leva a X03 preservando o destino', (t) async {
  // FluxoLogin('+5569999990002', redirectTo: '/bolao/abc'); minhaConta com aceitesPendentes: true
  await t.enterText(find.byKey(const Key('campo-codigo')), '123456');
  await t.pumpAndSettle();
  expect(repo.confirmados.single, ('+5569999990002', '123456'));
  expect(rotaAtual(), '/conta/termos?redirectTo=%2Fbolao%2Fabc');
});
testWidgets('A04: código errado limpa as caixas e mostra a mensagem', (t) async {
  // repo.erroNaConfirmacao = traduzirErroAuth(AuthException('x', code: 'otp_expired'))
  expect(find.text('Código errado ou vencido. Confira ou peça outro.'), findsOneWidget);
});
testWidgets('A04: reenviar só depois de 60 s e mostra o aviso de segurança', (t) async {
  expect(find.text('Ninguém do Cota Certa pede este código, nem o organizador.'), findsOneWidget);
  expect(t.widget<TextButton>(find.widgetWithText(TextButton, 'Reenviar código')).onPressed, isNull);
  await t.pump(const Duration(seconds: 60));
  expect(t.widget<TextButton>(find.widgetWithText(TextButton, 'Reenviar código')).onPressed, isNotNull);
});
testWidgets('A04 sem fluxo de login volta para /entrar', (t) async { /* FluxoLogin null */ });
testWidgets('A04: "Receber pelo WhatsApp" só com a flag otp_whatsapp', (t) async {
  // recursosLoginProvider = RecursosLogin(otpWhatsapp: false)
  expect(find.text('Receber pelo WhatsApp'), findsNothing);
  // recursosLoginProvider = RecursosLogin(otpWhatsapp: true)
  expect(find.text('Receber pelo WhatsApp'), findsOneWidget);
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/funcionalidades/auth/entrar_tela_test.dart test/funcionalidades/auth/codigo_tela_test.dart`
Expected: FAIL de compilação (`EntrarTela` não definida).

- [ ] **Step 3: Implementar captcha, A03 e A04**

`flutter pub add cloudflare_turnstile`. O token do captcha é de uso único: `reiniciar()` após cada envio, com ou sem erro.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/pubspec.yaml app/pubspec.lock app/lib/funcionalidades/auth app/test/funcionalidades/auth
git commit -m "feat(F03): telas A03 entrar com celular e A04 codigo com captcha"
```

---

### Tarefa F03.11: App — X03 Termos, privacidade e 18+

**Files:**
- Create: `app/lib/funcionalidades/conta/telas/termos_tela.dart`
- Test: `app/test/funcionalidades/conta/termos_tela_test.dart`

**Interfaces:**
- Consumes: `ContaRepositorio.lerDocumentosVigentes`, `registrarAceites`, `atualizarPerfil`, `minhaContaProvider`, `destinoSeguro`.
- Produces: `TermosTela` (X03, `/conta/termos`, parâmetros `redirectTo` e `modo=leitura`): título "Termos e privacidade"; os dois documentos vigentes com versão; campo "Seu nome" só quando `MinhaConta.nome` é nulo (salvo por `atualizarPerfil` antes do aceite); caixas "Tenho 18 anos ou mais" e "Li e aceito os Termos de uso e a Política de privacidade"; botão "Aceitar e continuar" desabilitado até as duas caixas (e o nome, quando pedido); texto fixo "O Cota Certa é só para maiores de 18 anos."; "Agora não" só quando `jaAceitou` (nova versão: leitura e obrigações continuam, reservar e publicar ficam bloqueados — L-63); `versao_desatualizada` recarrega os documentos e mostra a mensagem; sucesso recarrega `minhaContaProvider` e vai para `destinoSeguro(redirectTo)`. Em `modo=leitura` mostra só os textos e as datas de aceite.

- [ ] **Step 1: Escrever os testes que falham**

```dart
testWidgets('X03 primeiro acesso: pede nome, 18+ e aceite; envia as versões vigentes', (t) async {
  // MinhaConta(nome: null, jaAceitou: false); documentos termos_uso v1, politica_privacidade v1
  expect(find.text('Agora não'), findsNothing);
  await t.enterText(find.byKey(const Key('campo-nome')), 'Bruno Lima');
  await t.tap(find.text('Tenho 18 anos ou mais'));
  await t.tap(find.text('Li e aceito os Termos de uso e a Política de privacidade'));
  await t.tap(find.text('Aceitar e continuar'));
  await t.pumpAndSettle();
  expect(repo.perfisAtualizados.single.nome, 'Bruno Lima');
  expect(repo.aceites.single, ({'termos_uso': 1, 'politica_privacidade': 1}, true));
  expect(rotaAtual(), '/bolao/abc'); // redirectTo da URL
});
testWidgets('X03 sem 18+ não deixa continuar', (t) async {
  await t.tap(find.text('Li e aceito os Termos de uso e a Política de privacidade'));
  await t.pump();
  expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Aceitar e continuar')).onPressed, isNull);
});
testWidgets('X03 versão mudou durante a leitura: recarrega e avisa', (t) async {
  // repo.registrarAceites lança ErroApp('versao_desatualizada'); depois documentos com termos_uso v2
  expect(find.text('Os termos mudaram. Leia a versão nova.'), findsOneWidget);
  expect(find.textContaining('versão 2'), findsOneWidget);
});
testWidgets('X03 nova versão para quem já aceitou mostra "Agora não"', (t) async { /* jaAceitou: true */ });
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/funcionalidades/conta/termos_tela_test.dart`
Expected: FAIL de compilação (`TermosTela` não definida).

- [ ] **Step 3: Implementar `TermosTela`**

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/conta/telas/termos_tela.dart app/test/funcionalidades/conta/termos_tela_test.dart
git commit -m "feat(F03): tela X03 de termos, privacidade e 18+"
```

---

### Tarefa F03.12: App — A05 Início

**Files:**
- Create: `app/lib/funcionalidades/inicio/dados/inicio_repositorio.dart`
- Create: `app/lib/funcionalidades/inicio/estado/meus_boloes.dart`
- Create: `app/lib/funcionalidades/inicio/telas/inicio_tela.dart`
- Create: `app/lib/funcionalidades/inicio/telas/entrar_com_codigo.dart`
- Create: `app/lib/nucleo/barra_inferior.dart`
- Test: `app/test/funcionalidades/inicio/inicio_tela_test.dart`, `app/test/funcionalidades/inicio/entrar_com_codigo_test.dart`

**Interfaces:**
- Consumes: `listar_meus_boloes` (F03.5), `minhaContaProvider`, `formatarDataHora`, `chamarRpc`.
- Produces:
  - `class BolaoResumo { bolaoId, nome, cor, estado, papel, concursoNome, DateTime? fechaEm, DateTime sorteioPrevistoEm, int? totalCotas, int? cotasPagas, int? cotasReservadas, String? passoRascunho }` (lido de `itens`; `cotasPagas`, `cotasReservadas` e `passoRascunho` ficam nulos até a F04.7 preencher `contagens` e `passo_rascunho`); `class InicioRepositorio { Future<List<BolaoResumo>> listarMeusBoloes(); }`; `final meusBoloesProvider = FutureProvider<List<BolaoResumo>>`.
  - `String? normalizarCodigoConvite(String entrada)` — maiúsculas, sem espaços, 4 a 12 letras ou números, senão `null`; `Future<void> mostrarEntrarComCodigo(BuildContext context)` — modal "Entrar com código" que navega para `/b/<CODIGO>` (tela da F05).
  - `class DestinoBarra { final String rotulo; final IconData icone; final String rota; }`; `BarraInferior({required List<DestinoBarra> destinos, required String rotaAtual})`; `final destinosBarraProvider = Provider<List<DestinoBarra>>` com `Bolões` (`/inicio`) e `Perfil` (`/perfil`) — F13 e F14 acrescentam `Bilhetes` e `Avisos`.
  - `InicioTela` (A05, `/inicio`): saudação "Oi, <primeiro nome do nome curto>"; card de destaque com o primeiro bolão ativo ("Fecha em N dias", concurso, data do sorteio); lista "Seus bolões" com papel (`organiza`/`participa`/`co-organiza`) e status; banner "Os termos foram atualizados. Revise para reservar ou publicar." quando `aceitesPendentes`; vazio "Você ainda não está em nenhum bolão" com "Criar meu primeiro bolão" (`/bolao/novo/nome`, F04) e "Entrar com código"; erro com "Tentar novamente"; puxar para atualizar. Toques: rascunho → `/bolao/novo/<passoRascunho ?? 'nome'>?rascunho=<id>` (F04 retoma), organiza → `/bolao/:id` (F04), participa → `/bolao/:id` até a F05 definir o destino da carteira.

- [ ] **Step 1: Escrever os testes que falham**

```dart
testWidgets('A05 lista bolões com papel e saudação', (t) async {
  // meusBoloes = [BolaoResumo(nome: 'Bolão da Firma 2026', papel: 'organizador', estado: 'aberto', fechaEm: 30/12 18:00), BolaoResumo(nome: 'Bolão do RH', papel: 'participante', estado: 'fechado', ...)]
  // minhaConta.nomeCurto = 'Bruno L.'; relógio fixo em 26/12/2026 10:00 -03
  expect(find.text('Oi, Bruno'), findsOneWidget);
  expect(find.text('Bolão da Firma 2026'), findsWidgets);
  expect(find.text('organiza'), findsOneWidget);
  expect(find.text('participa'), findsOneWidget);
  expect(find.text('Fecha em 4 dias'), findsOneWidget);
});
testWidgets('A05 vazio mostra as duas ações', (t) async {
  expect(find.text('Você ainda não está em nenhum bolão'), findsOneWidget);
  await t.tap(find.text('Criar meu primeiro bolão'));
  await t.pumpAndSettle();
  expect(rotaAtual(), '/bolao/novo/nome');
});
testWidgets('A05 erro permite tentar de novo', (t) async {
  // primeira chamada lança ErroApp('erro_desconhecido', ...), segunda devolve []
  await t.tap(find.text('Tentar novamente'));
  await t.pumpAndSettle();
  expect(repo.chamadas, 2);
});
testWidgets('A05 mostra o banner de termos atualizados', (t) async { /* aceitesPendentes: true, jaAceitou: true */ });
test('código do convite normalizado', () {
  expect(normalizarCodigoConvite(' firma26 '), 'FIRMA26');
  expect(normalizarCodigoConvite('ab'), isNull);
  expect(normalizarCodigoConvite('FIRMA-26'), isNull);
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/funcionalidades/inicio`
Expected: FAIL de compilação (`InicioTela` não definida).

- [ ] **Step 3: Implementar repositório, provider, barra inferior, modal e A05**

O relógio vem de um `Provider<DateTime Function()>` (`agoraProvider`) para teste determinístico; dias até o fechamento contados no fuso `America/Sao_Paulo`.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/inicio app/lib/nucleo/barra_inferior.dart app/test/funcionalidades/inicio
git commit -m "feat(F03): tela A05 inicio com meus boloes e entrar com codigo"
```

---

### Tarefa F03.13: App — X01 Minha conta e sair

**Files:**
- Create: `app/lib/funcionalidades/conta/telas/minha_conta_tela.dart`
- Test: `app/test/funcionalidades/conta/minha_conta_tela_test.dart`

**Interfaces:**
- Consumes: `minhaContaProvider`, `ContaRepositorio.atualizarPerfil`, `AutenticacaoRepositorio.sair`, `formatarTelefoneBr`, `BarraInferior`.
- Produces: `MinhaContaTela` (X01, `/perfil`): nome, nome curto e telefone formatado ("Seu celular é a sua identidade no Cota Certa."); "Editar nome" (folha com nome e nome curto, envia a `revisao` lida; `revisao_conflito` recarrega e mostra a mensagem); "Termos e privacidade" (`/conta/termos?modo=leitura`); "Trocar telefone ou exportar meus dados" (texto "Peça pelo suporte: <SUPORTE_EMAIL>." — X02 e X05 depois, D-10); "Excluir conta" (`/privacidade/excluir-conta`); quando há pedido ativo, faixa "Exclusão pedida · protocolo PRV-…"; "Sair" com confirmação "Sair da conta neste aparelho?" → `sair()`, invalida `minhaContaProvider` e `meusBoloesProvider` e vai para `/entrar`, mesmo se a rede falhar. Pontos reservados para outras fases: chave Pix para prêmio (F12), notificações do navegador e adicionar à tela inicial (F14), AbacatePay (F16).

- [ ] **Step 1: Escrever os testes que falham**

```dart
testWidgets('X01 mostra os dados e edita o nome com a revisão', (t) async {
  // MinhaConta(nome: 'Bruno Lima', nomeCurto: 'Bruno L.', telefoneE164: '+5569999990002', revisao: 3)
  expect(find.text('(69) 99999-0002'), findsOneWidget);
  await t.tap(find.text('Editar nome'));
  await t.enterText(find.byKey(const Key('campo-nome')), 'Bruno Lima Souza');
  await t.tap(find.text('Salvar'));
  await t.pumpAndSettle();
  expect(repo.perfisAtualizados.single, (nome: 'Bruno Lima Souza', nomeCurto: 'Bruno L.', revisao: 3));
});
testWidgets('X01 conflito de revisão recarrega e avisa', (t) async {
  expect(find.text('Seus dados mudaram em outro aparelho. Confira e salve de novo.'), findsOneWidget);
});
testWidgets('X01 sair confirma, limpa e vai para /entrar mesmo sem rede', (t) async {
  // RepoAuthFalso.sair lança SocketException depois de limpar a sessão local
  await t.tap(find.text('Sair'));
  await t.tap(find.text('Sair da conta'));
  await t.pumpAndSettle();
  expect(repoAuth.saiu, isTrue);
  expect(rotaAtual(), '/entrar');
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/funcionalidades/conta/minha_conta_tela_test.dart`
Expected: FAIL de compilação (`MinhaContaTela` não definida).

- [ ] **Step 3: Implementar `MinhaContaTela`**

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/conta/telas/minha_conta_tela.dart app/test/funcionalidades/conta/minha_conta_tela_test.dart
git commit -m "feat(F03): tela X01 minha conta com editar nome e sair"
```

---

### Tarefa F03.14: App — X04 Excluir conta e acompanhar pedido

**Files:**
- Create: `app/lib/funcionalidades/conta/telas/excluir_conta_tela.dart`
- Test: `app/test/funcionalidades/conta/excluir_conta_tela_test.dart`

**Interfaces:**
- Consumes: `sessaoProvider`, `ContaRepositorio.consultarImpedimentos`, `solicitarExclusao`, `consultarPedido`, `AutenticacaoRepositorio.sair`, `formatarDataHora`.
- Produces: `ExcluirContaTela` (X04, `/privacidade/excluir-conta`, pública):
  - Sempre: explicação do que é apagado (nome, telefone, sessões), do que fica retido (histórico dos bolões, aceites dos documentos, com a identidade trocada por "Participante removido"), prazo "em até 30 dias" e o aviso "Dados que o organizador copiou fora do app, como WhatsApp ou extrato do banco, não são alcançados por este pedido."; formulário "Consultar pedido" (protocolo e recibo → estado, prazo e data prevista).
  - Sem sessão: botão "Entrar para pedir a exclusão" → `/entrar?redirectTo=%2Fprivacidade%2Fexcluir-conta`.
  - Com sessão: lista de impedimentos com nome do bolão, motivo em texto ("Você organiza este bolão em andamento", "Você participa deste bolão em andamento") e "Liberação prevista em dd/mm/aaaa"; texto "Seu pedido nunca é recusado. O que depende destes bolões será apagado quando eles terminarem."; campo "Digite EXCLUIR" e botão "Pedir exclusão" (chave de idempotência gerada uma vez por abertura da tela); `reautenticacao_necessaria` → `/entrar?reautenticar=1&redirectTo=%2Fprivacidade%2Fexcluir-conta`; sucesso mostra protocolo e recibo com "Copiar" e "Guarde este recibo. Ele é a única forma de consultar o pedido depois que a conta for apagada.", e o botão "Sair" (`sair()` → `/`); pedido ativo mostra protocolo, estado e prazo em vez do formulário.

- [ ] **Step 1: Escrever os testes que falham**

```dart
testWidgets('X04 sem sessão explica e manda entrar com retorno', (t) async {
  expect(find.textContaining('não são alcançados por este pedido'), findsOneWidget);
  await t.tap(find.text('Entrar para pedir a exclusão'));
  await t.pumpAndSettle();
  expect(rotaAtual(), '/entrar?redirectTo=%2Fprivacidade%2Fexcluir-conta');
});
testWidgets('X04 com impedimento mostra a data e pede EXCLUIR', (t) async {
  // Impedimento(bolaoNome: 'Bolão da Firma 2026', motivo: 'organiza_bolao_em_andamento', liberacaoPrevista: 2027-03-31 20:00 -03)
  expect(find.text('Liberação prevista em 31/03/2027'), findsOneWidget);
  expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Pedir exclusão')).onPressed, isNull);
  await t.enterText(find.byKey(const Key('campo-confirmacao')), 'EXCLUIR');
  await t.pump();
  await t.tap(find.text('Pedir exclusão'));
  await t.pumpAndSettle();
  expect(find.text('PRV-7K2M-9QXA'), findsOneWidget);
  expect(find.textContaining('Guarde este recibo'), findsOneWidget);
});
testWidgets('X04 duplo toque usa a mesma chave', (t) async {
  // dois toques rápidos em "Pedir exclusão"
  expect(repo.chavesDeExclusao.toSet().length, 1);
});
testWidgets('X04 login antigo pede reautenticação', (t) async {
  // solicitarExclusao lança ErroApp('reautenticacao_necessaria')
  expect(rotaAtual(), '/entrar?reautenticar=1&redirectTo=%2Fprivacidade%2Fexcluir-conta');
});
testWidgets('X04 consulta por protocolo e recibo', (t) async {
  // consultarPedido devolve PedidoResumo(estado: 'agendado', liberacaoPrevista: 2027-03-31)
  expect(find.text('Agendado'), findsOneWidget);
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/funcionalidades/conta/excluir_conta_tela_test.dart`
Expected: FAIL de compilação (`ExcluirContaTela` não definida).

- [ ] **Step 3: Implementar `ExcluirContaTela`**

Chave de idempotência: `const Uuid().v4()` guardada no estado da tela; o botão fica travado enquanto a chamada está em andamento.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/conta/telas/excluir_conta_tela.dart app/test/funcionalidades/conta/excluir_conta_tela_test.dart
git commit -m "feat(F03): tela X04 de exclusao de conta e consulta do pedido"
```

---

## Critério de pronto da fase

- `supabase stop && supabase start && supabase db reset && supabase test db` → `All tests successful.` (F02 e F03, inclusive a varredura `F02_zz_*`).
- `deno test --allow-net --allow-env supabase/tests/auth/` → `ok | 6 passed | 0 failed`.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`.
- Ensaio manual no Flutter Web local (`flutter run -d chrome --dart-define=...` com as chaves locais): `/` → onboarding → `/entrar` com `+55 69 99999-0002` e captcha de teste → código `123456` → X03 (nome, 18+, aceite) → A05 vazia; abrir `/bolao/qualquer` deslogado leva a `/entrar?redirectTo=…` e, após o código, volta para a rota original; X01 → Sair → `/entrar`; recarregar a página logado mantém a sessão; X04 com pedido → protocolo e recibo → em até 15 min `processar_pedidos_privacidade` conclui e o login com o mesmo número cria uma conta nova.
- `git grep -n "TWILIO_AUTH_TOKEN=\|CAPTCHA_SECRET=" -- ':!supabase/.env.example'` não encontra valores versionados.

## Riscos e pontos de atenção

- **Configuração do projeto Pro.** O `config.toml` vale para o Supabase local. No projeto Pro (F17) é preciso repetir: provedor Twilio, captcha Turnstile com segredo real, limites (`max_frequency`, `sms_sent`, por IP), e-mail e anônimo desligados, sem `test_otp`, validade do código SMS de 5 minutos, e o **alerta de gasto mensal no Twilio** (D-13.19). Entra no checklist da F17.
- **WhatsApp (D-13.19).** A comparação de preço antes de 10/12 não é código. Se aprovar, liga-se `config_loteria.flags.otp_whatsapp` por nova versão da configuração (F15); o app lê por `public.ler_recursos_login()` e passa `channel: OtpChannel.whatsapp` no reenvio; o Twilio precisa do remetente de WhatsApp aprovado.
- **Limite por IP depende da rede.** Atrás de proxy, o GoTrue usa `X-Forwarded-For`; no Pro isso funciona, localmente o teste `otp_limite_ip_test.ts` só passa logo após `supabase start`. Muitas pessoas no mesmo Wi-Fi da firma podem bater em `sign_in_sign_ups = 30` por 5 min; ajustar no ensaio de carga (F17).
- **`listar_meus_boloes`, `interno.impedimentos_exclusao` e `interno.desvincular_titular` são substituídas por fases posteriores** com a mesma assinatura: `listar_meus_boloes` pela F04.7 (contagens, `passo_rascunho` e cursor); as outras duas pela F05, F06 e F12. Os testes pgTAP desta fase continuam valendo e quebram se a substituição perder um passo.
- **Exclusão sem Edge Function.** O catálogo do 01 cita Edge `executar_exclusao` e `consultar_pedido_privacidade`; aqui são `interno.executar_exclusao` (pg_cron) e RPC `public.consultar_pedido_privacidade`, porque nada em 2026 exige chamada externa (sem Storage de foto de perfil, sem RevenueCat). Quando a F10 guardar arquivos do titular ou houver lojas, a parte externa vira Edge chamada pelo mesmo job.
- **`sair_da_conta`.** Nesta fase sair é só `signOut` local. A F14 cria a Edge `sair_da_conta` para desassociar a notificação do navegador e troca a chamada em `AutenticacaoRepositorio.sair`.
- **Eventos de conta.** O 04 cita eventos privados (`documentos_conta_aceitos`, `maioridade_declarada`, `perfil_atualizado`, `exclusao_solicitada`, `exclusao_executada`, `sessao_encerrada`). Não há cadeia de conta nesta fase: as linhas imutáveis de `aceite_conta` e o histórico de `pedido_privacidade` são o registro. Se a equipe precisar de trilha única, cria-se `evento_conta` depois.
- **Foto de perfil fora.** `autorizar_foto_perfil`/`publicar_foto_perfil` (04, fluxo 1) ficam para depois da Virada; a foto é privada (L-64) e não aparece em nenhuma tela da 1ª versão.
- **Textos legais provisórios** (D-14.5): a versão 1 dos termos e da política precisa de revisão do advogado antes do lançamento; publicar a versão revisada é inserir a versão 2 por migração, o que pede novo aceite a todos.
- **Escopo com a F04.** Pela reconciliação do plano mestre (item 12), A01–A05 ficam na F03 e A06 na F04. A F04 reaproveita `InicioTela`, `BarraInferior` e `listar_meus_boloes` (a F04.7 estende a RPC; a A05 passa a mostrar as contagens quando elas chegarem).
- **Impedimentos conservadores.** Até a F06 refinar, qualquer participação em bolão em andamento agenda a exclusão, mesmo sem cota paga. É mais lento que o necessário, mas nunca apaga quem tem direito em análise.
