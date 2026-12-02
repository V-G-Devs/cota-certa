# F15 — Apoio e equipe: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** dar à equipe do Cota Certa o mínimo para atender a LGPD e as denúncias na Virada: papel `equipe` com auditoria própria, denúncia X20 com protocolo, fila X06 mínima no painel interno, suspensão e configuração só por RPC chamada pelo SQL, exportação de dados por suporte e execução da exclusão de conta.

**Architecture:** tudo é RPC `security definer` no Postgres. Ações da equipe gravam numa trilha `auditoria_equipe` append-only encadeada por hash, separada da cadeia pública do bolão (denúncia nunca aparece para o organizador). As RPCs "só pelo SQL" (`decidir_suspensao`, `propor_configuracao`, `publicar_configuracao`, exportação) têm `EXECUTE` concedido apenas ao papel de banco `cota_equipe` (criado na F02); cada membro da equipe tem um login Postgres próprio, membro de `cota_equipe`, mapeado ao seu `perfil` por `equipe_papel.db_role` (tabela da F02). O painel interno (X06) é um segundo ponto de entrada Flutter Web, fora do `go_router` do app, com MFA (TOTP do Supabase Auth, `aal2`), e segue o padrão da F11: uma Edge (`painel_ocorrencias`) tira o operador do JWT e passa `p_operador_id` às RPCs `interno.*`.

**Tech Stack:** Postgres 15 (pgTAP, pgcrypto), Supabase Auth MFA, Deno 2 (Edge `executar_exclusao`), Flutter Web (`flutter_riverpod`, `go_router`).

**Spec:** `docs/fluxo/04-fluxos-de-apoio.md` §2 e §3; `docs/fluxo/01-backend.md` §2 (`ocorrencia`, `config_loteria`), §4 (linhas `abrir_ocorrencia`, `decidir_suspensao`, `propor_configuracao`, exclusão), §7; `docs/fluxo/02-frontend.md` (X20, rota `/bolao/:id/denuncia`); `DECISOES.md` D-10, D-13.10, D-13.17, D-13.18, D-14.1 (L-65 a L-71), D-14.5.

## Cabeçalho da fase

- **Objetivo:** apoio e equipe mínimos da D-10: X20, X06 mínima, suspensão e configuração pelo SQL auditadas, exportação por suporte, exclusão executada.
- **Depende de:** F02 (tabelas centrais, `registrar_evento`, `exigir_papel`, `config_loteria` com `flags`, tabela `equipe_papel`, papel de banco `cota_equipe`, `interno.eh_equipe()`, `interno.exigir_papel_equipe` nas formas `(p_papel text)` e `(p_operador_id uuid, p_papel text)`, gancho `interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid)`), F14.1 (`interno.enfileirar_aviso`), F03 (`pedido_privacidade`, `solicitar_exclusao`), F04/F05/F06 (RPCs que já chamam o gancho de suspensão), F08 (`registrar_devolucao`, `ler_devolucoes`), F09 (`marcar_registro_nao_declarado`), F12 (rateio e repasses, para a exportação).
- **Ordem especial (reconciliação):** F15.1 e F15.2 **executam cedo, logo após a F02 e a F14.1** (antes da F03), porque F09 (`marcar_registro_nao_declarado` abre ocorrência), F11 e F12 (`contestar_repasse`) precisam de `ocorrencia` e da auditoria da equipe. O restante da F15 roda depois da F13.
- **Entrega:** migrações `1501`–`1512`, testes pgTAP `F15_*`, Edge `executar_exclusao`, tela X20 no app, painel interno com X06 mínima, runbook da equipe em `supabase/equipe/`.
- **Decisões aplicadas:** D-10 (escopo), D-13.10 (config congelada em `publicar_bolao`), D-13.17 (config só por RPC), D-13.18 (suspensão só por RPC, fora da X06), D-14.1/L-65 (exclusão nunca recusada, agendada), L-67 (exportação ZIP, 15 dias, 7 dias de validade), L-68 (matriz de suspensão), L-69 (revisão por outro operador), L-71 (suporte só com protocolo), D-14.3/D-14.7 (LGPD), D-14.5 (regras jurídicas provisórias).
- **Telas:** X20 (app, `/bolao/:id/denuncia`), X06 mínima (painel interno), X15 completa mínima (app), X04 (só a parte de execução; a tela é da F03). X07, X08 e X10 não existem na 1ª versão.

## Global Constraints

- Nunca `UPDATE`/`DELETE` direto em `config_loteria`, `suspensao` ou `auditoria_equipe`; só pelas RPCs desta fase (D-13.17, D-13.18).
- `auditoria_equipe` e `evento_auditoria` não guardam telefone, CPF, chave Pix, relato de denúncia nem nome editável; só referências opacas (04 §3 "Dados e RLS").
- Denúncia nunca avisa o organizador nem entra na cadeia pública do bolão.
- Operador da equipe não tria, suspende nem consulta bolão em que seja organizador, co-organizador ou participante (erro `conflito_interesse`).
- Erros: `raise exception using errcode = 'P0001', message = '<codigo>'`.
- Funções `security definer`, `set search_path = ''`, objetos qualificados, `revoke execute ... from public, anon, authenticated` e concessão explícita. As chamáveis pelo app (`abrir_ocorrencia`, `ler_protocolo`, `listar_meus_protocolos`) levam o comentário `rpc:autenticado`.
- Reconciliação: esta fase **não cria** `equipe_papel` nem papel de banco próprio; usa `public.equipe_papel` (colunas `perfil_id`, `papel`, `ativo`, `db_role`, `concedido_por`, `revogado_em`, `motivo`) e o papel `cota_equipe` da F02. Papéis de equipe esperados no `check` da F02: `resultado`, `triagem`, `moderacao`, `suporte`, `configuracao`, `auditoria`, `privacidade`.
- Reconciliação: a suspensão entra só pelo corpo do gancho `interno.exigir_sem_suspensao` (F02), que F04, F05 e F06 já chamam; esta fase não redefine RPCs de outras fases.
- Avisos só por `interno.enfileirar_aviso` (F14.1); tipos novos (`suspensao_aplicada`, `suspensao_revogada`) entram em `modelo_aviso` na migração da F15.7.
- Interruptores de recurso em `config_loteria.flags` (F02).
- Papel do bolão: `coorganizador`. Testes de banco: apoio `testes` (F02); cenários em `supabase/tests/database/_apoio/F15_cenarios.psql` (perfis `gava`, `bia`, `zeca`, `carlos`, `bruno`, `estranho`, bolão `b`, logins `eq_gava`/`eq_bia`), incluídos com `\ir`. Migrações `15NN_<assunto>.sql`.
- Textos em português, frases curtas, sem emojis.

## Review Focus

1. Operador da equipe que também participa de um bolão denunciado: deve receber `conflito_interesse` em toda leitura e decisão daquele bolão (teste em F15.5 e F15.7).
2. Dois operadores triando a mesma denúncia ao mesmo tempo: o segundo recebe `versao_desatualizada`, nada é sobrescrito (teste em F15.5).
3. Suspensão aplicada durante as 2 h de conciliação: `conciliar_pagamentos_manuais`, `finalizar_conciliacao`, selo automático e `registrar_devolucao` continuam funcionando; só convite e reserva param (teste em F15.8).
4. Configuração publicada enquanto um bolão está em rascunho e outro já aberto: o aberto mantém `config_versao_id`; o rascunho passa a ver a nova versão (teste em F15.10).
5. Exclusão com pendência: protocolo sempre criado, parte sem pendência apagada, resto agendado; cadeia de hashes do bolão continua verificável byte a byte (teste em F15.12).

---

### Tarefa F15.1: Logins da equipe e auditoria da equipe

> **Executar cedo, logo após a F02** (e a F14.1), na ordem da reconciliação: F00 → F01 → F02 → F14.1 → F15.1–F15.2 → F03 …

**Files:**
- Create: `supabase/migrations/1501_equipe.sql`
- Create: `supabase/equipe/README.md` (runbook: criar membro, chamar RPC pelo SQL, revogar)
- Create: `supabase/equipe/criar_membro.sql` (modelo com variáveis `psql`, sem senha)
- Create: `supabase/tests/database/_apoio/F15_cenarios.psql`
- Test: `supabase/tests/database/F15_equipe.test.sql`

**Interfaces:**
- Consumes (F02, **não recriar nem alterar**): `public.perfil`; `public.exigir_papel(p_bolao_id uuid, p_papeis text[])`; tabela `public.equipe_papel (perfil_id, papel, ativo, db_role, concedido_por, revogado_em, motivo)`; papel de banco `cota_equipe` (nologin); `interno.eh_equipe() returns boolean`; `interno.exigir_papel_equipe(p_papel text) returns void` (operador da sessão SQL; erro `sem_permissao`) e `interno.exigir_papel_equipe(p_operador_id uuid, p_papel text) returns void` (operador do painel, vindo do JWT pela Edge; reconciliação, item 28); `interno.jcs`. Papel vigente = `ativo and revogado_em is null`.
- Produces:
  - Cada membro: `create role eq_<apelido> login in role cota_equipe` (pelo runbook, nunca em migração).
  - Dois caminhos de identificação do operador, sem mistura:
    - **Pelo SQL** (suspensão, configuração, exportação, papéis): `public.operador_sql(p_papel text) returns uuid` — chama `interno.exigir_papel_equipe(p_papel)` (F02) e devolve o `perfil_id` cujo `db_role = session_user`; erro `sem_permissao`.
    - **Pelo painel** (X06): mesmo padrão da Edge `painel_resultado` da F11 — a Edge tira o operador do JWT (e exige `aal = 'aal2'`) e passa `p_operador_id` às RPCs `interno.*`; no banco, a forma de painel da F02, `interno.exigir_papel_equipe(p_operador_id uuid, p_papel text) returns void` (reconciliação, item 28; não recriar; papel vigente em `equipe_papel`; erro `sem_permissao`). As RPCs `interno.*` do painel têm `EXECUTE` só para `service_role`.
  - `interno.exigir_sem_conflito(p_operador uuid, p_bolao_id uuid) returns void` — erro `conflito_interesse` se o operador tem `bolao_papel` ativo ou `participante` no bolão.
  - Tabela `public.auditoria_equipe(seq bigint primary key, operador_id uuid null, papel text, acao text, escopo text, alvo_ref uuid null, motivo text null, resultado text, ocorrido_em timestamptz, hash_anterior bytea, hash bytea)`.
  - `interno.registrar_auditoria_equipe(p_operador uuid, p_papel text, p_acao text, p_escopo text, p_alvo_ref uuid, p_motivo text, p_resultado text) returns bigint` — `hash = sha256(hash_anterior || interno.jcs(linha sem hash))`, serializado por `pg_advisory_xact_lock(hashtext('auditoria_equipe'))`.
  - `interno.conceder_papel_equipe(p_perfil_id uuid, p_papeis text[], p_db_role text, p_motivo text) returns void` e `interno.revogar_papel_equipe(p_perfil_id uuid, p_papel text, p_motivo text) returns void` — escrevem nas linhas de `equipe_papel` da F02 (insert/update de `ativo`, `revogado_em`, `concedido_por`, `motivo`, `db_role`); `EXECUTE` só para `cota_equipe` e dono; o operador precisa do papel `auditoria`, exceto no bootstrap (nenhum papel `auditoria` vigente, chamada pelo dono `postgres`). Gravam `papel_equipe_concedido` / `papel_equipe_revogado`. Revogar marca `ativo = false` e `revogado_em`; nunca apaga.
  - O papel `equipe` de `exigir_papel` continua resolvido pela F02 (`interno.eh_equipe()`); esta fase não redefine `exigir_papel`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
\ir _apoio/F15_cenarios.psql
select plan(9);
-- arrange como postgres: perfis :gava, :bia, :zeca; login eq_gava (membro de cota_equipe); bootstrap
select interno.conceder_papel_equipe(:'gava', array['auditoria','triagem','moderacao'], 'eq_gava', 'bootstrap');
select is((select count(*) from public.equipe_papel where perfil_id = :'gava' and ativo and revogado_em is null), 3::bigint, 'bootstrap concede 3 papéis');
select is((select acao from public.auditoria_equipe order by seq desc limit 1), 'papel_equipe_concedido', 'concessão auditada');
-- caminho SQL
set session authorization eq_gava;
select is(public.operador_sql('moderacao'), :'gava'::uuid, 'login próprio identifica o operador');
select throws_ok($$select public.operador_sql('configuracao')$$, 'P0001', 'sem_permissao');
reset session authorization;
-- caminho painel
select lives_ok(format($$select interno.exigir_papel_equipe(%L::uuid, 'triagem')$$, :'gava'));
select throws_ok(format($$select interno.exigir_papel_equipe(%L::uuid, 'triagem')$$, :'zeca'), 'P0001', 'sem_permissao');
-- append-only
select throws_ok($$update public.auditoria_equipe set motivo = 'x'$$, null, 'auditoria_equipe não aceita update');
select throws_ok($$delete from public.auditoria_equipe$$, null, 'auditoria_equipe não aceita delete');
-- cadeia
select ok((select bool_and(a.hash_anterior = b.hash) from public.auditoria_equipe a join public.auditoria_equipe b on b.seq = a.seq - 1), 'cadeia encadeada');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL em `F15_equipe.test.sql` com `function interno.conceder_papel_equipe(...) does not exist`.

- [ ] **Step 3: Implementar `1501_equipe.sql`**

`auditoria_equipe` e funções com as assinaturas acima (sem `alter table` em `equipe_papel` e sem `create role`: tudo isso é da F02; se faltar coluna ou o papel `privacidade` no `check`, parar e pedir o ajuste na F02). Trigger `before update or delete or truncate` em `auditoria_equipe` que lança `auditoria_imutavel`; `revoke update, delete, truncate` de todos os papéis de aplicação. RLS ligado em `auditoria_equipe` sem política para `anon`/`authenticated`. `operador_sql()` usa `session_user` (não `current_user`, que é o dono dentro de `security definer`). Conferir que os testes da F02 e da F11 continuam verdes. O runbook descreve: (1) a pessoa entra no app uma vez para ter `perfil`; (2) o dono cria o login com `psql` e `\password` (senha nunca em arquivo); (3) `interno.conceder_papel_equipe`; (4) conexão pela porta de sessão do pooler com o login próprio; (5) chamada de RPC dentro de `begin … commit`; (6) ativar o TOTP no painel antes de usar a X06 ou a X09.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1501_equipe.sql supabase/tests/database/_apoio/F15_cenarios.psql supabase/tests/database/F15_equipe.test.sql supabase/equipe/
git commit -m "feat(f15): logins da equipe e auditoria encadeada da equipe"
```

---

### Tarefa F15.2: Tabela `ocorrencia`, trilha de decisões e abertura pelo sistema

> **Executar cedo, logo após a F02** (logo depois da F15.1), na ordem da reconciliação.

**Files:**
- Create: `supabase/migrations/1502_ocorrencia.sql`
- Test: `supabase/tests/database/F15_ocorrencia.test.sql`

**Interfaces:**
- Consumes: `interno.registrar_auditoria_equipe(...)` (F15.1).
- Produces:
  - Tabela `public.ocorrencia(id uuid pk, protocolo text unique, bolao_id uuid null, autor_id uuid null, origem text check (origem in ('membro','sistema','suporte')), tipo text check (tipo in ('denuncia_troca_pix','denuncia_organizador','denuncia_pagamento','denuncia_premio','denuncia_outro','denuncia','registro_nao_declarado','alerta_montado','resultado_equipe','pagamento_divergente','repasse_contestado','financeira','webhook_quarentena','privacidade_exportacao','privacidade_excecao')), estado text check (estado in ('recebida','em_triagem','em_analise','encerrada','arquivada')) default 'recebida', prioridade text check (prioridade in ('normal','alta','critica')) default 'normal', responsavel_id uuid null, versao int default 1, criada_em, atualizada_em)`.
  - Tabela `public.ocorrencia_privado(ocorrencia_id uuid pk, relato text, dados jsonb)` — relato fora da tabela de fila.
  - Tabela `public.ocorrencia_decisao(id bigserial, ocorrencia_id uuid, versao int, operador_id uuid, estado_anterior text, estado_novo text, nota_interna text null, motivo text, decidido_em timestamptz)` — append-only.
  - `public.gerar_protocolo() returns text` — `'OC-' || 4 || '-' || 4` caracteres do alfabeto Crockford base32 (`0123456789ABCDEFGHJKMNPQRSTVWXYZ`), de `gen_random_bytes`; repete se colidir.
  - `interno.abrir_ocorrencia_sistema(p_bolao_id uuid, p_tipo text, p_prioridade text, p_dados jsonb) returns uuid` — origem `sistema`, sem autor; idempotente por `(bolao_id, tipo)` enquanto houver ocorrência não encerrada do mesmo tipo (devolve a existente). `EXECUTE` só `service_role` e `cota_equipe`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(6);
select matches(public.gerar_protocolo(), '^OC-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$', 'formato do protocolo');
select ok((select count(distinct public.gerar_protocolo()) from generate_series(1,500)) = 500, 'sem colisão em 500');
-- arrange: bolão :b
select lives_ok($$select interno.abrir_ocorrencia_sistema(:'b', 'registro_nao_declarado', 'critica', '{}'::jsonb)$$);
select is(interno.abrir_ocorrencia_sistema(:'b', 'registro_nao_declarado', 'critica', '{}'::jsonb),
          (select id from public.ocorrencia where bolao_id = :'b' and tipo = 'registro_nao_declarado'), 'idempotente por bolão e tipo');
select throws_ok($$insert into public.ocorrencia_decisao(ocorrencia_id, versao, operador_id, estado_anterior, estado_novo, motivo, decidido_em) values (gen_random_uuid(),1,gen_random_uuid(),'a','b','m',now()); update public.ocorrencia_decisao set motivo='x'$$, null, 'decisão é append-only');
set local role authenticated;
select is((select count(*) from public.ocorrencia), 0::bigint, 'authenticated não lê a fila direto');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.gerar_protocolo() does not exist`.

- [ ] **Step 3: Implementar `1502_ocorrencia.sql`**

Tabelas e funções acima. RLS ligado nas três tabelas, sem política de leitura direta (leitura só pelas RPCs de F15.3 e F15.5). Índices `(estado, prioridade, criada_em)` e `(bolao_id, tipo) where estado not in ('encerrada','arquivada')`. Trigger append-only em `ocorrencia_decisao`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1502_ocorrencia.sql supabase/tests/database/F15_ocorrencia.test.sql
git commit -m "feat(f15): ocorrencia com protocolo, trilha de decisoes e abertura pelo sistema"
```

---

### Tarefa F15.3: RPCs `abrir_ocorrencia` e `ler_protocolo` (lado do membro)

**Files:**
- Create: `supabase/migrations/1503_denuncia_membro.sql`
- Test: `supabase/tests/database/F15_denuncia_membro.test.sql`

**Interfaces:**
- Consumes: `public.exigir_papel` (F02), `public.executar_idempotente(p_chave text, p_escopo text)` (F02), `public.gerar_protocolo()` e tabelas de F15.2, `interno.registrar_auditoria_equipe` (F15.1).
- Produces:
  - `public.abrir_ocorrencia(p_bolao_id uuid, p_tipo text, p_relato text, p_chave text) returns table(protocolo text, estado text)` — papéis aceitos: `organizador`, `coorganizador`, `participante`. Tipos aceitos do membro: os `denuncia_*`. Erros: `sem_permissao`, `tipo_invalido`, `relato_curto` (< 10 caracteres após `btrim`), `relato_longo` (> 2000), `limite_denuncias` (mais de 5 na última hora ou 20 nas últimas 24 h pelo mesmo autor; limites lidos de `config_vigente(p_bolao_id).limites_canal->'ocorrencia'` com esses padrões). Mesma `p_chave` com mesma entrada devolve o mesmo protocolo. Grava `ocorrencia`, `ocorrencia_privado.relato` e `auditoria_equipe` com `acao = 'denuncia_recebida'`, `operador_id = null`, `papel = 'membro'`, sem o relato. **Não** chama `registrar_evento` (nada na cadeia do bolão) e **não** cria `notificacao` para organizador ou co-organizador.
  - `public.ler_protocolo(p_protocolo text) returns table(protocolo text, tipo text, estado_publico text, criada_em timestamptz, atualizada_em timestamptz)` — só o autor; para outro usuário devolve zero linhas (não revela existência). `estado_publico`: `recebida` → `Recebida`; `em_triagem`, `em_analise` → `Em análise`; `encerrada`, `arquivada` → `Concluída`.
  - `public.listar_meus_protocolos(p_bolao_id uuid) returns setof` mesma linha de `ler_protocolo`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(10);
-- arrange: bolão :b aberto; :carlos organizador; :bruno participante; :estranho sem vínculo
select set_config('request.jwt.claims', json_build_object('sub', :'bruno','role','authenticated')::text, true);
set local role authenticated;
select lives_ok($$select * from public.abrir_ocorrencia(:'b','denuncia_troca_pix','A chave mudou e o nome não bate.','k1')$$);
select is((select protocolo from public.abrir_ocorrencia(:'b','denuncia_troca_pix','A chave mudou e o nome não bate.','k1')),
          (select protocolo from public.listar_meus_protocolos(:'b') limit 1), 'mesma chave devolve o mesmo protocolo');
select throws_ok($$select * from public.abrir_ocorrencia(:'b','denuncia_outro','curto','k2')$$, 'P0001', 'relato_curto');
select throws_ok($$select * from public.abrir_ocorrencia(:'b','registro_nao_declarado','Relato com tamanho ok.','k3')$$, 'P0001', 'tipo_invalido');
select is((select estado_publico from public.listar_meus_protocolos(:'b') limit 1), 'Recebida');
-- limite: mais 4 passam, a 6ª na hora falha
select lives_ok($$select * from public.abrir_ocorrencia(:'b','denuncia_outro','Relato número dois ok.','k'||g) from generate_series(4,7) g$$);
select throws_ok($$select * from public.abrir_ocorrencia(:'b','denuncia_outro','Relato número seis ok.','k8')$$, 'P0001', 'limite_denuncias');
-- organizador não vê nada
select set_config('request.jwt.claims', json_build_object('sub', :'carlos','role','authenticated')::text, true);
select is((select count(*) from public.listar_meus_protocolos(:'b')), 0::bigint, 'organizador não vê denúncias de outros');
reset role;
select is((select count(*) from public.notificacao where destinatario_id = :'carlos'), 0::bigint, 'organizador não é avisado');
select is((select count(*) from public.evento_auditoria where bolao_id = :'b' and tipo like '%denuncia%'), 0::bigint, 'fora da cadeia pública');
select * from finish();
rollback;
```

Acrescentar ao mesmo arquivo: `:estranho` recebe `sem_permissao`.

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.abrir_ocorrencia(...) does not exist`.

- [ ] **Step 3: Implementar as três RPCs**

Contagem do limite por `ocorrencia.autor_id` e `criada_em`, sob `pg_advisory_xact_lock(hashtext('denuncia:'||autor))` para evitar corrida. `GRANT EXECUTE` para `authenticated`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1503_denuncia_membro.sql supabase/tests/database/F15_denuncia_membro.test.sql
git commit -m "feat(f15): abrir_ocorrencia e ler_protocolo com limite e sigilo do denunciante"
```

---

### Tarefa F15.4: Tela X20 — denunciar e acompanhar protocolo

**Files:**
- Create: `app/lib/funcionalidades/denuncia/dados/denuncia_repositorio.dart`
- Create: `app/lib/funcionalidades/denuncia/estado/denuncia_providers.dart`
- Create: `app/lib/funcionalidades/denuncia/telas/tela_denuncia.dart`
- Modify: `app/lib/rotas.dart` (rota `/bolao/:id/denuncia`)
- Modify: `app/lib/nucleo/erros.dart` (mensagens dos códigos `relato_curto`, `relato_longo`, `limite_denuncias`, `tipo_invalido`)
- Test: `app/test/funcionalidades/denuncia/tela_denuncia_test.dart`

**Interfaces:**
- Consumes: `chamarRpc` (F00), `abrir_ocorrencia`, `listar_meus_protocolos` (F15.3). Entradas já existentes que abrem a rota: D06, F04, G05 (botões "Algo estranho? Denunciar", "Algo não bate? Avisar", "Denunciar").
- Produces:
  - `class ProtocoloDenuncia { final String protocolo; final String tipo; final String estadoPublico; final DateTime criadaEm; }`
  - `class DenunciaRepositorio { Future<ProtocoloDenuncia> abrir({required String bolaoId, required String tipo, required String relato, required String chave}); Future<List<ProtocoloDenuncia>> meusProtocolos(String bolaoId); }`
  - `final denunciaRepositorioProvider = Provider<DenunciaRepositorio>`; `final meusProtocolosProvider = FutureProvider.family<List<ProtocoloDenuncia>, String>`.
  - `class TelaDenuncia extends ConsumerStatefulWidget { const TelaDenuncia({required this.bolaoId, this.tipoInicial}); }` — `tipoInicial` = `denuncia_troca_pix` quando vem de D06.

- [ ] **Step 1: Escrever o teste que falha**

```dart
testWidgets('envia denúncia e mostra o protocolo', (tester) async {
  final repo = RepositorioFalso(protocolo: 'OC-7K2M-Q9TA');
  await tester.pumpWidget(appDeTeste(overrides: [denunciaRepositorioProvider.overrideWithValue(repo)],
      child: const TelaDenuncia(bolaoId: 'b1', tipoInicial: 'denuncia_troca_pix')));
  expect(find.text('Vai direto para a equipe do Cota Certa. O organizador não é avisado.'), findsOneWidget);
  await tester.enterText(find.byKey(const Key('relato')), 'A chave mudou e o nome não bate.');
  await tester.tap(find.text('Enviar denúncia'));
  await tester.pumpAndSettle();
  expect(find.text('Protocolo OC-7K2M-Q9TA'), findsOneWidget);
  expect(find.text('Recebida'), findsOneWidget);
  expect(repo.ultimaChave, isNotEmpty);
});

testWidgets('relato curto bloqueia o envio', (tester) async {
  // relato 'curto' -> botão desabilitado e texto 'Conte em pelo menos 10 letras.'
});

testWidgets('limite_denuncias mostra a mensagem do código', (tester) async {
  // repo lança ErroApp('limite_denuncias', ...) -> 'Você já enviou muitas denúncias agora. Tente mais tarde.'
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/funcionalidades/denuncia`
Expected: FAIL com `TelaDenuncia` não definida.

- [ ] **Step 3: Implementar repositório, providers e tela**

Tipos no seletor: "Troca de chave Pix" (`denuncia_troca_pix`), "Organizador" (`denuncia_organizador`), "Pagamento" (`denuncia_pagamento`), "Prêmio" (`denuncia_premio`), "Outro" (`denuncia_outro`). Chave de idempotência gerada uma vez por abertura da tela (uuid v4). Abaixo do formulário, lista "Seus protocolos neste bolão" com `estadoPublico`. Sem campo de anexo na 1ª versão.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`.

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/denuncia app/lib/rotas.dart app/lib/nucleo/erros.dart app/test/funcionalidades/denuncia
git commit -m "feat(f15): tela X20 de denuncia com protocolo"
```

---

### Tarefa F15.5: Triagem pela equipe — `triar_ocorrencia`, fila, leitura auditada e Edge `painel_ocorrencias`

**Files:**
- Create: `supabase/migrations/1505_triagem.sql`
- Create: `supabase/functions/painel_ocorrencias/index.ts`, `acoes.ts`
- Test: `supabase/tests/database/F15_triagem.test.sql`, `supabase/functions/painel_ocorrencias/acoes_test.ts`

**Interfaces:**
- Consumes: `interno.exigir_papel_equipe(p_operador_id uuid, p_papel text)` (F02), `interno.exigir_sem_conflito`, `interno.registrar_auditoria_equipe` (F15.1); tabelas de F15.2; padrão da Edge `painel_resultado` (F11.9).
- Produces (RPCs com `EXECUTE` só para `service_role`; o operador vem sempre da Edge):
  - `interno.listar_fila_ocorrencias(p_operador_id uuid, p_estado text default null, p_antes_de timestamptz default null, p_limite int default 50) returns table(id uuid, protocolo text, tipo text, origem text, estado text, prioridade text, bolao_nome text, responsavel_nome_curto text, versao int, criada_em timestamptz)` — papel `triagem`; sem relato; ordena por prioridade (`critica`, `alta`, `normal`) e `criada_em`; omite ocorrências de bolões com conflito de interesse do operador. `p_limite` máximo 100. Audita `fila_lida`.
  - `interno.ler_ocorrencia_equipe(p_operador_id uuid, p_ocorrencia_id uuid, p_motivo text) returns jsonb` — papel `triagem`; exige `exigir_sem_conflito`; `p_motivo` obrigatório (erro `motivo_obrigatorio`); devolve `{protocolo, tipo, estado, versao, relato, dados, decisoes:[{versao, estado_novo, motivo, nota_interna, decidido_em}], bolao:{id, nome, estado}}`; nunca telefone, CPF ou chave Pix. Audita `ocorrencia_lida` antes de devolver.
  - `interno.triar_ocorrencia(p_operador_id uuid, p_ocorrencia_id uuid, p_versao int, p_estado text, p_responsavel_id uuid, p_prioridade text, p_nota_interna text, p_motivo text) returns int` (nova versão). Transições: `recebida → em_triagem | arquivada`; `em_triagem → em_analise | encerrada | arquivada`; `em_analise → encerrada | em_triagem`; `encerrada`/`arquivada` são finais (`transicao_invalida`). Erros: `sem_permissao`, `versao_desatualizada`, `transicao_invalida`, `conflito_interesse`, `responsavel_sem_papel`, `motivo_obrigatorio`. Grava `ocorrencia_decisao` e `auditoria_equipe` `ocorrencia_triada`.
  - Edge `painel_ocorrencias` (JWT verificado), `POST` com `Authorization: Bearer <JWT>`: `{"acao":"listar", "estado"?, "antes_de"?}`, `{"acao":"ler", "ocorrencia_id", "motivo"}`, `{"acao":"triar", "ocorrencia_id", "versao", "estado", "responsavel_id"?, "prioridade", "nota_interna"?, "motivo"}`. `autorizar(cliente, jwt): Promise<{ operadorId: string }>` em `acoes.ts`: `auth.getUser(jwt)`, exige claim `aal = 'aal2'` (senão `403 {"codigo":"mfa_exigido"}`) e papel `triagem` vigente (senão `403 {"codigo":"sem_permissao"}`). O operador vem do JWT, nunca do corpo. Erros das RPCs viram `409 {"codigo": "<codigo_snake>"}`.

- [ ] **Step 1: Escrever os testes que falham**

```sql
begin;
select plan(9);
-- arrange: :gava e :bia com papel triagem; :bia é participante do bolão :b; ocorrência :o em :b, versão 1
select is(interno.triar_ocorrencia(:'gava', :'o', 1, 'em_triagem', :'gava', 'alta', 'olhar extrato', 'abrindo análise'), 2);
select throws_ok($$select interno.triar_ocorrencia(:'gava', :'o', 1, 'em_analise', :'gava', 'alta', null, 'atrasado')$$, 'P0001', 'versao_desatualizada');
select throws_ok($$select interno.triar_ocorrencia(:'gava', :'o', 2, 'recebida', :'gava', 'alta', null, 'voltar')$$, 'P0001', 'transicao_invalida');
select throws_ok($$select interno.ler_ocorrencia_equipe(:'gava', :'o', '')$$, 'P0001', 'motivo_obrigatorio');
select ok((interno.ler_ocorrencia_equipe(:'gava', :'o', 'triagem')->>'relato') is not null, 'equipe lê o relato');
select is((select acao from public.auditoria_equipe order by seq desc limit 1), 'ocorrencia_lida');
select throws_ok($$select interno.ler_ocorrencia_equipe(:'bia', :'o', 'triagem')$$, 'P0001', 'conflito_interesse');
select is((select count(*) from interno.listar_fila_ocorrencias(:'bia') where id = :'o'), 0::bigint, 'fila omite bolão com conflito');
select throws_ok($$select * from interno.listar_fila_ocorrencias(:'zeca')$$, 'P0001', 'sem_permissao');
select * from finish();
rollback;
```

```ts
Deno.test("JWT aal1 responde 403 mfa_exigido", async () => { /* ... */ });
Deno.test("JWT sem papel triagem responde 403 sem_permissao", async () => { /* ... */ });
Deno.test("triar usa o operador do JWT mesmo com operador forjado no corpo", async () => { /* corpo com operador_id de outro -> rpc recebe p_operador_id do JWT */ });
Deno.test("erro versao_desatualizada da RPC vira 409 com o código", async () => { /* ... */ });
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db && deno test supabase/functions/painel_ocorrencias`
Expected: FAIL com `function interno.triar_ocorrencia(...) does not exist` e `Module not found "./acoes.ts"`.

- [ ] **Step 3: Implementar as três RPCs e a Edge**

`select … for update` na linha da `ocorrencia` antes de comparar `versao`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db && deno test supabase/functions/painel_ocorrencias`
Expected: `All tests successful` e `ok | 4 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1505_triagem.sql supabase/tests/database/F15_triagem.test.sql supabase/functions/painel_ocorrencias
git commit -m "feat(f15): triagem de ocorrencias pela Edge painel_ocorrencias com operador do JWT"
```

---

### Tarefa F15.6: Painel interno com MFA e X06 mínima

**Files:**
- Modify: `app/lib/painel/main_painel.dart` (criado na F11.10): rotas `/mfa`, `/ocorrencias`, `/ocorrencias/:id` e redirecionamento por MFA
- Create: `app/lib/painel/mfa/tela_mfa.dart`
- Create: `app/lib/painel/ocorrencias/painel_ocorrencias_repositorio.dart`
- Create: `app/lib/painel/ocorrencias/ocorrencias_providers.dart`
- Create: `app/lib/painel/ocorrencias/tela_x06_fila.dart`, `tela_x06_ocorrencia.dart`
- Test: `app/test/painel/ocorrencias/tela_x06_fila_test.dart`, `app/test/painel/mfa/tela_mfa_test.dart`

**Interfaces:**
- Consumes: `supabaseProvider`, `ErroApp`, `mensagemDoCodigo`, `temaCotaCerta()` (F00); `main_painel.dart` (F11.10); Edge `painel_ocorrencias` (F15.5); Supabase Auth MFA (`auth.mfa.enroll`, `challenge`, `verify`, `getAuthenticatorAssuranceLevel`).
- Produces:
  - Rotas do painel: `/mfa`, `/ocorrencias`, `/ocorrencias/:id`; qualquer rota do painel (inclusive a X09 da F11) redireciona para `/mfa` quando `currentLevel != aal2`.
  - `class ItemFila { final String id, protocolo, tipo, origem, estado, prioridade; final String? bolaoNome, responsavel; final int versao; final DateTime criadaEm; }`
  - `class PainelOcorrenciasRepositorio { Future<List<ItemFila>> fila({String? estado, DateTime? antesDe}); Future<Map<String, dynamic>> ler(String id, String motivo); Future<int> triar({required String id, required int versao, required String estado, String? responsavelId, required String prioridade, String? notaInterna, required String motivo}); }` — chama a Edge `painel_ocorrencias` com `functions.invoke`.
  - `TelaX06Fila`, `TelaX06Ocorrencia` (sem botão de suspender: D-13.18; a tela mostra "Suspensão: pelo SQL com `decidir_suspensao`").
  - Build: `flutter build web -t lib/painel/main_painel.dart --output build/painel` (o mesmo da F11).

- [ ] **Step 1: Escrever os testes que falham**

```dart
testWidgets('fila mostra protocolo, tipo e prioridade sem relato', (tester) async {
  // repo falso com 2 itens: OC-7K2M-Q9TA (critica, registro_nao_declarado) e OC-2B3C-4D5E (normal, denuncia_outro)
  // espera os dois protocolos, o primeiro no topo, e nenhum texto de relato
});
testWidgets('abrir ocorrência pede motivo antes de ler', (tester) async {
  // toque no item -> diálogo 'Por que você está abrindo?' ; sem texto, botão 'Abrir' desabilitado
});
testWidgets('versao_desatualizada recarrega e avisa', (tester) async {
  // triar lança ErroApp('versao_desatualizada') -> 'Outra pessoa mudou esta denúncia. Recarregamos.' e nova leitura
});
testWidgets('sem aal2 redireciona para /mfa', (tester) async { /* ... */ });
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/painel`
Expected: FAIL com `TelaX06Fila` não definida.

- [ ] **Step 3: Implementar painel, MFA e X06 mínima**

Tela de MFA: se não há fator TOTP, `enroll` e mostra o QR; depois `challenge` + `verify` com código de 6 dígitos. Ações da X06: assumir (responsável = eu), mudar estado conforme as transições de F15.5, prioridade, nota interna, motivo obrigatório.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test && flutter build web -t lib/painel/main_painel.dart --output build/painel`
Expected: `No issues found!`, `All tests passed!` e `✓ Built build/painel`.

- [ ] **Step 5: Commit**

```bash
git add app/lib/painel app/test/painel
git commit -m "feat(f15): painel interno com MFA e fila X06 minima"
```

---

### Tarefa F15.7: Suspensão — tabela `suspensao` e `decidir_suspensao` pelo SQL

**Files:**
- Create: `supabase/migrations/1507_suspensao.sql`
- Test: `supabase/tests/database/F15_suspensao.test.sql`

**Interfaces:**
- Consumes: `operador_sql('moderacao')`, `interno.exigir_sem_conflito`, `interno.registrar_auditoria_equipe` (F15.1); `ocorrencia` (F15.2); `travar_bolao`, `registrar_evento` (F02); `interno.enfileirar_aviso` (F14.1).
- Produces:
  - Tabela `public.suspensao(id uuid pk, ocorrencia_id uuid not null, alvo_tipo text check (alvo_tipo in ('bolao','organizador')), alvo_id uuid, acoes_bloqueadas text[] not null, motivo text not null, autor_id uuid, vigente_desde timestamptz, vigente_ate timestamptz null, revogada_em timestamptz null, revogada_por uuid null, motivo_revogacao text null)`.
  - Ações válidas (L-68): bolão `{'convite','reserva'}` (padrão) e opcional `'publicar_convite'`; organizador `{'criar_bolao','publicar_bolao'}` (padrão). Qualquer outro valor: erro `acao_invalida`. Nunca bloqueáveis (erro `acao_protegida`): `conciliar`, `finalizar_conciliacao`, `selar`, `registrar_devolucao`, `concluir_registro`, `declarar_repasse`, `confirmar_recebimento`, `leitura`.
  - `public.decidir_suspensao(p_protocolo text, p_alvo_tipo text, p_alvo_id uuid, p_decisao text, p_acoes_bloqueadas text[], p_motivo text, p_vigente_ate timestamptz default null) returns uuid` — `p_decisao in ('aplicar','revogar')`. `EXECUTE` **só** para `cota_equipe` (não `authenticated`: D-13.18). Erros: `sem_permissao`, `conflito_interesse`, `protocolo_inexistente`, `motivo_obrigatorio`, `ja_suspenso` (aplicar com suspensão ativa do mesmo alvo), `nao_suspenso` (revogar sem ativa), `acao_invalida`, `acao_protegida`. Alvo bolão: trava a linha com `travar_bolao` e grava na cadeia do bolão `suspensao_aplicada` / `suspensao_revogada` com `dados_publicaveis = {"acoes": [...]}` (sem motivo). Sempre grava `auditoria_equipe` com o motivo. Avisa o afetado (organizador do bolão ou o próprio organizador) por `interno.enfileirar_aviso(organizador, 'suspensao_aplicada' | 'suspensao_revogada', bolao_id, 'suspensao:<id>:aplicada' | 'suspensao:<id>:revogada', jsonb_build_object('protocolo', p_protocolo))`, sem o motivo restrito; os dois tipos entram em `modelo_aviso` nesta migração com o texto "A equipe do Cota Certa pausou … Para pedir revisão, responda pelo protocolo {protocolo}".
  - `public.suspensao_ativa(p_alvo_tipo text, p_alvo_id uuid, p_acao text) returns boolean` — `revogada_em is null and now() >= vigente_desde and (vigente_ate is null or now() < vigente_ate) and p_acao = any(acoes_bloqueadas)`.
  - A aplicação da suspensão nas RPCs fica para a F15.8 (corpo do gancho da F02).

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
\ir _apoio/F15_cenarios.psql
select plan(10);
-- arrange: :gava com 'moderacao', login eq_gava; bolão :b (organizador :carlos), ocorrência protocolo :p
set local role eq_gava;  -- session_user simulado: usar set session authorization eq_gava no teste
select isnt(public.decidir_suspensao(:'p','bolao',:'b','aplicar', array['convite','reserva'], 'Golpe relatado por 3 pessoas'), null);
select ok(public.suspensao_ativa('bolao', :'b', 'reserva'));
select ok(not public.suspensao_ativa('bolao', :'b', 'selar'));
select throws_ok($$select public.decidir_suspensao(:'p','bolao',:'b','aplicar', array['reserva'], 'de novo')$$, 'P0001', 'ja_suspenso');
select throws_ok($$select public.decidir_suspensao(:'p','bolao',:'b','aplicar', array['selar'], 'x')$$, 'P0001', 'acao_protegida');
select ok(public.suspensao_ativa('bolao', :'b', 'convite'), 'convite também bloqueado');
reset session authorization;
select is((select tipo from public.evento_auditoria where bolao_id = :'b' order by seq desc limit 1), 'suspensao_aplicada');
select ok((select dados_publicaveis::text from public.evento_auditoria where bolao_id = :'b' order by seq desc limit 1) not like '%Golpe%', 'motivo fora da cadeia pública');
select is((select count(*) from public.notificacao where destinatario_id = :'carlos' and tipo = 'suspensao_aplicada'), 1::bigint);
-- authenticated não pode chamar
set local role authenticated;
select throws_ok($$select public.decidir_suspensao(:'p','bolao',:'b','revogar', null, 'x')$$, '42501', null, 'só pelo SQL');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.decidir_suspensao(...) does not exist`.

- [ ] **Step 3: Implementar `1507_suspensao.sql`**

Revogar: preenche `revogada_em`, `revogada_por`, `motivo_revogacao`; nunca apaga linha (histórico preservado). RLS ligado em `suspensao` sem leitura direta pelo cliente.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1507_suspensao.sql supabase/tests/database/F15_suspensao.test.sql
git commit -m "feat(f15): decidir_suspensao pelo SQL, auditada, com matriz da L-68"
```

---

### Tarefa F15.8: Corpo do gancho `interno.exigir_sem_suspensao` e mensagem de bolão pausado

Reconciliação (item 9): a F02 cria o gancho vazio `interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid) returns void`, e F04, F05 e F06 já o chamam em `criar_bolao`, `publicar_bolao`, `reservar_cotas`/`reservar_presencial`, `entrar_fila`/`aceitar_oferta_vaga`. Esta tarefa **só substitui o corpo do gancho**; não redefine nenhuma RPC de outra fase.

**Files:**
- Create: `supabase/migrations/1508_gancho_suspensao.sql`
- Modify: `app/lib/nucleo/erros.dart` (`bolao_suspenso`, `organizador_suspenso`)
- Test: `supabase/tests/database/F15_guardas_suspensao.test.sql`, `app/test/nucleo/erros_suspensao_test.dart`

**Interfaces:**
- Consumes: gancho `interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid)` (F02, mesma assinatura); `public.suspensao_ativa` (F15.7); RPCs que já chamam o gancho (F04, F05, F06) só nos testes.
- Produces:
  - `create or replace function interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid) returns void` (mesma assinatura, `security definer`, `set search_path = ''`). Ação deduzida do contexto, sem parâmetro novo:
    - `p_bolao_id is null` (criar bolão) → `organizador_suspenso` se `public.suspensao_ativa('organizador', p_perfil_id, 'criar_bolao')`;
    - bolão em `rascunho` (publicar) → `organizador_suspenso` se `public.suspensao_ativa('organizador', <organizador do bolão>, 'publicar_bolao')`;
    - bolão em `aberto` (reservar, entrar na fila, aceitar vaga) → `bolao_suspenso` se `public.suspensao_ativa('bolao', p_bolao_id, 'reserva')`;
    - qualquer outro estado → nada (obrigações seguem: conciliação, finalizar conciliação, selo, devolução, registro, repasses — L-68).
  - Mensagens no app: `bolao_suspenso` → "Este bolão está pausado pela equipe do Cota Certa."; `organizador_suspenso` → "Sua conta de organizador está pausada pela equipe do Cota Certa. Responda pelo protocolo para pedir revisão."

- [ ] **Step 1: Escrever os testes que falham**

```sql
begin;
\ir _apoio/F15_cenarios.psql
select plan(8);
-- arrange: bolão :b 'aberto' de :carlos com suspensão ativa de 'convite','reserva'; bolão :bf 'fechado' (dentro das 2 h) com a mesma suspensão; :carlos com suspensão de organizador 'criar_bolao','publicar_bolao'; rascunho :rascunho de :carlos
select throws_ok($$select interno.exigir_sem_suspensao(:'bruno', :'b')$$, 'P0001', 'bolao_suspenso');
select throws_ok($$select interno.exigir_sem_suspensao(:'carlos', null)$$, 'P0001', 'organizador_suspenso');
select throws_ok($$select interno.exigir_sem_suspensao(:'carlos', :'rascunho')$$, 'P0001', 'organizador_suspenso');
select lives_ok($$select interno.exigir_sem_suspensao(:'carlos', :'bf')$$, 'bolão fechado: obrigações seguem (L-68)');
-- pelas RPCs reais, que já chamam o gancho (parâmetros exatos das fases donas)
select throws_ok($$select * from public.reservar_cotas(...)$$, 'P0001', 'bolao_suspenso');
select lives_ok($$select * from public.conciliar_pagamentos_manuais(...)$$, 'conciliação segue (L-68)');
select lives_ok($$select interno.finalizar_conciliacao(:'bf')$$, 'relógio do fechamento mantido');
-- revogada: volta a funcionar
select lives_ok($$select interno.exigir_sem_suspensao(:'bruno', :'b_revogado')$$);
select * from finish();
rollback;
```

Os `...` são os parâmetros exatos das assinaturas das fases donas (F05, F06); copiar do Interfaces delas.

```dart
test('bolao_suspenso tem mensagem de bolão pausado', () {
  expect(mensagemDoCodigo('bolao_suspenso'), 'Este bolão está pausado pela equipe do Cota Certa.');
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL em `interno.exigir_sem_suspensao(:'bruno', :'b')` sem erro (`threw nothing`), porque o gancho da F02 ainda é vazio.

- [ ] **Step 3: Substituir o corpo do gancho e as mensagens**

Só `create or replace` de `interno.exigir_sem_suspensao` com a mesma assinatura; nenhuma outra função de outra fase muda. `revoke execute ... from public, anon, authenticated`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db && cd app && flutter analyze && flutter test`
Expected: `All tests successful`, `No issues found!` e `All tests passed!`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1508_gancho_suspensao.sql supabase/tests/database/F15_guardas_suspensao.test.sql app/lib/nucleo/erros.dart app/test/nucleo/erros_suspensao_test.dart
git commit -m "feat(f15): corpo do gancho de suspensao; obrigacoes seguem"
```

---

### Tarefa F15.9: `propor_configuracao` pelo SQL com validação

**Files:**
- Create: `supabase/migrations/1509_propor_configuracao.sql`
- Test: `supabase/tests/database/F15_propor_configuracao.test.sql`

**Interfaces:**
- Consumes: `config_loteria` (F02, colunas do 01 §2), `operador_sql('configuracao')`, `interno.registrar_auditoria_equipe` (F15.1).
- Produces:
  - Tabela `public.config_proposta(id uuid pk, modalidade text, versao_base int, alteracoes jsonb, resultante jsonb, vigente_desde timestamptz, motivo text, sensivel bool, autor_id uuid, estado text check (estado in ('proposta','publicada','descartada')), criada_em, publicada_em null, publicada_por null, config_id null)`.
  - `public.propor_configuracao(p_modalidade text, p_versao_base int, p_alteracoes jsonb, p_vigente_desde timestamptz, p_motivo text) returns uuid` — `EXECUTE` só `cota_equipe`. Monta `resultante = to_jsonb(linha base) || p_alteracoes` (genérico: colunas novas de outras fases entram sem mudar esta função; interruptores ficam em `flags` (F02), substituído inteiro pelo objeto enviado; `politicas_prazo` é mesclado chave a chave (`base.politicas_prazo || alteracoes.politicas_prazo`), para uma proposta mudar um prazo sem reenviar os outros; chave desconhecida dá `campo_desconhecido`; `id`, `versao`, `vigencia`, `modalidade` não podem ser alterados: `campo_protegido`). Erros: `versao_desatualizada` (base ≠ maior versão), `motivo_obrigatorio`, `vigencia_no_passado` (`p_vigente_desde < now()`), e os de validação abaixo. `sensivel = true` quando altera `aliquota_ir_bp`, `preco_base_ct`, `faixas`, `politicas_prazo` ou `flags` (L-69; inclui `passe_ligado` e `abacatepay_beta`). Audita `configuracao_proposta` com a lista das chaves alteradas (não os valores).
  - `public.validar_config(p_cfg jsonb) returns void` — converte `p_cfg` em `public.config_loteria` (`jsonb_populate_record`) e chama `interno.validar_config` da F02 (mesmas regras D-13.2, D-13.20 e 04 §3; mesmas chaves de `politicas_prazo` do seed da F02, inclusive `aviso_registro_desde`, `alerta_equipe_registro`, `limite_registro`, `prazo_repasse_dias` e `encerrar_sem_recebi_dias` — reconciliação, item 31); acrescenta `faixas` com `acertos` distintos entre 4 e 6. Traduz o `detail` de `config_invalida` para os erros da equipe: `valor_invalido`, `aliquota_invalida`, `prazo_incoerente`, `faixas_invalidas`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(8);
-- arrange: config Virada 2026 versão 1 do seed; :gava com 'configuracao' via login eq_gava
select isnt(public.propor_configuracao('megasena', 1, '{"aliquota_ir_bp": 3000}', now() + interval '1 hour', 'Teste'), null);
select ok((select sensivel from public.config_proposta order by criada_em desc limit 1), 'IR é sensível');
select throws_ok($$select public.propor_configuracao('megasena', 0, '{}', now() + interval '1 hour', 'x')$$, 'P0001', 'versao_desatualizada');
select throws_ok($$select public.propor_configuracao('megasena', 1, '{"aliquota_ir_bp": 10001}', now() + interval '1 hour', 'x')$$, 'P0001', 'aliquota_invalida');
select throws_ok($$select public.propor_configuracao('megasena', 1, '{"politicas_prazo": {"limite_registro": "2026-12-31T14:00:00-03:00"}}', now() + interval '1 hour', 'x')$$, 'P0001', 'prazo_incoerente');
select throws_ok($$select public.propor_configuracao('megasena', 1, '{"versao": 9}', now() + interval '1 hour', 'x')$$, 'P0001', 'campo_protegido');
select throws_ok($$select public.propor_configuracao('megasena', 1, '{"nao_existe": 1}', now() + interval '1 hour', 'x')$$, 'P0001', 'campo_desconhecido');
select is((select count(*) from public.config_loteria where modalidade = 'megasena'), 1::bigint, 'propor não altera config_loteria');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.propor_configuracao(...) does not exist`.

- [ ] **Step 3: Implementar `validar_config`, `config_proposta` e `propor_configuracao`**

Testar também `selo_apos_fechamento = "13:00:00"` com `fechamento_maximo` 30/12 20:00 → selo 31/12 09:00, depois de `abertura_lotericas` (08:00) → `prazo_incoerente` (D-13.20).

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1509_propor_configuracao.sql supabase/tests/database/F15_propor_configuracao.test.sql
git commit -m "feat(f15): propor_configuracao com validacao de prazos, IR e faixas"
```

---

### Tarefa F15.10: `publicar_configuracao` com revisão por outro operador

**Files:**
- Create: `supabase/migrations/1510_publicar_configuracao.sql`
- Modify: `supabase/equipe/README.md` (seção "Mudar a configuração")
- Test: `supabase/tests/database/F15_publicar_configuracao.test.sql`

**Interfaces:**
- Consumes: `config_proposta`, `validar_config` (F15.9); `config_vigente(p_bolao_id)` (F02).
- Produces:
  - `public.publicar_configuracao(p_proposta_id uuid, p_motivo text) returns uuid` (id da nova linha de `config_loteria`) — `EXECUTE` só `cota_equipe`. Sob `pg_advisory_xact_lock(hashtext('config:'||modalidade))`: revalida `versao_base` = maior versão (senão `versao_desatualizada`), revalida com `validar_config`, exige `estado = 'proposta'` (`proposta_ja_publicada`), e se `sensivel` exige publicador ≠ autor (`revisao_exige_outro_operador`, L-69). Insere nova linha em `config_loteria` com `versao = base + 1` e `vigencia = tstzrange(vigente_desde, null)`. Nenhum `UPDATE` em linhas existentes. Audita `configuracao_publicada`.
  - Regra de vigência usada por `config_vigente` para rascunho (precisa ser a da F02; se não for, redefinir aqui): maior `versao` com `lower(vigencia) <= now()`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(7);
-- arrange: :gava e :bia com 'configuracao'; bolão :aberto (config_versao_id = v1) e :rascunho
-- :gava propõe IR 2900 (sensível) com vigente_desde = now()
select throws_ok($$select public.publicar_configuracao(:'prop', 'ok')$$, 'P0001', 'revisao_exige_outro_operador'); -- como :gava
-- como :bia
select isnt(public.publicar_configuracao(:'prop', 'revisado'), null);
select is((select max(versao) from public.config_loteria where modalidade = 'megasena'), 2);
select is((public.config_vigente(:'aberto')).versao, 1, 'publicado mantém a versão congelada (D-13.10)');
select is((public.config_vigente(:'rascunho')).versao, 2, 'rascunho vê a vigente');
select throws_ok($$select public.publicar_configuracao(:'prop', 'de novo')$$, 'P0001', 'proposta_ja_publicada');
-- concorrência: segunda proposta com base 1 já é velha
select throws_ok($$select public.publicar_configuracao(:'prop_base1', 'x')$$, 'P0001', 'versao_desatualizada');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.publicar_configuracao(...) does not exist`.

- [ ] **Step 3: Implementar `publicar_configuracao`**

Runbook: exemplo de sessão `psql` com `begin; select public.propor_configuracao(...); commit;` e a publicação pelo segundo operador. Reverter erro de configuração = nova proposta com os valores antigos.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1510_publicar_configuracao.sql supabase/tests/database/F15_publicar_configuracao.test.sql supabase/equipe/README.md
git commit -m "feat(f15): publicar_configuracao atomica, sem update, com revisao por outro operador"
```

---

### Tarefa F15.11: Exportação de dados do titular por suporte

**Files:**
- Create: `supabase/migrations/1511_exportacao_suporte.sql`
- Create: `supabase/equipe/exportar_titular.sh` (bash: `psql` → JSON → ZIP cifrado com senha gerada; nada gravado no repositório)
- Test: `supabase/tests/database/F15_exportacao.test.sql`

**Interfaces:**
- Consumes: `operador_sql('privacidade')`, `interno.registrar_auditoria_equipe` (F15.1); `ocorrencia` tipo `privacidade_exportacao` (F15.2); tabelas de F02–F12 e F03 (`aceite_conta`, `pedido_privacidade`).
- Produces:
  - `interno.exportar_dados_titular(p_protocolo text, p_perfil_id uuid) returns jsonb` — `EXECUTE` só `cota_equipe`. Exige ocorrência `privacidade_exportacao` não encerrada com esse protocolo (`protocolo_inexistente`). Devolve `{gerado_em, perfil:{nome, nome_curto, verificado_em}, aceites:[...], boloes:[{bolao_id, nome, papel, cotas:[{numero, estado, valor_ct}], pagamentos:[...], ajustes:[...], premios:[...]}], protocolos:[...]}`. Terceiros mascarados: outros participantes só por `nome_curto`; nunca telefone, CPF, chave Pix ou comprovante de terceiros; chave Pix do próprio titular mascarada. Audita `exportacao_gerada` (sem conteúdo).
  - Script: `exportar_titular.sh <protocolo> <perfil_id>` gera `export-<protocolo>.zip` com senha impressa uma vez no terminal; o runbook manda entregar por canal verificado, registrar prazo de 15 dias e apagar o arquivo em 7 dias (L-67).

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
select plan(5);
-- arrange: :bruno com 2 cotas pagas no bolão :b de :carlos; :maria outra participante; ocorrência :p tipo privacidade_exportacao
select ok(jsonb_array_length(interno.exportar_dados_titular(:'p', :'bruno')->'boloes') = 1);
select is(jsonb_array_length(interno.exportar_dados_titular(:'p', :'bruno')->'boloes'->0->'cotas'), 2);
select ok(interno.exportar_dados_titular(:'p', :'bruno')::text !~ :'telefone_maria', 'sem telefone de terceiros');
select throws_ok($$select interno.exportar_dados_titular('OC-0000-0000', :'bruno')$$, 'P0001', 'protocolo_inexistente');
select is((select acao from public.auditoria_equipe order by seq desc limit 1), 'exportacao_gerada');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function interno.exportar_dados_titular(...) does not exist`.

- [ ] **Step 3: Implementar a função e o script**

O script lê a conexão de `PGSERVICE` (arquivo `~/.pg_service.conf` da máquina do operador, fora do repositório) e usa `zip -e` ou `7z -p`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1511_exportacao_suporte.sql supabase/equipe/exportar_titular.sh supabase/tests/database/F15_exportacao.test.sql
git commit -m "feat(f15): exportacao de dados do titular por suporte, mascarada e auditada"
```

---

### Tarefa F15.12: Execução da exclusão de conta (`executar_exclusao`)

**Pular esta tarefa se o plano F03 já entregar `executar_exclusao` e `desvincular_titular`.** Nesse caso, só acrescentar ao teste da F03 o caso de borda "cadeia continua verificável" desta tarefa.

**Files:**
- Create: `supabase/migrations/1512_executar_exclusao.sql`
- Create: `supabase/functions/executar_exclusao/index.ts`
- Create: `supabase/functions/executar_exclusao/index_test.ts`
- Test: `supabase/tests/database/F15_exclusao.test.sql`

**Interfaces:**
- Consumes: `pedido_privacidade` e `solicitar_exclusao` (F03); `consultar_impedimentos_exclusao` (F03); `registrar_evento` (F02); Storage (F10); Auth Admin API (`auth.admin.deleteUser`) com `service_role` dos secrets.
- Produces:
  - Tabela `public.pedido_privacidade_fase(pedido_id uuid, fase text check (fase in ('reservas','convites','dados_privados','storage','auth','concluido')), tentativa int, estado text check (estado in ('pendente','feito','erro','agendado')), agendado_para timestamptz null, motivo text null, atualizado_em)`.
  - `interno.desvincular_titular(p_pedido_id uuid) returns jsonb` — sob locks dos bolões do titular (ordem por `bolao_id`): revalida pendências; expira reservas sem pagamento e sem conciliação pendente; revoga convites pessoais e `verificacao_cota`; apaga `participante_privado` (nome completo, contato, chave, CPF), `perfil.nome`, foto; troca `participante.nome_curto` por `Participante removido` **onde não houver obrigação aberta**; com obrigação aberta (cota paga em bolão não encerrado, devolução, rateio ou repasse pendente, ou organizador de bolão em andamento), marca a fase `agendado` com `agendado_para` = data prevista do fim da obrigação. Não toca `evento_auditoria`, `lista_jogos`, `jogo`, `cota`, `pagamento`, `ajuste_cota`, `premio_*`. Grava `exclusao_executada` (evento privado) e devolve `{fases:[...], retido:[categorias]}`.
  - Edge `executar_exclusao` (service): `POST {pedido_id}` ou lote dos pedidos `confirmado`/`agendado` vencidos; chama `desvincular_titular`, apaga objetos do Storage do titular (fotos de perfil, exportações), e só quando nenhuma fase está `agendado` chama `auth.admin.deleteUser`. Falha numa fase deixa `erro` para nova tentativa; o que já foi apagado continua apagado.
  - Job pg_cron `executar_exclusoes` diário às 03:00 (`America/Sao_Paulo`), chamando a Edge via `pg_net` com token lido do Vault.

- [ ] **Step 1: Escrever os testes que falham**

```sql
begin;
select plan(6);
-- arrange: :bruno com reserva sem pagamento em :b1 (aberto) e cota paga em :b2 (rateado, repasse pendente); pedido :ped confirmado
select lives_ok($$select interno.desvincular_titular(:'ped')$$);
select is((select estado from public.reserva where id = :'reserva_b1'), 'expirada');
select is((select count(*) from public.participante_privado where participante_id = :'part_b1'), 0::bigint, 'dados privados sem pendência apagados');
select is((select estado from public.pedido_privacidade_fase where pedido_id = :'ped' and fase = 'dados_privados'), 'agendado', 'b2 com repasse pendente fica agendado');
select ok((select agendado_para from public.pedido_privacidade_fase where pedido_id = :'ped' and fase = 'dados_privados') is not null, 'data visível');
-- cadeia intacta: recomputar hash de cada evento de :b2
select ok(public.verificar_cadeia(:'b2'), 'cadeia do bolão verificável byte a byte');
select * from finish();
rollback;
```

`public.verificar_cadeia(p_bolao_id uuid) returns boolean` é da F02; se não existir, recomputar no teste com a fórmula da F02 (reconciliação, item 4): `digest(hash_anterior || interno.evento_canonico(evento), 'sha256')`.

```ts
Deno.test("não apaga do Auth enquanto houver fase agendada", async () => {
  const auth = new AuthFalso();
  await executar({ pedidoId: "p1" }, { rpc: rpcFalsa({ fases: [{ fase: "dados_privados", estado: "agendado" }] }), auth, storage: new StorageFalso() });
  assertEquals(auth.excluidos, []);
});
Deno.test("falha no Storage deixa fase em erro e não chama Auth", async () => { /* ... */ });
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db && deno test supabase/functions/executar_exclusao`
Expected: FAIL com `function interno.desvincular_titular(uuid) does not exist` e módulo `index.ts` sem `executar`.

- [ ] **Step 3: Implementar**

`export async function executar(entrada: { pedidoId?: string }, deps: DepsExclusao): Promise<ResultadoExclusao>` em `index.ts`; o `Deno.serve` só injeta dependências reais. Função publicada com verificação de JWT ligada e aceitando só `service_role`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db && deno test supabase/functions/executar_exclusao`
Expected: `All tests successful` e `ok | 2 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1512_executar_exclusao.sql supabase/functions/executar_exclusao supabase/tests/database/F15_exclusao.test.sql
git commit -m "feat(f15): executar_exclusao por fases, agendando o que tem obrigacao aberta"
```

---

### Tarefa F15.13: X15 completa mínima — devoluções de todas as origens

**Files:**
- Modify: `app/lib/funcionalidades/devolucoes/telas/tela_devolucoes.dart` (criada na F08) ou Create se não existir
- Modify: `app/lib/funcionalidades/carteira/telas/` (F02 / bilhete: seção "Sua devolução")
- Test: `supabase/tests/database/F15_devolucoes_origens.test.sql`, `app/test/funcionalidades/devolucoes/tela_devolucoes_test.dart`

**Interfaces:**
- Consumes: `registrar_devolucao`, `ler_devolucoes` (F08); `ajuste_cota.tipo` das origens: desistência (F06), fora do prazo D-01 e verificação D-13.11 (F08), cancelamento D-13.3 (F08), proporcional D-05 (F09).
- Produces: nenhum nome novo de backend. Na tela, agrupamento por origem com os rótulos "Ficou de fora no fechamento", "Pix achado na verificação", "Cancelamento", "Jogos não registrados", "Desistência"; titular vê só as próprias parcelas; grupo vê total devido e total devolvido.

- [ ] **Step 1: Escrever os testes que falham**

```sql
-- arrange: um ajuste de cada origem no bolão :b
select is((select count(distinct tipo) from public.ler_devolucoes(:'b')), 5::bigint, 'todas as origens aparecem para o organizador');
-- como titular :bruno: só as próprias linhas
select ok((select bool_and(titular_id = :'bruno') from public.ler_devolucoes(:'b')));
select throws_ok($$select public.registrar_devolucao(:'aj_cancel', 999999, null, 'k9')$$, 'P0001', 'valor_acima_do_devido');
```

```dart
testWidgets('X15 agrupa por origem e mostra o total', (tester) async {
  // 5 ajustes falsos -> 5 cabeçalhos de origem e 'Total devido R$ 150,00 · devolvido R$ 50,00'
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db && cd app && flutter test test/funcionalidades/devolucoes`
Expected: FAIL onde alguma origem não aparece (ajuste da F09 fora de `ler_devolucoes`) ou na tela sem agrupamento.

- [ ] **Step 3: Ajustar `ler_devolucoes` (só se faltar origem) e a tela**

Se `ler_devolucoes` da F08 filtra tipos, redefinir em `supabase/migrations/1513_devolucoes_origens.sql` incluindo todos os tipos de devolução de `ajuste_cota`.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db && cd app && flutter analyze && flutter test`
Expected: `All tests successful`, `No issues found!`, `All tests passed!`.

- [ ] **Step 5: Commit**

```bash
git add supabase/ app/
git commit -m "feat(f15): X15 minima com devolucoes de todas as origens"
```

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful`, incluindo `F15_equipe`, `F15_ocorrencia`, `F15_denuncia_membro`, `F15_triagem`, `F15_suspensao`, `F15_guardas_suspensao`, `F15_propor_configuracao`, `F15_publicar_configuracao`, `F15_exportacao`, `F15_exclusao`, `F15_devolucoes_origens`.
- `deno test supabase/functions/executar_exclusao` → `0 failed`.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`.
- `flutter build web -t lib/painel/main_painel.dart --output build/painel` → build sem erro.
- Verificação manual no banco local: `\df+ public.decidir_suspensao` mostra `EXECUTE` só para `cota_equipe`; `select count(*) from public.auditoria_equipe` cresce a cada ação do roteiro do runbook.

## Riscos e pontos de atenção

- **Ordem (reconciliação):** `equipe_papel`, `cota_equipe`, `interno.eh_equipe()`, `interno.exigir_papel_equipe(p_papel text)` e o gancho de suspensão são da F02. F15.1 e F15.2 rodam logo após a F02 e a F14.1, antes da F03; F09, F11 e F12 já encontram `ocorrencia` e `abrir_ocorrencia_sistema`.
- **Check de `papel` da F02:** a F15 precisa de `privacidade` e `configuracao` na lista; se faltar, o ajuste é na F02 (dona da tabela), não aqui.
- **Gancho sem ação explícita (F15.8):** o gancho deduz a ação pelo estado do bolão. Se F04, F05 ou F06 passarem a chamá-lo em outro ponto (ex.: `informar_pagamento`), conferir que o estado do bolão leva à regra certa; obrigações nunca são bloqueadas fora de `aberto`. O bloqueio de `convite` não muda a leitura do convite (`obter_convite` é da F05); a pausa aparece na reserva e na fila com a mensagem de `bolao_suspenso`.
- **Revisão por outro operador (L-69):** com uma só pessoa na equipe, mudanças sensíveis não publicam. Antes de 10/12, garantir dois logins de equipe com `configuracao`.
- **Logins de banco no Supabase Pro:** conexão pelo pooler exige o usuário no formato `eq_nome.<project-ref>`; senha só no `\password`, nunca em arquivo. Conferir que `session_user` chega com o nome do login pelo pooler em modo sessão (no modo transação pode não chegar; usar a porta de sessão 5432).
- **MFA no painel:** o projeto precisa do MFA TOTP habilitado no Auth (F17). Sem ele, o painel não abre.
- **Exportação e exclusão são regras provisórias (D-14.5):** prazos de 15/30/7 dias e categorias retidas a confirmar com o advogado (checklist da F17).
