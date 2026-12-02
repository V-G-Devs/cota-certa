# F08 — Fechamento, montagem e selo: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** fechar o bolão no horário, montar a candidata com o dinheiro confirmado, dar 2 h para confirmar pagamentos, congelar a base, remontar com a mesma semente e selar a lista (manual ou automaticamente no limite), com cancelamento e devoluções registradas.

**Depende de:** F01 (domínio `montarJogos`, `calcularSelo`, `compromissoSemente`, vetores), F02 (helpers, auditoria, `config_vigente`), F04 (semente e compromisso no `bolao`, `formato`), F05 (cotas e reservas), F06 (pagamentos, `ajuste_cota`, `conciliar_pagamentos_manuais`, `registrar_devolucao`), F07 (sugestões, `interno.ranking_sugestoes`, `ordenarRanking`), F14.1 (`interno.enfileirar_aviso`, `interno.enfileirar_aviso_membros`), F15.1–F15.2 (`interno.abrir_ocorrencia_sistema`).

**Entrega:** RPCs `fechar_bolao`, `finalizar_conciliacao`, `selar_lista`, `cancelar_bolao`, `ler_fechamento`, `ler_lista_selada`, `ler_devolucoes`; internas `interno.montar_jogos`, `interno.ler_entrada_montagem`, `interno.solicitar_montagem`; Edge de serviço `processar_lista`; quatro tarefas pg_cron (fechar, finalizar, selo automático, `repedir_montagens`); telas E02, E03, X14, X15, cancelar bolão e o estado "fechado" de A06/E01.

**Decisões aplicadas:** D-01 (2 h para confirmar, só entra cota confirmada), D-02 (monta sozinho, selo manual ou automático no limite; `montado` = montado e selado), D-08 e D-09 (Passe desligado; só verificação de configuração), D-13.1 (E02 não troca formato), D-13.2 (selo limite = fechamento + 4 h), D-13.3 (cancelamento até o selo; zero jogos não sela), D-13.11 (`verificacao_pendente`), D-13.12 (mesma semente; `entrada_hash` no fechamento), D-13.16 ("Selo automático às HH:MM"), D-13.20, D-13.27 (Pix na chave antiga em X14), D-14.2 (sem fechamento antecipado), D-14.6 (JCS + SHA-256, versão no selo).

**Telas:** A06 (botão "Fechar e montar jogos"), E01 (estado fechado), E02, E03, X14 (`/bolao/:id/conciliacao`), X15 mínima (`/bolao/:id/devolucoes`), cancelar bolão (`/bolao/:id/cancelar`).

**Architecture:** o Postgres faz estado, trava, prazos e o selo; a Edge `processar_lista` lê a entrada congelada por `interno.ler_entrada_montagem`, roda `await montarJogos(...)` do domínio F01 (retorna `Promise<ListaMontada>`) e grava a candidata por `interno.montar_jogos`. A Edge é chamada de forma assíncrona pelo banco via pg_net (`interno.solicitar_montagem`) e o job `repedir_montagens` pede de novo o que faltar; a Edge só monta, nunca sela. O selo é calculado dentro de `selar_lista` por um serializador SQL de esquema fixo (`interno.canonico_lista_v1`) que tem de produzir byte a byte o mesmo texto do vetor de ouro do F01; o TS e o Dart verificam pelo mesmo vetor. O selo é calculado com `interno.canonico_lista_v1` + `extensions.digest(..., 'sha256')` dentro de `selar_lista`; assim o selo, o estado e o evento ficam na mesma transação, e um pgTAP obriga o vetor `C028-3EBE`.

**Tech Stack:** Postgres (pgTAP, pg_cron, pg_net, pgcrypto, Vault), Deno 2, Flutter Web (`flutter_riverpod`, `go_router`).

**Spec:** `docs/fluxo/DECISOES.md`; `01-backend.md` §2 (`fechamento`, `cota_elegivel`, `lista_jogos`, `jogo`), §3 (transições `fechar_bolao` a `selar_lista`, `cancelar_bolao`), §6 (três tarefas), §8.1 e §8.2; `02-frontend.md` E02, E03, X14, X15; `03-passo-a-passo.md` Etapa 7; `04-fluxos-de-apoio.md` fluxo 5.

## Global Constraints

Valem as do plano mestre. Nesta fase, em especial:

- Prazos lidos de `public.config_vigente(p_bolao_id).politicas_prazo`: confirmação 2 h, selo limite 4 h após `fecha_em`; validação `conciliacao_ate < selo_limite_em < abertura das lotéricas` (31/12 08:00). Calcular sempre a partir de `bolao.fecha_em` persistido, nunca do horário em que o job rodou.
- Relógio: toda comparação de prazo usa `interno.agora()` (servidor), nunca horário do cliente.
- Toda RPC pública: `security definer`, `set search_path = ''` com todos os objetos qualificados (`public.`, `interno.`, `extensions.`, `net.`, `vault.`), comentário `rpc:autenticado` (`comment on function ... is 'rpc:autenticado'`), ator por `auth.uid()`, `revoke execute ... from public, anon` e `grant execute ... to authenticated`. Funções `interno.*`: `security definer`, `set search_path = ''`, só `service_role` e `postgres`.
- Interruptores de recurso só por `interno.recurso_ligado(p_bolao_id uuid, p_flag text) returns boolean` (F02, lê `config_loteria.flags`); nunca `politicas_prazo.passe_ligado` nem `config_loteria.recursos`.
- Preço do jogo simples vem da configuração (`preco_base_ct`), nunca fixo no código; 600 nos testes.
- Avisos a pessoas: sempre por `interno.enfileirar_aviso(p_destinatario uuid, p_tipo text, p_bolao_id uuid, p_referencia text, p_params jsonb default '{}', p_data_alvo timestamptz default now()) returns uuid` e `interno.enfileirar_aviso_membros(p_bolao_id uuid, p_tipo text, p_referencia text, p_params jsonb default '{}', p_papeis text[] default array['participante'], p_excluir uuid[] default '{}') returns int` (F14.1), na mesma transação da transição; nunca `insert` direto em `notificacao`. Tipos e referências conforme a tabela da F14: `bolao_fechado`/`conciliacao_aberta` (`bolao:<id>:fechado`), `cota_fora_do_jogo` (`reserva:<id>:fora`), `verificacao_pendente` (`bolao:<id>:verificacao`), `jogos_prontos_selar` (`bolao:<id>:selar`), `jogos_selados` (`lista:<id>:selada`), `bolao_cancelado` (`bolao:<id>:cancelado`). Tipo fora do catálogo (`selo_impossivel_sem_jogos`) entra em `modelo_aviso` na própria migração (`insert ... on conflict do nothing`).
- Ocorrências de sistema (alerta para a equipe) só por `interno.abrir_ocorrencia_sistema(p_bolao_id uuid, p_tipo text, p_prioridade text, p_dados jsonb) returns uuid` (F15.1–F15.2), tipo `alerta_montado`; esta fase não cria tabela de alerta.
- Papel do co-organizador: `coorganizador` (nome do plano mestre). Ele não fecha, não concilia, não sela e não cancela.
- Convenção dos testes pgTAP desta fase: apoio comum no esquema `testes` da F02 (`supabase/tests/database/F02_00_apoio.test.sql`: `testes.criar_usuario`, `testes.criar_bolao`, `testes.dar_papel`, `testes.entrar_como`, `testes.definir_claims`, `testes.entrar_servico`, `testes.sair`); cenários da fase em `supabase/tests/database/_apoio/F08_cenarios.psql`, incluído com `\ir`. Cada arquivo roda em `begin … rollback`, define `set local cota.ambiente = 'teste'` e usa `:'nome'` para os ids criados pelos cenários. Chamadas de RPC pública rodam depois de `testes.entrar_como(...)`; asserções que leem tabelas ou chamam `interno.*` rodam depois de `testes.sair()`. Os trechos abaixo omitem essas linhas de preparo quando óbvias.

## Review Focus

1. Job do selo atrasado ou repetido: retentativa não gera novo hash nem novo evento; seção pinada em F08.8 (`test_selo_repetido_nao_duplica`).
2. Candidata final ainda não calculada pela Edge quando chega o `selo_limite_em`: o selo automático espera e o job seguinte tenta de novo; o sweep de remontagem pede a montagem outra vez. Pinado em F08.8 (`test_selo_auto_sem_candidata_final_nao_sela`) e F08.4 (`test_sweep_repede_montagem`).
3. Confirmação concorrente com `finalizar_conciliacao` no instante do corte: vale a ordem da transação sob o lock do bolão. Pinado em F08.7 (`test_confirmar_apos_corte_recusa`).
4. Organizador com a tela E02 aberta numa candidata antiga: `candidata_desatualizada`, a tela recarrega. Pinado em F08.8 e F08.11.
5. Organizador cancela durante as 2 h com pagamentos confirmados: uma devolução pendente por cota paga, nada perdido. Pinado em F08.9.

---

### Tarefa F08.1: Tabelas do fechamento e da lista, relógio e imutabilidade

**Files:**
- Create: `supabase/migrations/0801_fechamento_tabelas.sql`
- Test: `supabase/tests/database/F08_tabelas.test.sql`
- Create: `supabase/tests/database/_apoio/F08_cenarios.psql` (cenários da F08 incluídos com `\ir`; a F09 e a F10 o incluem antes dos seus próprios `_apoio/F09_cenarios.psql` e `_apoio/F10_cenarios.psql`)

**Interfaces:**
- Consumes (F02): `public.bolao`, `public.cota`, `public.config_loteria`, `public.registrar_evento`, `public.travar_bolao`, `public.exigir_papel`; apoio de teste `testes.*` (F02).
- Produces:
  - `public.fechamento(id uuid pk, bolao_id uuid unique fk, corte_em timestamptz not null, entrada_canonica text not null, entrada_hash bytea not null check (octet_length = 32), algoritmo_versao text not null, total_pago_ct bigint null, taxas_dedutiveis_ct bigint not null default 0, orcamento_ct bigint null, finalizado_em timestamptz null, base_final_hash bytea null)`. `total_pago_ct`, `orcamento_ct`, `finalizado_em` e `base_final_hash` só são preenchidos por `finalizar_conciliacao`.
  - `public.cota_elegivel(fechamento_id uuid, cota_id uuid, titular_id uuid not null, numero int not null, peso int not null default 1 check (peso > 0), valor_ct bigint not null, primary key (fechamento_id, cota_id))`.
  - `public.lista_jogos(id uuid pk, bolao_id uuid fk, fechamento_id uuid fk, versao int not null, base text not null check (base in ('provisoria','final')), base_hash bytea not null, formato text not null, custo_ct bigint not null, sobra_ct bigint not null, resumo jsonb not null default '{}', criada_em timestamptz not null, selada_em timestamptz null, origem_selo text null check (origem_selo in ('manual','automatico')), lista_canonica text null, hash bytea null, codigo_publico text null, semente_revelada bytea null, unique (bolao_id, versao))`; índice único parcial `(bolao_id) where selada_em is not null` (uma lista selada por bolão).
  - `public.jogo(id uuid pk, lista_id uuid fk, ordem int not null, dezenas smallint[] not null, custo_ct bigint not null, origem text not null check (origem in ('ranking','surpresinha','manual')), unique (lista_id, ordem))`.
  - `interno.agora() returns timestamptz` — `now()`; só quando `current_setting('cota.ambiente', true) = 'teste'` lê `current_setting('cota.agora', true)`. Se a F02 já criou um relógio de teste, usar o dela e não criar este.
  - Triggers `bloquear_alteracao_lista_selada` (`before update or delete` em `lista_jogos` com `old.selada_em is not null`) e `bloquear_alteracao_jogo_selado` (em `jogo` cuja lista está selada): erro `item_selado_imutavel`. A única atualização permitida em `lista_jogos` é a que preenche o selo pela primeira vez (`old.selada_em is null`).
  - RLS ligado nas quatro tabelas; nenhuma política de escrita para `anon`/`authenticated`; leitura só pelas RPCs de leitura desta fase.
  - Cenários `_apoio/F08_cenarios.psql` (inclui com `\ir` o `_apoio/F07_cenarios.psql`, que já inclui o da F06): função temporária `pg_temp.bolao_fechavel(p_cotas int, p_pagas int, p_informadas int, p_cota_ct bigint default 2500) returns uuid`, montada sobre `testes.criar_usuario`, `testes.criar_bolao` e `testes.dar_papel` (F02), que cria organizador, co-organizador (`coorganizador`), participantes, bolão `aberto` com `fecha_em = '2026-12-30 18:00-03'`, `formato = 'so6'`, compromisso da semente conhecido (semente `00…01` em hex) e as cotas nos estados pedidos; e `pg_temp.lista_vetor()` que cria o bolão `00000000-0000-0000-0000-000000000001` (concurso 3100, `config_versao` 1, `so6`) com a lista do vetor de ouro (2 jogos de 600). Troca de usuário só por `testes.entrar_como`/`testes.sair` (F02). A F09 e a F10 definem as funções delas nos próprios `_apoio/F09_cenarios.psql` e `_apoio/F10_cenarios.psql`, que incluem este arquivo; nada é acrescentado aqui por elas.

- [ ] **Step 1: Escrever o teste que falha**

```sql
-- F08_tabelas.test.sql
begin;
\ir _apoio/F08_cenarios.psql
select plan(6);
select has_table('public','fechamento','tabela fechamento');
select has_table('public','lista_jogos','tabela lista_jogos');
-- uma lista selada por bolão
select throws_ok($$ insert into lista_jogos(...) values (/* 2ª lista selada do mesmo bolão */) $$,
  '23505', null, 'só uma lista selada por bolão');
-- lista selada não muda
select throws_ok($$ update lista_jogos set sobra_ct = 1 where selada_em is not null $$,
  'P0001', 'item_selado_imutavel', 'lista selada é imutável');
select throws_ok($$ delete from jogo where lista_id = (select id from lista_jogos where selada_em is not null) $$,
  'P0001', 'item_selado_imutavel', 'jogo selado é imutável');
-- cliente não escreve direto
select testes.entrar_como(:'organizador');
select throws_ok($$ insert into fechamento(bolao_id) values (:'bolao') $$, '42501', null, 'authenticated não insere');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL em `F08_tabelas.test.sql` ("relation public.fechamento does not exist").

- [ ] **Step 3: Implementar `0801_fechamento_tabelas.sql`** com as tabelas, índices, RLS, triggers e `interno.agora()` descritos em Interfaces. FKs para fatos históricos com `on delete restrict`. `jogo.dezenas`: check de 6 a 15 elementos, valores entre 1 e `universo`, ordem crescente e sem repetição (função `interno.dezenas_validas(smallint[], smallint) returns boolean`).

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0801_fechamento_tabelas.sql supabase/tests/database/F08_tabelas.test.sql supabase/tests/database/_apoio/F08_cenarios.psql
git commit -m "feat(f08): tabelas de fechamento, lista e jogos com imutabilidade do selo"
```

---

### Tarefa F08.2: Forma canônica da lista e da entrada no banco (vetor de ouro)

**Files:**
- Create: `supabase/migrations/0802_canonico_selo.sql`
- Test: `supabase/tests/database/F08_canonico.test.sql`

**Interfaces:**
- Consumes: vetor `vetores/selo.json` do F01 (os valores abaixo são os mesmos); `interno.ranking_sugestoes(p_bolao_id uuid) returns jsonb` (F07.3); `interno.decifrar(p_dado bytea) returns text` (F04); `public.config_vigente` (F02).
- Produces:
  - `interno.canonico_lista_v1(p_lista_id uuid, p_selada_em timestamptz) returns text` — JSON RFC 8785 de esquema fixo: chaves `bolao_id`, `concurso` (= `concurso.numero`), `config_versao` (= `config_loteria.versao` congelada), `formato`, `jogos` (por `ordem`: `custo_ct`, `dezenas` crescentes, `ordem`), `selada_em` (UTC `AAAA-MM-DDThh:mm:ssZ`), `v` = `"lista-v1"`. Sem espaços, chaves em ordem lexicográfica, IDs em minúsculas. Montado por concatenação explícita (só inteiros e strings sem caracteres de escape), nunca por `jsonb::text`.
  - `interno.semente_do_bolao(p_bolao_id uuid) returns bytea` — `decode(interno.decifrar(bolao.semente_cifrada), 'hex')` (cifra da F04). Nunca em log.
  - `interno.canonico_entrada_v1(p_bolao_id uuid) returns text` — `{"compromisso":"<hex>","formato":"<formato>","modo_numeros":"<modo>","ranking":[[dezena,votos],...],"v":"entrada-v1"}`; `ranking` = contagem de `interno.ranking_sugestoes` (F07.3: um voto por participante por dezena, sem peso por cota, reserva `desistente` fora — L-34), por dezena crescente e sem semente (a semente só é revelada no selo, D-13.12; o desempate `ranking-desempate-v1` é feito na Edge por `ordenarRanking` da F07.4).
  - `interno.codigo_publico(p_hash bytea) returns text` — 8 primeiros hex em maiúsculas, `XXXX-XXXX`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
-- F08_canonico.test.sql
begin;
\ir _apoio/F08_cenarios.psql
select plan(4);
-- cenário pg_temp.lista_vetor(): bolão 00000000-0000-0000-0000-000000000001, concurso 3100, config_versao 1, formato so6,
-- lista com jogos ordem 1 [6,10,17,23,41,58] e ordem 2 [3,10,17,29,44,51], custo 600 cada
select is(interno.canonico_lista_v1(:'lista_vetor', '2026-12-30T23:04:00Z'),
  '{"bolao_id":"00000000-0000-0000-0000-000000000001","concurso":3100,"config_versao":1,"formato":"so6","jogos":[{"custo_ct":600,"dezenas":[6,10,17,23,41,58],"ordem":1},{"custo_ct":600,"dezenas":[3,10,17,29,44,51],"ordem":2}],"selada_em":"2026-12-30T23:04:00Z","v":"lista-v1"}',
  'canônico igual ao vetor de ouro');
select is(encode(digest(interno.canonico_lista_v1(:'lista_vetor','2026-12-30T23:04:00Z'),'sha256'),'hex'),
  'c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541', 'SHA-256 do vetor');
select is(interno.codigo_publico(decode('c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541','hex')),
  'C028-3EBE', 'código público');
select matches(interno.canonico_entrada_v1(:'bolao_vetor'),
  '^\{"compromisso":"[0-9a-f]{64}","formato":"so6","modo_numeros":"[a-z_]+","ranking":\[.*\],"v":"entrada-v1"\}$',
  'entrada canônica com chaves em ordem, sem semente');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL ("function interno.canonico_lista_v1 does not exist").

- [ ] **Step 3: Implementar** as funções em `0802_canonico_selo.sql` (`security definer`, `set search_path = ''`, `extensions.digest`; `interno.codigo_publico` `immutable`, as que leem tabelas `stable`). Datas com `to_char(p_selada_em at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')`.

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0802_canonico_selo.sql supabase/tests/database/F08_canonico.test.sql
git commit -m "feat(f08): forma canônica da lista e da entrada no banco, conferida pelo vetor de ouro"
```

---

### Tarefa F08.3: `fechar_bolao` e a tarefa agendada de fechamento

**Files:**
- Create: `supabase/migrations/0803_fechar_bolao.sql`
- Test: `supabase/tests/database/F08_fechar_bolao.test.sql`

**Interfaces:**
- Consumes: `interno.canonico_entrada_v1`, `interno.agora()`, `public.config_vigente`, `public.travar_bolao`, `public.exigir_papel`, `public.registrar_evento`; `interno.enfileirar_aviso`, `interno.enfileirar_aviso_membros` (F14.1); `interno.solicitar_montagem` (F08.4; nesta tarefa criada como função provisória `returns bigint` que devolve `null`, preenchida na F08.4).
- Produces:
  - `public.fechar_bolao(p_bolao_id uuid) returns public.bolao` — organizador (a partir de `fecha_em`) ou serviço. Erros: `bolao_inexistente`, `sem_permissao`, `fechamento_antes_do_horario`, `estado_invalido`. Chamada repetida com o bolão já `fechado` devolve a linha sem novo evento.
  - `interno.fechar_bolao_servico(p_bolao_id uuid) returns public.bolao` — mesmo corpo, sem checar papel (para o cron).
  - `interno.fechar_vencidos() returns int` — fecha, um por transação lógica, os bolões `aberto` com `fecha_em <= interno.agora()`; devolve quantos.
  - Job pg_cron `fechar_boloes` a cada minuto: `select interno.fechar_vencidos()`.
  - Evento `bolao_fechado` com `dados_publicaveis = {fecha_em, conciliacao_ate, selo_limite_em, entrada_hash (hex), algoritmo_versao}`.
  - Avisos na mesma transação: `interno.enfileirar_aviso_membros(p_bolao_id, 'bolao_fechado', 'bolao:' || p_bolao_id || ':fechado', jsonb_build_object('conciliacao_ate', ...), array['participante','coorganizador'])` e `interno.enfileirar_aviso(<organizador>, 'conciliacao_aberta', p_bolao_id, 'bolao:' || p_bolao_id || ':fechado', jsonb_build_object('conciliacao_ate', ...))`.
  - `public.fechar_bolao` com `comment on function ... is 'rpc:autenticado'`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
-- F08_fechar_bolao.test.sql
begin;
\ir _apoio/F08_cenarios.psql
select plan(10);
-- 40 cotas, 34 pagas, 2 informadas (pagamento informado), 4 só reservadas
set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 17:59:59-03';
select testes.entrar_como(:'organizador');
select throws_ok($$ select fechar_bolao(:'bolao') $$, 'P0001', 'fechamento_antes_do_horario', 'sem fechamento antecipado (D-14.2)');
select testes.entrar_como(:'participante');
set local cota.agora = '2026-12-30 18:00:00-03';
select throws_ok($$ select fechar_bolao(:'bolao') $$, 'P0001', 'sem_permissao', 'participante não fecha');
select testes.entrar_como(:'coorganizador');
select throws_ok($$ select fechar_bolao(:'bolao') $$, 'P0001', 'sem_permissao', 'co-organizador não fecha');
select testes.entrar_como(:'organizador');
select is((fechar_bolao(:'bolao')).estado, 'fechado', 'aberto -> fechado');
select is((select conciliacao_ate from bolao where id = :'bolao'), '2026-12-30 20:00:00-03'::timestamptz, 'conciliacao_ate = fecha_em + 2 h (D-01)');
select is((select selo_limite_em from bolao where id = :'bolao'), '2026-12-30 22:00:00-03'::timestamptz, 'selo_limite_em = fecha_em + 4 h (D-13.2)');
select is((select entrada_hash from fechamento where bolao_id = :'bolao'),
  digest((select entrada_canonica from fechamento where bolao_id = :'bolao'), 'sha256'), 'entrada_hash = SHA-256 da entrada canônica');
select is((select count(*) from evento_auditoria where bolao_id = :'bolao' and tipo = 'bolao_fechado'), 1::bigint, 'um evento');
select lives_ok($$ select fechar_bolao(:'bolao') $$, 'repetição devolve a linha sem novo evento');
select testes.sair();
select ok((select count(*) from notificacao where bolao_id = :'bolao' and tipo = 'bolao_fechado') > 0, 'aviso bolao_fechado enfileirado pela F14.1 (sem repetir na 2ª chamada)');
select * from finish();
rollback;
```

Acrescentar um segundo arquivo de caso: `interno.fechar_vencidos()` com `cota.agora = '2026-12-30 18:03-03'` (job atrasado) grava `conciliacao_ate = 20:00`, não 20:03.

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL ("function fechar_bolao does not exist").

- [ ] **Step 3: Implementar** em `0803_fechar_bolao.sql`. Ordem sob o lock: `travar_bolao` → papel → estado `aberto` → `interno.agora() >= fecha_em` → `fechado_em = interno.agora()`, `conciliacao_ate = fecha_em + intervalo de confirmação`, `selo_limite_em = fecha_em + intervalo do selo` (intervalos de `politicas_prazo`; erro `configuracao_invalida` se `selo_limite_em <= conciliacao_ate` ou `>=` abertura das lotéricas) → insere `fechamento` com `corte_em`, `entrada_canonica`, `entrada_hash`, `algoritmo_versao` (constante `'montagem-v1'`, igual à do F01) → `public.registrar_evento('bolao_fechado', …)` → avisos (`interno.enfileirar_aviso_membros`/`interno.enfileirar_aviso`) → `interno.solicitar_montagem(p_bolao_id, 'provisoria')`. `set search_path = ''`, objetos qualificados, `extensions.digest`. O evento entra na cadeia antes de qualquer candidata (§8.2).

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0803_fechar_bolao.sql supabase/tests/database/F08_fechar_bolao*.test.sql
git commit -m "feat(f08): fechar_bolao no horário com entrada_hash e prazos de 2 h e 4 h"
```

---

### Tarefa F08.4: Entrada da montagem, gravação da candidata e pedido à Edge

**Files:**
- Create: `supabase/migrations/0804_montagem_candidata.sql`
- Test: `supabase/tests/database/F08_montar_jogos.test.sql`

**Interfaces:**
- Consumes: `fechamento`, `lista_jogos`, `jogo`, `cota`, `pagamento` (F06), `bolao.semente_cifrada` (F04); `interno.semente_do_bolao` (F08.2, sobre `interno.decifrar` da F04); `interno.ranking_sugestoes` (F07.3).
- Produces:
  - `interno.base_atual(p_bolao_id uuid) returns table (cota_id uuid, numero int, titular_id uuid, peso int, valor_ct bigint)` — cotas `paga` e não reembolsadas, ordenadas por `numero`.
  - `interno.hash_base(p_bolao_id uuid) returns bytea` — SHA-256 de `numero:titular_id:peso:valor_ct` das linhas de `base_atual`, unidas por `;`.
  - `interno.ler_entrada_montagem(p_bolao_id uuid) returns jsonb` — `{bolao_id, base: 'provisoria'|'final', base_hash (hex), semente_hex, compromisso_hex, formato, modo_numeros, orcamento_ct, preco_base_ct, universo, dezenas_max, limites_canal, ranking: [{dezena, votos}], jogos_manuais: [[...]], algoritmo_versao}` (`ranking` = `interno.ranking_sugestoes`; a ordem final com desempate é feita na Edge por `ordenarRanking`). Na base `provisoria`, `orcamento_ct = soma(valor_ct) de base_atual`; na `final`, `fechamento.orcamento_ct`. Erro `estado_invalido` fora de `fechado`.
  - `interno.montar_jogos(p_bolao_id uuid, p_base text, p_base_hash bytea, p_lista jsonb) returns uuid` — `p_lista = {formato, custo_ct, sobra_ct, resumo: {dezenas_sugeridas_usadas}, jogos: [{ordem, dezenas, custo_ct, origem}]}`. Sob o lock: recusa fora de `fechado` ou com lista selada (`estado_invalido`), base `final` antes de `finalizado_em` (`base_final_pendente`), `p_base_hash` diferente do hash atual (`base_mudou`; a Edge pede de novo); valida dezenas, custo de cada jogo = C(n,6) × `preco_base_ct` (`custo_invalido`), soma = `custo_ct` ≤ orçamento (`orcamento_excedido`), `sobra_ct = orçamento − custo_ct` e `sobra_ct < preco_base_ct` salvo `resumo.motivo_sobra = 'capacidade_canal'` (`sobra_invalida`; item 18: sobra menor que um jogo não entra; item 19: no modo manual a sobra é completada com surpresinha), nenhum par de jogos com 6 ou mais dezenas em comum (`jogos_repetidos`). Se a última lista do bolão tem a mesma `base` e o mesmo `base_hash`, devolve o id dela sem gravar nada. Senão grava `versao = max + 1`, os jogos e o evento `jogos_montados` (primeira) ou `jogos_remontados` (demais), com `{versao, base, jogos, custo_ct, sobra_ct}`; envia Broadcast `realtime.send(..., 'fechamento', 'bolao:' || p_bolao_id, true)` com `{versao}`.
  - `interno.solicitar_montagem(p_bolao_id uuid, p_base text) returns bigint` — `net.http_post` para `<url_funcoes>/processar_lista` com `Authorization: Bearer <token_servico>`, ambos lidos de `vault.decrypted_secrets` (nomes `url_funcoes` e `token_servico`) no momento da chamada; corpo `{bolao_id, base}`; devolve o id do pg_net.
  - Trigger `pedir_remontagem` (`after insert or update of estado on cota`, por instrução): para cada bolão `fechado` sem `finalizado_em` cujo `hash_base` mudou, chama `solicitar_montagem(bolao, 'provisoria')`. É assim que a confirmação em X14 (F06) gera nova candidata sem mudar o código da F06.
  - `interno.repedir_montagens() returns int` + job pg_cron `repedir_montagens` a cada minuto: para bolões `fechado` cuja última lista não tem o `base_hash` esperado (provisória: `hash_base` atual; final: `fechamento.base_final_hash`), pede de novo.

- [ ] **Step 1: Escrever o teste que falha** (`F08_montar_jogos.test.sql`, dados da fábrica: 36 cotas pagas de 2.500, base 600)

```sql
select plan(10);
select is((interno.ler_entrada_montagem(:'bolao')->>'orcamento_ct')::bigint, 90000::bigint, 'orçamento provisório = 36 × 2.500');
-- p_lista com 150 jogos so6 válidos e distintos, custo 90000, sobra 0 (gerada pela fábrica a partir do vetor de montagem do F01)
select isnt(interno.montar_jogos(:'bolao','provisoria', interno.hash_base(:'bolao'), :'lista150'), null, 'grava candidata');
select is((select count(*) from jogo j join lista_jogos l on l.id = j.lista_id where l.bolao_id = :'bolao' and l.versao = 1), 150::bigint, '150 jogos');
select is(interno.montar_jogos(:'bolao','provisoria', interno.hash_base(:'bolao'), :'lista150'),
  (select id from lista_jogos where bolao_id = :'bolao' and versao = 1), 'mesma base devolve a mesma lista');
select is((select count(*) from evento_auditoria where bolao_id = :'bolao' and tipo in ('jogos_montados','jogos_remontados')), 1::bigint, 'sem evento repetido');
select throws_ok($$ select interno.montar_jogos(:'bolao','provisoria', interno.hash_base(:'bolao'), :'lista_com_dois_de_7_com_6_em_comum') $$,
  'P0001','jogos_repetidos','dois jogos de 7 com 6 dezenas em comum (§8.1)');
select throws_ok($$ select interno.montar_jogos(:'bolao','provisoria', interno.hash_base(:'bolao'), :'lista_151') $$,
  'P0001','orcamento_excedido','custo acima do orçamento');
select throws_ok($$ select interno.montar_jogos(:'bolao','provisoria', '\x00'::bytea, :'lista150') $$,
  'P0001','base_mudou','base desatualizada');
select throws_ok($$ select interno.montar_jogos(:'bolao','provisoria', interno.hash_base(:'bolao'), :'lista_149_sobra_600') $$,
  'P0001','sobra_invalida','sobra do tamanho de um jogo não fica de fora');
select testes.entrar_como(:'organizador');
select throws_ok($$ select interno.montar_jogos(:'bolao','provisoria', null, '{}') $$, '42501', null, 'authenticated não executa interno');
```

Caso adicional `test_sweep_repede_montagem`: com `net.http_post` substituído por função de teste que conta chamadas, `interno.repedir_montagens()` devolve 1 para bolão `fechado` sem lista e 0 depois de gravada a candidata com o hash atual. Caso com dois jogos de 7 com 5 dezenas em comum: aceita.

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL ("function interno.ler_entrada_montagem does not exist").

- [ ] **Step 3: Implementar** em `0804_montagem_candidata.sql`. Repetição de combinação: para jogos de n > 6, comparar pares por `cardinality(array(select unnest(a) intersect select unnest(b))) >= 6`; lista típica é de até 200 jogos, comparar pares é suficiente na 1ª versão. Todas `security definer`, `set search_path = ''`, objetos qualificados (`extensions.digest`, `net.http_post`, `vault.decrypted_secrets`, `realtime.send`). `revoke all on function interno.* from public, anon, authenticated; grant execute to service_role`.

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0804_montagem_candidata.sql supabase/tests/database/F08_montar_jogos.test.sql
git commit -m "feat(f08): candidata versionada, validação de repetição e pedido de montagem"
```

---

### Tarefa F08.5: Edge de serviço `processar_lista`

**Files:**
- Create: `supabase/functions/processar_lista/index.ts`
- Create: `supabase/functions/processar_lista/processar.ts` (lógica pura com dependências injetadas)
- Test: `supabase/functions/processar_lista/processar.test.ts`
- Modify: `supabase/config.toml` (`[functions.processar_lista] verify_jwt = false`)
- Create (se a F02/F06 não criou): `supabase/functions/_shared/infra/banco.ts` — `comBanco<T>(fn: (sql: Sql) => Promise<T>): Promise<T>` com `npm:postgres` e `SUPABASE_DB_URL` (o esquema `interno` não é exposto pelo PostgREST).

**Interfaces:**
- Consumes: `montarJogos(entrada: EntradaMontagem): Promise<ListaMontada>` (sempre com `await`), `compromissoSemente(bolaoId, sementeHex): Promise<string>` (F01); `ordenarRanking(votos: VotoDezena[], sementeHex: string): Promise<number[]>` (F07.4); `interno.ler_entrada_montagem`, `interno.montar_jogos` (F08.4). A Edge só monta: o selo é do banco (`selar_lista`).
- Produces:
  - `processar(pedido: { bolao_id: string; base: "provisoria" | "final" }, deps: { lerEntrada(id: string): Promise<EntradaBanco>; gravar(id: string, base: string, baseHashHex: string, lista: ListaMontada): Promise<string> }): Promise<{ lista_id: string; jogos: number }>` — lança `ErroServico("semente_nao_confere")` se `compromissoSemente(bolao_id, semente_hex) !== compromisso_hex` (não grava nada).
  - HTTP: `POST /processar_lista` com `Authorization: Bearer <TOKEN_SERVICO>` (secret da Edge, comparação em tempo constante); 401 sem token; 200 `{lista_id, jogos}`; 409 `{codigo}` para `semente_nao_confere`, `base_mudou` (a Edge relê e tenta uma vez antes de devolver 409).

- [ ] **Step 1: Escrever o teste que falha**

```ts
// processar.test.ts
Deno.test("36 cotas de 2.500 com base 600 geram 150 jogos, custo 90.000, sobra 0", async () => {
  const gravado: unknown[] = [];
  const r = await processar({ bolao_id: ID, base: "final" }, depsFalsos(entrada36(), gravado));
  assertEquals(r.jogos, 150);
  assertEquals((gravado[0] as ListaMontada).custoCt, 90000);
  assertEquals((gravado[0] as ListaMontada).sobraCt, 0);
});
Deno.test("orçamento 500 gera lista vazia com sobra 500 (D-13.3)", async () => { /* jogos 0, sobra 500 */ });
Deno.test("equilibrado com 90.000 gera 2 jogos de 8 e 94 de 6, sobra 0 (item 18)", async () => { /* vetor F01.5 'equilibrado do canvas E02' */ });
Deno.test("manual com dois jogos de 7 e orçamento 9.000 completa a sobra com surpresinha (item 19)", async () => {
  /* vetor F01 'manual com cinco em comum e sobra completada': 3º jogo [9,20,22,31,44,57] origem surpresinha, sobra 0 */
});
Deno.test("semente que não confere com o compromisso não grava", async () => {
  await assertRejects(() => processar({ bolao_id: ID, base: "final" }, depsFalsos(entradaComSementeTrocada(), [])),
    ErroServico, "semente_nao_confere");
});
Deno.test("mesma entrada gera a mesma lista (reprodução)", async () => { /* duas chamadas, listas iguais */ });
Deno.test("handler recusa sem token de serviço com 401", async () => { /* Request sem Authorization */ });
```

- [ ] **Step 2: Rodar e ver falhar** — `deno test supabase/functions/processar_lista`; Expected: FAIL ("Module not found processar.ts").

- [ ] **Step 3: Implementar** `processar` (lê, confere o compromisso, ordena o ranking com `await ordenarRanking(ranking, semente_hex)`, converte `EntradaBanco` para `EntradaMontagem` do F01, chama `await montarJogos(entrada)`, grava; nunca calcula selo) e o `index.ts` (valida token, `comBanco` para `select interno.ler_entrada_montagem($1)` e `select interno.montar_jogos($1,$2,decode($3,'hex'),$4)`). Nenhum log com semente ou token.

- [ ] **Step 4: Rodar e ver passar** — `deno test supabase/functions/processar_lista`; Expected: `ok | 7 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/processar_lista supabase/functions/_shared/infra/banco.ts supabase/config.toml
git commit -m "feat(f08): edge processar_lista monta a candidata com o domínio e confere a semente"
```

---

### Tarefa F08.6: `finalizar_conciliacao` e a tarefa agendada do corte

**Files:**
- Create: `supabase/migrations/0805_finalizar_conciliacao.sql`
- Test: `supabase/tests/database/F08_finalizar_conciliacao.test.sql`

**Interfaces:**
- Consumes: `reserva`, `cota`, `pagamento`, `pagamento_cota`, `ajuste_cota` (F05/F06); `interno.base_atual`, `interno.hash_base`, `interno.solicitar_montagem`; `interno.enfileirar_aviso` (F14.1).
- Produces:
  - `interno.finalizar_conciliacao(p_bolao_id uuid) returns public.fechamento` — serviço. Erros: `estado_invalido` (não `fechado`), `prazo_nao_vencido` (`interno.agora() < conciliacao_ate`). Já finalizado: devolve a linha, sem efeito (uma finalização por bolão).
  - Efeitos, sob o lock: (1) `cota_elegivel` = `base_atual`; (2) `total_pago_ct` = soma, `orcamento_ct = total_pago_ct - taxas_dedutiveis_ct` (taxas 0 no modo simples), `base_final_hash`, `finalizado_em`; (3) reservas sem cota paga → `expirada`, evento `reserva_expirada_no_fechamento` por reserva; (4) pagamento `informado` → `verificacao_pendente`, evento `verificacao_pendente_aberta` (D-13.11); (5) pagamento `divergente` com `valor_recebido_ct > 0` e sem cota paga → `ajuste_cota` de devolução `pendente` no valor recebido, evento `devolucao_pendente`; (6) evento `conciliacao_encerrada` com `{cotas_elegiveis, cotas_fora, total_pago_ct, orcamento_ct}`; (7) avisos por `interno.enfileirar_aviso`: `cota_fora_do_jogo` ao titular de cada reserva vencida (`reserva:<id>:fora`), `verificacao_pendente` ao organizador quando houver pendências (`bolao:<id>:verificacao`, `{quantidade}`), `jogos_prontos_selar` ao organizador (`bolao:<id>:selar`, `{selo_limite_em}`); (8) `interno.solicitar_montagem(p_bolao_id, 'final')`.
  - `interno.finalizar_vencidas() returns int` + job pg_cron `finalizar_conciliacoes` a cada minuto.
  - Valores de `ajuste_cota.tipo` usados nesta fase: `devolucao_fora_do_jogo` e `devolucao_cancelamento`. Se a F06 restringiu `tipo` por CHECK, esta migração recria o CHECK acrescentando os dois.

- [ ] **Step 1: Escrever o teste que falha** (fábrica: 42 cotas de 2.500; 34 pagas antes do fechamento; 2 confirmadas durante as 2 h; 2 reservas de 1 cota com pagamento `informado`; 1 reserva de 1 cota sem pagamento; 1 reserva de 2 cotas com Pix `divergente` de 5.100 para 5.000)

```sql
select plan(11);
set local cota.agora = '2026-12-30 19:59:59-03';
select throws_ok($$ select interno.finalizar_conciliacao(:'bolao') $$, 'P0001', 'prazo_nao_vencido', 'antes do corte');
set local cota.agora = '2026-12-30 20:00:00-03';
select isnt(interno.finalizar_conciliacao(:'bolao'), null, 'finaliza no conciliacao_ate');
select is((select count(*) from cota_elegivel ce join fechamento f on f.id = ce.fechamento_id where f.bolao_id = :'bolao'), 36::bigint, '36 elegíveis');
select is((select orcamento_ct from fechamento where bolao_id = :'bolao'), 90000::bigint, 'orçamento congelado (§8.1)');
select is((select count(*) from pagamento where bolao_id = :'bolao' and estado = 'verificacao_pendente'), 2::bigint, 'informados viram pendência (D-13.11)');
select is((select count(*) from reserva where bolao_id = :'bolao' and estado = 'expirada'), 4::bigint, 'reservas sem pagamento confirmado vencem (D-01)');
select is((select sum(valor_ct) from ajuste_cota where bolao_id = :'bolao' and tipo = 'devolucao_fora_do_jogo' and estado = 'pendente'), 5100::bigint, 'Pix divergente vira devolução pendente');
select is((select count(*) from evento_auditoria where bolao_id = :'bolao' and tipo = 'conciliacao_encerrada'), 1::bigint, 'evento conciliacao_encerrada');
select lives_ok($$ select interno.finalizar_conciliacao(:'bolao') $$, 'segunda chamada sem efeito');
select is((select count(*) from evento_auditoria where bolao_id = :'bolao' and tipo = 'conciliacao_encerrada'), 1::bigint, 'uma finalização por bolão');
select is((select count(*) from notificacao where bolao_id = :'bolao' and tipo = 'cota_fora_do_jogo'), 4::bigint, 'um aviso por reserva vencida (F14.1), sem repetir');
```

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL ("function interno.finalizar_conciliacao does not exist").

- [ ] **Step 3: Implementar** em `0805_finalizar_conciliacao.sql` na ordem de locks bolão → reservas/cotas/pagamentos → auditoria (§3). `security definer`, `set search_path = ''`, objetos qualificados.

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0805_finalizar_conciliacao.sql supabase/tests/database/F08_finalizar_conciliacao.test.sql
git commit -m "feat(f08): finalizar_conciliacao congela a base, vence reservas e abre pendências"
```

---

### Tarefa F08.7: Conciliação depois do corte (X14) e leitura de devoluções (X15)

**Files:**
- Create: `supabase/migrations/0806_conciliacao_pos_corte.sql`
- Test: `supabase/tests/database/F08_conciliacao_pos_corte.test.sql`

**Interfaces:**
- Consumes (F06): `public.conciliar_pagamentos_manuais(p_bolao_id uuid, p_itens jsonb, p_chave text) returns jsonb` com itens `{pagamento_id, decisao}`; `public.registrar_devolucao(p_ajuste_id uuid, p_valor_ct bigint, p_comprovante_id uuid, p_chave text)`. Se a F06 fixou outra assinatura, vale a dela e esta tarefa se ajusta.
- Produces:
  - Nova versão de `conciliar_pagamentos_manuais` (mesma assinatura; os testes da F06 continuam verdes) que, com o bolão `fechado` e `interno.agora() >= conciliacao_ate`, só aceita itens em `verificacao_pendente` com decisão `achei_pix` (gera `ajuste_cota` `devolucao_fora_do_jogo` `pendente` no valor informado; evento `devolucao_pendente`; pagamento fica `verificacao_pendente` com `ajuste` vinculado) ou `nao_encontrei` (pagamento → `nao_localizado`; evento `pagamento_nao_localizado`). Qualquer `confirmar` depois do corte: item com `{erro: 'prazo_encerrado'}` sem reabrir a base. Antes do corte, com o bolão `fechado`, vale o comportamento da F06 e o trigger `pedir_remontagem` gera a nova candidata. Resultado por item, como na F06.
  - `public.ler_devolucoes(p_bolao_id uuid) returns jsonb` (`rpc:autenticado`) — organizador: `[{ajuste_id, cota_numero, titular_nome_curto, tipo, valor_devido_ct, valor_devolvido_ct, estado}]`; titular: só as próprias; co-organizador e demais: `sem_permissao`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
select plan(6);
-- bolão finalizado com 2 pagamentos em verificacao_pendente (P1 2.500, P2 2.500)
select testes.entrar_como(:'organizador');
set local cota.agora = '2026-12-30 20:30:00-03';
select is(conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('pagamento_id', :'p1', 'decisao','confirmar')), 'k1')->0->>'erro',
  'prazo_encerrado', 'test_confirmar_apos_corte_recusa');
select lives_ok($$ select conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('pagamento_id', :'p1','decisao','achei_pix')), 'k2') $$, 'achei o Pix');
select is((select valor_ct from ajuste_cota where pagamento_id = :'p1'), 2500::bigint, 'vira devolução (D-13.11)');
select lives_ok($$ select conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('pagamento_id', :'p2','decisao','nao_encontrei')), 'k3') $$, 'não encontrei');
select is((select estado from pagamento where id = :'p2'), 'nao_localizado', 'marcado Não encontrei');
select is((select count(*) from cota_elegivel ce join fechamento f on f.id = ce.fechamento_id where f.bolao_id = :'bolao'), 36::bigint, 'base final não reabre');
```

Arquivo extra `F08_ler_devolucoes.test.sql`: organizador vê 2 linhas; titular de P1 vê 1; co-organizador recebe `sem_permissao`; nenhuma linha traz telefone.

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL (item `achei_pix` recusado como decisão desconhecida; `ler_devolucoes` inexistente).

- [ ] **Step 3: Implementar** em `0806_conciliacao_pos_corte.sql`: `create or replace` da função da F06 acrescentando o ramo pós-corte no início (depois do lock); o ramo antigo fica intacto (mantém o comentário `rpc:autenticado`, `set search_path = ''` e os avisos da F06 por `interno.enfileirar_aviso`, ex.: `pagamento_nao_localizado`). `ler_devolucoes` com seleção explícita de colunas.

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.` (inclui os testes da F06).

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0806_conciliacao_pos_corte.sql supabase/tests/database/F08_conciliacao_pos_corte.test.sql supabase/tests/database/F08_ler_devolucoes.test.sql
git commit -m "feat(f08): pendência de verificação depois do corte e leitura de devoluções"
```

---

### Tarefa F08.8: `selar_lista` manual e automático

**Files:**
- Create: `supabase/migrations/0807_selar_lista.sql`
- Test: `supabase/tests/database/F08_selar_lista.test.sql`
- Test: `supabase/tests/database/F08_selo_automatico.test.sql`

**Interfaces:**
- Consumes: `interno.canonico_lista_v1`, `interno.codigo_publico`, `interno.semente_do_bolao` (F08.2), `public.config_vigente`, `interno.recurso_ligado(p_bolao_id uuid, p_flag text) returns boolean` (F02), `interno.enfileirar_aviso_membros` (F14.1), `interno.abrir_ocorrencia_sistema(p_bolao_id uuid, p_tipo text, p_prioridade text, p_dados jsonb) returns uuid` (F15.1–F15.2).
- Produces:
  - `public.selar_lista(p_bolao_id uuid, p_lista_id uuid) returns jsonb` → `{lista_id, hash (hex), codigo_publico, selada_em, origem}` — só organizador. Erros: `sem_permissao`, `estado_invalido`, `conciliacao_em_andamento` (antes de `finalizado_em`), `candidata_final_pendente` (não há lista `final` com `base_final_hash`), `candidata_desatualizada` (`p_lista_id` não é a última lista final), `sem_jogos_para_selar` (D-13.3), `passe_ligado_sem_suporte`. Se a lista já foi selada, devolve o mesmo resultado sem novo evento. Comentário `rpc:autenticado`.
  - `interno.selar(p_bolao_id uuid, p_lista_id uuid, p_origem text) returns jsonb` — corpo comum: `selada_em = date_trunc('second', interno.agora())`; `lista_canonica = interno.canonico_lista_v1(lista, selada_em)`; `hash = extensions.digest(lista_canonica,'sha256')`; `codigo_publico = interno.codigo_publico(hash)`; `origem_selo`; `semente_revelada = interno.semente_do_bolao`; bolão `fechado → montado`; evento `lista_selada` `{hash, codigo_publico, selada_em, origem, jogos, custo_ct, semente_hex}`; aviso `interno.enfileirar_aviso_membros(p_bolao_id, 'jogos_selados', 'lista:' || p_lista_id || ':selada', {jogos, codigo_publico}, array['participante','coorganizador','organizador'])`; Broadcast `fechamento`. Tudo na mesma transação: o selo nunca é calculado fora do banco (a Edge não sela).
  - `interno.verificar_passe_no_selo(p_bolao_id uuid, p_origem text) returns void` — se `not interno.recurso_ligado(p_bolao_id, 'passe_ligado')` (lê `config_loteria.flags`), retorna; se ligado, lança `passe_ligado_sem_suporte` (a F16 substitui por D-06/D-09).
  - `interno.selar_vencidos() returns int` + job pg_cron `selar_no_limite` a cada minuto: bolões `fechado`, finalizados, com `selo_limite_em <= interno.agora()`. Com candidata final de 1+ jogos: `interno.selar(..., 'automatico')`. Com candidata final de 0 jogos: não sela, grava uma vez o evento `selo_impossivel_sem_jogos` (verificação por existência do evento) e avisa o organizador por `interno.enfileirar_aviso(..., 'selo_impossivel_sem_jogos', ..., 'bolao:<id>:sem_jogos')`. Sem candidata final: não sela (o `repedir_montagens` pede de novo) e abre o alerta para a equipe com `interno.abrir_ocorrencia_sistema(p_bolao_id, 'alerta_montado', 'critica', {motivo: 'sem_candidata_final', selo_limite_em})` — idempotente por bolão e tipo (F15.2), sem tabela própria. Selo automático que falha (ex.: `passe_ligado_sem_suporte`) também abre `alerta_montado` com o código do erro e não derruba o job dos outros bolões.

- [ ] **Step 1: Escrever os testes que falham**

```sql
-- F08_selar_lista.test.sql
select plan(12);
select testes.entrar_como(:'organizador');
set local cota.agora = '2026-12-30 19:00:00-03';
select throws_ok($$ select selar_lista(:'bolao', :'lista_prov') $$, 'P0001', 'conciliacao_em_andamento', 'sem selo durante as 2 h');
-- finaliza, grava lista final v3 (150 jogos)
set local cota.agora = '2026-12-30 20:04:00-03';
select throws_ok($$ select selar_lista(:'bolao', :'lista_prov') $$, 'P0001', 'candidata_desatualizada', 'candidata antiga');
select testes.entrar_como(:'coorganizador');
select throws_ok($$ select selar_lista(:'bolao', :'lista_final') $$, 'P0001', 'sem_permissao', 'co-organizador não sela');
select testes.entrar_como(:'organizador');
select is(selar_lista(:'bolao', :'lista_final')->>'origem', 'manual', 'selo manual');
select is((select estado from bolao where id = :'bolao'), 'montado', 'fechado -> montado (D-02)');
select is((select hash from lista_jogos where id = :'lista_final'), digest((select lista_canonica from lista_jogos where id = :'lista_final'),'sha256'), 'hash = SHA-256 do canônico');
select is((select selada_em from lista_jogos where id = :'lista_final'), '2026-12-30 23:04:00+00'::timestamptz, 'selada_em em segundos UTC');
select isnt((select semente_revelada from lista_jogos where id = :'lista_final'), null, 'semente revelada');
select is(selar_lista(:'bolao', :'lista_final')->>'hash', (select encode(hash,'hex') from lista_jogos where id = :'lista_final'), 'test_selo_repetido_nao_duplica: mesmo hash');
select is((select count(*) from evento_auditoria where bolao_id = :'bolao' and tipo = 'lista_selada'), 1::bigint, 'um evento lista_selada');
select is(interno.recurso_ligado(:'bolao', 'passe_ligado'), false, 'Virada 2026 com Passe desligado em config_loteria.flags (D-08)');
-- vetor de ouro: bolão do cenário pg_temp.lista_vetor() finalizado, selado às 20:04 BRT
select testes.sair();
set local cota.agora = '2026-12-30 20:04:00-03';
select is(interno.selar(:'bolao_vetor', :'lista_vetor', 'manual')->>'codigo_publico', 'C028-3EBE', 'selo calculado no banco bate o vetor C028-3EBE (item 15)');
```

```sql
-- F08_selo_automatico.test.sql
select plan(7);
set local cota.agora = '2026-12-30 21:59:00-03';
select is(interno.selar_vencidos(), 0, 'antes do limite não sela');
set local cota.agora = '2026-12-30 22:00:00-03';
select is(interno.selar_vencidos(), 1, 'sela no selo_limite_em');
select is((select origem_selo from lista_jogos where bolao_id = :'bolao' and selada_em is not null), 'automatico', 'origem automática');
-- bolão B com orçamento 500: candidata final com 0 jogos
select is((select estado from bolao where id = :'bolao_sem_jogos'), 'fechado', 'zero jogos não sela (D-13.3)');
select is((select count(*) from evento_auditoria where bolao_id = :'bolao_sem_jogos' and tipo = 'selo_impossivel_sem_jogos'), 1::bigint, 'avisa uma vez');
-- bolão C finalizado sem candidata final gravada
select is((select estado from bolao where id = :'bolao_sem_candidata'), 'fechado', 'test_selo_auto_sem_candidata_final_nao_sela');
select is((select count(*) from ocorrencia where bolao_id = :'bolao_sem_candidata' and tipo = 'alerta_montado' and origem = 'sistema'), 1::bigint, 'alerta_montado aberto uma vez (F15.2)');
```

Caso extra no primeiro arquivo: organizador com orçamento 500 → `sem_jogos_para_selar`. Caso com `flags.passe_ligado = true` numa config de teste (`testes.inserir_config` + `update ... set flags = flags || '{"passe_ligado": true}'`) → `passe_ligado_sem_suporte`.

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL ("function selar_lista does not exist").

- [ ] **Step 3: Implementar** em `0807_selar_lista.sql` (`security definer`, `set search_path = ''`, objetos qualificados; `insert into public.modelo_aviso ... on conflict do nothing` para `selo_impossivel_sem_jogos`). O trigger de imutabilidade da F08.1 permite este único `update` (selada_em de nulo para preenchido).

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0807_selar_lista.sql supabase/tests/database/F08_selar_lista.test.sql supabase/tests/database/F08_selo_automatico.test.sql
git commit -m "feat(f08): selar_lista manual e automático no limite, sem selo com zero jogos"
```

---

### Tarefa F08.9: `cancelar_bolao` com motivo e devoluções

**Files:**
- Create: `supabase/migrations/0808_cancelar_bolao.sql`
- Test: `supabase/tests/database/F08_cancelar_bolao.test.sql`

**Interfaces:**
- Consumes: `public.executar_idempotente`, `ajuste_cota` (F06), `convite` (F04), `interno.enfileirar_aviso_membros` (F14.1).
- Produces:
  - `public.cancelar_bolao(p_bolao_id uuid, p_motivo text, p_chave text) returns public.bolao` — só organizador. Estados aceitos: `rascunho`, `aberto`, `fechado` (inclusive nas 2 h), `montado` só se `not interno.tem_aposta_registrada(p_bolao_id)`. Erros: `sem_permissao`, `motivo_obrigatorio` (motivo vazio ou com menos de 5 caracteres), `estado_invalido`, `cancelamento_com_aposta_registrada`. Efeitos: `estado = 'cancelado'`, `cancelado_motivo`, convites revogados, reservas ativas canceladas, um `ajuste_cota` `devolucao_cancelamento` `pendente` por cota paga (valor da cota), eventos `bolao_cancelado` `{motivo, cotas_a_devolver, total_ct}` e `devolucao_pendente` por ajuste; aviso `interno.enfileirar_aviso_membros(p_bolao_id, 'bolao_cancelado', 'bolao:' || p_bolao_id || ':cancelado', {motivo}, array['participante','coorganizador'])`. Lista selada e histórico preservados. Mesma `p_chave`: devolve a linha sem repetir efeitos. Comentário `rpc:autenticado`.
  - `interno.tem_aposta_registrada(p_bolao_id uuid) returns boolean` — nesta fase devolve `false`; a F09 substitui pela consulta a `registro_jogo`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
select plan(9);
select testes.entrar_como(:'organizador');
select throws_ok($$ select cancelar_bolao(:'bolao', '', 'c1') $$, 'P0001', 'motivo_obrigatorio', 'motivo obrigatório (D-13.3)');
select testes.entrar_como(:'coorganizador');
select throws_ok($$ select cancelar_bolao(:'bolao', 'Grupo desistiu', 'c1') $$, 'P0001', 'sem_permissao', 'co-organizador não cancela');
select testes.entrar_como(:'organizador');
set local cota.agora = '2026-12-30 19:00:00-03'; -- fechado, dentro das 2 h, 3 cotas pagas
select is((cancelar_bolao(:'bolao', 'Grupo desistiu', 'c1')).estado, 'cancelado', 'cancela durante as 2 h');
select is((select count(*) from ajuste_cota where bolao_id = :'bolao' and tipo = 'devolucao_cancelamento' and estado = 'pendente'), 3::bigint, 'uma devolução por cota paga');
select is((select count(*) from evento_auditoria where bolao_id = :'bolao' and tipo = 'bolao_cancelado'), 1::bigint, 'evento');
select lives_ok($$ select cancelar_bolao(:'bolao', 'Grupo desistiu', 'c1') $$, 'mesma chave, sem repetir');
select is((select count(*) from ajuste_cota where bolao_id = :'bolao' and tipo = 'devolucao_cancelamento'), 3::bigint, 'sem duplicar devoluções');
select testes.sair();
select ok((select count(*) from notificacao where bolao_id = :'bolao' and tipo = 'bolao_cancelado') > 0, 'membros avisados (F14.1)');
select testes.entrar_como(:'organizador');
-- bolão 2 montado, com interno.tem_aposta_registrada redefinida no teste para true
select throws_ok($$ select cancelar_bolao(:'bolao2', 'Mudou de ideia', 'c2') $$, 'P0001', 'cancelamento_com_aposta_registrada', 'depois do selo só sem aposta');
```

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL ("function cancelar_bolao does not exist").

- [ ] **Step 3: Implementar** em `0808_cancelar_bolao.sql` (`security definer`, `set search_path = ''`, objetos qualificados).

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0808_cancelar_bolao.sql supabase/tests/database/F08_cancelar_bolao.test.sql
git commit -m "feat(f08): cancelar_bolao até o selo com motivo e devoluções pendentes"
```

---

### Tarefa F08.10: Leituras `ler_fechamento` e `ler_lista_selada`

**Files:**
- Create: `supabase/migrations/0809_leituras_fechamento.sql`
- Test: `supabase/tests/database/F08_leituras.test.sql`

**Interfaces:**
- Produces:
  - `public.ler_fechamento(p_bolao_id uuid) returns jsonb` (`rpc:autenticado`) — membros do bolão. Campos para todos: `{estado, fase: 'aberto'|'conciliando'|'revisao'|'sem_jogos'|'selado'|'cancelado', fecha_em, conciliacao_ate, selo_limite_em, compromisso_semente_hex, publicado_em, formato, cotas_pagas, total_pago_ct, cotas_fora, lista: {id, versao, base, jogos, custo_ct, sobra_ct, dezenas_sugeridas_usadas, previa: [3 primeiros jogos {ordem, dezenas}]}}`. Só organizador: `verificacoes_pendentes` (lista com `pagamento_id`, `nome_curto`, `valor_ct`, `chave_antiga_mascara` quando o pagamento foi instruído para versão anterior da chave — D-13.27), `pendentes_confirmacao` e `devolucoes_pendentes` (contagem). Participante nunca recebe nome de quem não pagou.
  - `public.ler_lista_selada(p_bolao_id uuid) returns jsonb` (`rpc:autenticado`) — membros: `{lista_id, codigo_publico, hash, selada_em, origem, semente_hex, jogos: [{ordem, dezenas, custo_ct, origem}], custo_ct, sobra_ct}`. Erro `lista_nao_selada`.

- [ ] **Step 1: Escrever o teste que falha** — casos: organizador durante as 2 h vê `fase = 'conciliando'` e 2 `pendentes_confirmacao`; participante não recebe as chaves `verificacoes_pendentes` nem `pendentes_confirmacao` (`select ok(not (ler_fechamento(:'bolao') ? 'verificacoes_pendentes'))`); depois da finalização com 150 jogos `lista.jogos = 150` e `previa` com 3 itens; orçamento 500 dá `fase = 'sem_jogos'`; antes do selo `ler_lista_selada` → `lista_nao_selada`; depois, `codigo_publico` no formato `^[0-9A-F]{4}-[0-9A-F]{4}$`; não membro → `sem_permissao`.

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL ("function ler_fechamento does not exist").

- [ ] **Step 3: Implementar** em `0809_leituras_fechamento.sql` (`stable`, `security definer`, `set search_path = ''`, seleção explícita de colunas).

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0809_leituras_fechamento.sql supabase/tests/database/F08_leituras.test.sql
git commit -m "feat(f08): leituras do fechamento e da lista selada por papel"
```

---

### Tarefa F08.11: App — repositório, providers e E02 (revisar e selar)

**Files:**
- Create: `app/lib/funcionalidades/fechamento/dados/fechamento_repositorio.dart`
- Create: `app/lib/funcionalidades/fechamento/dados/modelos.dart`
- Create: `app/lib/funcionalidades/fechamento/estado/fechamento_providers.dart`
- Create: `app/lib/funcionalidades/fechamento/telas/tela_fechamento.dart`
- Modify: `app/lib/rotas.dart` (rota `/bolao/:id/fechamento`)
- Modify: `app/lib/nucleo/erros.dart` (`mensagemDoCodigo` para os códigos desta fase)
- Test: `app/test/funcionalidades/fechamento/tela_fechamento_test.dart`

**Interfaces:**
- Consumes: `chamarRpc`, `formatarCentavos`, `formatarDataHora`, `ErroApp`, `supabaseProvider`.
- Produces:
  - `class Fechamento` (campos de `ler_fechamento`; `fase` como `enum FaseFechamento { aberto, conciliando, revisao, semJogos, selado, cancelado }`), `class ListaCandidata`, `class ResultadoSelo { String hash; String codigoPublico; DateTime seladaEm; String origem; }`.
  - `class FechamentoRepositorio { Future<Fechamento> ler(String bolaoId); Future<ResultadoSelo> selar(String bolaoId, String listaId); Future<void> fechar(String bolaoId); Future<void> cancelar(String bolaoId, String motivo, String chave); Future<ListaSelada> lerListaSelada(String bolaoId); }`; `final fechamentoRepositorioProvider = Provider<FechamentoRepositorio>`.
  - `final fechamentoProvider = FutureProvider.autoDispose.family<Fechamento, String>` — invalidado ao receber Broadcast `fechamento` no canal privado `bolao:<id>`.
  - `class TelaFechamento extends ConsumerWidget { const TelaFechamento({required this.bolaoId}); }`.
  - Textos fixos em `mensagemDoCodigo`: `candidata_desatualizada` → "Os jogos mudaram. Mostramos a versão nova."; `sem_jogos_para_selar` → "O dinheiro confirmado não compra nenhum jogo. Só dá para cancelar com devolução."; `conciliacao_em_andamento` → "Ainda dá para confirmar pagamentos até {hora}. O selo libera depois disso."

- [ ] **Step 1: Escrever o teste que falha**

```dart
testWidgets('revisão mostra base, formato e selo automático (D-13.16)', (t) async {
  await t.pumpWidget(comOverrides(TelaFechamento(bolaoId: 'b1'), fechamento: fechamentoRevisao150()));
  await t.pumpAndSettle();
  expect(find.text('36 cotas · R\$ 900,00'), findsOneWidget);
  expect(find.text('150 jogos de 6 dezenas · R\$ 900,00 · sobra R\$ 0,00'), findsOneWidget);
  expect(find.text('Selo automático às 22:00'), findsOneWidget);
  expect(find.text('... e mais 147 jogos'), findsOneWidget);
  expect(find.widgetWithText(FilledButton, 'Selar lista e avisar o grupo'), findsOneWidget);
  expect(find.text('Equilibrado'), findsNothing); // E02 não troca formato (D-13.1)
});
testWidgets('durante as 2 h é prévia e o selo fica desabilitado', (t) async {
  // fase conciliando, conciliacao_ate 20:00
  expect(find.text('Prévia — ainda pode mudar até 20:00'), findsOneWidget);
  expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Selar lista e avisar o grupo')).onPressed, isNull);
});
testWidgets('zero jogos só oferece cancelar (D-13.3)', (t) async {
  expect(find.text('Selar lista e avisar o grupo'), findsNothing);
  expect(find.text('Cancelar bolão'), findsOneWidget);
});
testWidgets('candidata desatualizada recarrega a lista', (t) async {
  // repositório falso lança ErroApp('candidata_desatualizada', ...) e depois devolve versão 4
  expect(find.text('Os jogos mudaram. Mostramos a versão nova.'), findsOneWidget);
});
testWidgets('selo com sucesso navega para /bolao/b1/selado', (t) async { /* GoRouter de teste */ });
```

- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/funcionalidades/fechamento`; Expected: FAIL (arquivos inexistentes).

- [ ] **Step 3: Implementar** repositório (`chamarRpc` com `ler_fechamento`, `selar_lista`, `fechar_bolao`, `cancelar_bolao`, `ler_lista_selada`), providers, tela e rota. Horários formatados com `formatarDataHora` (fuso de São Paulo). Texto educativo para formatos com jogos de 7+: "A chance de sena por real é a mesma em qualquer formato." Sem conexão: botão de selar desabilitado com "Selar exige conexão". Selo com sucesso: animação `M03` se já existir no app; senão, navegação direta.

- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test`; Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/fechamento app/lib/rotas.dart app/lib/nucleo/erros.dart app/test/funcionalidades/fechamento
git commit -m "feat(f08): tela E02 de revisão e selo com selo automático às HH:MM"
```

---

### Tarefa F08.12: App — X14 (confirmar pagos em 2 h) e X15 mínima (devoluções)

**Files:**
- Create: `app/lib/funcionalidades/fechamento/telas/tela_conciliacao.dart`
- Create: `app/lib/funcionalidades/fechamento/telas/tela_devolucoes.dart`
- Create: `app/lib/funcionalidades/fechamento/dados/devolucoes_repositorio.dart`
- Modify: `app/lib/funcionalidades/fechamento/estado/fechamento_providers.dart`
- Modify: `app/lib/rotas.dart` (`/bolao/:id/conciliacao`, `/bolao/:id/devolucoes`)
- Test: `app/test/funcionalidades/fechamento/tela_conciliacao_test.dart`, `tela_devolucoes_test.dart`

**Interfaces:**
- Consumes: repositório de pagamentos da F06 para `conciliar_pagamentos_manuais` e `registrar_devolucao` (se a F06 expôs `PagamentosRepositorio`, reutilizar; não duplicar chamadas).
- Produces:
  - `class TelaConciliacao extends ConsumerWidget { const TelaConciliacao({required this.bolaoId}); }` — conta regressiva até `conciliacao_ate` ("Faltam 1h20 para confirmar"), aviso "Quem não for confirmado até 20:00 fica de fora; se pagou, você devolve pelo seu banco e registra no app", itens com marca "chave antiga (••••4321)" (D-13.27), ações `Confirmar` / `Não encontrei`; após o corte, lista só leitura e seção "Pendências de verificação" com `Achei o Pix` / `Não encontrei`; atalhos `Ver jogos montados` (E02), `Cancelar bolão`.
  - `class DevolucoesRepositorio { Future<List<Devolucao>> ler(String bolaoId); Future<void> registrar(String ajusteId, int valorCt, String chave); }`, `final devolucoesProvider = FutureProvider.autoDispose.family<List<Devolucao>, String>`.
  - `class TelaDevolucoes extends ConsumerWidget` — lista com motivo e valor devido, campo de valor devolvido; vazio: "Nenhuma devolução pendente".

- [ ] **Step 1: Escrever os testes que falham** — X14 às 18:40 com corte 20:00: `find.text('Faltam 1h20 para confirmar')`; item com `chaveAntigaMascara: '••••4321'` mostra "chave antiga (••••4321)"; tocar `Confirmar` chama o repositório falso com decisão `confirmar`; com `fase: revisao` e 2 pendências: seção "Pendências de verificação" e `Achei o Pix` envia `achei_pix`; co-organizador que abre a rota vê "Só o organizador confirma pagamentos". X15: lista vazia mostra "Nenhuma devolução pendente"; registrar valor acima do devido mostra o erro traduzido de `valor_acima_do_devido` (código da F06).

- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/funcionalidades/fechamento`; Expected: FAIL.

- [ ] **Step 3: Implementar** telas, repositório e rotas. Conta regressiva com `Timer.periodic` de 1 min a partir do horário do servidor devolvido pela leitura (não do relógio do aparelho para decidir; só para exibir). Toda ação exige conexão.

- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test`; Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/fechamento app/lib/rotas.dart app/test/funcionalidades/fechamento
git commit -m "feat(f08): telas X14 de confirmação em 2 h e X15 mínima de devoluções"
```

---

### Tarefa F08.13: App — E03, cancelar bolão e estado fechado em A06/E01

**Files:**
- Create: `app/lib/funcionalidades/fechamento/telas/tela_lista_selada.dart`
- Create: `app/lib/funcionalidades/fechamento/telas/tela_cancelar_bolao.dart`
- Modify: painel A06 da F04/F05 (`app/lib/funcionalidades/painel/telas/tela_painel.dart` ou o caminho que a F04 fixou): botão "Fechar e montar jogos" visível a partir de `fecha_em` e cartão de fase do fechamento
- Modify: tela E01 da F07: estado fechado "O bolão já fechou" sem botões de salvar
- Modify: `app/lib/rotas.dart` (`/bolao/:id/selado`, `/bolao/:id/cancelar`)
- Test: `app/test/funcionalidades/fechamento/tela_lista_selada_test.dart`, `tela_cancelar_bolao_test.dart`

**Interfaces:**
- Consumes: `FechamentoRepositorio.lerListaSelada`, `FechamentoRepositorio.cancelar`, `FechamentoRepositorio.fechar`.
- Produces:
  - `class TelaListaSelada extends ConsumerWidget` — código `A3F9-77C2` em destaque, "Selado por você às 20:04" ou "Selado automaticamente às 22:00", jogos e valor total, semente revelada, aviso "Ninguém, nem o organizador, troca um jogo sem que todos vejam."; ações `Avisar o grupo no WhatsApp` (texto pronto `textoAvisoSelo(String nomeBolao, String codigo, int jogos)` aberto por `url_launcher` em `https://wa.me/?text=`), `Ir para a folha da lotérica` (E04), `Verificar` (F04).
  - `String textoAvisoSelo(String nomeBolao, String codigo, int jogos)` → "Os jogos do bolão {nome} estão selados: {jogos} jogos, código {codigo}. Confira no Cota Certa."
  - `class TelaCancelarBolao extends ConsumerWidget` — campo de motivo obrigatório, texto "Todos serão avisados. As devoluções você faz pelo seu banco e registra no app.", confirmação dupla; sucesso vai para X15.

- [ ] **Step 1: Escrever os testes que falham** — E03 com origem `automatico` mostra "Selado automaticamente às 22:00"; `textoAvisoSelo('Firma 26','A3F9-77C2',150)` igual ao texto acima; cancelar com motivo vazio mantém o botão desabilitado; erro `cancelamento_com_aposta_registrada` mostra a mensagem traduzida; não organizador que abre `/bolao/:id/cancelar` é redirecionado para `/bolao/:id`.

- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/funcionalidades/fechamento`; Expected: FAIL.

- [ ] **Step 3: Implementar** as telas, o texto pronto e as alterações em A06/E01. Nenhum texto usa "checkout" ou "compre".

- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test`; Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib app/test
git commit -m "feat(f08): tela E03 da lista selada, cancelar bolão e estado fechado no painel"
```

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful.` com os arquivos `F08_*.test.sql` (e os da F06 continuam verdes depois da F08.7).
- O pgTAP `F08_selar_lista.test.sql` prova que o selo calculado no banco (`interno.selar` com `interno.canonico_lista_v1` + `extensions.digest`) dá `C028-3EBE` para o vetor de ouro, e `F08_canonico.test.sql` confere o hash `c0283ebe…`.
- `deno test supabase/functions/processar_lista supabase/functions/_shared/dominio` → `ok | N passed | 0 failed` (inclui os 7 testes de `processar.test.ts`, com equilibrado 2×8 + 94×6 e manual com sobra em surpresinha).
- Varredura de segurança da F02 verde: toda função `public.*` desta fase tem `rpc:autenticado` e `search_path = ''`.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- Ensaio local de ponta a ponta (`supabase start`, `supabase functions serve`): bolão de teste com `fecha_em` daqui a 2 min, 36 cotas pagas e 2 informadas → o cron fecha, a Edge grava a candidata, X14 confirma 1 pagamento e a candidata muda de versão, o corte finaliza com 37 elegíveis, E02 mostra "Selo automático às HH:MM", o selo automático acontece no limite e E03 mostra o código; `select interno.canonico_lista_v1(...)` do vetor dá `c0283ebe…`.
- `select jobname, schedule from cron.job` lista `fechar_boloes`, `finalizar_conciliacoes`, `selar_no_limite`, `repedir_montagens`, todos `* * * * *`, e nenhum comando contém token.
- `select tipo, count(*) from notificacao` no ensaio mostra `bolao_fechado`, `jogos_prontos_selar` e `jogos_selados` enfileirados pela F14.1; nenhum `insert` direto em `notificacao` no código da F08.

## Riscos e pontos de atenção

- **Montagem assíncrona.** A candidata depende da Edge. Se ela falhar perto das 22:00, o selo automático espera; o `repedir_montagens` repete a cada minuto. Monitorar no ensaio de 30/12 (F17) o tempo entre `conciliacao_encerrada` e a lista final; meta de menos de 1 min.
- **Serializador SQL × JCS.** O canônico do banco só vale para o esquema fixo `lista-v1` (inteiros e strings sem escape). Qualquer campo novo exige `lista-v2`, novo vetor e a mesma prova nos três lados (SQL, TS, Dart).
- **Redefinição de `conciliar_pagamentos_manuais` (F08.7).** Toca uma função da F06; rodar a suíte da F06 junto. Se a F06 já tratou o pós-corte, a F08.7 vira só a leitura de devoluções.
- **Semente decifrada no banco.** `interno.semente_do_bolao` depende do esquema de cifra da F04; a semente só sai do banco para a Edge de serviço e no selo, nunca em log.
- **Relógio de teste.** `interno.agora()` só obedece `cota.agora` com `cota.ambiente = 'teste'` definido no banco local; garantir que o banco de produção não tem essa configuração (checklist F17).
- **Avisos.** Esta fase enfileira avisos por `interno.enfileirar_aviso`/`interno.enfileirar_aviso_membros` da F14.1 (executada logo depois da F02); a entrega pelo navegador e os lembretes são da F14 restante, que precisa entrar antes do ensaio de 30/12.
- **Passe.** O interruptor é `config_loteria.flags.passe_ligado`, lido por `interno.recurso_ligado`. Se alguém ligar `passe_ligado` antes da F16, o selo automático falha com `passe_ligado_sem_suporte`. `publicar_configuracao` (F15) deve recusar ligar o Passe até a F16 existir.
