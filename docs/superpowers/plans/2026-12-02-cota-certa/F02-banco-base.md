# F02 — Banco base: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Objetivo da fase:** criar no Postgres a base que todas as outras fases usam: tabelas centrais, configuração versionada com os padrões das decisões (incluindo os interruptores `flags`), o concurso da Mega da Virada 2026, os helpers de trava, papel, equipe, auditoria encadeada, configuração congelada e idempotência, o gancho de suspensão, a RLS base e a convenção de erros.

**Depende de:** F00 (monorepo, `supabase/config.toml`, Supabase local, pgTAP no CI, `app/lib/nucleo/erros.dart`).

**Entrega:** `supabase db reset && supabase test db` verde com as migrações `0201`–`0211`; helpers com nomes fixos do plano mestre prontos para F03 em diante; `equipe_papel`, papel de banco `cota_equipe`, `interno.eh_equipe()`, `interno.exigir_papel_equipe`, `interno.recurso_ligado` e o gancho `interno.exigir_sem_suspensao` (reconciliação, itens 6, 7 e 9); esquema `testes` de apoio aos testes pgTAP (`F02_00_apoio.test.sql`) e cenários `supabase/tests/database/_apoio/F02_cenarios.psql`; vetor de ouro `vetores/evento_auditoria_v1.json`.

**Decisões aplicadas:** D-01 (2 h de conciliação na configuração), D-02 e D-13.2 (selo = fechamento + 4 h), D-08 (Passe desligado por configuração), D-07 (beta AbacatePay desligado), D-11 (segredos fora do código), D-13.10 (configuração congelada na publicação), D-13.17 (configuração só por RPC, nunca `UPDATE` direto), D-13.19 (canal do código de login em flag), D-13.20 (fechamento padrão 30/12 18:00, máximo 30/12 20:00, abertura das lotéricas 31/12 08:00), D-13.25 (alíquota de IR 3000 bp só para estimativa), D-14.3 e D-14.7 (LGPD e limites de nome), D-14.6 (JCS), D-15 (horários de 31/12 na configuração: apostas 17:00, aviso 12:00, alerta à equipe 15:00, limite do registro = encerramento das apostas, sorteio 20:00).

**Telas:** nenhuma. Única mudança no app: catálogo de mensagens dos códigos de erro.

**Architecture:** migrações SQL numeradas `0201`–`0211` (`supabase/migrations/NNNN_<assunto>.sql`, NNNN = 200 + k). Tudo que é helper interno fica no esquema `interno` (não exposto pelo PostgREST, sem `USAGE` nem `EXECUTE` para `anon`/`authenticated`; única exceção: `EXECUTE` de `interno.tem_papel` para `authenticated`, exigido porque as políticas de RLS o chamam com os privilégios de quem consulta); os cinco helpers de nome fixo ficam em `public`, com `EXECUTE` revogado de `PUBLIC`, `anon` e `authenticated`. O hash da auditoria usa uma implementação de JCS em PL/pgSQL (`interno.jcs`) conferida contra o vetor do selo do `01` §8.2, para que TypeScript, Dart e Postgres produzam os mesmos bytes.

**Tech Stack:** Postgres 15 (Supabase local), pgcrypto (`extensions.digest`), pgTAP, Flutter (`flutter test`) só para o catálogo de erros.

**Spec:** `docs/fluxo/01-backend.md` §2 (modelo), §3 (travas), §7 (RLS), §8.2 (cadeia e JCS); `docs/fluxo/DECISOES.md`; plano mestre `00-plano-mestre.md` (nomes fixos).

## Global Constraints

Valem as do plano mestre. Em especial para esta fase:
- Erros de RPC: `raise exception using errcode = 'P0001', message = '<codigo_snake>'` (sempre por `interno.falhar`).
- Funções `security definer` com `set search_path = ''` (reconciliação, item 2) e todos os objetos qualificados (`public.`, `interno.`, `extensions.`, `auth.`, `pg_catalog.` quando ambíguo).
- Papel do bolão: `coorganizador` (sem sublinhado) em valores, `check` e testes; "co-organizador" só em texto de interface.
- Testes de banco: apoio comum no esquema `testes` (`supabase/tests/database/F02_00_apoio.test.sql`); cenários desta fase em `supabase/tests/database/_apoio/F02_cenarios.psql`, incluídos com `\ir _apoio/F02_cenarios.psql`.
- Toda tabela de `public` com RLS ligada; `anon` e `authenticated` sem `INSERT`/`UPDATE`/`DELETE`.
- Dinheiro `bigint` com sufixo `_ct`; percentuais em pontos-base inteiros; hashes `bytea` de 32 bytes, publicados em hex minúsculo.
- `evento_auditoria`: `hash = sha256(hash_anterior || evento_canonico_utf8)`; primeiro evento com `hash_anterior` = 32 bytes zero; sem `update`/`delete`/`truncate` para nenhum papel de aplicação, inclusive `service_role`.
- `ator_ref` e `dados_publicaveis` só com referências opacas (`perfil.id`, `participante.id`, número da cota); nunca `auth.users.id`, nome, telefone, CPF ou chave Pix (04, fluxo 2).

## Convenção de RPC (vale para todas as fases)

- Função `security definer` em `public` chamada pelo app recebe `comment on function … is 'rpc:autenticado'`; chamada também sem conta recebe `'rpc:anon'`. A varredura da Tarefa F02.11 recusa função `security definer` de `public` executável por `anon`/`authenticated` sem esse comentário.
- Funções só de serviço ou helpers ficam em `interno` ou em `public` sem `EXECUTE` para `anon`/`authenticated`. A varredura também recusa função de `interno` executável por `anon`, e por `authenticated` fora da lista de exceção (`interno.tem_papel`).
- Operações da equipe pelo app passam por uma Edge que tira o operador do JWT e chama RPC `interno.*` (`EXECUTE` só para `service_role`) com `p_operador_id`; pelo SQL, a pessoa da equipe usa o próprio login, membro de `cota_equipe` (F02.7).

## Review Focus

1. Ordem de chaves do `jsonb`: o `jsonb::text` do Postgres ordena por tamanho de chave e põe espaços; o hash tem de usar `interno.jcs`, nunca `::text`. Teste com `{"b":1,"aa":2}` na F02.2.
2. Número decimal ou inteiro acima de 2^53 em `dados_publicaveis` quebraria a igualdade entre Postgres, TS e Dart: recusar com `jcs_valor_invalido` (F02.2).
3. Dado pessoal gravado por engano na cadeia imutável não pode mais ser apagado (LGPD): `registrar_evento` recusa chaves `nome`, `nome_completo`, `telefone`, `cpf`, `chave_pix`, `email` em qualquer nível com `dados_pessoais_no_evento` (F02.8).
4. `semente_cifrada` do bolão lida por um membro pela API revelaria a surpresinha antes do selo: privilégio de coluna negado (F02.6).
5. Configuração publicada alterada depois de um bolão congelá-la mudaria prazos de um bolão em andamento: trigger `config_imutavel` (F02.4) e `config_vigente` sempre pela versão congelada (F02.10); `interno.recurso_ligado` lê `flags` pela mesma versão congelada.
6. `equipe_papel` vazada ou editável pelo cliente daria poder de equipe a qualquer conta: RLS ligada sem política, sem grants para `anon`/`authenticated`; `interno.eh_equipe()` usa `session_user` (não `current_user`, que é o dono dentro de `security definer`) e exige papel vigente (F02.7).
7. Políticas de RLS que chamam função de `interno` precisam de `EXECUTE` dela para `authenticated`; só `interno.tem_papel` recebe essa exceção, e a varredura (F02.11) fixa a lista.

---

### Tarefa F02.1: Base do banco e convenção de erros

**Files:**
- Create: `supabase/migrations/0201_base.sql`
- Create: `supabase/tests/database/F02_00_apoio.test.sql`
- Create: `supabase/tests/database/F02_base.test.sql`
- Modify: `app/lib/nucleo/erros.dart` (mapa de `mensagemDoCodigo`)
- Test: `app/test/nucleo/erros_test.dart`

**Interfaces:**
- Consumes: `ErroApp`, `mensagemDoCodigo(String codigo)` (F00).
- Produces:
  - `interno.falhar(p_codigo text, p_detalhe text default null) returns void` — `raise exception using errcode = 'P0001', message = p_codigo, detail = coalesce(p_detalhe, '')`.
  - Esquema `interno` (sem `usage` para `anon`, `authenticated`; `usage` para `cota_equipe` e `service_role`); papel de banco `cota_equipe` (`nologin`), do qual cada login da equipe é membro, usado por `interno.eh_equipe()` na F02.7 (reconciliação, item 7).
  - Privilégios padrão: funções novas em `public` e `interno` nascem sem `EXECUTE` para `PUBLIC`, `anon` e `authenticated`; tabelas novas em `public` nascem sem `INSERT`/`UPDATE`/`DELETE` para `anon` e `authenticated`.
  - Esquema de teste `testes` (criado só pelo arquivo `F02_00_apoio.test.sql`, que não faz `rollback`; não vai para produção). As tarefas seguintes acrescentam funções a ele.
  - Mensagens no app para os códigos da F02: `nao_autenticado`, `perfil_inexistente`, `bolao_inexistente`, `sem_permissao`, `papel_invalido`, `config_indisponivel`, `config_invalida`, `config_imutavel`, `auditoria_imutavel`, `jcs_valor_invalido`, `dados_pessoais_no_evento`, `idempotencia_conflito`.

- [ ] **Step 1: Escrever os testes que falham**

`F02_00_apoio.test.sql` (sem `begin`/`rollback`; idempotente):
```sql
create schema if not exists testes;
grant usage on schema testes to anon, authenticated, service_role;
-- funções acrescentadas nas tarefas F02.3, F02.4 e F02.6; cenários em _apoio/F02_cenarios.psql (F02.6)
select plan(1);
select has_schema('testes');
select * from finish();
```

`F02_base.test.sql`:
```sql
begin;
select plan(7);
select has_extension('extensions', 'pgcrypto');
select has_schema('interno');
select throws_ok($$ select interno.falhar('sem_permissao') $$, 'P0001', 'sem_permissao');
select ok(not has_schema_privilege('authenticated', 'interno', 'USAGE'), 'authenticated sem acesso a interno');
select ok(not has_schema_privilege('anon', 'interno', 'USAGE'), 'anon sem acesso a interno');
select ok(exists(select 1 from pg_roles where rolname = 'cota_equipe' and not rolcanlogin), 'papel cota_equipe nologin');
select ok(has_schema_privilege('cota_equipe', 'interno', 'USAGE'), 'equipe enxerga interno pelo SQL');
select * from finish();
rollback;
```

`erros_test.dart`:
```dart
test('códigos da F02 têm mensagem própria', () {
  expect(mensagemDoCodigo('sem_permissao'), 'Você não tem permissão para fazer isso.');
  expect(mensagemDoCodigo('bolao_inexistente'), 'Bolão não encontrado.');
  expect(mensagemDoCodigo('nao_autenticado'), 'Entre com seu celular para continuar.');
  expect(mensagemDoCodigo('idempotencia_conflito'), 'Esta ação já foi feita com outros dados. Recarregue a página.');
  expect(mensagemDoCodigo('codigo_que_nao_existe'), mensagemDoCodigo('erro_desconhecido'));
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db` e `cd app && flutter test test/nucleo/erros_test.dart`
Expected: FAIL em `has_schema('interno')`, `function interno.falhar does not exist` e nas mensagens.

- [ ] **Step 3: Implementar `0201_base.sql` e o catálogo**

`create extension if not exists pgcrypto with schema extensions`; `create schema interno`; `revoke all on schema interno from public, anon, authenticated`; `create role cota_equipe nologin` (com guarda `if not exists` via `do $$`); `grant usage on schema interno to cota_equipe, service_role`; `alter default privileges in schema public revoke execute on functions from public, anon, authenticated`; `alter default privileges in schema interno revoke execute on functions from public, anon, authenticated`; `alter default privileges in schema public revoke insert, update, delete on tables from anon, authenticated`. `interno.falhar` em `plpgsql`, `volatile`. No app, acrescentar ao mapa de `mensagemDoCodigo` as mensagens acima e, para os demais códigos da F02: `perfil_inexistente` → "Sua conta ainda não está pronta. Entre de novo.", `papel_invalido` e `jcs_valor_invalido` e `dados_pessoais_no_evento` → mensagem genérica de erro interno "Algo deu errado. Tente de novo.", `config_indisponivel` → "Configuração indisponível. Tente mais tarde.", `config_invalida`/`config_imutavel`/`auditoria_imutavel` → genérica.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db` e `cd app && flutter test test/nucleo/erros_test.dart`
Expected: `All tests successful.` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0201_base.sql supabase/tests/database/F02_00_apoio.test.sql supabase/tests/database/F02_base.test.sql app/lib/nucleo/erros.dart app/test/nucleo/erros_test.dart
git commit -m "feat(F02): base do banco, esquema interno e convencao de erros"
```

---

### Tarefa F02.2: JCS (RFC 8785) no banco

**Files:**
- Create: `supabase/migrations/0202_jcs.sql`
- Test: `supabase/tests/database/F02_jcs.test.sql`

**Interfaces:**
- Consumes: `interno.falhar`.
- Produces: `interno.jcs(p_valor jsonb) returns text` (`immutable`, `strict`) — forma canônica igual ao `canonicalizar` do F01 para objetos, arrays, strings, inteiros, `true`, `false`, `null`. Erro `jcs_valor_invalido` para número não inteiro ou com módulo acima de 9007199254740991.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(7);
-- vetor do selo do 01 §8.2 (chaves fora de ordem na entrada)
select is(
  interno.jcs('{"v":"lista-v1","selada_em":"2026-12-30T23:04:00Z","jogos":[{"ordem":1,"dezenas":[6,10,17,23,41,58],"custo_ct":600},{"ordem":2,"dezenas":[3,10,17,29,44,51],"custo_ct":600}],"formato":"so6","config_versao":1,"concurso":3100,"bolao_id":"00000000-0000-0000-0000-000000000001"}'),
  '{"bolao_id":"00000000-0000-0000-0000-000000000001","concurso":3100,"config_versao":1,"formato":"so6","jogos":[{"custo_ct":600,"dezenas":[6,10,17,23,41,58],"ordem":1},{"custo_ct":600,"dezenas":[3,10,17,29,44,51],"ordem":2}],"selada_em":"2026-12-30T23:04:00Z","v":"lista-v1"}');
select is(
  encode(extensions.digest(convert_to(interno.jcs('{"bolao_id":"00000000-0000-0000-0000-000000000001","concurso":3100,"config_versao":1,"formato":"so6","jogos":[{"custo_ct":600,"dezenas":[6,10,17,23,41,58],"ordem":1},{"custo_ct":600,"dezenas":[3,10,17,29,44,51],"ordem":2}],"selada_em":"2026-12-30T23:04:00Z","v":"lista-v1"}'), 'UTF8'), 'sha256'), 'hex'),
  'c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541');
select is(interno.jcs('{"b":1,"aa":2}'), '{"aa":2,"b":1}', 'ordem lexicográfica, não a do jsonb');
select is(interno.jcs('{"b":"a\"b\nc","a":[true,null,-5]}'), '{"a":[true,null,-5],"b":"a\"b\nc"}');
select is(interno.jcs('{"nome":"Bolão"}'), '{"nome":"Bolão"}', 'UTF-8 sem escape');
select throws_ok($$ select interno.jcs('{"x":1.5}') $$, 'P0001', 'jcs_valor_invalido');
select throws_ok($$ select interno.jcs('{"x":9007199254740992}') $$, 'P0001', 'jcs_valor_invalido');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F02_jcs.test.sql`
Expected: FAIL com `function interno.jcs(unknown) does not exist`.

- [ ] **Step 3: Implementar `interno.jcs(p_valor jsonb) returns text`**

Recursiva em `plpgsql` por `jsonb_typeof`: objeto → chaves ordenadas com `order by key collate "C"` (chaves são ASCII `snake_case`; ordem de bytes = ordem UTF-16 da RFC), pares `"chave":valor` sem espaços; array na ordem original; string pelo `to_json(texto)::text` do Postgres (escapes curtos `\b \f \n \r \t \" \\` e `\u00xx` minúsculo, igual à RFC); número: recusa se `valor <> trunc(valor)` ou `abs(valor) > 9007199254740991`, senão `valor::bigint::text`; `true`/`false`/`null` literais.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase test db supabase/tests/database/F02_jcs.test.sql`
Expected: `ok 1` … `ok 7`, `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0202_jcs.sql supabase/tests/database/F02_jcs.test.sql
git commit -m "feat(F02): canonicalizacao JCS no banco conferida com o vetor do selo"
```

---

### Tarefa F02.3: Tabela `perfil` e ator da sessão

**Files:**
- Create: `supabase/migrations/0203_perfil.sql`
- Modify: `supabase/tests/database/F02_00_apoio.test.sql`
- Test: `supabase/tests/database/F02_perfil.test.sql`

**Interfaces:**
- Consumes: `interno.falhar`.
- Produces:
  - Tabela `public.perfil`: `id uuid pk default gen_random_uuid()`, `auth_id uuid unique null references auth.users(id) on delete set null` (mapeamento removível do 04, fluxo 2), `nome text null`, `nome_curto text null`, `verificado_em timestamptz null`, `status text not null default 'ativo' check (status in ('ativo','exclusao_solicitada','excluido'))`, `revisao int not null default 1`, `criado_em`, `atualizado_em timestamptz not null default now()`. RLS: `select` só da própria linha (`auth_id = auth.uid()`); nenhuma escrita por `anon`/`authenticated`.
  - `interno.perfil_atual() returns uuid` — `perfil.id` de `auth.uid()`; erros `nao_autenticado` (sem sessão) e `perfil_inexistente`.
  - Apoio de teste (no `F02_00_apoio.test.sql`):
    - `testes.criar_usuario(p_telefone text, p_nome text default null) returns uuid` — devolve `perfil.id`; cria `auth.users` com `phone`, `phone_confirmed_at = now()`, `aud`/`role` `authenticated`, e o perfil com `on conflict (auth_id) do nothing` (a F03 passa a criar o perfil por trigger), preenchendo `nome`, `nome_curto` e `verificado_em`.
    - `testes.definir_claims(p_perfil_id uuid, p_autenticado_ha interval default interval '1 minute') returns void` — só grava `request.jwt.claims` (`sub` = `auth_id`, `role` = `authenticated`, `amr = [{"method":"otp","timestamp": <epoch de now() - p_autenticado_ha>}]`), mantendo o papel `postgres`. Serve para testar funções de `interno` e funções sem `EXECUTE` para o cliente.
    - `testes.entrar_como(p_perfil_id uuid, p_autenticado_ha interval default interval '1 minute') returns void` — `definir_claims` + `set_config('role', 'authenticated', true)`. Serve para testar RLS e RPCs `rpc:*`.
    - `testes.entrar_anonimo()`, `testes.entrar_servico()`, `testes.sair()` (volta a `postgres` e limpa os claims).

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(6);
select has_table('public', 'perfil');
select ok((select relrowsecurity from pg_class where oid = 'public.perfil'::regclass), 'RLS ligada');
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
select testes.definir_claims(:'carlos');
select is(interno.perfil_atual(), :'carlos'::uuid);
select set_config('request.jwt.claims', '', true);
select throws_ok($$ select interno.perfil_atual() $$, 'P0001', 'nao_autenticado');
select testes.entrar_como(:'carlos');
select is((select count(*) from public.perfil)::int, 1, 'só vê o próprio perfil');
select throws_ok($$ update public.perfil set nome = 'x' $$, '42501');
select testes.sair();
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F02_perfil.test.sql`
Expected: FAIL com `relation public.perfil does not exist`.

- [ ] **Step 3: Implementar tabela, RLS, `interno.perfil_atual()` e o apoio de teste**

`perfil_atual`: `security definer`, `stable`, `set search_path = ''`; `auth.uid()` nulo → `falhar('nao_autenticado')`; sem linha → `falhar('perfil_inexistente')`. Trigger `before update` que grava `atualizado_em = now()`. `revoke insert, update, delete on public.perfil from anon, authenticated`; política `perfil_proprio` `for select to authenticated using (auth_id = auth.uid())`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0203_perfil.sql supabase/tests/database/F02_00_apoio.test.sql supabase/tests/database/F02_perfil.test.sql
git commit -m "feat(F02): perfil com mapeamento removivel para auth.users e ator da sessao"
```

---

### Tarefa F02.4: `config_loteria` versionada, validada e imutável

**Files:**
- Create: `supabase/migrations/0204_config_loteria.sql`
- Test: `supabase/tests/database/F02_config_loteria.test.sql`

**Interfaces:**
- Consumes: `interno.falhar`.
- Produces:
  - Tabela `public.config_loteria` (colunas do 01 §2 mais `estado`, `publicada_em`, `motivo`, `flags`):
    `id uuid pk`, `modalidade text not null`, `versao int not null`, `vigencia tstzrange not null`, `estado text not null check (estado in ('rascunho','publicada'))`, `publicada_em timestamptz`, `motivo text`, `universo smallint`, `base smallint`, `preco_base_ct bigint`, `faixas jsonb`, `limites_canal jsonb`, `aliquota_ir_bp int`, `limite_resgate_ct bigint`, `prazo_resgate_dias int`, `reserva_min int`, `politicas_prazo jsonb`, `flags jsonb not null`; `unique (modalidade, versao)`; exclusão `exclude using gist (modalidade with =, vigencia with &&) where (estado = 'publicada')` (vigência sem sobreposição; requer `btree_gist`).
  - Chaves obrigatórias de `politicas_prazo` (instantes ISO 8601 com fuso; durações no formato de `interval`): `fechamento_padrao`, `fechamento_maximo`, `abertura_lotericas`, `conciliacao_duracao`, `selo_apos_fechamento`, `reserva_validade`, `oferta_fila_validade`, `lembrete_reserva_antes`, `rascunho_expira`, `premio_pendente`, `exclusao_prazo`, `aviso_registro_desde`, `alerta_equipe_registro`, `limite_registro` (instantes do dia do sorteio; consumidos pela F09, F10 e F14 — reconciliação, itens 27 e 31; D-15); e os inteiros de dias > 0 `encerrar_sem_recebi_dias` (consumido pela F12 — reconciliação, item 23) e `prazo_repasse_dias` (consumido pela F12 — reconciliação, item 31).
  - Coluna `flags jsonb not null default '{"passe_ligado": false, "abacatepay_beta": false, "otp_whatsapp": false}'` com os interruptores de recurso (reconciliação, item 6). Chaves obrigatórias: `passe_ligado`, `abacatepay_beta`, `otp_whatsapp` (booleanos, padrão `false`). É o único lugar dos interruptores: não existem `politicas_prazo.passe_ligado` nem `config_loteria.recursos`.
  - Chave obrigatória `limites_canal.amigos` com `nome_min`, `nome_max`, `cota_min_ct`, `total_cotas_max`, `participantes_max`, `dezenas_min`, `dezenas_max`, `cota_padrao_ct`, `total_cotas_padrao`, `max_por_pessoa_padrao`.
  - `interno.validar_config(p_config public.config_loteria) returns void` — erro `config_invalida` com `detail` = regra violada. Reusada por `propor_configuracao`/`publicar_configuracao` (F15).
  - `interno.cfg_intervalo(p_config public.config_loteria, p_chave text) returns interval` e `interno.cfg_instante(p_config public.config_loteria, p_chave text) returns timestamptz` — leem `politicas_prazo`; chave ausente → `config_invalida`.
  - `interno.config_atual(p_modalidade text) returns public.config_loteria` — versão `publicada` com `vigencia @> now()`; nenhuma → `config_indisponivel`.
  - Trigger: `update` de linha `publicada` só pode mudar o limite superior de `vigencia` (fechar a versão ao publicar a próxima, F15); qualquer outra mudança ou `delete` de linha `publicada` → `config_imutavel`.
  - Grants: `select` para `anon`, `authenticated` (política `using (estado = 'publicada')`); nenhuma escrita para `anon`, `authenticated` nem `service_role` (D-13.17).

- [ ] **Step 1: Escrever o teste que falha**

Apoio acrescentado nesta tarefa: `testes.config_padrao_json() returns table(faixas jsonb, limites_canal jsonb, politicas_prazo jsonb, flags jsonb)` com os valores da F02.5 (nesta tarefa, literais; na F02.5 passa a ler a linha `megasena` v1) e `testes.inserir_config(p_modalidade text, p_versao int, p_vigencia tstzrange default tstzrange('2026-12-01', null), p_ajuste_prazos jsonb default '{}', p_aliquota_ir_bp int default 3000, p_preco_base_ct bigint default 600, p_ajuste_flags jsonb default '{}') returns uuid` — insere uma versão `publicada` com os valores padrão, `politicas_prazo || p_ajuste_prazos`, `flags || p_ajuste_flags`, `universo 60`, `base 6`, `limite_resgate_ct 225920`, `prazo_resgate_dias 90`, `reserva_min 1`.
```sql
begin;
select plan(12);
select has_table('public', 'config_loteria');
select lives_ok($$ select testes.inserir_config('teste', 1) $$, 'configuração padrão é válida');
select throws_ok($$ select testes.inserir_config('teste2', 1, p_ajuste_prazos => '{"selo_apos_fechamento":"13:00:00"}') $$, 'P0001', 'config_invalida', 'selo depois da abertura das lotéricas');
select throws_ok($$ select testes.inserir_config('teste3', 1, p_ajuste_prazos => '{"selo_apos_fechamento":"02:00:00"}') $$, 'P0001', 'config_invalida', 'selo não posterior à conciliação');
select throws_ok($$ select testes.inserir_config('teste4', 1, p_ajuste_prazos => '{"fechamento_padrao":"2026-12-30T21:00:00-03:00"}') $$, 'P0001', 'config_invalida', 'padrão depois do máximo');
select throws_ok($$ select testes.inserir_config('teste5', 1, p_aliquota_ir_bp => 10001) $$, 'P0001', 'config_invalida', 'IR acima de 10000 bp');
select throws_ok($ select testes.inserir_config('teste6', 1, p_ajuste_prazos => '{"encerrar_sem_recebi_dias":0}') $, 'P0001', 'config_invalida', 'encerrar sem Recebi precisa de dias > 0');
select throws_ok($ select testes.inserir_config('teste8', 1, p_ajuste_prazos => '{"limite_registro":"2026-12-31T14:00:00-03:00"}') $, 'P0001', 'config_invalida', 'limite do registro antes do alerta à equipe');
select throws_ok($$ select testes.inserir_config('teste7', 1, p_ajuste_flags => '{"passe_ligado":"sim"}') $$, 'P0001', 'config_invalida', 'flag precisa ser booleana');
select throws_ok($$ update public.config_loteria set preco_base_ct = 700 where modalidade = 'teste' $$, 'P0001', 'config_imutavel');
select lives_ok($$ update public.config_loteria set vigencia = tstzrange(lower(vigencia), '2027-02-01') where modalidade = 'teste' $$, 'fechar a vigência é permitido');
select is(interno.cfg_intervalo(interno.config_atual('teste'), 'conciliacao_duracao'), interval '2 hours');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F02_config_loteria.test.sql`
Expected: FAIL com `relation public.config_loteria does not exist`.

- [ ] **Step 3: Implementar tabela, `interno.validar_config`, acessores, `interno.config_atual` e triggers**

Regras de `validar_config` (cada uma com `detail` próprio):
- `universo > base > 0`; `preco_base_ct > 0`; `0 <= aliquota_ir_bp <= 10000`; `prazo_resgate_dias > 0`; `reserva_min >= 1`; `faixas` array não vazio de objetos com `faixa` e `acertos`.
- Todas as chaves obrigatórias de `politicas_prazo`, `flags` e `limites_canal.amigos` presentes e convertíveis; `flags` só com valores `jsonb` booleanos; `encerrar_sem_recebi_dias` e `prazo_repasse_dias` inteiros > 0.
- `aviso_registro_desde < alerta_equipe_registro < limite_registro` (D-15: o limite do registro é o encerramento das apostas, antes do sorteio; a comparação com `concurso.sorteio_previsto_em` é feita na F09, porque o concurso não faz parte da configuração).
- `fechamento_padrao <= fechamento_maximo`.
- `conciliacao_duracao > 0` e `selo_apos_fechamento > conciliacao_duracao` (selo limite posterior a `conciliacao_ate` — D-13.2).
- `fechamento_maximo + selo_apos_fechamento <= abertura_lotericas` (D-13.20).
- `nome_min >= 1`, `nome_min <= nome_max`, `cota_min_ct > 0`, `dezenas_min = base`, `dezenas_min <= dezenas_max <= universo`.
Trigger `before insert or update` chama `validar_config(new)`; trigger `before update or delete` aplica a imutabilidade.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0204_config_loteria.sql supabase/tests/database/F02_config_loteria.test.sql supabase/tests/database/F02_00_apoio.test.sql
git commit -m "feat(F02): config_loteria versionada, validada e imutavel apos publicada"
```

---

### Tarefa F02.5: Concurso e configuração da Mega da Virada 2026

**Files:**
- Create: `supabase/migrations/0205_concurso.sql`
- Create: `supabase/migrations/0206_seed_virada_2026.sql`
- Test: `supabase/tests/database/F02_seed_virada.test.sql`

**Interfaces:**
- Consumes: `public.config_loteria`, `interno.cfg_instante`, `interno.cfg_intervalo`, `interno.config_atual`.
- Produces:
  - Tabela `public.concurso`: `id uuid pk`, `config_id uuid not null references public.config_loteria(id) on delete restrict`, `modalidade text not null`, `numero int not null`, `nome text not null`, `fuso text not null`, `encerra_apostas_em timestamptz not null`, `sorteio_previsto_em timestamptz not null`, `sorteio_real_em timestamptz null`, `status text not null default 'aberto' check (status in ('aberto','apostas_encerradas','sorteado'))`, `origem_calendario text not null`; `unique (modalidade, numero)`; índice em `sorteio_previsto_em`. RLS: `select` para `anon` e `authenticated`; sem escrita.
  - Dados (em migração, para existirem também em produção; `seed.sql` fica só com dados de desenvolvimento):
    - `config_loteria` `modalidade = 'megasena'`, `versao = 1`, `estado = 'publicada'`, `vigencia = [2026-12-01 00:00-03, ∞)`, `universo = 60`, `base = 6`, `preco_base_ct = 600`, `aliquota_ir_bp = 3000`, `prazo_resgate_dias = 90`, `reserva_min = 1`, `limite_resgate_ct = 225920` (conferir com a CAIXA na F17), `faixas = [{"faixa":"sena","acertos":6},{"faixa":"quina","acertos":5},{"faixa":"quadra","acertos":4}]`.
    - `politicas_prazo`: `fechamento_padrao = "2026-12-30T18:00:00-03:00"`, `fechamento_maximo = "2026-12-30T20:00:00-03:00"`, `abertura_lotericas = "2026-12-31T08:00:00-03:00"`, `conciliacao_duracao = "02:00:00"` (D-01), `selo_apos_fechamento = "04:00:00"` (D-13.2), `reserva_validade = "48:00:00"` (L-08), `oferta_fila_validade = "06:00:00"` (L-26), `lembrete_reserva_antes = "06:00:00"` (01 §6), `rascunho_expira = "30 days"` (L-18), `premio_pendente = "5 days"` (D-13.29), `exclusao_prazo = "30 days"` (L-65), `aviso_registro_desde = "2026-12-31T12:00:00-03:00"`, `alerta_equipe_registro = "2026-12-31T15:00:00-03:00"`, `limite_registro = "2026-12-31T17:00:00-03:00"` (= `encerra_apostas_em` do concurso; D-15, reconciliação, item 27), `encerrar_sem_recebi_dias = 15` (reconciliação, item 23), `prazo_repasse_dias = 5` (reconciliação, item 31).
    - `flags`: `{"passe_ligado": false, "abacatepay_beta": false, "otp_whatsapp": false}` (D-08, D-07, D-13.19).
    - `limites_canal.amigos`: `nome_min 3`, `nome_max 40`, `cota_padrao_ct 2500`, `total_cotas_padrao 40`, `max_por_pessoa_padrao 4` (D-14.7), `participantes_max 50` (L-53; 100 se o teste de carga da F17 passar), `cota_min_ct 100`, `total_cotas_max 100`, `dezenas_min 6`, `dezenas_max 15` (limites iniciais da reconciliação, item 24: `total_cotas_max` 100, `cota_min_ct` 100, `dezenas_max` 15, `participantes_max` 50; o Gava pode revisar por nova versão da configuração).
    - `concurso`: `modalidade 'megasena'`, `numero 0` (provisório; o número real é confirmado na F17), `nome 'Mega da Virada 2026'`, `fuso 'America/Sao_Paulo'`, `encerra_apostas_em '2026-12-31 17:00-03'` (D-15; confirmar na F17), `sorteio_previsto_em '2026-12-31 20:00-03'` (reconciliação, item 17: sorteio em 31/12/2026, nunca 01/01), `origem_calendario 'plano 2026-12-02; numero 0 e 20:00 provisorios; conferir no cronograma oficial (F17)'`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(22);
select is((select count(*) from public.concurso where modalidade = 'megasena' and numero = 0)::int, 1, 'concurso da Virada com número provisório 0');
select is((select fuso from public.concurso where modalidade = 'megasena' and numero = 0), 'America/Sao_Paulo');
select is((select sorteio_previsto_em from public.concurso where modalidade = 'megasena' and numero = 0), '2026-12-31 20:00-03'::timestamptz, 'sorteio em 31/12/2026 20:00');
select is((select (sorteio_previsto_em at time zone 'America/Sao_Paulo')::date from public.concurso where modalidade = 'megasena' and numero = 0), '2026-12-31'::date, 'nunca 01/01');
select is((select encerra_apostas_em from public.concurso where modalidade = 'megasena' and numero = 0), '2026-12-31 17:00-03'::timestamptz);
select is(interno.cfg_instante(interno.config_atual('megasena'), 'fechamento_padrao'), '2026-12-30 21:00Z'::timestamptz);
select is(interno.cfg_instante(interno.config_atual('megasena'), 'fechamento_maximo'), '2026-12-30 23:00Z'::timestamptz);
select is(interno.cfg_instante(interno.config_atual('megasena'), 'fechamento_padrao') + interno.cfg_intervalo(interno.config_atual('megasena'), 'conciliacao_duracao'), '2026-12-30 20:00-03'::timestamptz, 'conciliacao_ate padrão 20:00');
select is(interno.cfg_instante(interno.config_atual('megasena'), 'fechamento_padrao') + interno.cfg_intervalo(interno.config_atual('megasena'), 'selo_apos_fechamento'), '2026-12-30 22:00-03'::timestamptz, 'selo padrão 22:00');
select is(interno.cfg_instante(interno.config_atual('megasena'), 'fechamento_maximo') + interno.cfg_intervalo(interno.config_atual('megasena'), 'selo_apos_fechamento'), '2026-12-31 00:00-03'::timestamptz, 'selo do fechamento máximo cai em 31/12 00:00');
select is(interno.cfg_instante(interno.config_atual('megasena'), 'abertura_lotericas'), '2026-12-31 08:00-03'::timestamptz);
select is((interno.config_atual('megasena')).aliquota_ir_bp, 3000);
select is((interno.config_atual('megasena')).flags, '{"passe_ligado": false, "abacatepay_beta": false, "otp_whatsapp": false}'::jsonb);
select is(((interno.config_atual('megasena')).politicas_prazo ->> 'encerrar_sem_recebi_dias')::int, 15);
select is(((interno.config_atual('megasena')).politicas_prazo ->> 'prazo_repasse_dias')::int, 5);
select is(interno.cfg_instante(interno.config_atual('megasena'), 'aviso_registro_desde'), '2026-12-31 12:00-03'::timestamptz, 'aviso de registro pendente desde 12:00 (D-15)');
select is(interno.cfg_instante(interno.config_atual('megasena'), 'alerta_equipe_registro'), '2026-12-31 15:00-03'::timestamptz, 'alerta à equipe 15:00 (D-15)');
select is(interno.cfg_instante(interno.config_atual('megasena'), 'limite_registro'), (select encerra_apostas_em from public.concurso where modalidade = 'megasena' and numero = 0), 'limite do registro = encerramento das apostas (D-15)');
select is((interno.config_atual('megasena')).limites_canal -> 'amigos' -> 'total_cotas_max', '100'::jsonb);
select is((interno.config_atual('megasena')).limites_canal -> 'amigos' -> 'cota_min_ct', '100'::jsonb);
select is((interno.config_atual('megasena')).limites_canal -> 'amigos' -> 'dezenas_max', '15'::jsonb);
select is((interno.config_atual('megasena')).limites_canal -> 'amigos' -> 'participantes_max', '50'::jsonb);
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F02_seed_virada.test.sql`
Expected: FAIL com `relation public.concurso does not exist`.

- [ ] **Step 3: Implementar `0205_concurso.sql` e `0206_seed_virada_2026.sql`**

O seed insere a configuração primeiro (passa por `validar_config`) e depois o concurso com `config_id` da versão 1. `testes.config_padrao_json()` (F02.4) passa a ler os JSONs da linha `megasena` v1, para não haver duas cópias dos valores.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0205_concurso.sql supabase/migrations/0206_seed_virada_2026.sql supabase/tests/database/F02_seed_virada.test.sql supabase/tests/database/F02_00_apoio.test.sql
git commit -m "feat(F02): concurso e configuracao padrao da Mega da Virada 2026"
```

---

### Tarefa F02.6: Tabelas `bolao` e `bolao_papel` com RLS

**Files:**
- Create: `supabase/migrations/0207_bolao.sql`
- Modify: `supabase/tests/database/F02_00_apoio.test.sql`
- Create: `supabase/tests/database/_apoio/F02_cenarios.psql`
- Test: `supabase/tests/database/F02_bolao.test.sql`

**Interfaces:**
- Consumes: `public.perfil`, `public.concurso`, `public.config_loteria`.
- Produces:
  - Tabela `public.bolao` com as colunas do 01 §2: `id uuid pk`, `grupo_id uuid null` (FK acrescentada pela F04), `organizador_id uuid not null references public.perfil(id) on delete restrict`, `concurso_id uuid not null references public.concurso(id) on delete restrict`, `nome text not null check (char_length(nome) between 3 and 40)`, `cor text null`, `estado text not null default 'rascunho' check (estado in ('rascunho','aberto','fechado','montado','registrado','sorteado','rateado','encerrado','cancelado'))`, `tipo text not null default 'amigos' check (tipo in ('amigos','caixa'))`, `canal_registro text null`, `modo_pix text null`, `modo_numeros text null`, `formato text null` (valores e `check` desses quatro ficam com a F04), `cota_ct bigint null check (cota_ct > 0)`, `total_cotas int null check (total_cotas > 0)`, `max_por_pessoa int null check (max_por_pessoa between 1 and total_cotas)`, `fecha_em`, `fechado_em`, `conciliacao_ate`, `selo_limite_em`, `registro_nao_declarado_em` (`timestamptz null`), `plano_id uuid null` (FK pela F16), `exige_aprovacao boolean not null default false`, `config_versao_id uuid null references public.config_loteria(id) on delete restrict`, `compromisso_semente bytea null check (octet_length(compromisso_semente) = 32)`, `semente_cifrada bytea null`, `cancelado_motivo text null`, `criado_em`, `atualizado_em timestamptz not null default now()`; `check (estado = 'rascunho' or config_versao_id is not null)`. Índices: `(organizador_id)`, `(concurso_id, estado)`, `(estado, fecha_em)`.
  - Tabela `public.bolao_papel`: `bolao_id uuid references public.bolao(id) on delete restrict`, `perfil_id uuid references public.perfil(id) on delete restrict`, `papel text check (papel in ('organizador','coorganizador','participante'))`, `ativo boolean not null default true`, `criado_em`, `atualizado_em`; PK `(bolao_id, perfil_id, papel)`; índice único parcial `(bolao_id) where papel = 'coorganizador' and ativo` (no máximo um — D-13.7) e `(bolao_id) where papel = 'organizador' and ativo`; índice `(perfil_id, papel)`.
  - RLS: `bolao` — `select` para `authenticated` quando `interno.tem_papel(id, array['organizador','coorganizador','participante'])` (função criada na F02.7; nesta tarefa a política usa um `exists` direto em `bolao_papel` e a F02.7 troca pela função); privilégio de coluna: `revoke select on public.bolao from anon, authenticated` e `grant select (todas as colunas menos semente_cifrada)` a `authenticated`. `bolao_papel` — `select` das próprias linhas (`perfil_id` = perfil de `auth.uid()`); a política "organizador vê todas as linhas do bolão" entra na F02.7 com `interno.tem_papel`, porque uma política de `bolao_papel` que consulta `bolao` ou a própria `bolao_papel` entra em recursão infinita de RLS.
  - Apoio de teste: `testes.criar_bolao(p_organizador uuid, p_estado text default 'rascunho', p_nome text default 'Bolão da Firma 2026') returns uuid` (concurso da Virada: `modalidade = 'megasena'` e `numero = 0`, `cota_ct 2500`, `total_cotas 40`, `max_por_pessoa 4`, `fecha_em` = `fechamento_padrao`, `config_versao_id` da versão vigente quando o estado não é `rascunho`; cria o papel `organizador`); `testes.dar_papel(p_bolao_id uuid, p_perfil_id uuid, p_papel text, p_ativo boolean default true) returns void`.
  - Cenário comum da fase em `supabase/tests/database/_apoio/F02_cenarios.psql` (reconciliação, item 13), incluído nos testes com `\ir _apoio/F02_cenarios.psql` logo depois de `plan()`. Define as variáveis `psql` `:carlos` (+5569999990001, organizador), `:bruno` (+5569999990002), `:estranho` (+5569999990003), `:ana` (+5569999990004) e `:b` (bolão `aberto` do Carlos, sem outros papéis):
    ```sql
    -- Cenário comum da F02. Uso: \ir _apoio/F02_cenarios.psql (dentro de begin … rollback, depois de plan()).
    select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
    select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
    select testes.criar_usuario('+5569999990003', 'Estranho') as estranho \gset
    select testes.criar_usuario('+5569999990004', 'Ana P.') as ana \gset
    select testes.criar_bolao(:'carlos', 'aberto') as b \gset
    ```

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(7);
\ir _apoio/F02_cenarios.psql
select testes.dar_papel(:'b', :'bruno', 'participante');
select testes.entrar_como(:'bruno');
select is((select count(*) from public.bolao)::int, 1, 'participante vê o bolão');
select throws_ok($$ select semente_cifrada from public.bolao $$, '42501', null, 'semente_cifrada não é legível');
select is((select count(*) from public.bolao_papel)::int, 1, 'participante vê só o próprio papel');
select throws_ok($$ update public.bolao set nome = 'Outro nome' $$, '42501');
select testes.entrar_como(:'estranho');
select is((select count(*) from public.bolao)::int, 0, 'quem não participa não vê');
select testes.sair();
select testes.dar_papel(:'b', :'bruno', 'coorganizador');
select throws_ok(format($$ select testes.dar_papel(%L, %L, 'coorganizador') $$, :'b', :'estranho'), '23505', null, 'no máximo um co-organizador ativo');
select throws_ok($$ insert into public.bolao (organizador_id, concurso_id, nome) select id, (select id from public.concurso where modalidade = 'megasena' and numero = 0), 'AB' from public.perfil limit 1 $$, '23514', null, 'nome com menos de 3 caracteres');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F02_bolao.test.sql`
Expected: FAIL com `relation public.bolao does not exist`.

- [ ] **Step 3: Implementar tabelas, índices, RLS, privilégios de coluna, trigger de `atualizado_em` e apoio de teste**

`bolao` e `bolao_papel` ficam fora da publicação `supabase_realtime` (colunas privadas; Broadcast fica com F05/F14, 01 §7).

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0207_bolao.sql supabase/tests/database/F02_00_apoio.test.sql supabase/tests/database/_apoio/F02_cenarios.psql supabase/tests/database/F02_bolao.test.sql
git commit -m "feat(F02): tabelas bolao e bolao_papel com RLS por associacao"
```

---

### Tarefa F02.7: `travar_bolao`, `exigir_papel`, equipe e gancho de suspensão

**Files:**
- Create: `supabase/migrations/0208_papeis.sql`
- Test: `supabase/tests/database/F02_papeis.test.sql`
- Test: `supabase/tests/database/F02_equipe.test.sql`
- Create: `supabase/tests/concorrencia/travar_bolao.sh`

**Interfaces:**
- Consumes: `public.bolao`, `public.bolao_papel`, `public.perfil`, `interno.perfil_atual`, `interno.falhar`, papel de banco `cota_equipe` (F02.1), cenário `_apoio/F02_cenarios.psql` (F02.6).
- Produces:
  - `public.travar_bolao(p_bolao_id uuid) returns public.bolao` — `select * from public.bolao where id = p_bolao_id for update`; sem linha → `bolao_inexistente`. `security definer`, `set search_path = ''`; sem `EXECUTE` para `anon`/`authenticated`.
  - `interno.tem_papel(p_bolao_id uuid, p_papeis text[]) returns boolean` — `stable`, `security definer`, `set search_path = ''`; verdadeiro se o perfil da sessão tem papel ativo em `p_papeis` no bolão, ou se `'equipe' = any(p_papeis)` e `interno.eh_equipe()`. Sem sessão → falso (não lança). `EXECUTE` só para `authenticated` (única exceção de `interno`: as políticas de RLS a chamam com os privilégios de quem consulta; sem `USAGE` no esquema, o cliente não a alcança pelo nome).
  - Tabela `public.equipe_papel` (reconciliação, item 7; F11 e F15 só usam): `id bigint generated always as identity pk`, `perfil_id uuid not null references public.perfil(id) on delete restrict`, `papel text not null check (papel in ('resultado','triagem','moderacao','suporte','configuracao','auditoria','privacidade'))`, `ativo boolean not null default true`, `db_role text null` (login Postgres próprio da pessoa, membro de `cota_equipe`), `concedido_por uuid null references public.perfil(id) on delete restrict`, `concedido_em timestamptz not null default now()`, `revogado_em timestamptz null`, `motivo text null`; `check (ativo = (revogado_em is null))`; índice único parcial `(perfil_id, papel) where ativo`; `exclude using gist (db_role with =, perfil_id with <>) where (db_role is not null)` (um login, um perfil). Papel vigente = `ativo and revogado_em is null`; revogar nunca apaga. RLS ligada **sem nenhuma política**; `revoke all on public.equipe_papel from public, anon, authenticated`; fora do Realtime. Nesta fase a concessão é feita pelo dono (`postgres`) por SQL; as RPCs `interno.conceder_papel_equipe`/`revogar_papel_equipe` com auditoria são da F15.
  - `interno.eh_equipe() returns boolean` — `stable`, `security definer`, `set search_path = ''`; verdadeiro quando `pg_has_role(session_user, 'cota_equipe', 'member')` **e** existe `equipe_papel` vigente com `db_role = session_user` (usa `session_user`, não `current_user`, que é o dono dentro de `security definer`). A equipe chama pelo SQL com usuário próprio (D-13.17, D-13.18). `EXECUTE` só para `cota_equipe`.
  - `interno.exigir_papel_equipe(p_papel text) returns void` — caminho SQL: exige papel vigente `p_papel` no `equipe_papel` cujo `db_role = session_user` (e `session_user` membro de `cota_equipe`); papel fora da lista do `check` → `papel_invalido`; senão → `sem_permissao`. `EXECUTE` só para `cota_equipe`.
  - `interno.exigir_papel_equipe(p_operador_id uuid, p_papel text) returns void` — caminho do painel: a Edge tira o operador do JWT e passa `p_operador_id`; exige papel vigente `p_papel` para `perfil_id = p_operador_id`; mesmos erros. `EXECUTE` só para `service_role`.
  - `interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid) returns void` — gancho de corpo vazio (`begin null; end`), `security definer`, `set search_path = ''`; `p_bolao_id` pode ser `null` (criar bolão). F04, F05 e F06 já o chamam em criar, publicar, reservar e entrar na fila; a F15 só troca o corpo com `create or replace` (mesma assinatura), sem reescrever as RPCs (reconciliação, item 9). Sem `EXECUTE` para `anon`/`authenticated`.
  - `public.exigir_papel(p_bolao_id uuid, p_papeis text[]) returns void` — papéis aceitos: `organizador`, `coorganizador`, `participante`, `equipe`; papel fora da lista → `papel_invalido`; bolão inexistente → `bolao_inexistente`; sem sessão e sem equipe → `nao_autenticado`; sem o papel → `sem_permissao`.
  - A política de `select` de `bolao` (F02.6) passa a usar `interno.tem_papel`; `bolao_papel` ganha a política `bolao_papel_organizador` `for select to authenticated using (interno.tem_papel(bolao_id, array['organizador']))`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(10);
\ir _apoio/F02_cenarios.psql
select testes.dar_papel(:'b', :'ana', 'coorganizador');
select testes.dar_papel(:'b', :'bruno', 'participante', false);
select is((public.travar_bolao(:'b')).id, :'b'::uuid);
select throws_ok($$ select public.travar_bolao('00000000-0000-0000-0000-00000000dead') $$, 'P0001', 'bolao_inexistente');
select testes.definir_claims(:'carlos');
select lives_ok(format($$ select public.exigir_papel(%L, array['organizador']) $$, :'b'));
select testes.definir_claims(:'ana');
select throws_ok(format($$ select public.exigir_papel(%L, array['organizador']) $$, :'b'), 'P0001', 'sem_permissao', 'co-organizador não é organizador');
select lives_ok(format($$ select public.exigir_papel(%L, array['organizador','coorganizador']) $$, :'b'));
select testes.definir_claims(:'bruno');
select throws_ok(format($$ select public.exigir_papel(%L, array['participante']) $$, :'b'), 'P0001', 'sem_permissao', 'papel inativo não vale');
select throws_ok(format($$ select public.exigir_papel(%L, array['dono']) $$, :'b'), 'P0001', 'papel_invalido');
select set_config('request.jwt.claims', '', true);
select throws_ok(format($$ select public.exigir_papel(%L, array['organizador']) $$, :'b'), 'P0001', 'nao_autenticado');
select ok(pg_get_functiondef('public.travar_bolao(uuid)'::regprocedure) ~* 'for update', 'trava a linha');
select testes.entrar_como(:'carlos');
select is((select count(*) from public.bolao_papel)::int, 3, 'organizador vê todos os papéis do bolão');
select testes.sair();
select * from finish();
rollback;
```

`F02_equipe.test.sql`:
```sql
begin;
select plan(18);
\ir _apoio/F02_cenarios.psql
-- tabela fechada ao cliente
select ok((select relrowsecurity from pg_class where oid = 'public.equipe_papel'::regclass), 'equipe_papel com RLS');
select is((select count(*) from pg_policies where schemaname = 'public' and tablename = 'equipe_papel')::int, 0, 'sem política: fechada ao cliente');
select ok(not has_table_privilege('authenticated', 'public.equipe_papel', 'SELECT') and not has_table_privilege('anon', 'public.equipe_papel', 'SELECT'), 'cliente não lê equipe_papel');
-- arrange: login de teste da equipe (desfeito no rollback)
create role eq_teste_f02 login in role cota_equipe;
insert into public.equipe_papel (perfil_id, papel, db_role, motivo) values (:'estranho', 'resultado', 'eq_teste_f02', 'teste');
select throws_ok(format($$ insert into public.equipe_papel (perfil_id, papel) values (%L, 'dono') $$, :'estranho'), '23514', null, 'papel de equipe fora da lista');
select throws_ok(format($$ insert into public.equipe_papel (perfil_id, papel, db_role) values (%L, 'triagem', 'eq_teste_f02') $$, :'ana'), '23P01', null, 'um login de banco, um perfil');
-- caminho do painel (operador vindo do JWT pela Edge)
select lives_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'resultado') $$, :'estranho'));
select throws_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'triagem') $$, :'estranho'), 'P0001', 'sem_permissao', 'sem o papel pedido');
select throws_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'resultado') $$, :'carlos'), 'P0001', 'sem_permissao', 'organizador não é equipe');
select throws_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'dono') $$, :'estranho'), 'P0001', 'papel_invalido');
-- caminho SQL (login próprio)
select is(interno.eh_equipe(), false, 'postgres não é equipe');
select throws_ok($$ select interno.exigir_papel_equipe('resultado') $$, 'P0001', 'sem_permissao', 'sessão sem login de equipe');
set session authorization eq_teste_f02;
select interno.eh_equipe() as eh \gset
select 'passou' as r from (select interno.exigir_papel_equipe('resultado')) x \gset
reset session authorization;
select is(:'eh'::boolean, true, 'login da equipe com papel vigente');
select is(:'r', 'passou', 'exigir_papel_equipe pelo SQL');
-- revogação
update public.equipe_papel set ativo = false, revogado_em = now() where perfil_id = :'estranho';
select throws_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'resultado') $$, :'estranho'), 'P0001', 'sem_permissao', 'papel revogado não vale');
-- gancho de suspensão (corpo vazio até a F15)
select has_function('interno', 'exigir_sem_suspensao', array['uuid','uuid']);
select lives_ok(format($$ select interno.exigir_sem_suspensao(%L, %L) $$, :'carlos', :'b'), 'gancho não lança');
select lives_ok(format($$ select interno.exigir_sem_suspensao(%L, null) $$, :'carlos'), 'gancho aceita bolão nulo (criar)');
-- nada disso é executável pelo cliente
select ok(not has_function_privilege('authenticated', 'interno.exigir_sem_suspensao(uuid,uuid)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'interno.exigir_papel_equipe(uuid,text)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'interno.exigir_papel_equipe(text)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'interno.eh_equipe()', 'EXECUTE'), 'equipe e suspensão fechadas ao cliente');
select * from finish();
rollback;
```

`travar_bolao.sh` (verificação manual de concorrência, roda contra o banco local): cria um bolão de teste e confirma; sessão A `begin; select public.travar_bolao(:id); select pg_sleep(3); commit;` em segundo plano; sessão B `set lock_timeout = '500ms'; select public.travar_bolao(:id);` deve terminar com `canceling statement due to lock timeout`; apaga o bolão de teste como `postgres` ao final.

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F02_papeis.test.sql supabase/tests/database/F02_equipe.test.sql`
Expected: FAIL com `function public.travar_bolao(uuid) does not exist` e, em `F02_equipe.test.sql`, `relation public.equipe_papel does not exist`.

- [ ] **Step 3: Implementar a tabela `equipe_papel`, as funções e as políticas**

Ordem em `0208_papeis.sql`: `equipe_papel` (com `btree_gist`, já exigido na F02.4), `eh_equipe`, as duas `exigir_papel_equipe`, `tem_papel`, `travar_bolao`, `exigir_papel`, `exigir_sem_suspensao`, troca da política de `bolao` e nova política de `bolao_papel`. Grants: `revoke execute on function public.travar_bolao(uuid), public.exigir_papel(uuid, text[]) from public, anon, authenticated`; `revoke execute` de todas as funções `interno.*` desta tarefa `from public, anon, authenticated`; `grant execute on function interno.tem_papel(uuid, text[]) to authenticated`; `grant execute on function interno.eh_equipe(), interno.exigir_papel_equipe(text) to cota_equipe`; `grant execute on function interno.exigir_papel_equipe(uuid, text) to service_role`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db` e `bash supabase/tests/concorrencia/travar_bolao.sh`
Expected: `All tests successful.` e a sessão B termina com `lock timeout`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0208_papeis.sql supabase/tests/database/F02_papeis.test.sql supabase/tests/database/F02_equipe.test.sql supabase/tests/concorrencia/travar_bolao.sh
git commit -m "feat(F02): travar_bolao, exigir_papel, equipe_papel e gancho de suspensao"
```

---

### Tarefa F02.8: `evento_auditoria` encadeado e `registrar_evento`

**Files:**
- Create: `supabase/migrations/0209_auditoria.sql`
- Create: `vetores/evento_auditoria_v1.json`
- Test: `supabase/tests/database/F02_auditoria.test.sql`

**Interfaces:**
- Consumes: `interno.jcs`, `public.bolao`, `interno.tem_papel`, `interno.falhar`, cenário `_apoio/F02_cenarios.psql` (F02.6).
- Produces:
  - Tabela `public.evento_auditoria`: `bolao_id uuid not null references public.bolao(id) on delete restrict`, `seq bigint not null`, `tipo text not null check (tipo ~ '^[a-z][a-z0-9_]*$')`, `ator_ref uuid null`, `ocorrido_em timestamptz not null` (truncado ao segundo), `dados_publicaveis jsonb not null default '{}' check (jsonb_typeof(dados_publicaveis) = 'object')`, `hash_anterior bytea not null check (octet_length = 32)`, `hash bytea not null check (octet_length = 32)`; PK `(bolao_id, seq)`; índice `(bolao_id, tipo, seq)`.
  - `interno.evento_canonico(p_bolao_id uuid, p_seq bigint, p_tipo text, p_ator uuid, p_ocorrido_em timestamptz, p_dados jsonb) returns text` — `interno.jcs` de `{"ator_ref": <uuid minúsculo ou null>, "bolao_id", "dados": p_dados, "ocorrido_em": "AAAA-MM-DDThh:mm:ssZ" (UTC), "seq", "tipo", "v": "evento-v1"}`.
  - `interno.hash_evento(p_anterior bytea, p_canonico text) returns bytea` — `extensions.digest(p_anterior || convert_to(p_canonico, 'UTF8'), 'sha256')`.
  - `public.registrar_evento(p_bolao_id uuid, p_tipo text, p_ator uuid, p_dados jsonb) returns bigint` — trava a linha do bolão (`for update`, reentrante na mesma transação), `seq = max(seq) + 1` (1 no primeiro), `hash_anterior` = hash do anterior ou 32 bytes zero, `ocorrido_em = date_trunc('second', now())`, grava e devolve `seq`. Erros: `bolao_inexistente`, `jcs_valor_invalido`, `dados_pessoais_no_evento` (chave `nome`, `nome_completo`, `telefone`, `cpf`, `chave_pix` ou `email` em qualquer nível de `p_dados`). Único jeito de escrever na tabela.
  - `interno.primeira_quebra_cadeia(p_bolao_id uuid) returns bigint` — recalcula a cadeia em ordem de `seq`; devolve o primeiro `seq` com sequência faltando, `hash_anterior` diferente do hash anterior ou `hash` diferente do recalculado; `null` se íntegra. Usada pela F13.
  - Imutabilidade: `revoke insert, update, delete, truncate on public.evento_auditoria from public, anon, authenticated, service_role`; triggers `before update or delete` (por linha) e `before truncate` (por comando) com `auditoria_imutavel`.
  - RLS: `select` para `authenticated` quando `interno.tem_papel(bolao_id, array['organizador','coorganizador','participante'])`.
  - Vetor `vetores/evento_auditoria_v1.json` (consumido pela F13 em TS e Dart):
    ```json
    {"versao": "evento-v1", "formula": "sha256(hash_anterior || utf8(canonico))", "casos": [
      {"bolao_id": "00000000-0000-0000-0000-000000000001", "seq": 1, "tipo": "bolao_criado",
       "ator_ref": "00000000-0000-0000-0000-0000000000a1", "ocorrido_em": "2026-12-26T13:00:00Z", "dados": {"concurso": 3100},
       "anterior_hex": "0000000000000000000000000000000000000000000000000000000000000000",
       "canonico": "{\"ator_ref\":\"00000000-0000-0000-0000-0000000000a1\",\"bolao_id\":\"00000000-0000-0000-0000-000000000001\",\"dados\":{\"concurso\":3100},\"ocorrido_em\":\"2026-12-26T13:00:00Z\",\"seq\":1,\"tipo\":\"bolao_criado\",\"v\":\"evento-v1\"}",
       "hash_hex": "bbe082cea39cd2a29b5820839b0c4445222ae5fc2b3987658bff17be9263a8fd"},
      {"bolao_id": "00000000-0000-0000-0000-000000000001", "seq": 2, "tipo": "bolao_publicado",
       "ator_ref": null, "ocorrido_em": "2026-12-26T13:05:00Z", "dados": {"total_cotas": 40, "config_versao": 1},
       "anterior_hex": "bbe082cea39cd2a29b5820839b0c4445222ae5fc2b3987658bff17be9263a8fd",
       "canonico": "{\"ator_ref\":null,\"bolao_id\":\"00000000-0000-0000-0000-000000000001\",\"dados\":{\"config_versao\":1,\"total_cotas\":40},\"ocorrido_em\":\"2026-12-26T13:05:00Z\",\"seq\":2,\"tipo\":\"bolao_publicado\",\"v\":\"evento-v1\"}",
       "hash_hex": "d0a4f9d87974a739ddbf9600450ed4eaa9ff6935a9c56846f06d0ac4b5d474a1"}
    ]}
    ```
    (hashes calculados com `sha256sum` sobre os bytes exatos acima.)

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(12);
-- vetor de ouro
select is(interno.evento_canonico('00000000-0000-0000-0000-000000000001', 1, 'bolao_criado', '00000000-0000-0000-0000-0000000000a1', '2026-12-26T13:00:00Z', '{"concurso":3100}'),
  '{"ator_ref":"00000000-0000-0000-0000-0000000000a1","bolao_id":"00000000-0000-0000-0000-000000000001","dados":{"concurso":3100},"ocorrido_em":"2026-12-26T13:00:00Z","seq":1,"tipo":"bolao_criado","v":"evento-v1"}');
select is(encode(interno.hash_evento(decode(repeat('00', 32), 'hex'), interno.evento_canonico('00000000-0000-0000-0000-000000000001', 1, 'bolao_criado', '00000000-0000-0000-0000-0000000000a1', '2026-12-26T13:00:00Z', '{"concurso":3100}')), 'hex'),
  'bbe082cea39cd2a29b5820839b0c4445222ae5fc2b3987658bff17be9263a8fd');
select is(encode(interno.hash_evento(decode('bbe082cea39cd2a29b5820839b0c4445222ae5fc2b3987658bff17be9263a8fd', 'hex'), interno.evento_canonico('00000000-0000-0000-0000-000000000001', 2, 'bolao_publicado', null, '2026-12-26T13:05:00Z', '{"total_cotas":40,"config_versao":1}')), 'hex'),
  'd0a4f9d87974a739ddbf9600450ed4eaa9ff6935a9c56846f06d0ac4b5d474a1');
-- gravação encadeada
\ir _apoio/F02_cenarios.psql
select is(public.registrar_evento(:'b', 'bolao_criado', :'carlos', '{"concurso":3100}'), 1::bigint);
select is(public.registrar_evento(:'b', 'bolao_publicado', null, '{"total_cotas":40}'), 2::bigint);
select is((select hash_anterior from public.evento_auditoria where bolao_id = :'b' and seq = 2), (select hash from public.evento_auditoria where bolao_id = :'b' and seq = 1));
select is(interno.primeira_quebra_cadeia(:'b'), null::bigint, 'cadeia íntegra');
select throws_ok(format($$ select public.registrar_evento(%L, 'x', null, '{"participante":{"telefone":"+5569"}}') $$, :'b'), 'P0001', 'dados_pessoais_no_evento');
select throws_ok(format($$ select public.registrar_evento(%L, 'x', null, '{"valor":1.5}') $$, :'b'), 'P0001', 'jcs_valor_invalido');
-- imutável mesmo para o dono e para service_role
select throws_ok(format($$ update public.evento_auditoria set tipo = 'adulterado' where bolao_id = %L $$, :'b'), 'P0001', 'auditoria_imutavel');
select throws_ok(format($$ delete from public.evento_auditoria where bolao_id = %L $$, :'b'), 'P0001', 'auditoria_imutavel');
select testes.entrar_servico();
select throws_ok($$ update public.evento_auditoria set tipo = 'x' $$, '42501');
select testes.sair();
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F02_auditoria.test.sql`
Expected: FAIL com `function interno.evento_canonico(...) does not exist`.

- [ ] **Step 3: Implementar tabela, funções, triggers, grants, RLS e o arquivo de vetor**

`registrar_evento`: `security definer`, `set search_path = ''`, sem `EXECUTE` para `anon`/`authenticated`. A checagem de chaves pessoais percorre `p_dados` recursivamente (`jsonb_each` / `jsonb_array_elements`). Ordem de locks: bolão primeiro (01 §3).

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0209_auditoria.sql vetores/evento_auditoria_v1.json supabase/tests/database/F02_auditoria.test.sql
git commit -m "feat(F02): auditoria encadeada por hash, append-only, com vetor de ouro"
```

---

### Tarefa F02.9: `comando_idempotente` e `executar_idempotente`

**Files:**
- Create: `supabase/migrations/0210_idempotencia.sql`
- Test: `supabase/tests/database/F02_idempotencia.test.sql`

**Interfaces:**
- Consumes: `interno.jcs`, `interno.falhar`, `public.perfil`, cenário `_apoio/F02_cenarios.psql` (F02.6).
- Produces:
  - Tabela `public.comando_idempotente`: `id bigint generated always as identity pk`, `ator_ref uuid null` (perfil da sessão; `null` para serviço), `escopo text not null`, `chave text not null check (char_length(chave) between 8 and 200)`, `entrada_hash bytea null`, `resultado jsonb null`, `criado_em timestamptz not null default now()`; `unique nulls not distinct (ator_ref, escopo, chave)`. RLS ligada e nenhuma política (acesso só pelas funções).
  - `public.executar_idempotente(p_chave text, p_escopo text) returns boolean` — `true` na primeira vez (insere), `false` nas repetições do mesmo ator, escopo e chave.
  - `public.executar_idempotente(p_chave text, p_escopo text, p_entrada jsonb) returns boolean` — igual, gravando `sha256(jcs(p_entrada))`; repetição com entrada diferente → `idempotencia_conflito` (04, introdução).
  - `interno.gravar_resultado_comando(p_chave text, p_escopo text, p_resultado jsonb) returns void` e `interno.resultado_comando(p_chave text, p_escopo text) returns jsonb` — para a RPC devolver na repetição o resultado já gravado.
  - Ator: `perfil.id` de `auth.uid()` quando houver sessão, senão `null`. Concorrência: `insert … on conflict do nothing` + releitura, sem condição de corrida.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(8);
\ir _apoio/F02_cenarios.psql
select testes.definir_claims(:'bruno');
select is(public.executar_idempotente('chave-0001', 'reservar_cotas:b1'), true);
select is(public.executar_idempotente('chave-0001', 'reservar_cotas:b1'), false);
select is(public.executar_idempotente('chave-0001', 'reservar_cotas:b2'), true, 'outro escopo');
select is(public.executar_idempotente('chave-0002', 'x', '{"qtd":2}'), true);
select is(public.executar_idempotente('chave-0002', 'x', '{"qtd":2}'), false);
select throws_ok($$ select public.executar_idempotente('chave-0002', 'x', '{"qtd":3}') $$, 'P0001', 'idempotencia_conflito');
select interno.gravar_resultado_comando('chave-0002', 'x', '{"reserva_id":"r1"}');
select is(interno.resultado_comando('chave-0002', 'x'), '{"reserva_id":"r1"}'::jsonb);
select testes.definir_claims(:'estranho');
select is(public.executar_idempotente('chave-0001', 'reservar_cotas:b1'), true, 'outro ator');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F02_idempotencia.test.sql`
Expected: FAIL com `function public.executar_idempotente(unknown, unknown) does not exist`.

- [ ] **Step 3: Implementar tabela e funções**

`security definer`, `set search_path = ''`; `revoke execute … from public, anon, authenticated` nas quatro.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0210_idempotencia.sql supabase/tests/database/F02_idempotencia.test.sql
git commit -m "feat(F02): comandos idempotentes por ator, escopo e chave"
```

---

### Tarefa F02.10: `config_vigente` e `recurso_ligado`

**Files:**
- Create: `supabase/migrations/0211_config_vigente.sql`
- Test: `supabase/tests/database/F02_config_vigente.test.sql`

**Interfaces:**
- Consumes: `public.bolao`, `public.concurso`, `public.config_loteria` (com `flags`, F02.4), `interno.config_atual`, `testes.inserir_config` (com `p_ajuste_flags`), cenário `_apoio/F02_cenarios.psql` (F02.6).
- Produces:
  - `public.config_vigente(p_bolao_id uuid) returns public.config_loteria` — com `config_versao_id` preenchido, devolve essa versão (congelada em `publicar_bolao`, D-13.10); em `rascunho` sem versão, devolve `interno.config_atual(concurso.modalidade)`. Erros `bolao_inexistente`, `config_indisponivel`. `security definer`, `stable`, `set search_path = ''`; `EXECUTE` só para `authenticated` (`comment … 'rpc:autenticado'`; a configuração é pública e o id do bolão não é enumerável).
  - `interno.recurso_ligado(p_bolao_id uuid, p_flag text) returns boolean` (reconciliação, item 6) — `coalesce((public.config_vigente(p_bolao_id)).flags ->> p_flag, 'false')::boolean`: lê os interruptores (`passe_ligado`, `abacatepay_beta`, `otp_whatsapp`) da configuração congelada do bolão (ou da vigente, se rascunho); com `p_bolao_id` nulo lê `interno.config_atual('megasena')`, a configuração vigente (uso fora de um bolão — reconciliação, item 29); flag ausente → `false`. Erros `bolao_inexistente`, `config_indisponivel`. `security definer`, `stable`, `set search_path = ''`; sem `EXECUTE` para `anon`/`authenticated`. F08 e F16 usam esta função; ninguém lê `politicas_prazo.passe_ligado` nem `config_loteria.recursos`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(13);
\ir _apoio/F02_cenarios.psql
select testes.criar_bolao(:'carlos', 'rascunho') as rasc \gset
-- :b é o bolão aberto do cenário (versão 1 congelada)
select is((public.config_vigente(:'rasc')).versao, 1);
select is(interno.recurso_ligado(:'rasc', 'passe_ligado'), false, 'Passe desligado (D-08)');
select is(interno.recurso_ligado(:'b', 'abacatepay_beta'), false, 'beta AbacatePay desligado (D-07)');
select is(interno.recurso_ligado(:'b', 'otp_whatsapp'), false, 'código por WhatsApp desligado (D-13.19)');
select is(interno.recurso_ligado(:'b', 'nao_existe'), false, 'flag ausente = false');
-- nova versão publicada: fecha a v1 e publica a v2 com preço 700 e Passe ligado (como F15 fará)
update public.config_loteria set vigencia = tstzrange(lower(vigencia), now()) where modalidade = 'megasena' and versao = 1;
select testes.inserir_config('megasena', 2, tstzrange(now(), null), p_preco_base_ct => 700, p_ajuste_flags => '{"passe_ligado": true}');
select is((public.config_vigente(:'rasc')).versao, 2, 'rascunho mostra a vigente');
select is((public.config_vigente(:'b')).versao, 1, 'publicado mantém a congelada');
select is(interno.recurso_ligado(:'rasc', 'passe_ligado'), true, 'rascunho segue a flag vigente');
select is(interno.recurso_ligado(:'b', 'passe_ligado'), false, 'publicado segue a flag congelada');
select throws_ok($$ select public.config_vigente('00000000-0000-0000-0000-00000000dead') $$, 'P0001', 'bolao_inexistente');
select throws_ok($$ select interno.recurso_ligado('00000000-0000-0000-0000-00000000dead', 'passe_ligado') $$, 'P0001', 'bolao_inexistente');
select is(interno.recurso_ligado(null, 'passe_ligado'), true, 'bolão nulo lê a configuração vigente (item 29)');
select ok(not has_function_privilege('authenticated', 'interno.recurso_ligado(uuid,text)', 'EXECUTE') and not has_function_privilege('anon', 'interno.recurso_ligado(uuid,text)', 'EXECUTE'), 'recurso_ligado fechado ao cliente');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase test db supabase/tests/database/F02_config_vigente.test.sql`
Expected: FAIL com `function public.config_vigente(uuid) does not exist`.

- [ ] **Step 3: Implementar `public.config_vigente` e `interno.recurso_ligado`**

`revoke execute on function interno.recurso_ligado(uuid, text) from public, anon, authenticated`; `grant execute on function public.config_vigente(uuid) to authenticated`; `comment on function public.config_vigente(uuid) is 'rpc:autenticado'`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0211_config_vigente.sql supabase/tests/database/F02_config_vigente.test.sql
git commit -m "feat(F02): config_vigente e recurso_ligado pela versao congelada na publicacao"
```

---

### Tarefa F02.11: Varredura de segurança (RLS, grants, funções, equipe e Realtime)

**Files:**
- Test: `supabase/tests/database/F02_zz_varredura_seguranca.test.sql` (prefixo `zz` para rodar depois de todos os testes da F02; vale para as fases seguintes, que só acrescentam objetos)

**Interfaces:**
- Consumes: todos os objetos da F02 e a Convenção de RPC acima.
- Produces: guarda permanente para todas as fases. Qualquer fase que crie tabela sem RLS, conceda escrita ao cliente, crie função `security definer` sem `set search_path = ''`, exponha função de `public` sem o comentário `rpc:anon`/`rpc:autenticado` (ou com comentário `rpc:` fora desses dois), dê `EXECUTE` de função `interno.*` a `anon` ou a `authenticated` (fora da exceção `interno.tem_papel`), abra `equipe_papel`/`comando_idempotente` ao cliente, ou ponha tabela privada no Realtime quebra este teste.

- [ ] **Step 1: Escrever o teste**

```sql
begin;
select plan(11);
select is(array(select c.relname::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity), '{}'::text[], 'toda tabela de public com RLS');
select is(array(select c.relname::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind = 'r' and (has_table_privilege('authenticated', c.oid, 'INSERT') or has_table_privilege('authenticated', c.oid, 'UPDATE') or has_table_privilege('authenticated', c.oid, 'DELETE')
    or has_table_privilege('anon', c.oid, 'INSERT') or has_table_privilege('anon', c.oid, 'UPDATE') or has_table_privilege('anon', c.oid, 'DELETE'))), '{}'::text[], 'cliente não escreve direto');
select is(array(select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname in ('public','interno') and p.prosecdef and not ('search_path=""' = any(coalesce(p.proconfig, '{}')))), '{}'::text[], 'definer com search_path vazio');
select is(array(select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.prosecdef and has_function_privilege('anon', p.oid, 'EXECUTE') and coalesce(obj_description(p.oid, 'pg_proc'), '') <> 'rpc:anon'), '{}'::text[], 'anon só executa rpc:anon');
select is(array(select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.prosecdef and has_function_privilege('authenticated', p.oid, 'EXECUTE') and coalesce(obj_description(p.oid, 'pg_proc'), '') not in ('rpc:anon','rpc:autenticado')), '{}'::text[], 'authenticated só executa rpc:*');
select is(array(select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and obj_description(p.oid, 'pg_proc') like 'rpc:%' and obj_description(p.oid, 'pg_proc') not in ('rpc:anon','rpc:autenticado')), '{}'::text[], 'comentário rpc: só anon ou autenticado');
select is(array(select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'interno' and has_function_privilege('anon', p.oid, 'EXECUTE')), '{}'::text[], 'anon não executa nada de interno');
select is(array(select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'interno' and has_function_privilege('authenticated', p.oid, 'EXECUTE') order by 1), array['interno.tem_papel(uuid,text[])'], 'authenticated só executa interno.tem_papel (RLS)');
select ok(not has_schema_privilege('anon', 'interno', 'USAGE') and not has_schema_privilege('authenticated', 'interno', 'USAGE'), 'interno fechado');
select is(array(select t from unnest(array['public.equipe_papel','public.comando_idempotente']) t
  where has_table_privilege('anon', t, 'SELECT') or has_table_privilege('authenticated', t, 'SELECT')
    or exists (select 1 from pg_policies pp where pp.schemaname || '.' || pp.tablename = t)), '{}'::text[], 'equipe_papel e comando_idempotente fechadas ao cliente');
select is(array(select t from unnest(array['public.bolao','public.perfil','public.bolao_papel','public.comando_idempotente','public.equipe_papel','public.pagamento','public.participante_privado','public.reserva','public.ajuste_cota','public.chave_pix_historico','public.conexao_abacatepay']) t
  where to_regclass(t) is not null and exists (select 1 from pg_publication_tables pt where pt.pubname = 'supabase_realtime' and pt.schemaname || '.' || pt.tablename = t)), '{}'::text[], 'tabelas privadas fora do Realtime');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar**

Run: `supabase db reset && supabase test db`
Expected: se algum item falhar, a mensagem lista o objeto; corrigir na migração da tarefa que o criou (nunca afrouxar o teste).

- [ ] **Step 3: Corrigir o que a varredura apontar**

Típico: `revoke execute … from public` esquecido (o Postgres concede `EXECUTE` a `PUBLIC` por padrão), `set search_path = public` em vez de `''`, ou privilégios padrão do Supabase em tabelas novas. Os `alter default privileges` de `public` e `interno` já estão em `0201_base.sql` (F02.1); se faltar algum, acrescentar lá.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/tests/database/F02_zz_varredura_seguranca.test.sql supabase/migrations/0201_base.sql
git commit -m "test(F02): varredura permanente de RLS, grants, funcoes e Realtime"
```

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful.` com todos os arquivos `F02_*.test.sql`.
- `bash supabase/tests/concorrencia/travar_bolao.sh` → a segunda sessão termina com `canceling statement due to lock timeout`.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`.
- `select interno.config_atual('megasena')` mostra a versão 1 com os padrões da F02.5 (`flags` todas `false`, `encerrar_sem_recebi_dias` 15, limites 100/100/15/50); `select * from public.concurso` mostra o concurso da Virada com `numero` 0 e sorteio em 31/12/2026 20:00 (America/Sao_Paulo).
- `F02_equipe.test.sql` verde: `equipe_papel` fechada, `interno.eh_equipe()`, `interno.exigir_papel_equipe` (SQL e painel) e `interno.exigir_sem_suspensao` presentes; `F02_zz_varredura_seguranca.test.sql` verde.
- `vetores/evento_auditoria_v1.json` existe e os hashes conferem no pgTAP.
- Nenhuma credencial em migração, teste ou script (D-11).

## Riscos e pontos de atenção

- **Fórmula do hash da auditoria.** O plano mestre fixa `sha256(hash_anterior || evento canônico)`; o pseudocódigo do 01 §8.2 põe `anterior` dentro do canônico. Este plano segue o plano mestre e grava a fórmula no vetor. F13 (verificação em TS e Dart) precisa usar a mesma.
- **`search_path`.** A reconciliação (item 2) fixa `set search_path = ''` em toda função `security definer`, com todos os objetos qualificados; a varredura da F02.11 recusa qualquer outro valor.
- **Nome do papel.** O 01 escreve o papel com sublinhado; o plano mestre e a reconciliação (item 1) fixam `coorganizador`. `bolao_papel.papel` usa `coorganizador`.
- **`config_versao_id`.** O 04 sugere uma tabela `config_versao` que agrupe `plano` e `config_loteria`; aqui `bolao.config_versao_id` aponta direto para `config_loteria`. Se a F16 precisar congelar também o `plano`, ela acrescenta `bolao.plano_id` (já existe) e não muda esta FK.
- **Dados da Virada em migração, não em `seed.sql`.** A configuração e o concurso precisam existir em produção; por isso estão em `0206`. Valores a conferir antes do lançamento (F17): número do concurso (provisório 0), horário do sorteio (provisório 31/12/2026 20:00; nunca 01/01 — reconciliação, item 17), `encerra_apostas_em` (provisório 31/12 17:00), `limite_resgate_ct` e os limites iniciais de `limites_canal` (item 24). Concurso pode ser corrigido por migração; a configuração só por nova versão (F15).
- **Esquema `testes` fora das migrações.** Criado pelo primeiro arquivo de teste, sem `rollback`. Se o CLI passar a rodar cada arquivo isolado num banco limpo, mover o apoio para um `supabase/tests/database/00_apoio.sql` incluído no início de cada teste.
- **Colunas do `bolao` sem `check` de domínio** (`canal_registro`, `modo_pix`, `modo_numeros`, `formato`): ficam com a F04, que conhece os valores de B02–B05 e acrescenta os `check` em migração própria.
- **Concorrência real** de `travar_bolao` só é provada pelo script manual; o pgTAP roda numa sessão só.
- **`set session authorization` no teste da equipe.** `F02_equipe.test.sql` troca o `session_user` para um login de teste; isso exige que o usuário do `supabase test db` possa fazê-lo (superusuário no Supabase local). Se não puder, esse trecho (2 asserções) vai para um script manual como `supabase/tests/concorrencia/travar_bolao.sh`, conectando com o login de teste.
- **Exceção `interno.tem_papel`.** As políticas de RLS rodam com os privilégios de quem consulta; por isso `authenticated` precisa de `EXECUTE` em `interno.tem_papel`. O esquema continua sem `USAGE` para o cliente e fora do PostgREST, então a função não é chamável por nome; a varredura fixa a exceção numa lista de um item.
- **Valores de `equipe_papel.papel`.** A lista (`resultado`, `triagem`, `moderacao`, `suporte`, `configuracao`, `auditoria`, `privacidade`) segue F11 e F15 e cobre os da reconciliação, item 28 (`resultado`, `moderacao`, `configuracao`, `privacidade`, `suporte`; `triagem` e `auditoria` são usados pela F15); papel novo exige migração que amplie o `check`.
