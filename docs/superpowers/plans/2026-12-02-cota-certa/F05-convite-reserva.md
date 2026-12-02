# F05 — Convite e reserva (plano de implementação)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** quem recebe o link `/b/CODIGO` vê o convite sem conta, reserva cotas por 48 h com 18+ e combinados aceitos, entra na fila ou pede aprovação; o organizador aprova pedidos, cadastra quem não tem celular e convida um co-organizador.

**Architecture:** leitura pública do convite por Edge Function (`obter_convite`) que chama uma função interna e aplica limite por IP; prévia Open Graph por outra Edge (`gerar_previa_convite`), lida pela Pages Function do Cloudflare Pages em `/b/[codigo]` (F17.6; hospedagem proposta na reconciliação, item 25); toda escrita é RPC que trava o bolão, aloca cotas atomicamente e grava evento; fila processada por `pg_cron`; app com C02–C04 e as telas mínimas de pedidos, cadastro manual e co-organizador.

**Tech Stack:** Postgres (pgTAP, pgcrypto, Vault, pg_cron), Deno 2 (`deno test`, `og_edge` para a imagem), Flutter Web (`flutter_riverpod`, `go_router`, `package:web` para "adicionar à tela inicial").

**Spec:** `docs/fluxo/` — `DECISOES.md`, `01-backend.md` (§2 `participante`, `fila_entrada`, `reserva`, `cota`, `aceite_combinado`, `verificacao_cota`; §3 cota e reserva; §4; §7; §8.5), `02-frontend.md` (C01–C04, telas complementares, §4.1, §4.2), `03-passo-a-passo.md` (Etapas 2 e 3).

| Item | Valor |
|---|---|
| Objetivo da fase | Convite público, reserva, fila, aprovação, cadastro manual e co-organizador mínimo |
| Depende de | F04 (bolão publicado, convite, combinados, pontos de extensão), F03 (login com retorno, aceite de conta) |
| Entrega | Migrações `0501`–`0507`, Edges `obter_convite` e `gerar_previa_convite`, telas C02, C03, C04, pedidos, cadastro manual, co-organizador e aceite de co-organização |
| Decisões aplicadas | D-04, D-06, D-08, D-13.6, D-13.7, D-13.22, D-13.23, D-14.1 (L-08, L-19, L-22, L-23, L-24, L-26, L-27, L-48, L-52), D-14.3, D-14.4, D-14.7 |
| Telas | C01 (prévia no WhatsApp), C02, C03, C04, "Aprovar pedidos" (`/bolao/:id/pedidos`), "Cadastro manual" (`/bolao/:id/pessoas/manual`), "Co-organizador" (`/bolao/:id/co-organizador`), aceite do convite de co-organização (`/co-organizador/:token`), modal "Entrar com código" de A05. C05 (Passe) não entra (D-08) |

## Global Constraints

Valem todas as do plano mestre. As que mais pesam nesta fase:
- O Passe nunca bloqueia reserva nem gera fila (D-06); está desligado (D-08).
- Visitante sem conta vê só contagens, nunca nomes (D-14.7, L-52); ninguém além do organizador vê telefone de participante; co-organizador não vê telefone (D-14.3).
- Reserva vence no que vier primeiro: 48 h (configuração) ou o fechamento (L-08). Segunda reserva soma até o máximo por pessoa, com prazo próprio (L-27). A F05 só grava `expira_em`; quem expira é a F06, e reserva com "Já paguei" (pagamento informado) não vence antes do fechamento (reconciliação, item 22).
- Limites iniciais de `config_loteria.limites_canal.amigos` (reconciliação, item 24): `participantes_max` 50 por bolão (checado aqui, em `interno.garantir_participante`) e `total_cotas_max` 100 (checado na F04).
- Fila por ordem de chegada; oferta de consumo único com prazo de 6 h (configuração); aceite parcial; posição visível só ao próprio e ao organizador (L-26, D-14.7).
- Link novo invalida só o código antigo; reservas existentes continuam (L-22). Convite de bolão fora de `aberto` mostra o estado sem botão de participar (L-23).
- Proteção contra varredura: limite de tentativas por IP e códigos com entropia (L-24).
- Eventos de auditoria sem dados pessoais (`dados_publicaveis` leva números de cota, quantidades e ids opacos).
- Textos sem "compre"/"checkout"; avisos só pelos canais da D-04 (sem SMS de aviso).

Convenções de banco da reconciliação (plano mestre, itens 1–14), valem para todas as tarefas:
- Funções `security definer` com `set search_path = ''` e todos os objetos qualificados (`public.`, `interno.`, `extensions.`, `auth.`, `vault.`). Funções sem acesso do cliente ficam em `interno`, com `execute` revogado de `public`, `anon` e `authenticated`.
- Toda RPC `public.*` desta fase chamável pelo app leva o comentário `rpc:autenticado` (`comment on function ... is 'rpc:autenticado'`), checado pela varredura de segurança da F02. Nenhuma é `rpc:anon`: o visitante lê o convite só pela Edge `obter_convite`.
- Papel do co-organizador em `bolao_papel` e em `exigir_papel`: `coorganizador` (o texto de interface continua "co-organizador").
- Conta apta: `interno.exigir_conta_apta(p_perfil_id uuid)` da F03 (não criada aqui). Suspensão: gancho `interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid)` da F02 (corpo da F15), chamado em `reservar_cotas`, `entrar_fila` e `aceitar_oferta_vaga`.
- Avisos só por `interno.enfileirar_aviso(...)` e `interno.enfileirar_aviso_membros(...)` da F14.1; nunca `insert` direto em `notificacao`.
- Hash dos combinados = SHA-256 do JCS (`interno.jcs`, F02) do `conteudo`, o mesmo de `combinado_versao.hash` (F04).
- Testes de banco: apoio comum no esquema `testes` (F02, `supabase/tests/database/F02_00_apoio.test.sql`); cenários desta fase em `supabase/tests/database/_apoio/F05_cenarios.psql`, incluídos com `\ir` (ele inclui `F04_cenarios.psql`).
- Migrações `supabase/migrations/05NN_<assunto>.sql` (`0501`–`0507`).

## Review Focus

1. Duas pessoas pegam a última cota ao mesmo tempo: uma reserva, a outra recebe `cotas_esgotadas` e a opção de fila, sem cota duplicada — teste sequencial em F05.4 e roteiro de concorrência com duas sessões `psql` no critério de pronto.
2. Reserva feita 10 h antes do fechamento vence no fechamento, não em 48 h — teste em F05.4.
3. Oferta da fila para quem já tem 3 de 4 cotas oferece no máximo 1 — teste em F05.5.
4. Toque duplo em "Reservar e ver o Pix" (ou reenvio após a rede cair) não cria duas reservas — teste de idempotência em F05.4.
5. Código digitado com minúsculas ou espaços (`firma7kq2 `) abre o mesmo convite; dez códigos errados seguidos do mesmo IP recebem 429 — teste em F05.2.

---

### Tarefa F05.1: Tabelas de participante, reserva e cota; cotas livres na publicação

**Files:**
- Create: `supabase/migrations/0501_tabelas_reserva.sql`
- Create: `supabase/tests/database/_apoio/F05_cenarios.psql`
- Test: `supabase/tests/database/F05_tabelas.test.sql`

**Interfaces:**
- Consumes (F04): `interno.apos_publicar`, `interno.contagens_cotas`, `interno.regras_bolao`, cenários `_apoio/F04_cenarios.psql`; F02: esquema `testes` (`testes.entrar_como`, `testes.entrar_servico`).
- Produces:
  - Tabelas (colunas do 01 §2): `participante(id, bolao_id, perfil_id?, nome_curto, status check in ('pendente_aprovacao','na_fila','ativo','recusado','saiu'), origem check in ('app','presencial'))` único `(bolao_id, perfil_id) where perfil_id is not null`; `participante_privado(participante_id, nome_completo, contato_cifrado?, pix_premio_cifrado?, cpf_cifrado?, versao_pix)`; `fila_entrada(id, bolao_id, participante_id, motivo check in ('lotacao','aprovacao'), quantidade, estado check in ('aguardando','ofertada','aprovada','recusada','atendida','expirada','cancelada'), entrou_em, oferta_ate?)` com índice único parcial `(bolao_id, participante_id) where estado in ('aguardando','ofertada')` e índice `(bolao_id, estado, entrou_em)`; `reserva(id, bolao_id, participante_id, estado check in ('ativa','expirada','desistente','convertida'), criada_em, expira_em, versao_recebedor_id?, total_ct)`; `cota(id, bolao_id, numero, reserva_id?, titular_id?, estado check in ('livre','reservada','aguardando_pagamento','paga'), valor_ct, nota_compartilhamento?)` único `(bolao_id, numero)`; `aceite_combinado(participante_id, versao_id, hash bytea, aceito_em, declarou_18, origem check in ('app','presencial'), prova_ref?)` (`hash` = `combinado_versao.hash` da versão aceita, SHA-256 do JCS) único `(participante_id, versao_id)`; `verificacao_cota(cota_id, reserva_id, token_hash, emitido_em, revogado_em?)`.
  - `interno.apos_publicar(p_bolao_id uuid)` substituída: cria `total_cotas` cotas `livre` numeradas de 1 a N com `valor_ct = cota_ct`.
  - `interno.contagens_cotas(p_bolao_id uuid)` substituída: `{"livres","reservadas","pagas","total_pago_ct","em_oferta"}` contando `cota.estado` (`reservadas` inclui `aguardando_pagamento`; `pagas` e `total_pago_ct` ficam completos com a F06) e `em_oferta` = soma de `fila_entrada.quantidade` em `ofertada`.
  - `interno.cotas_disponiveis(p_bolao_id uuid) returns int` = livres − em oferta.
  - Tabela `interno.limite_tentativa(chave text, janela_inicio timestamptz, contagem int)` (PK `chave, janela_inicio`; a F05 é a dona, reconciliação item 11; usada pelo limite por IP de `obter_convite` e `gerar_previa_convite`) e `interno.consumir_limite(p_chave text, p_maximo int, p_janela interval) returns boolean` (false quando estourou).
  - Cenários `_apoio/F05_cenarios.psql`: incluem `F04_cenarios.psql` com `\ir` e oferecem `pg_temp.bolao_aberto(p_org uuid, p_total int default 40, p_max int default 4) returns uuid` e `pg_temp.participante_apto(p_rotulo text) returns uuid` (usuário criado e com termos aceitos).

RLS ligado em todas, sem acesso direto de `anon`/`authenticated`. Nenhuma destas tabelas entra na publicação `supabase_realtime` (01 §7).

- [ ] **Step 1: Write the failing test**

```sql
begin;
\ir _apoio/F05_cenarios.psql
select plan(6);
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org') as b \gset
select is((select count(*)::int from cota where bolao_id = :'b' and estado = 'livre'), 40, '40 cotas livres');
select results_eq(format('select min(numero), max(numero), min(valor_ct) from cota where bolao_id = %L', :'b'),
  $$values (1, 40, 2500::bigint)$$, 'numeradas 1 a 40 com R$ 25');
select is(public.ler_painel(:'b')->'contagens'->>'livres', '40', 'painel conta cotas reais');
select is(interno.consumir_limite('ip:x', 2, interval '10 minutes'), true, '1ª');
select is(interno.consumir_limite('ip:x', 2, interval '10 minutes') and not interno.consumir_limite('ip:x', 2, interval '10 minutes'), true, '3ª estoura');
select throws_ok('select * from public.reserva', '42501', null, 'cliente não lê reserva');
select * from finish();
rollback;
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db` — Expected: FAIL ("relation cota does not exist").

- [ ] **Step 3: Implement `0501_tabelas_reserva.sql`**

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db` — Expected: `All tests successful.` (os testes da F04 continuam verdes).

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0501_tabelas_reserva.sql supabase/tests/database/_apoio/F05_cenarios.psql supabase/tests/database/F05_tabelas.test.sql
git commit -m "feat(F05): tabelas de participante, fila, reserva e cota; cotas livres na publicação"
```

---

### Tarefa F05.2: Edge `obter_convite` com limite por IP

**Files:**
- Create: `supabase/migrations/0502_resumo_convite.sql`
- Test: `supabase/tests/database/F05_resumo_convite.test.sql`
- Create: `supabase/functions/obter_convite/index.ts`
- Create: `supabase/functions/obter_convite/convite.ts`
- Test: `supabase/functions/obter_convite/convite_test.ts`

**Interfaces:**
- Consumes: `interno.contagens_cotas`, `interno.cotas_disponiveis`, `interno.consumir_limite`, `public.combinado_versao` (com `hash` = SHA-256 do `interno.jcs(conteudo)`, F04), `public.convite`.
- Produces:
  - `interno.resumo_convite(p_codigo text, p_perfil_id uuid default null) returns jsonb` (só `service_role`) → `{"situacao":"ok"|"inexistente"|"revogado", "bolao": {"id","nome","cor","estado","concurso":{"numero","sorteio_previsto_em","encerra_apostas_em"},"organizador":{"nome_curto","iniciais","verificado":true},"cota_ct","total_cotas","max_por_pessoa","fecha_em","exige_aprovacao"}, "contagens": {"livres","reservadas","pagas","disponiveis","participantes"}, "lotado": bool, "combinados": {"versao","hash_hex","itens"} (`hash_hex` = `encode(combinado_versao.hash, 'hex')`, hash JCS), "minha_situacao": null | {"papel","cotas":int,"reserva_ativa_id","fila":{"id","motivo","estado","posicao","quantidade","oferta_ate"} | null,"aceite_versao": int | null,"reaceite_pendente": bool}}`. Código normalizado com `upper(regexp_replace(p_codigo, '[^A-Za-z0-9]', '', 'g'))`. Bolão em `rascunho` responde `situacao = 'inexistente'` (não vaza rascunho); `fechado`/`cancelado`/demais estados devolvem só `bolao.nome`, `bolao.estado` e `fecha_em` (L-23). Nunca devolve telefone nem nomes de participantes.
  - `normalizarCodigo(codigo: string): string` e `respostaConvite(resumo: ResumoConvite): { status: number; corpo: unknown }` em `convite.ts` (200 `ok`; 404 `{"erro":"convite_inexistente"}`; 410 `{"erro":"convite_revogado"}`).
  - Edge `obter_convite` (GET `?codigo=`, `verify_jwt = false`; lê o JWT do cabeçalho se houver, para preencher `minha_situacao`): `interno.consumir_limite('convite:' || sha256(ip), 120, '1 minute')` para toda chamada e `interno.consumir_limite('convite_erro:' || sha256(ip), 10, '10 minutes')` para respostas 404/410 → 429 `{"erro":"muitas_tentativas"}`. IP do primeiro item de `x-forwarded-for`; só o hash é gravado.
  - Job `pg_cron` diário `limpar_limites`: `delete from interno.limite_tentativa where janela_inicio < now() - interval '1 day'`.

- [ ] **Step 1: Write the failing tests**

```sql
begin;
\ir _apoio/F05_cenarios.psql
select plan(8);
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org') as b \gset
select codigo as cod from convite where bolao_id = :'b' and finalidade = 'participacao' \gset
select testes.entrar_servico();
select is(interno.resumo_convite(lower(:'cod') || ' ')->>'situacao', 'ok', 'normaliza código');
select is(interno.resumo_convite(:'cod')->'combinados'->>'hash_hex',
  encode(extensions.digest(convert_to(interno.jcs((select conteudo from public.combinado_versao where bolao_id = :'b' and versao = 1)), 'UTF8'), 'sha256'), 'hex'),
  'hash dos combinados por JCS');
select is(interno.resumo_convite(:'cod')->'contagens'->>'disponiveis', '40', 'contagem');
select ok(interno.resumo_convite(:'cod')::text !~ '(phone|telefone|nome_completo)', 'sem dado pessoal');
select is(interno.resumo_convite('NAOEXISTE')->>'situacao', 'inexistente', 'inexistente');
select is(interno.resumo_convite(:'cod', :'org')->'minha_situacao'->>'papel', 'organizador', 'situação do logado');
update bolao set estado = 'cancelado' where id = :'b';
select is(interno.resumo_convite(:'cod')->'bolao'->>'estado', 'cancelado', 'mostra estado (L-23)');
select is(interno.resumo_convite(:'cod')->'combinados', null, 'sem combinados fora de aberto');
select * from finish();
rollback;
```

```ts
import { assertEquals } from "jsr:@std/assert";
import { normalizarCodigo, respostaConvite } from "./convite.ts";
Deno.test("normaliza minúsculas e espaços", () => assertEquals(normalizarCodigo(" firma-7kq2 "), "FIRMA7KQ2"));
Deno.test("revogado vira 410", () => assertEquals(respostaConvite({ situacao: "revogado" } as never).status, 410));
Deno.test("inexistente vira 404", () => assertEquals(respostaConvite({ situacao: "inexistente" } as never).status, 404));
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `supabase test db` e `deno test supabase/functions/obter_convite` — Expected: FAIL.

- [ ] **Step 3: Implement `interno.resumo_convite` e a Edge `obter_convite`**

Posição na fila = 1 + entradas `aguardando` com `motivo = 'lotacao'` e `entrou_em` anterior; só aparece em `minha_situacao`, que é do próprio usuário. `reaceite_pendente` = há versão de combinados mais nova que a do último aceite.

- [ ] **Step 4: Run tests to verify they pass**

Run: `supabase test db` → `All tests successful.`; `deno test supabase/functions/obter_convite` → `ok | 3 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0502_resumo_convite.sql supabase/tests/database/F05_resumo_convite.test.sql supabase/functions/obter_convite
git commit -m "feat(F05): obter_convite público com limite por IP"
```

---

### Tarefa F05.3: Edge `gerar_previa_convite` (dados Open Graph e capa)

**Files:**
- Create: `supabase/functions/gerar_previa_convite/index.ts`
- Create: `supabase/functions/gerar_previa_convite/previa.ts`
- Create: `supabase/functions/gerar_previa_convite/capa.tsx`
- Test: `supabase/functions/gerar_previa_convite/previa_test.ts`
- Create: `app/web/og/convite-padrao.png`
- Modify: `app/web/index.html` (metatags OG padrão da marca, para quando a borda não injeta as do convite)

**Interfaces:**
- Consumes: `interno.resumo_convite` (F05.2).
- Produces (contrato que a F17.6 já consome: a Pages Function do Cloudflare Pages em `cotacerta.app/b/[codigo]` (`hospedagem/`, proposta do item 25 da reconciliação; se a F17 mudar a hospedagem, o contrato JSON abaixo não muda) pede estes dados e injeta as metatags no `index.html`):
  - `versaoCapa(reservadas: number): number` = `Math.floor(reservadas / 5)` (L-19: a URL da imagem muda quando a contagem muda bastante).
  - `formatarReais(ct: number): string` (`2500` → `R$ 25,00`).
  - `montarPrevia(p: { codigo: string; resumo: ResumoConvite; urlFuncao: string }): { titulo: string; descricao: string; imagem_url: string }` — `titulo` = nome do bolão; `descricao` = "Cota de R$ 25,00 · {reservadas} de {total} cotas reservadas · fecha em 30/12 às 18:00. O app só organiza. O pagamento é direto com o organizador."; `imagem_url` = `{urlFuncao}?codigo={codigo}&capa=1&v={versaoCapa}`. Fora de `aberto`, a descrição diz o estado ("Bolão fechado", "Bolão cancelado"). Nunca leva nome de participante nem telefone.
  - Edge `gerar_previa_convite` (GET `?codigo=`, `verify_jwt = false`): `200 {titulo, descricao, imagem_url}` ou `404` (inexistente ou revogado); com `capa=1`, PNG 1200×630 (`og_edge`, `ImageResponse`) com nome, valor da cota, data de fechamento e barra "{reservadas} de {total} reservadas"; falha ao gerar a imagem → 302 para `{URL_PUBLICA}/og/convite-padrao.png`. `Cache-Control: public, max-age=300`. Variáveis de ambiente `URL_PUBLICA` e `URL_FUNCAO_PREVIA` (não são segredos). Usa o mesmo limite por IP de `obter_convite`.

- [ ] **Step 1: Write the failing test**

```ts
import { assertEquals, assertStringIncludes } from "jsr:@std/assert";
import { formatarReais, montarPrevia, versaoCapa } from "./previa.ts";
const resumo = { situacao: "ok", bolao: { nome: "Bolão da Firma 2026", estado: "aberto", cota_ct: 2500, total_cotas: 40, fecha_em: "2026-12-30T21:00:00Z" }, contagens: { reservadas: 28 } };
Deno.test("versão da capa muda a cada 5 reservas", () => assertEquals([versaoCapa(24), versaoCapa(25), versaoCapa(28)], [4, 5, 5]));
Deno.test("R$ com vírgula", () => assertEquals(formatarReais(2500), "R$ 25,00"));
Deno.test("dados da prévia com contagem, prazo e capa versionada", () => {
  const p = montarPrevia({ codigo: "FIRMA7KQ2", resumo: resumo as never, urlFuncao: "https://x.supabase.co/functions/v1/gerar_previa_convite" });
  assertEquals(p.titulo, "Bolão da Firma 2026");
  assertStringIncludes(p.descricao, "28 de 40 cotas reservadas");
  assertStringIncludes(p.descricao, "fecha em 30/12 às 18:00");
  assertStringIncludes(p.imagem_url, "codigo=FIRMA7KQ2&capa=1&v=5");
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `deno test supabase/functions/gerar_previa_convite` — Expected: FAIL.

- [ ] **Step 3: Implement `previa.ts`, `capa.tsx`, a Edge e as metatags padrão do `index.html`**

Datas em `America/Sao_Paulo` com `Intl.DateTimeFormat("pt-BR", { timeZone })`.

- [ ] **Step 4: Run test to verify it passes**

Run: `deno test supabase/functions/gerar_previa_convite` — Expected: `ok | 3 passed | 0 failed`. Manual: `supabase functions serve` e `curl "http://localhost:54321/functions/v1/gerar_previa_convite?codigo=<codigo>"` devolve o JSON; `&capa=1` devolve `content-type: image/png`.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/gerar_previa_convite app/web/og/convite-padrao.png app/web/index.html
git commit -m "feat(F05): dados Open Graph e capa dinâmica do convite"
```

---

### Tarefa F05.4: `reservar_cotas`, `aceitar_combinados` e token de `verificacao_cota`

**Files:**
- Create: `supabase/migrations/0503_reservar_cotas.sql`
- Test: `supabase/tests/database/F05_reservar_cotas.test.sql`

**Interfaces:**
- Consumes: `public.travar_bolao`, `public.registrar_evento`, `public.executar_idempotente`, `public.config_vigente` (F02); `interno.exigir_conta_apta(p_perfil_id uuid) returns void` (F03, reconciliação item 8; não criada aqui); `interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid) returns void` (gancho da F02, reconciliação item 9; não criado aqui); `interno.jcs` (F02); `public.combinado_versao.hash` (F04); `interno.regras_bolao`, `interno.cotas_disponiveis`.
- Produces:
  - `public.reservar_cotas(p_codigo text, p_quantidade int, p_nome text, p_dividida_com text, p_declarou_18 boolean, p_versao_combinados int, p_chave_idempotencia text) returns jsonb` → `{"reserva_id","bolao_id","numeros":[int],"expira_em","total_ct"}`.
  - `public.aceitar_combinados(p_bolao_id uuid, p_versao int, p_declarou_18 boolean) returns jsonb` → `{"versao","aceito_em","hash_hex"}` (reaceite depois de `versionar_combinados`; também chamado por dentro de `reservar_cotas`). Grava `aceite_combinado.hash` = `combinado_versao.hash` da versão aceita, conferindo antes que ele é igual a `extensions.digest(convert_to(interno.jcs(conteudo), 'UTF8'), 'sha256')` (hash por JCS, reconciliação item 5; nunca o texto do `jsonb`); divergência → `combinados_hash_invalido`.
  - Internas, reutilizadas por F05.5 e F05.7: `interno.garantir_participante(p_bolao_id uuid, p_perfil_id uuid, p_nome text, p_origem text) returns uuid` (cria `participante` + `participante_privado`, `nome_curto` = primeiro nome + inicial do último, ex. "Bruno L."; grava `bolao_papel(papel = 'participante')` na primeira reserva, para `listar_meus_boloes` e `exigir_papel`; participante novo quando o bolão já tem `participantes_max` (50, `limites_canal.amigos` de `public.config_vigente`) participantes em `pendente_aprovacao`, `na_fila` ou `ativo` → `limite_participantes`, reconciliação item 24); `interno.alocar_reserva(p_bolao_id uuid, p_participante_id uuid, p_quantidade int, p_nota text) returns jsonb` (pega as menores cotas `livre` sob o lock do bolão, cria a `reserva` `ativa` com `expira_em = least(now() + reserva, fecha_em)` (`reserva` de `interno.regras_bolao`, 48 h) e `total_ct`, marca as cotas `reservada` com `reserva_id`/`titular_id`, emite os tokens); `interno.emitir_verificacao_cota(p_cota_id uuid, p_reserva_id uuid) returns void`; `interno.token_verificacao_cota(p_cota_id uuid) returns text` = HMAC-SHA256 (chave do Vault `chave_token_cota_v1`) de `cota_id|reserva_id|emitido_em` da emissão ativa, em hex; `token_hash = sha256(token)`; `interno.revogar_verificacao_cota(p_cota_id uuid) returns void` (usada pela F06 na expiração e na transferência).
  - Avisos da fase (usados em F05.5 e F05.6) só por `interno.enfileirar_aviso(...)` / `interno.enfileirar_aviso_membros(...)` da Tarefa F14.1 (antecipada na ordem de execução: roda logo depois da F02), com os tipos do catálogo da F14: `vaga_lista_espera` (referência `fila:<id>:oferta:<n>`) e `pedido_aprovacao` (referência `fila:<id>:pedido`, parâmetro `nome`), mais `entrada_decidida` (referência `fila:<id>:decidida`), que a F05.6 acrescenta em `public.modelo_aviso` com `insert ... on conflict do nothing`. Esta fase não cria nem substitui essas funções nem insere em `notificacao`.
  - Erros, nesta ordem de checagem: `convite_inexistente`, `convite_revogado`, `bolao_nao_aberto`, `prazo_encerrado` (`now() >= fecha_em`, mesmo antes do cron), os de `interno.exigir_conta_apta(interno.perfil_atual())` (F03: `perfil_inexistente`, `telefone_nao_verificado`, `conta_em_exclusao`, `aceite_pendente`) e de `interno.exigir_sem_suspensao(interno.perfil_atual(), bolao_id)` (F02/F15), `nome_obrigatorio`, `declaracao_18_obrigatoria`, `combinados_nao_aceitos` (versão nula), `combinados_desatualizados` (versão diferente da vigente), `aprovacao_pendente` / `pedido_recusado` (com `exige_aprovacao` e sem aprovação nem cotas anteriores), `limite_participantes` (participante novo acima de `participantes_max`), `quantidade_invalida` (< 1), `limite_por_pessoa` (cotas ativas + pedido > máximo; `detail` = quantas ainda pode), `cotas_esgotadas` (pedido > `cotas_disponiveis`).
  - Eventos: `combinados_aceitos` (`{"versao"}`) e `cotas_reservadas` (`{"reserva_id","quantidade","numeros","expira_em"}`).

Regras: o Passe nunca entra na checagem (D-06). Aceite gravado com `origem = 'app'` e `declarou_18`; o Termo de Rateio está dentro dos combinados (L-48). `p_dividida_com` vai para `cota.nota_compartilhamento` (o prêmio continua do titular). Repetição com a mesma chave devolve a reserva ativa mais recente do participante, sem nova alocação. Se há aprovação consumida, a entrada da fila passa a `atendida`.

- [ ] **Step 1: Write the failing test**

```sql
begin;
\ir _apoio/F05_cenarios.psql
select plan(18);
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org', 40, 4) as b \gset
select codigo as cod from convite where bolao_id = :'b' and finalidade = 'participacao' \gset
select pg_temp.participante_apto('bruno') as bruno \gset
select testes.entrar_como(:'bruno');
select public.reservar_cotas(:'cod', 2, 'Bruno Lima', null, true, 1, 'r1') as r \gset
select is((:'r'::jsonb->>'total_ct')::bigint, 5000::bigint, '2 x R$ 25');
select is(:'r'::jsonb->'numeros', '[1, 2]'::jsonb, 'menores números livres');
select is((:'r'::jsonb->>'expira_em')::timestamptz, (select criada_em from reserva where id = (:'r'::jsonb->>'reserva_id')::uuid) + interval '48 hours', '48 h');
select is(public.reservar_cotas(:'cod', 2, 'Bruno Lima', null, true, 1, 'r1')->>'reserva_id', :'r'::jsonb->>'reserva_id', 'idempotente');
select is((select count(*)::int from cota where bolao_id = :'b' and estado = 'reservada'), 2, 'sem alocação dupla');
select is((select nome_curto from participante where perfil_id = :'bruno'), 'Bruno L.', 'nome curto');
select is((select a.hash from public.aceite_combinado a join public.participante p on p.id = a.participante_id where p.perfil_id = :'bruno'),
  extensions.digest(convert_to(interno.jcs((select conteudo from public.combinado_versao where bolao_id = :'b' and versao = 1)), 'UTF8'), 'sha256'),
  'aceite guarda o hash JCS da versão');
select is((select count(*)::int from verificacao_cota v join cota c on c.id = v.cota_id where c.bolao_id = :'b' and v.revogado_em is null), 2, 'um token por cota');
select throws_ok(format('select public.reservar_cotas(%L, 3, %L, null, true, 1, %L)', :'cod', 'Bruno Lima', 'r2'), 'P0001', 'limite_por_pessoa');
select lives_ok(format('select public.reservar_cotas(%L, 2, %L, null, true, 1, %L)', :'cod', 'Bruno Lima', 'r3'), 'soma até 4 (L-27)');
select is((select count(*)::int from reserva r join participante p on p.id = r.participante_id where p.perfil_id = :'bruno'), 2, 'prazo próprio: reserva nova');
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, false, 1, %L)', :'cod', 'Ana', 'a1'), 'P0001', 'declaracao_18_obrigatoria');
select ok((select dados_publicaveis::text from evento_auditoria where bolao_id = :'b' and tipo = 'cotas_reservadas' limit 1) !~ 'Bruno', 'evento sem nome');
-- última cota: 1 livre, Ana leva, Caio fica sem
select testes.entrar_servico();
update cota set estado = 'reservada' where bolao_id = :'b' and numero between 5 and 39;
select testes.entrar_como(pg_temp.participante_apto('ana'));
select lives_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Ana Paula', 'a2'), 'Ana pega a última');
select pg_temp.participante_apto('caio') as caio \gset
select testes.entrar_como(:'caio');
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Caio', 'c1'), 'P0001', 'cotas_esgotadas');
-- perto do fechamento: vence no fechamento (L-08)
select testes.entrar_servico();
update cota set estado = 'livre', reserva_id = null, titular_id = null where bolao_id = :'b' and numero = 39;
update bolao set fecha_em = now() + interval '10 hours' where id = :'b';
select testes.entrar_como(:'caio');
select is((public.reservar_cotas(:'cod', 1, 'Caio', null, true, 1, 'c2')->>'expira_em')::timestamptz, (select fecha_em from bolao where id = :'b'), 'vence no fechamento');
select testes.entrar_servico();
update bolao set fecha_em = now() - interval '1 minute' where id = :'b';
select testes.entrar_como(:'bruno');
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Bruno', 'r9'), 'P0001', 'prazo_encerrado');
-- limite de participantes: 50 por bolão (reconciliação, item 24)
select testes.entrar_servico();
update bolao set fecha_em = now() + interval '1 day' where id = :'b';
update cota set estado = 'livre', reserva_id = null, titular_id = null where bolao_id = :'b' and numero = 38;
insert into public.participante (bolao_id, nome_curto, status, origem)
  select :'b', 'Extra ' || g, 'ativo', 'presencial'
  from generate_series(1, 50 - (select count(*)::int from public.participante where bolao_id = :'b')) g;
select testes.entrar_como(pg_temp.participante_apto('davi'));
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Davi', 'd1'), 'P0001', 'limite_participantes');
select * from finish();
rollback;
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase test db` — Expected: FAIL ("function public.reservar_cotas does not exist").

- [ ] **Step 3: Implement as RPCs e funções internas em `0503_reservar_cotas.sql`**

Alocação sob o lock do bolão (`public.travar_bolao`), escolhendo `public.cota` com `estado = 'livre' order by numero limit p_quantidade for update`. `token_verificacao_cota` e `revogar_verificacao_cota` só para `service_role`; a leitura do token pelo titular entra com o bilhete (F13). Todas com `security definer` e `set search_path = ''`; `reservar_cotas` e `aceitar_combinados` com `comment on function ... is 'rpc:autenticado'`; as `interno.*` sem `execute` para `anon`/`authenticated`.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase test db` — Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0503_reservar_cotas.sql supabase/tests/database/F05_reservar_cotas.test.sql
git commit -m "feat(F05): reservar_cotas atômica com aceite dos combinados e token de verificação"
```

---

### Tarefa F05.5: Lista de espera — `entrar_fila`, `ofertar_vaga`, `aceitar_oferta_vaga`

**Files:**
- Create: `supabase/migrations/0504_fila.sql`
- Test: `supabase/tests/database/F05_fila.test.sql`

**Interfaces:**
- Consumes: `interno.garantir_participante`, `interno.alocar_reserva`, `interno.cotas_disponiveis`, `aceitar_combinados` (F05.4); `interno.exigir_conta_apta(p_perfil_id uuid)` (F03) e `interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid)` (F02), chamadas em `entrar_fila` e `aceitar_oferta_vaga` como em `reservar_cotas`; `interno.enfileirar_aviso` e `interno.enfileirar_aviso_membros` (F14.1).
- Produces:
  - `public.entrar_fila(p_codigo text, p_quantidade int, p_nome text, p_declarou_18 boolean, p_versao_combinados int) returns jsonb` → `{"fila_id","motivo","posicao"}`. Motivo `aprovacao` quando `exige_aprovacao` e o participante não tem aprovação nem cotas; senão `lotacao`, só se `cotas_disponiveis < 1` (senão erro `ha_vagas`). Erros: `ja_na_fila` (`detail` = posição), `pedido_recusado`, `bolao_nao_aberto`, `prazo_encerrado`, `quantidade_invalida`, `limite_por_pessoa`, mais os de aceite de F05.4. Grava o aceite dos combinados. Eventos `entrada_solicitada` (aprovação) ou `fila_entrada` (lotação), `{"fila_id","quantidade"}`. Quando é aprovação, aviso `pedido_aprovacao` ao organizador por `interno.enfileirar_aviso_membros(bolao_id, 'pedido_aprovacao', 'fila:<id>:pedido', jsonb_build_object('nome', nome_curto), array['organizador'])` (só o nome curto; nunca telefone).
  - `interno.ofertar_vaga(p_bolao_id uuid) returns int` (só `service_role`; devolve quantas cotas ofertou): expira ofertas vencidas (`oferta_expirada`), depois percorre `aguardando`/`lotacao` por `entrou_em` e oferta `least(quantidade, disponiveis, max_por_pessoa − cotas ativas do participante)`, com `oferta_ate = now() + oferta_fila` (6 h); pula quem já está no máximo. Eventos `vaga_ofertada` (`{"fila_id","quantidade","oferta_ate"}`); aviso `vaga_lista_espera` ao participante por `interno.enfileirar_aviso(perfil_id, 'vaga_lista_espera', bolao_id, 'fila:<id>:oferta:<n>')` (`n` = número da oferta daquela entrada; participante presencial sem `perfil_id` não recebe).
  - `public.aceitar_oferta_vaga(p_fila_id uuid, p_quantidade int, p_chave_idempotencia text) returns jsonb` → mesmo formato de `reservar_cotas`. Aceite parcial: `1 <= p_quantidade <= quantidade ofertada`; a entrada vai a `atendida` e o restante volta ao bolão, com `interno.ofertar_vaga` chamada na mesma transação. Erros: `oferta_inexistente`, `oferta_expirada`, `quantidade_invalida`, `limite_por_pessoa`, `prazo_encerrado`. Evento `oferta_aceita`.
  - `public.sair_da_fila(p_fila_id uuid) returns void` → estado `cancelada`.
  - Job `pg_cron` `processar_fila` a cada minuto: `select interno.processar_fila()` que chama `ofertar_vaga` para bolões `aberto` com fila `aguardando` e cotas disponíveis ou com oferta vencida. A F06 libera cotas na expiração da reserva e este job oferece na rodada seguinte.

- [ ] **Step 1: Write the failing test**

```sql
begin;
\ir _apoio/F05_cenarios.psql
select plan(11);
-- bolão de 40 cotas com 40 reservadas; Ana (quer 3) e Bia (quer 1) na fila, nessa ordem
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org', 40, 4) as b \gset
select codigo as cod from convite where bolao_id = :'b' and finalidade = 'participacao' \gset
select pg_temp.lotar(:'b');
select pg_temp.participante_apto('ana') as ana \gset
select pg_temp.participante_apto('bia') as bia \gset
select testes.entrar_como(:'ana');
select (public.entrar_fila(:'cod', 3, 'Ana Paula', true, 1)->>'fila_id') as fa \gset
select throws_ok(format('select public.entrar_fila(%L, 3, %L, true, 1)', :'cod', 'Ana Paula'), 'P0001', 'ja_na_fila');
select testes.entrar_como(:'bia');
select is((public.entrar_fila(:'cod', 1, 'Bia', true, 1)->>'posicao')::int, 2, 'Bia é a 2ª');
select testes.entrar_servico();
select pg_temp.liberar(:'b', 2);                 -- duas cotas voltam a livre
select is(interno.ofertar_vaga(:'b'), 2, 'oferta 2');
select is((select quantidade from fila_entrada where id = :'fa'), 2, 'Ana recebe 2 de 3 (parcial)');
select is((select count(*)::int from public.notificacao where destinatario_id = :'ana' and tipo = 'vaga_lista_espera'), 1, 'aviso da vaga pela F14.1');
select is((select estado from fila_entrada where participante_id = (select id from participante where perfil_id = :'bia')), 'aguardando', 'Bia espera');
select testes.entrar_como(:'ana');
select lives_ok(format('select public.aceitar_oferta_vaga(%L, 1, %L)', :'fa', 'o1'), 'Ana aceita 1');
select is((select estado from fila_entrada where participante_id = (select id from participante where perfil_id = :'bia')), 'ofertada', 'a sobra vai para Bia');
select throws_ok(format('select public.aceitar_oferta_vaga(%L, 1, %L)', :'fa', 'o2'), 'P0001', 'oferta_inexistente');
select testes.entrar_servico();
update fila_entrada set oferta_ate = now() - interval '1 minute' where estado = 'ofertada';
select is(interno.ofertar_vaga(:'b'), 0, 'ninguém mais na fila');
select is((select estado from fila_entrada where participante_id = (select id from participante where perfil_id = :'bia')), 'expirada', 'oferta de 6 h vence');
select * from finish();
rollback;
```

`pg_temp.lotar(p_bolao_id)` e `pg_temp.liberar(p_bolao_id, p_n)` entram em `_apoio/F05_cenarios.psql` (reservam todas as cotas para um participante de apoio; devolvem `p_n` cotas a `livre`).

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase test db` — Expected: FAIL ("function public.entrar_fila does not exist").

- [ ] **Step 3: Implement fila, oferta, aceite parcial e o job em `0504_fila.sql`**

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase test db` — Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0504_fila.sql supabase/tests/database/F05_fila.test.sql supabase/tests/database/_apoio/F05_cenarios.psql
git commit -m "feat(F05): lista de espera com oferta de 6 h e aceite parcial"
```

---

### Tarefa F05.6: Aprovação de entrada e novo código de convite

**Files:**
- Create: `supabase/migrations/0505_aprovacao.sql`
- Test: `supabase/tests/database/F05_aprovacao.test.sql`

**Interfaces:**
- Consumes: `public.exigir_papel` (F02), `interno.gerar_codigo_convite` (F04), `interno.enfileirar_aviso` (F14.1), `public.modelo_aviso` (F14.1).
- Produces:
  - `public.configurar_aprovacao(p_bolao_id uuid, p_exige boolean) returns boolean` — organizador, estado `rascunho` ou `aberto`; evento `aprovacao_configurada` (`{"exige"}`). Ligar não afeta quem já tem cota.
  - `public.listar_pedidos_entrada(p_bolao_id uuid) returns jsonb` → `[{"fila_id","nome","telefone","quantidade","pedido_em"}]` — só organizador (telefone de `auth.users.phone`, D-14.3); co-organizador recebe `sem_permissao`.
  - `public.decidir_entrada(p_fila_id uuid, p_aprovar boolean, p_motivo text default null) returns jsonb` → `{"estado"}`; `aprovada` libera `reservar_cotas` para o participante (a reserva revalida vaga, limite e prazo); `recusada` faz `reservar_cotas`/`entrar_fila` responderem `pedido_recusado`. Erros: `pedido_inexistente`, `pedido_ja_decidido`. Eventos `entrada_aprovada`/`entrada_recusada` (`{"fila_id"}`); aviso `entrada_decidida` ao participante por `interno.enfileirar_aviso(perfil_id, 'entrada_decidida', bolao_id, 'fila:<id>:decidida', jsonb_build_object('resultado', 'aprovada'|'recusada'))`.
  - Linha nova em `public.modelo_aviso` para o tipo `entrada_decidida` (fora do catálogo da F14), gravada nesta migração com `insert ... on conflict do nothing`; título "Seu pedido no {bolao}", corpo "O organizador {resultado} sua entrada.", link `/b/{codigo}`; sem telefone.
  - `public.rotacionar_convite(p_bolao_id uuid) returns jsonb` → `{"codigo"}`; revoga o convite `participacao` ativo e cria outro; evento `link_regenerado`. Reservas existentes não mudam (L-22).

- [ ] **Step 1: Write the failing test**

```sql
begin;
\ir _apoio/F05_cenarios.psql
select plan(11);
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org') as b \gset
select codigo as cod from convite where bolao_id = :'b' and finalidade = 'participacao' \gset
select pg_temp.participante_apto('bruno') as bruno \gset
select testes.entrar_como(:'bruno');
select public.reservar_cotas(:'cod', 1, 'Bruno Lima', null, true, 1, 'r1');
select testes.entrar_como(:'org');
select public.configurar_aprovacao(:'b', true);
select pg_temp.participante_apto('dani') as dani \gset
select testes.entrar_como(:'dani');
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Dani', 'd1'), 'P0001', 'aprovacao_pendente');
select (public.entrar_fila(:'cod', 2, 'Dani Souza', true, 1)->>'fila_id') as fd \gset
select testes.entrar_como(:'bruno');
select lives_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Bruno Lima', 'r2'), 'quem já tem cota segue');
select testes.entrar_como(:'org');
select ok((public.listar_pedidos_entrada(:'b')->0->>'telefone') is not null, 'organizador vê telefone');
select is((select count(*)::int from public.notificacao where destinatario_id = :'org' and tipo = 'pedido_aprovacao'), 1, 'aviso do pedido ao organizador (F14.1)');
select is(public.decidir_entrada(:'fd', true)->>'estado', 'aprovada', 'aprovado');
select testes.entrar_como(:'dani');
select is((select count(*)::int from public.notificacao where tipo = 'entrada_decidida' and referencia = 'fila:' || :'fd' || ':decidida'), 1, 'aviso da decisão à Dani');
select testes.entrar_como(:'org');
select throws_ok(format('select public.decidir_entrada(%L, false)', :'fd'), 'P0001', 'pedido_ja_decidido');
select testes.entrar_como(:'dani');
select lives_ok(format('select public.reservar_cotas(%L, 2, %L, null, true, 1, %L)', :'cod', 'Dani Souza', 'd2'), 'aprovada reserva');
select testes.entrar_como(:'org');
select public.rotacionar_convite(:'b')->>'codigo' as novo \gset
select isnt(:'novo', :'cod', 'código novo');
select testes.entrar_como(pg_temp.participante_apto('eva'));
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Eva', 'e1'), 'P0001', 'convite_revogado');
select is((select count(*)::int from cota where bolao_id = :'b' and estado = 'reservada'), 4, 'reservas mantidas (L-22)');
select * from finish();
rollback;
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase test db` — Expected: FAIL.

- [ ] **Step 3: Implement as quatro RPCs e o modelo de aviso `entrada_decidida` em `0505_aprovacao.sql`**

As quatro RPCs com `set search_path = ''` e `comment on function ... is 'rpc:autenticado'`.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase test db` — Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0505_aprovacao.sql supabase/tests/database/F05_aprovacao.test.sql
git commit -m "feat(F05): aprovação de entrada e novo código de convite"
```

---

### Tarefa F05.7: `reservar_presencial` (cadastro manual pelo organizador)

**Files:**
- Create: `supabase/migrations/0506_reservar_presencial.sql`
- Test: `supabase/tests/database/F05_reservar_presencial.test.sql`

**Interfaces:**
- Consumes: `interno.garantir_participante`, `interno.alocar_reserva` (F05.4), `public.exigir_papel` (F02).
- Produces: `public.reservar_presencial(p_bolao_id uuid, p_nome text, p_quantidade int, p_declarou_18 boolean, p_chave_idempotencia text) returns jsonb` (`rpc:autenticado`, `set search_path = ''`) → mesmo formato de `reservar_cotas` mais `participante_id`. Só organizador (`coorganizador` e participante: `sem_permissao`). Cria participante com `perfil_id = null`, `origem = 'presencial'`; aceite da versão vigente com `origem = 'presencial'`, `declarou_18` informado pelo organizador e o `hash` JCS da versão; respeita máximo por pessoa, `participantes_max`, disponibilidade e prazo; ignora `exige_aprovacao`. Evento `cota_cadastrada_pelo_organizador` (`{"reserva_id","quantidade","numeros"}`). "Pago em dinheiro" é marcado depois na conciliação (F06), não aqui.

- [ ] **Step 1: Write the failing test**

```sql
begin;
\ir _apoio/F05_cenarios.psql
select plan(5);
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org') as b \gset
select public.reservar_presencial(:'b', 'Dona Cida', 2, true, 'm1') as r \gset
select is((select origem from participante where id = (:'r'::jsonb->>'participante_id')::uuid), 'presencial', 'origem presencial');
select is((select perfil_id from participante where id = (:'r'::jsonb->>'participante_id')::uuid), null, 'sem telefone verificado');
select is((select tipo from evento_auditoria where bolao_id = :'b' order by seq desc limit 1), 'cota_cadastrada_pelo_organizador', 'evento');
select throws_ok(format('select public.reservar_presencial(%L, %L, 5, true, %L)', :'b', 'Seu Zé', 'm2'), 'P0001', 'limite_por_pessoa');
select testes.entrar_como(pg_temp.participante_apto('bruno'));
select throws_ok(format('select public.reservar_presencial(%L, %L, 1, true, %L)', :'b', 'X', 'm3'), 'P0001', 'sem_permissao');
select * from finish();
rollback;
```

- [ ] **Step 2: Run test to verify it fails** — `supabase test db` → FAIL.
- [ ] **Step 3: Implement `reservar_presencial` em `0506_reservar_presencial.sql`**
- [ ] **Step 4: Run test to verify it passes** — `supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0506_reservar_presencial.sql supabase/tests/database/F05_reservar_presencial.test.sql
git commit -m "feat(F05): cadastro manual de participante pelo organizador"
```

---

### Tarefa F05.8: Co-organizador mínimo

**Files:**
- Create: `supabase/migrations/0507_coorganizador.sql`
- Test: `supabase/tests/database/F05_coorganizador.test.sql`

**Interfaces:**
- Consumes: `public.convite` com `finalidade = 'coorganizacao'` (F04.1), `interno.gerar_codigo_convite`, `interno.pendencias_painel` (F04); `public.exigir_papel` com o papel `coorganizador` (F02); `interno.exigir_conta_apta(p_perfil_id uuid)` (F03).
- Produces:
  - `public.convidar_coorganizador(p_bolao_id uuid) returns jsonb` → `{"token","expira_em"}`; token = 16 caracteres aleatórios do alfabeto da F04, `expira_em = now() + 7 days`; revoga convite de co-organização anterior não usado. Só organizador; erro `coorganizador_ja_definido` se já há um ativo. Evento `coorganizacao_convidada` (`{}`).
  - `public.aceitar_coorganizacao(p_token text) returns jsonb` → `{"bolao_id"}`; exige conta apta (`interno.exigir_conta_apta(interno.perfil_atual())`); grava `bolao_papel(papel = 'coorganizador', ativo = true)` e revoga o convite. Erros: `convite_coorganizacao_invalido` (inexistente, revogado ou vencido), `organizador_nao_pode`, `coorganizador_ja_definido`. Evento `coorganizador_definido` (`{"perfil_ref"}` com o id opaco).
  - `public.remover_coorganizador(p_bolao_id uuid) returns void` → `ativo = false`; evento `coorganizador_removido`.
  - `interno.pendencias_painel(p_bolao_id uuid)` substituída: `[{"tipo":"pedidos_entrada","quantidade","rota":"/bolao/:id/pedidos"},{"tipo":"fila","quantidade","rota":"/bolao/:id"}]`, só itens com quantidade > 0.
  - `ler_painel` passa a preencher `coorganizador.nome_curto` (de `perfil.nome_curto`).

Regras (D-13.7, D-13.22): um co-organizador ativo por bolão; ele lê o painel (`exigir_papel` com `coorganizador` em `ler_painel`) e é contato de reserva; as RPCs da F04/F05 que mudam o bolão (`editar_rascunho`, `publicar_bolao`, `versionar_combinados`, `configurar_aprovacao`, `decidir_entrada`, `listar_pedidos_entrada`, `rotacionar_convite`, `reservar_presencial`, `convidar_coorganizador`, `remover_coorganizador`) aceitam só `organizador`.

- [ ] **Step 1: Write the failing test**

```sql
begin;
\ir _apoio/F05_cenarios.psql
select plan(8);
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org') as b \gset
select public.convidar_coorganizador(:'b')->>'token' as t \gset
select throws_ok(format('select public.aceitar_coorganizacao(%L)', :'t'), 'P0001', 'organizador_nao_pode');
select pg_temp.participante_apto('gil') as gil \gset
select testes.entrar_como(:'gil');
select is(public.aceitar_coorganizacao(:'t')->>'bolao_id', :'b', 'aceito');
select is(public.ler_painel(:'b')->>'papel', 'coorganizador', 'lê o painel');
select throws_ok(format('select public.configurar_aprovacao(%L, true)', :'b'), 'P0001', 'sem_permissao');
select throws_ok(format('select public.listar_pedidos_entrada(%L)', :'b'), 'P0001', 'sem_permissao');
select testes.entrar_como(:'org');
select throws_ok(format('select public.convidar_coorganizador(%L)', :'b'), 'P0001', 'coorganizador_ja_definido');
select public.remover_coorganizador(:'b');
select is((select ativo from bolao_papel where bolao_id = :'b' and perfil_id = :'gil' and papel = 'coorganizador'), false, 'removido');
select testes.entrar_como(pg_temp.participante_apto('hugo'));
select throws_ok(format('select public.aceitar_coorganizacao(%L)', :'t'), 'P0001', 'convite_coorganizacao_invalido');
select * from finish();
rollback;
```

- [ ] **Step 2: Run test to verify it fails** — `supabase test db` → FAIL.
- [ ] **Step 3: Implement as três RPCs (`rpc:autenticado`, `set search_path = ''`) e a nova `interno.pendencias_painel` em `0507_coorganizador.sql`**
- [ ] **Step 4: Run test to verify it passes** — `supabase test db` → `All tests successful.` (inclui `F04_painel`).
- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0507_coorganizador.sql supabase/tests/database/F05_coorganizador.test.sql
git commit -m "feat(F05): co-organizador mínimo, um por bolão"
```

---

### Tarefa F05.9: App — repositório do convite, C02 e modal "Entrar com código"

**Files:**
- Create: `app/lib/funcionalidades/convite/dados/convite_repositorio.dart`
- Create: `app/lib/funcionalidades/convite/dados/modelos_convite.dart`
- Create: `app/lib/funcionalidades/convite/estado/convite_providers.dart`
- Create: `app/lib/funcionalidades/convite/telas/c02_convite_tela.dart`
- Create: `app/lib/funcionalidades/convite/telas/entrar_com_codigo_modal.dart`
- Modify: `app/lib/rotas.dart` (`/b/:codigo`, sem login)
- Modify: `app/lib/funcionalidades/painel/telas/a05_inicio_tela.dart` (botão `Entrar com código`)
- Modify: `app/lib/nucleo/erros.dart` (códigos da F05)
- Test: `app/test/funcionalidades/convite/c02_test.dart`

**Interfaces:**
- Consumes: Edge `obter_convite` (F05.2) via `supabase.functions.invoke('obter_convite', method: HttpMethod.get, queryParameters: {'codigo': c})`.
- Produces:
  - `class ConviteRepositorio { Future<ResumoConvite> obter(String codigo); Future<ReservaFeita> reservar(PedidoReserva p); Future<ReservaFeita> aceitarOferta({required String filaId, required int quantidade, required String chave}); Future<EntradaFila> entrarFila(PedidoFila p); Future<void> aceitarCombinados({required String bolaoId, required int versao}); }` e `final conviteRepositorioProvider`.
  - Modelos: `ResumoConvite` (espelha F05.2; `situacao` como `enum SituacaoConvite { ok, inexistente, revogado }`), `MinhaSituacao`, `EntradaFila`, `PedidoReserva({codigo, quantidade, nome, divididaCom, declarou18, versaoCombinados, chave})`, `PedidoFila`, `ReservaFeita({reservaId, bolaoId, numeros, expiraEm, totalCt})`.
  - `final conviteProvider = FutureProvider.family<ResumoConvite, String>` com recarga a cada 30 s enquanto a tela estiver aberta.
  - Mensagens novas: `convite_inexistente` "Código não encontrado."; `convite_revogado` "Link expirado — peça o link novo ao organizador."; `muitas_tentativas` "Muitas tentativas. Espere alguns minutos."; `bolao_nao_aberto` "Este bolão não está aceitando reservas."; `prazo_encerrado` "O prazo para reservar acabou."; `cotas_esgotadas` "As cotas acabaram agora."; `limite_por_pessoa` "Você já chegou ao máximo de cotas por pessoa."; `declaracao_18_obrigatoria` e `combinados_nao_aceitos` "Marque os dois aceites para continuar."; `combinados_desatualizados` "Os combinados mudaram. Leia e aceite a versão nova."; `aprovacao_pendente` "O organizador precisa aprovar sua entrada."; `pedido_recusado` "O organizador recusou o pedido."; `ja_na_fila` "Você já está na fila."; `ha_vagas` "Ainda há cotas livres. Reserve direto."; `oferta_inexistente` "Esta vaga não está mais disponível."; `oferta_expirada` "O prazo da vaga acabou."; `quantidade_invalida` "Escolha uma quantidade válida."; `nome_obrigatorio` "Informe seu nome."; `coorganizador_ja_definido` "Este bolão já tem co-organizador."; `organizador_nao_pode` "Você já organiza este bolão."; `convite_coorganizacao_invalido` "Convite inválido ou expirado."; `pedido_ja_decidido` "Este pedido já foi decidido."; `limite_participantes` "Este bolão já chegou ao número máximo de participantes."

C02 (sem login): badge `Convite`, nome, concurso e data limite, organizador (iniciais, nome curto, "celular verificado"), valor da cota, cotas restantes, contagem regressiva, barra reservadas/pagas, "Como funciona" (3 passos), "Já estão dentro: {N} pessoas" (só número — D-14.7), combinados resumidos, rodapé "O Cota Certa não recebe dinheiro nem registra apostas." e "Só participe se conhecer quem organiza."; botão fixo `Quero participar` → `/b/:codigo/reservar`. Lotado ou aprovação exigida → mostra C04 no lugar (F05.11). Estado fora de `aberto`: mostra o estado ("fechado em 30/12 18:00", "cancelado") sem botão. Já participa: banner "Você já está neste bolão" com atalho para `/bilhetes`. Vazio: "Seja o primeiro a reservar". Sem conexão: "Sem internet para carregar este convite" + `Tentar novamente`. Modal de A05: campo de código → `/b/<codigo normalizado>`.

- [ ] **Step 1: Write the failing widget tests**

```dart
testWidgets('C02 visitante vê contagem e não vê nomes', (t) async {
  await t.pumpWidget(appDeTeste(rota: '/b/FIRMA7KQ2', conviteRepo: ConviteFalso(resumo: resumoAberto(reservadas: 22))));
  await t.pumpAndSettle();
  expect(find.text('Já estão dentro: 22 pessoas'), findsOneWidget);
  expect(find.text('Quero participar'), findsOneWidget);
});
testWidgets('C02 revogado mostra Link expirado', (t) async { /* situacao revogado → 'Link expirado — peça o link novo ao organizador.' e sem 'Quero participar' */ });
testWidgets('C02 cancelado mostra o estado sem botão (L-23)', (t) async { /* estado cancelado → find.text('Quero participar') findsNothing */ });
testWidgets('Modal Entrar com código normaliza e navega', (t) async { /* digita ' firma7kq2 ' → rota '/b/FIRMA7KQ2' */ });
```

- [ ] **Step 2: Run tests to verify they fail** — `cd app && flutter test test/funcionalidades/convite` → FAIL.
- [ ] **Step 3: Implement repositório, providers, C02, modal, rota pública e mensagens**

A rota `/b/:codigo` fica fora do redirecionamento de login da F03.

- [ ] **Step 4: Run tests to verify they pass** — `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/convite app/lib/funcionalidades/painel/telas/a05_inicio_tela.dart app/lib/rotas.dart app/lib/nucleo/erros.dart app/test/funcionalidades/convite
git commit -m "feat(F05): página do convite C02 e entrar com código"
```

---

### Tarefa F05.10: App — C03 reservar, retorno do login e convite "adicionar à tela inicial"

**Files:**
- Create: `app/lib/funcionalidades/convite/telas/c03_reservar_tela.dart`
- Create: `app/lib/funcionalidades/convite/estado/reserva_pendente_provider.dart`
- Create: `app/lib/funcionalidades/convite/telas/combinados_modal.dart`
- Create: `app/lib/nucleo/web/instalacao_web.dart`
- Create: `app/lib/nucleo/web/convite_tela_inicial.dart`
- Modify: `app/web/index.html` (captura de `beforeinstallprompt` em `window.cotaCertaPromptInstalacao`)
- Modify: `app/lib/rotas.dart` (`/b/:codigo/reservar`)
- Test: `app/test/funcionalidades/convite/c03_test.dart`
- Test: `app/test/nucleo/web/convite_tela_inicial_test.dart`

**Interfaces:**
- Consumes: `ConviteRepositorio.reservar`, `aceitarOferta`; F03: rota `/entrar?volta=<rota>` e `/conta/termos?volta=<rota>` (login e X03 devolvem para `volta`).
- Produces:
  - `final reservaPendenteProvider = NotifierProvider<ReservaPendenteNotifier, PedidoReserva?>` — guarda o formulário de C03 durante o login; ao voltar com sessão, C03 envia sozinho uma vez.
  - `abstract class InstalacaoWeb { bool get jaInstalado; bool get ehIosSafari; bool get temPromptNativo; Future<bool> pedirInstalacao(); bool get dispensado; void dispensar(); }`, `final instalacaoWebProvider = Provider<InstalacaoWeb>` (implementação com `package:web`; `dispensado` em `localStorage['cc_convite_tela_inicial_dispensado']`).
  - `class ConviteTelaInicial extends ConsumerWidget` — não aparece se `jaInstalado` ou `dispensado`; Android/Chrome: botão "Adicionar à tela inicial" chama `pedirInstalacao`; iPhone: "Toque em Compartilhar e depois em Adicionar à Tela de Início. Assim os avisos do bolão chegam no seu iPhone." (D-13.6, D-04). A F14 reaproveita este widget em X01.
  - `const chaveIdempotenciaReserva` gerada por tela (uuid v4) e reaproveitada nos reenvios.

C03: resumo e valor por cota; `−/+` limitado a `min(max_por_pessoa − cotas já minhas, disponiveis)` (ou à quantidade ofertada, quando `minha_situacao.fila.estado == 'ofertada'`, e aí chama `aceitarOferta`); total em reais; "Seu nome"; celular mostrado só quando logado (bloqueado); "Esta cota é dividida com outra pessoa" com nome do parceiro e aviso "O prêmio vai para o titular."; checkboxes "Tenho 18 anos ou mais" e "Li e aceito os combinados do bolão" (link `ler` abre `combinados_modal` com os itens da versão vigente); prévia "Cota · reservada — NÃO VÁLIDO ATÉ O PAGAMENTO"; rodapé com a validade ("Sua reserva vale até {expira_em previsto}", o menor entre 48 h e o fechamento). `Reservar e ver o Pix`: sem sessão → guarda em `reservaPendenteProvider` e vai a `/entrar?volta=/b/:codigo/reservar`; com sessão → `reservar`. Sucesso: bilhete reservado com os números, `ConviteTelaInicial` e botão `Ver o Pix` → `/bolao/:id/pix/:reservaId` (tela da F06). Erros: `cotas_esgotadas` oferece `Entrar na lista de espera` (C04); `limite_por_pessoa` mostra "Você ainda pode reservar {detail} cota(s)."; `combinados_desatualizados` reabre o modal com a versão nova; sem conexão mantém o formulário.

- [ ] **Step 1: Write the failing widget tests**

```dart
testWidgets('C03: sem os dois aceites não reserva', (t) async {
  /* toca Reservar com 18+ desmarcado → 'Marque os dois aceites para continuar.' e repo.chamadas vazio */
});
testWidgets('C03: 2 cotas mostram R\$ 50,00 e o seletor para no máximo', (t) async {
  /* max_por_pessoa 4, já tenho 3 → '+' desabilita em 1 */
});
testWidgets('C03: sem sessão guarda o pedido e vai para /entrar com volta', (t) async {
  /* sessão nula → rota '/entrar?volta=%2Fb%2FFIRMA7KQ2%2Freservar' e reservaPendenteProvider preenchido */
});
testWidgets('C03: ao voltar logado envia uma vez com a mesma chave', (t) async { /* repo.reservar chamado 1 vez */ });
testWidgets('C03: cotas_esgotadas oferece a lista de espera', (t) async { /* find.text('Entrar na lista de espera') */ });
testWidgets('C03: sucesso mostra o convite para a tela inicial no iPhone', (t) async {
  /* InstalacaoFalsa(ehIosSafari: true) → find.textContaining('Adicionar à Tela de Início') */
});
```

```dart
testWidgets('convite some quando já instalado ou dispensado', (t) async { /* jaInstalado true → SizedBox.shrink */ });
```

- [ ] **Step 2: Run tests to verify they fail** — `cd app && flutter test test/funcionalidades/convite test/nucleo/web` → FAIL.
- [ ] **Step 3: Implement C03, provider pendente, modal de combinados, `InstalacaoWeb` e `ConviteTelaInicial`**
- [ ] **Step 4: Run tests to verify they pass** — `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/convite app/lib/nucleo/web app/web/index.html app/lib/rotas.dart app/test
git commit -m "feat(F05): reserva C03 com retorno do login e convite para a tela inicial"
```

---

### Tarefa F05.11: App — C04 lotado ou pede aprovação

**Files:**
- Create: `app/lib/funcionalidades/convite/telas/c04_restrito_tela.dart`
- Modify: `app/lib/funcionalidades/convite/telas/c02_convite_tela.dart` (escolhe C02 ou C04)
- Test: `app/test/funcionalidades/convite/c04_test.dart`

**Interfaces:**
- Consumes: `ConviteRepositorio.entrarFila`, `ResumoConvite.lotado`, `bolao.exigeAprovacao`, `minhaSituacao.fila`.
- Produces: `class C04RestritoTela extends ConsumerWidget { const C04RestritoTela({required this.resumo}); }` com dois modos: "Bolão lotado ({total} de {total})" com `Entrar na lista de espera` e "Pede aprovação" com `Pedir para participar` e o texto "O organizador vai ver só seu nome e celular para aprovar.". Os dois pedem nome, quantidade, 18+ e aceite (mesmo formulário de C03, sem o bilhete) e passam pelo login com `volta`. Sucesso: "Você é o {posicao}º da fila — avisaremos se liberar vaga" ou "Pedido enviado ao {organizador}". Já na fila: mostra a posição atual. Recusado: "O organizador recusou o pedido.". Oferta ativa: botão `Reservar agora` → `/b/:codigo/reservar` (C03 usa `aceitarOferta`).

- [ ] **Step 1: Write the failing widget tests**

```dart
testWidgets('lotado: entrar na fila mostra a posição', (t) async {
  /* resumo lotado; ConviteFalso.entrarFila devolve posicao 3 → 'Você é o 3º da fila — avisaremos se liberar vaga' */
});
testWidgets('aprovação: pedido enviado ao organizador', (t) async { /* 'Pedido enviado ao Carlos' */ });
testWidgets('oferta ativa leva a reservar', (t) async { /* fila.estado ofertada → 'Reservar agora' */ });
```

- [ ] **Step 2: Run tests to verify they fail** — `cd app && flutter test test/funcionalidades/convite/c04_test.dart` → FAIL.
- [ ] **Step 3: Implement C04 e a escolha C02/C04**
- [ ] **Step 4: Run tests to verify they pass** — `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/convite app/test/funcionalidades/convite/c04_test.dart
git commit -m "feat(F05): convite lotado e pedido de aprovação (C04)"
```

---

### Tarefa F05.12: App — telas mínimas do organizador: pedidos, cadastro manual e co-organizador

**Files:**
- Create: `app/lib/funcionalidades/gestao_bolao/dados/gestao_repositorio.dart`
- Create: `app/lib/funcionalidades/gestao_bolao/telas/pedidos_tela.dart`
- Create: `app/lib/funcionalidades/gestao_bolao/telas/cadastro_manual_tela.dart`
- Create: `app/lib/funcionalidades/gestao_bolao/telas/coorganizador_tela.dart`
- Create: `app/lib/funcionalidades/gestao_bolao/telas/aceitar_coorganizacao_tela.dart`
- Modify: `app/lib/funcionalidades/painel/telas/a06_painel_tela.dart` (itens do `MenuBolao`)
- Modify: `app/lib/rotas.dart` (`/bolao/:id/pedidos`, `/bolao/:id/pessoas/manual`, `/bolao/:id/co-organizador`, `/co-organizador/:token`)
- Test: `app/test/funcionalidades/gestao_bolao/gestao_test.dart`

**Interfaces:**
- Consumes: `listar_pedidos_entrada`, `decidir_entrada`, `configurar_aprovacao`, `rotacionar_convite`, `reservar_presencial`, `convidar_coorganizador`, `aceitar_coorganizacao`, `remover_coorganizador`; `MenuBolao`/`ItemMenuBolao` (F04.11); `compartilharNoWhatsApp` (F04.10).
- Produces: `class GestaoRepositorio { Future<List<PedidoEntrada>> pedidos(String bolaoId); Future<void> decidir(String filaId, {required bool aprovar}); Future<void> configurarAprovacao(String bolaoId, bool exige); Future<String> novoCodigo(String bolaoId); Future<ReservaFeita> cadastrarManual({required String bolaoId, required String nome, required int quantidade, required bool declarou18, required String chave}); Future<({String token, DateTime expiraEm})> convidarCoorganizador(String bolaoId); Future<String> aceitarCoorganizacao(String token); Future<void> removerCoorganizador(String bolaoId); }` e `final gestaoRepositorioProvider`.

Telas (D-13.7, rotas D-13.23): "Aprovar pedidos" lista nome, celular e quantidade com `Aprovar`/`Recusar` e o interruptor "Aprovar cada participante"; "Cadastrar participante" com nome, quantidade, "A pessoa declarou ter 18 anos ou mais" e o aviso "Sem celular verificado. Você entrega o bilhete para ela."; "Co-organizador" mostra o atual (nome curto) com `Remover`, ou `Convidar` que gera o link `{URL_PUBLICA}/co-organizador/{token}` e abre o WhatsApp com "Oi, quer ser co-organizador do {bolão} no Cota Certa? Você vai poder fotografar os bilhetes e ajudar no registro. Aceite aqui: {link}", com a lista do que o co-organizador faz e não faz; aceite (`/co-organizador/:token`, exige login com `volta`) com `Aceitar` → `/bolao/:id`. Menu do A06 ganha: "Aprovar pedidos", "Cadastrar participante", "Co-organizador", "Novo código de convite" (confirmação "O link antigo para de funcionar. Quem já reservou continua no bolão."). Só aparecem para `papel == 'organizador'`.

- [ ] **Step 1: Write the failing widget tests**

```dart
testWidgets('pedidos: aprovar chama decidir e some da lista', (t) async { /* GestaoFalsa com 1 pedido → toca Aprovar → chamadas ['decidir:true'] e lista vazia */ });
testWidgets('cadastro manual exige nome e 18+', (t) async { /* sem 18+ → botão desabilitado */ });
testWidgets('co-organizador: convidar abre o WhatsApp com o link', (t) async { /* lançador falso recebe texto contendo '/co-organizador/' */ });
testWidgets('menu do A06: co-organizador não vê itens de gestão', (t) async { /* papel coorganizador → find.text('Aprovar pedidos') findsNothing */ });
testWidgets('novo código pede confirmação', (t) async { /* find.text('O link antigo para de funcionar. Quem já reservou continua no bolão.') */ });
```

- [ ] **Step 2: Run tests to verify they fail** — `cd app && flutter test test/funcionalidades/gestao_bolao` → FAIL.
- [ ] **Step 3: Implement repositório, as quatro telas, rotas e itens do menu**
- [ ] **Step 4: Run tests to verify they pass** — `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/gestao_bolao app/lib/funcionalidades/painel/telas/a06_painel_tela.dart app/lib/rotas.dart app/test/funcionalidades/gestao_bolao
git commit -m "feat(F05): telas mínimas de pedidos, cadastro manual e co-organizador"
```

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful.` (F04 e F05: `F05_tabelas`, `F05_resumo_convite`, `F05_reservar_cotas`, `F05_fila`, `F05_aprovacao`, `F05_reservar_presencial`, `F05_coorganizador`).
- `deno test supabase/functions/obter_convite supabase/functions/gerar_previa_convite` → `ok | 6 passed | 0 failed`.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- Concorrência (manual, Supabase local): bolão com 1 cota livre; duas sessões `psql` autenticadas como usuários diferentes rodam `begin; select public.reservar_cotas(...)` ao mesmo tempo; uma devolve a reserva, a outra espera o lock e recebe `cotas_esgotadas`; `select count(*) from cota where estado = 'reservada'` = total.
- Roteiro no navegador (`flutter run -d chrome`): abrir `/b/<codigo>` sem login, ver contagens sem nomes, reservar 2 cotas passando pelo login, ver o bilhete reservado e o convite "adicionar à tela inicial"; `curl` na Edge de prévia devolve `{titulo, descricao, imagem_url}`; com aprovação ligada, um segundo usuário pede entrada, o organizador aprova em `/bolao/:id/pedidos` e o usuário reserva; código novo derruba o antigo e mantém as reservas.

## Riscos e pontos de atenção

- **Retorno do login (F03).** C03 e C04 dependem de `/entrar?volta=` e `/conta/termos?volta=`; se a F03 usar outro mecanismo, adaptar só `reservaPendenteProvider`.
- **Avisos dependem da F14.1.** `interno.enfileirar_aviso` e `interno.enfileirar_aviso_membros` vêm da Tarefa F14.1, que a ordem de execução da reconciliação põe logo depois da F02 (F00 → F01 → F02 → F14.1 → F15.1–F15.2 → F03 → F04 → F05). Sem ela, as RPCs desta fase falham em tempo de execução. O organizador continua sendo o canal principal (D-04).
- **Assinaturas consumidas da F02/F03.** Esta fase usa `interno.exigir_conta_apta(p_perfil_id uuid) returns void` e `interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid) returns void` como fixadas na reconciliação (itens 8 e 9). A F03 já alinhada confirma essa assinatura; o perfil da sessão vem de `interno.perfil_atual()`, e os erros são `perfil_inexistente`, `telefone_nao_verificado`, `conta_em_exclusao` e `aceite_pendente` (mensagens no app da F03).
- **Pontos de extensão.** F05 substitui `apos_publicar`, `contagens_cotas` e `pendencias_painel`; a F06 precisa manter o que está aqui ao completar `pagas`/`total_pago_ct` e acrescentar pendências.
- **Prévia do WhatsApp.** O cache do WhatsApp pode mostrar contagem antiga (L-19, aceito); a injeção das metatags em `/b/[codigo]` é da borda (F17.6) e precisa ser testada com o WhatsApp real antes de 10/12.
- **Limite por IP.** Atrás do proxy do Supabase o IP vem de `x-forwarded-for`; confirmar no projeto Pro. A tabela `interno.limite_tentativa` é limpa pelo job diário `limpar_limites` (F05.2).
- **Token de verificação derivado por HMAC** (não guardado em claro): só `token_hash` fica na tabela, e o token é recalculável pelo servidor para o bilhete. Trocar a chave `chave_token_cota_v1` invalida todos os QR já mostrados; rotação só com nova versão do nome da chave.
- **Concorrência real.** pgTAP roda numa transação só; a prova de "última cota" é o roteiro manual com duas sessões. Não pular.
- **`reservar_presencial` sem "pago em dinheiro".** A tela mínima do 02 cita esse campo; o pagamento é da F06, que acrescenta a marcação no D03.
