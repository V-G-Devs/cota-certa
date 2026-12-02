# F09 — Registro na lotérica: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** dar ao organizador a folha da lotérica (volante, digitação e PDF) para registrar os jogos selados, marcar e corrigir cada jogo, declarar os não registrados com devolução proporcional antes do sorteio e concluir o registro; marcar "registro não declarado" quando nada foi feito até o sorteio.

**Depende de:** F08 (lista selada, `cota_elegivel`, `interno.tem_aposta_registrada`, `ler_lista_selada`, cenários de teste `_apoio/F08_cenarios.psql`), F06 (`ajuste_cota`, `registrar_devolucao`), F02 (helpers, auditoria, apoio de teste `testes`), F14.1 (`interno.enfileirar_aviso`, `interno.enfileirar_aviso_membros`), F15.1–F15.2 (`interno.abrir_ocorrencia_sistema`, executadas cedo).

**Entrega:** tabela `registro_jogo`; RPCs `ler_folha_registro`, `marcar_registro_jogo`, `corrigir_registro_jogo`, `concluir_registro`; internas `interno.distribuir_maior_resto`, `interno.marcar_registro_nao_declarado`, `interno.alertar_registro_pendente`, `interno.exigir_registro_declarado`; Edge `gerar_folha_pdf`; jobs pg_cron dos alertas de 31/12 e do sorteio; telas E04, E05, E06 e X17, com folha guardada no navegador e fila de marcações.

**Decisões aplicadas:** D-05 (declarar não registrados; prêmio só dos registrados; devolução proporcional antes do sorteio), D-13.3 (zero registrados: cancelamento), D-13.4 (aviso ao organizador desde 31/12 12:00 e alerta à equipe; `registro_nao_declarado_em`), D-15 (horários de 31/12 pela configuração: alerta à equipe 15:00, limite do registro = encerramento das apostas, 17:00), D-13.5 (maior resto, desempate pelo número da cota), D-13.9 (PDF plano B; "Abra a folha antes de sair de casa"), D-13.22 (co-organizador só lê E04–E06 e baixa o PDF), D-14.1 (correção do registro até o sorteio, com prova; L-37 valor pago).

**Telas:** E04 (`/bolao/:id/registro/volante`), E05 (`/bolao/:id/registro/digitacao`), E06 (`/bolao/:id/registro/pdf`), X17 (`/bolao/:id/registro/nao-registrados`).

**Architecture:** o registro é uma série de versões por jogo em `registro_jogo` (nunca se edita uma versão). `concluir_registro` valida a partição completa dos jogos selados e, na mesma transação, calcula a devolução proporcional com `interno.distribuir_maior_resto` (SQL, conferido pelo vetor de ouro `maior_resto` do F01) e grava os `ajuste_cota`. O app guarda a folha e uma fila de marcações no navegador; a Edge `gerar_folha_pdf` lê a folha com o JWT do próprio usuário (a RPC decide o acesso) e devolve o PDF A4.

**Tech Stack:** Postgres (pgTAP, pg_cron), Deno 2 (`npm:pdf-lib`, `npm:qrcode`), Flutter Web (`shared_preferences`, `wakelock_plus`, `flutter_tts`, `url_launcher`).

**Spec:** `01-backend.md` §2 (`registro_jogo`), §3 (`concluir_registro`, `marcar_registro_nao_declarado`), §4 (linha da folha), §6 ("Lembrar registro", "Bolão parado em montado"), §8.1 (registro parcial); `02-frontend.md` E04, E05, E06, X17; `03-passo-a-passo.md` Etapa 8; `04-fluxos-de-apoio.md` fluxo 5, passos 6–7.

## Global Constraints

Valem as do plano mestre. Nesta fase, em especial:

- Sorteio da Mega da Virada 2026 em **31/12/2026** (seed de desenvolvimento: 31/12 20:00, concurso número 0; horário e número confirmados na F17). Nunca 01/01. Lotéricas abrem 31/12 08:00 (`politicas_prazo->>'abertura_lotericas'`).
- Prazo do servidor para marcar, corrigir e concluir: antes de `concurso.sorteio_previsto_em` (`interno.agora()`). O horário limite do registro mostrado nas telas é `least(politicas_prazo->>'limite_registro', concurso.encerra_apostas_em)` (D-15: padrão 31/12 17:00, o encerramento das apostas); tem de ficar antes do sorteio. Onde D-05 e D-13.4 citam um horário fixo na noite de 31/12, vale "no limite configurado" (D-15).
- Funções `security definer` com `set search_path = ''` e todos os objetos qualificados (`public.`, `interno.`, `extensions.`). RPCs chamáveis pelo app levam o comentário `rpc:autenticado`; funções `interno.*` não têm `EXECUTE` para o cliente.
- Volantes: jogos por volante lidos de `config_vigente(p_bolao_id).limites_canal->'loterica'->>'jogos_por_volante'` (nunca fixo no código; 3 na fábrica de testes).
- Só o organizador marca, corrige, declara e conclui. O co-organizador (`coorganizador`) só lê `ler_folha_registro` e baixa o PDF. Participante não lê a folha.
- Devolução proporcional sobre o custo em centavos dos jogos declarados não registrados, distribuída pelo peso das cotas elegíveis com maior resto, desempate pelo número da cota crescente, soma exata (D-13.5).
- Avisos a pessoas só por `interno.enfileirar_aviso(...)` / `interno.enfileirar_aviso_membros(...)` (F14.1), na mesma transação e depois de `public.registrar_evento`; nunca `insert` direto em `notificacao`. Tipos usados: `jogo_corrigido`, `registro_concluido`, `jogos_nao_registrados`, `registro_pendente` (catálogo da F14).
- Ocorrências à equipe só por `interno.abrir_ocorrencia_sistema(p_bolao_id, p_tipo, p_prioridade, p_dados)` (F15.1–F15.2, executadas cedo): `alerta_montado` (`alta`) no alerta à equipe e `registro_nao_declarado` (`critica`) no sorteio. Esta fase não cria tabela de ocorrência nem insere em `ocorrencia`.
- Testes pgTAP: apoio comum no esquema `testes` (F02, `supabase/tests/database/F02_00_apoio.test.sql`: `testes.entrar_como`, `testes.definir_claims`, `testes.sair`); cenários da F08 em `supabase/tests/database/_apoio/F08_cenarios.psql` e desta fase em `supabase/tests/database/_apoio/F09_cenarios.psql` (criado na F09.1), incluídos com `\ir`; relógio `cota.agora`. Sorteio previsto dos cenários em 31/12 20:00 -03; prazos dos cenários (os padrões da F02, D-15): `aviso_registro_desde` 31/12 12:00, `alerta_equipe_registro` 31/12 15:00, `limite_registro` 31/12 17:00. Os trechos omitem as linhas de preparo.

## Review Focus

1. Marcações feitas sem rede e reenviadas duas vezes pela fila: a mesma `p_chave` não cria versão nova. Pinado em F09.3 (`test_marcar_repetido_mesma_chave`) e F09.7.
2. Organizador que conclui com o valor pago diferente do esperado e todos os jogos marcados: aceita e registra a diferença, sem inventar jogos excluídos. Pinado em F09.4 (`test_valor_diferente_particao_completa`).
3. Correção depois de `concluir_registro` (jogo registrado errado descoberto à noite): permitida até o sorteio, com prova anexada. Pinado em F09.3 (`test_correcao_apos_conclusao_exige_prova`).
4. Co-organizador que abre X17 ou toca "Marquei" por link direto: o servidor recusa e a tela não mostra os botões. Pinado em F09.3, F09.4 e F09.8.
5. Bolão em `montado` no sorteio, com o job atrasado: a marcação usa o horário do sorteio persistido e não muda o estado. Pinado em F09.5.

---

### Tarefa F09.1: `registro_jogo`, maior resto no banco e aposta registrada

**Files:**
- Create: `supabase/migrations/0901_registro_jogo.sql`
- Create: `supabase/tests/database/_apoio/F09_cenarios.psql`
- Test: `supabase/tests/database/F09_registro_jogo.test.sql`
- Test: `supabase/tests/database/F09_maior_resto.test.sql`

**Interfaces:**
- Consumes: `public.jogo`, `public.lista_jogos` (F08), `interno.tem_aposta_registrada` (F08, substituída aqui); `_apoio/F08_cenarios.psql` (F08), `testes.*` (F02).
- Produces:
  - Cenários `_apoio/F09_cenarios.psql` (faz `\ir F08_cenarios.psql`): `pg_temp.selar_para_teste(p_bolao uuid, p_jogos int) returns uuid` (lista final selada com N jogos simples de 600; devolve `lista_jogos.id`) e `pg_temp.concurso_sorteio(p_sorteio timestamptz default '2026-12-31 20:00-03')`; os bolões dos cenários usam uma versão de configuração criada por `testes.inserir_config(..., p_ajuste_prazos => '{"limite_registro":"2026-12-31T17:00:00-03:00","aviso_registro_desde":"2026-12-31T12:00:00-03:00","alerta_equipe_registro":"2026-12-31T15:00:00-03:00"}')` (mesmos valores do seed da F02) e `limites_canal.loterica.jogos_por_volante = 3`. A F10 inclui este arquivo.
  - `public.registro_jogo(jogo_id uuid fk, versao int, status text not null check (status in ('registrado','corrigido','desfeito','nao_registrado')), volante int null, dezenas_reais smallint[] null, custo_real_ct bigint null, registrado_em timestamptz null, declarado_em timestamptz not null, motivo text null, prova_arquivo_id uuid null, ator_id uuid not null, primary key (jogo_id, versao))`. `prova_arquivo_id` ganha FK para `arquivo` na F10. Trigger `bloquear_alteracao_registro` (sem `update`/`delete`; correção acrescenta versão). RLS ligado, sem escrita pelo cliente.
  - View interna `interno.registro_vigente(jogo_id, versao, status, dezenas_efetivas, volante)` — última versão por jogo; `dezenas_efetivas = coalesce(dezenas_reais, jogo.dezenas)`; sem `select` para o cliente.
  - `interno.distribuir_maior_resto(p_total_ct bigint, p_pesos int[], p_desempate int[]) returns bigint[]` (`immutable`, `set search_path = ''`) — mesmo contrato de `distribuirMaiorResto` do F01: parcela = `total × peso div W`; os centavos que faltam vão às maiores sobras, empate pelo menor `p_desempate`; soma = total; erro `pesos_invalidos` se W = 0 ou tamanhos diferentes.
  - `interno.tem_aposta_registrada(p_bolao_id uuid) returns boolean` (substitui a da F08; `security definer`, `set search_path = ''`): existe jogo da lista selada com versão vigente em `registrado` ou `corrigido`.

- [ ] **Step 1: Escrever os testes que falham**

```sql
-- F09_maior_resto.test.sql (valores do 01 §8.1 e §8.4)
select plan(4);
select is(interno.distribuir_maior_resto(600, array_fill(1, array[36]), array(select generate_series(1,36))),
  array_fill(17::bigint, array[24]) || array_fill(16::bigint, array[12]), '600 em 36 cotas: 1–24 recebem 17, 25–36 recebem 16');
select is(interno.distribuir_maior_resto(100, array[1,1,1], array[1,2,3]), array[34,33,33]::bigint[], 'empate vai à cota 1');
select is(interno.distribuir_maior_resto(83999, array_fill(1, array[36]), array(select generate_series(1,36))),
  array_fill(2334::bigint, array[11]) || array_fill(2333::bigint, array[25]), 'exemplo da Virada');
select throws_ok($$ select interno.distribuir_maior_resto(10, array[]::int[], array[]::int[]) $$, 'P0001', 'pesos_invalidos', 'sem cotas');
```

```sql
-- F09_registro_jogo.test.sql
\ir _apoio/F09_cenarios.psql
select plan(3);
select has_table('public','registro_jogo','tabela');
select throws_ok($$ update public.registro_jogo set status = 'registrado' $$, 'P0001', 'item_selado_imutavel', 'versões não mudam');
select is(interno.tem_aposta_registrada(:'bolao_montado_sem_registro'), false, 'sem registro, sem aposta');
```

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL ("function interno.distribuir_maior_resto does not exist").

- [ ] **Step 3: Implementar** `0901_registro_jogo.sql`. Corpo do maior resto (o teste não decide a ordenação sozinho):

```sql
-- base[i] = total * peso[i] / W ; resto[i] = total * peso[i] % W
-- faltam = total - sum(base)
-- ordenar índices por resto desc, desempate[i] asc; somar 1 às primeiras "faltam" posições
```

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0901_registro_jogo.sql supabase/tests/database/_apoio/F09_cenarios.psql supabase/tests/database/F09_registro_jogo.test.sql supabase/tests/database/F09_maior_resto.test.sql
git commit -m "feat(f09): registro_jogo versionado e maior resto no banco pelo vetor de ouro"
```

---

### Tarefa F09.2: `ler_folha_registro`

**Files:**
- Create: `supabase/migrations/0902_ler_folha_registro.sql`
- Test: `supabase/tests/database/F09_ler_folha.test.sql`

**Interfaces:**
- Consumes: `interno.registro_vigente`, `public.lista_jogos`, `public.config_vigente`, `public.exigir_papel`, `public.perfil` (nome do organizador), `public.concurso` (`encerra_apostas_em`, `sorteio_previsto_em`).
- Produces: `public.ler_folha_registro(p_bolao_id uuid) returns jsonb` — `rpc:autenticado`; organizador e co-organizador (`coorganizador`); erros `sem_permissao`, `lista_nao_selada`. Retorno: `{bolao_id, nome_bolao, organizador_nome, concurso, estado, codigo_publico, selada_em, jogos_por_volante, limite_registro, sorteio_previsto_em, esperado_ct, preco_base_ct, total_jogos, registrados, nao_registrados, pode_editar (true só para o organizador), jogos: [{jogo_id, ordem, volante, dezenas, custo_ct, status, dezenas_reais, versao}]}`. `volante = ceil(ordem / jogos_por_volante)`; `status = 'pendente'` quando não há versão; `esperado_ct = soma de custo_ct da lista`; `limite_registro = least(politicas_prazo->>'limite_registro', concurso.encerra_apostas_em)`.

- [ ] **Step 1: Escrever o teste que falha** (`\ir _apoio/F09_cenarios.psql`; RPC depois de `testes.entrar_como(...)`) — bolão selado com 150 jogos de 600: organizador recebe `total_jogos = 150`, `esperado_ct = 90000`, `registrados = 0`, `pode_editar = true`, jogo de ordem 5 com `volante = 2`; co-organizador recebe a mesma folha com `pode_editar = false`; participante → `sem_permissao`; bolão `fechado` → `lista_nao_selada`; `limite_registro = '2026-12-31T17:00:00-03:00'` e `sorteio_previsto_em = '2026-12-31T20:00:00-03:00'`; a resposta não contém telefone (`ok(public.ler_folha_registro(:'bolao')::text !~ '\+55')`).

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL ("function ler_folha_registro does not exist").

- [ ] **Step 3: Implementar** `0902_ler_folha_registro.sql` (`stable`, `security definer`, `set search_path = ''`, comentário `rpc:autenticado`, papéis `{organizador, coorganizador}` por `public.exigir_papel`).

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0902_ler_folha_registro.sql supabase/tests/database/F09_ler_folha.test.sql
git commit -m "feat(f09): ler_folha_registro com volantes e leitura do co-organizador"
```

---

### Tarefa F09.3: `marcar_registro_jogo` e `corrigir_registro_jogo`

**Files:**
- Create: `supabase/migrations/0903_marcar_corrigir_registro.sql`
- Test: `supabase/tests/database/F09_marcar_corrigir.test.sql`

**Interfaces:**
- Consumes: `public.executar_idempotente(p_chave, p_escopo)`, `public.travar_bolao`, `public.exigir_papel`, `public.registrar_evento`, `interno.dezenas_validas` (F08), `interno.agora()`, `interno.enfileirar_aviso_membros` (F14.1).
- Produces (ambas `security definer`, `set search_path = ''`, comentário `rpc:autenticado`):
  - `public.marcar_registro_jogo(p_jogo_id uuid, p_volante int, p_chave text) returns jsonb` → `{jogo_id, versao, status, registrados, total}` — só organizador, bolão `montado`, antes do sorteio. Grava versão `registrado` com `registrado_em = interno.agora()`; evento `jogo_marcado` `{ordem, volante}`. Jogo já `registrado`/`corrigido`: devolve o estado sem nova versão. Mesma `p_chave`: devolve o resultado gravado.
  - `public.corrigir_registro_jogo(p_jogo_id uuid, p_dezenas_reais smallint[], p_motivo text, p_prova_arquivo_id uuid, p_chave text) returns jsonb` — só organizador, bolão `montado` ou `registrado`, antes do sorteio. `p_dezenas_reais` nulo = desfazer (versão `desfeito`, evento `registro_desfeito`); com dezenas = versão `corrigido` com `custo_real_ct = C(n,6) × preco_base_ct`, evento `jogo_corrigido` `{ordem, dezenas_planejadas, dezenas_reais, motivo}` e, depois do evento, `interno.enfileirar_aviso_membros(bolao_id, 'jogo_corrigido', 'jogo:'||p_jogo_id||':corrigido:'||versao, jsonb_build_object('ordem', ordem), array['participante','coorganizador'])`. Erros: `dezenas_invalidas`, `prazo_encerrado`, `prova_obrigatoria` (bolão já `registrado` e `p_prova_arquivo_id` nulo — D-14.1), `motivo_obrigatorio` (correção com dezenas e motivo vazio), `sem_permissao`, `estado_invalido`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
\ir _apoio/F09_cenarios.psql
select plan(11);
select testes.entrar_como(:'organizador');
set local cota.agora = '2026-12-31 10:00:00-03';
select is((public.marcar_registro_jogo(:'jogo5', 2, 'm1'))->>'status', 'registrado', 'marca');
select is((public.marcar_registro_jogo(:'jogo5', 2, 'm1'))->>'versao', '1', 'test_marcar_repetido_mesma_chave');
select testes.sair();
select is((select count(*) from public.evento_auditoria where tipo = 'jogo_marcado' and bolao_id = :'bolao'), 1::bigint, 'um evento');
select testes.entrar_como(:'organizador');
select is((public.corrigir_registro_jogo(:'jogo5', array[4,10,17,22,44,55]::smallint[], 'Atendente digitou 22', null, 'c1'))->>'status',
  'corrigido', 'correção com dezenas reais (§8.3)');
select testes.sair();
select ok((select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'jogo_corrigido') > 0, 'aviso jogo_corrigido pela F14.1');
select testes.entrar_como(:'organizador');
select throws_ok($$ select public.corrigir_registro_jogo(:'jogo6', array[4,10,17,22,44]::smallint[], 'x', null, 'c2') $$, 'P0001', 'dezenas_invalidas', 'cinco dezenas');
select throws_ok($$ select public.corrigir_registro_jogo(:'jogo6', array[4,4,17,22,44,61]::smallint[], 'x', null, 'c3') $$, 'P0001', 'dezenas_invalidas', 'repetida e fora do universo');
select is((public.corrigir_registro_jogo(:'jogo5', null, 'Desfazer', null, 'c4'))->>'status', 'desfeito', 'desfazer gera versão');
select testes.entrar_como(:'coorganizador');
select throws_ok($$ select public.marcar_registro_jogo(:'jogo7', 3, 'm2') $$, 'P0001', 'sem_permissao', 'co-organizador só lê (D-13.22)');
select testes.entrar_como(:'organizador');
-- bolão 2 já registrado
select throws_ok($$ select public.corrigir_registro_jogo(:'jogo_b2', array[1,2,3,4,5,6]::smallint[], 'Bilhete diferente', null, 'c5') $$,
  'P0001', 'prova_obrigatoria', 'test_correcao_apos_conclusao_exige_prova');
set local cota.agora = '2026-12-31 20:00:00-03'; -- sorteio_previsto_em dos cenários
select throws_ok($$ select public.marcar_registro_jogo(:'jogo8', 3, 'm3') $$, 'P0001', 'prazo_encerrado', 'até o sorteio');
```

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL ("function marcar_registro_jogo does not exist").

- [ ] **Step 3: Implementar** `0903_marcar_corrigir_registro.sql`. Lock do bolão via `public.travar_bolao` a partir de `jogo → lista_jogos → bolao`. `marcar_registro_jogo` não gera aviso (o resumo sai em `concluir_registro`).

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0903_marcar_corrigir_registro.sql supabase/tests/database/F09_marcar_corrigir.test.sql
git commit -m "feat(f09): marcar e corrigir registro de jogo com versões até o sorteio"
```

---

### Tarefa F09.4: `concluir_registro` com declaração de não registrados e devolução proporcional

**Files:**
- Create: `supabase/migrations/0904_concluir_registro.sql`
- Test: `supabase/tests/database/F09_concluir_registro.test.sql`

**Interfaces:**
- Consumes: `interno.registro_vigente`, `interno.distribuir_maior_resto`, `public.cota_elegivel` (F08), `public.ajuste_cota` (F06), `interno.enfileirar_aviso` e `interno.enfileirar_aviso_membros` (F14.1).
- Produces: `public.concluir_registro(p_bolao_id uuid, p_valor_pago_ct bigint, p_nao_registrados uuid[], p_motivo text, p_chave text) returns jsonb` → `{estado, registrados, nao_registrados, esperado_ct, valor_pago_ct, diferenca_ct, devolucao_total_ct}` (`security definer`, `set search_path = ''`, comentário `rpc:autenticado`).
  - Só organizador; bolão `montado`; `interno.agora() < sorteio_previsto_em`.
  - Partição: cada jogo da lista selada está em `registrado`/`corrigido` **ou** em `p_nao_registrados`, nunca nos dois e sem jogo de fora da lista. Falta de jogo: erro `registro_incompleto` com `detail` = lista JSON das ordens pendentes (o app mostra quais faltam). Jogo marcado e declarado ao mesmo tempo, ou jogo de outra lista: `particao_invalida`. Nenhum registrado: `nenhuma_aposta_registrada` (o app oferece cancelar — D-13.3). `p_nao_registrados` não vazio exige `p_motivo` (`motivo_obrigatorio`).
  - Efeitos: versão `nao_registrado` para cada jogo declarado (`declarado_em`, `motivo`); `devolucao_total_ct` = soma de `custo_ct` dos declarados; se > 0, `interno.distribuir_maior_resto(total, pesos de cota_elegivel, numeros)` e um `ajuste_cota` `devolucao_jogo_nao_registrado` `pendente` por cota com parcela > 0; `esperado_ct` = soma de custo dos registrados (corrigidos pelo `custo_real_ct`); `diferenca_ct = p_valor_pago_ct - esperado_ct` (aceita diferente de zero, registrada no evento); estado `montado → registrado`; eventos `jogos_nao_registrados_declarados` `{ordens, total_ct, motivo}` (se houver), `devolucao_proporcional_calculada` `{total_ct, parcelas: [{cota_numero, valor_ct}]}` (se houver) e `registro_concluido` `{registrados, valor_pago_ct, esperado_ct, diferenca_ct}`.
  - Avisos, depois dos eventos: `interno.enfileirar_aviso_membros(p_bolao_id, 'registro_concluido', 'bolao:'||p_bolao_id||':registro_concluido', jsonb_build_object('jogos', registrados, 'total', total_jogos), array['participante','coorganizador'])`; se houve declarados, para cada titular com conta (`participante.perfil_id` não nulo) `interno.enfileirar_aviso(perfil_id, 'jogos_nao_registrados', p_bolao_id, 'bolao:'||p_bolao_id||':nao_registrados', jsonb_build_object('jogos', qtd_declarados, 'valor_ct', soma das parcelas das cotas dele))`.
  - Tipo `devolucao_jogo_nao_registrado` acrescentado ao CHECK de `ajuste_cota.tipo`, se houver CHECK.

- [ ] **Step 1: Escrever o teste que falha** (fábrica: 150 jogos simples de 600, 36 cotas elegíveis de peso 1)

```sql
\ir _apoio/F09_cenarios.psql
select plan(12);
select testes.entrar_como(:'organizador');
set local cota.agora = '2026-12-31 15:00:00-03'; -- antes do limite (17:00) e do sorteio (20:00)
-- 149 jogos marcados, jogo 150 pendente
select throws_ok($$ select public.concluir_registro(:'bolao', 89400, '{}', null, 'r1') $$, 'P0001', 'registro_incompleto', 'falta declarar o jogo 150');
select throws_ok($$ select public.concluir_registro(:'bolao', 89400, array[:'jogo1']::uuid[], 'x', 'r2') $$, 'P0001', 'particao_invalida', 'jogo marcado e declarado');
select is((public.concluir_registro(:'bolao', 89400, array[:'jogo150']::uuid[], 'Lotérica fechou', 'r3'))->>'estado', 'registrado', 'montado -> registrado (D-05)');
select testes.sair();
select is((select sum(valor_ct) from public.ajuste_cota where bolao_id = :'bolao' and tipo = 'devolucao_jogo_nao_registrado'), 600::bigint, 'soma fecha em 600 (D-13.5)');
select is((select count(*) from public.ajuste_cota a join public.cota c on c.id = a.cota_id where a.bolao_id = :'bolao' and a.tipo = 'devolucao_jogo_nao_registrado' and c.numero <= 24 and a.valor_ct = 17), 24::bigint, 'cotas 1–24 recebem 17');
select is((select count(*) from public.ajuste_cota a join public.cota c on c.id = a.cota_id where a.bolao_id = :'bolao' and a.tipo = 'devolucao_jogo_nao_registrado' and c.numero > 24 and a.valor_ct = 16), 12::bigint, 'cotas 25–36 recebem 16');
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo in ('jogos_nao_registrados_declarados','devolucao_proporcional_calculada','registro_concluido')), 3::bigint, 'três eventos');
select is(interno.tem_aposta_registrada(:'bolao'), true, 'aposta registrada bloqueia cancelar');
select ok((select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'registro_concluido') > 0, 'aviso registro_concluido pela F14.1');
select ok((select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'jogos_nao_registrados') > 0, 'aviso jogos_nao_registrados aos titulares');
select testes.entrar_como(:'organizador');
-- bolão 2: todos os 150 marcados, pagou 90600
select is((public.concluir_registro(:'bolao2', 90600, '{}', null, 'r4'))->>'diferenca_ct', '600', 'test_valor_diferente_particao_completa');
-- bolão 3: todos declarados não registrados
select throws_ok($$ select public.concluir_registro(:'bolao3', 0, :'todos_b3', 'Não registrei', 'r5') $$, 'P0001', 'nenhuma_aposta_registrada', 'zero registrados');
```

Casos extras: co-organizador → `sem_permissao`; `cota.agora = '2026-12-31 20:00-03'` (sorteio) → `prazo_encerrado`; mesma `p_chave` repetida não duplica ajustes nem avisos.

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL ("function concluir_registro does not exist").

- [ ] **Step 3: Implementar** `0904_concluir_registro.sql` numa única transação, ordem de locks bolão → jogos/registros → cotas/ajustes → auditoria.

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0904_concluir_registro.sql supabase/tests/database/F09_concluir_registro.test.sql
git commit -m "feat(f09): concluir_registro com partição completa e devolução proporcional pelo maior resto"
```

---

### Tarefa F09.5: Registro não declarado e alertas de 31/12 (pg_cron)

**Files:**
- Create: `supabase/migrations/0905_registro_nao_declarado.sql`
- Test: `supabase/tests/database/F09_registro_nao_declarado.test.sql`

**Interfaces:**
- Consumes: `bolao.registro_nao_declarado_em` (F02), `concurso.sorteio_previsto_em` (31/12/2026; seed de dev 20:00), `politicas_prazo->>'aviso_registro_desde'` (D-13.4 e D-15: 31/12 12:00) e `politicas_prazo->>'alerta_equipe_registro'` (D-15: 31/12 15:00, antes do limite do registro e do sorteio); `interno.enfileirar_aviso_membros` (F14.1); `interno.abrir_ocorrencia_sistema(p_bolao_id uuid, p_tipo text, p_prioridade text, p_dados jsonb) returns uuid` (F15.1–F15.2, idempotente por bolão e tipo enquanto aberta).
- Produces (todas `interno.*`, `security definer`, `set search_path = ''`, sem `EXECUTE` para o cliente):
  - `interno.marcar_registro_nao_declarado(p_bolao_id uuid) returns boolean` — bolão `montado` sem versão `nao_registrado` e sem `registro_concluido`, com `interno.agora() >= sorteio_previsto_em`: grava `registro_nao_declarado_em = sorteio_previsto_em` (horário persistido, não o do job), mantém `montado`, evento `registro_nao_declarado` `{sorteio_previsto_em, registrados, total_jogos}` e, depois do evento, `interno.abrir_ocorrencia_sistema(p_bolao_id, 'registro_nao_declarado', 'critica', jsonb_build_object('sorteio_previsto_em', ..., 'registrados', ..., 'total_jogos', ...))`. Já marcado ou não `montado`: `false`, sem efeito.
  - `interno.alertar_registro_pendente() returns int` — bolões `montado` do concurso, devolve quantos bolões receberam aviso novo nesta execução: a partir de `aviso_registro_desde` e antes do sorteio, `interno.enfileirar_aviso_membros(bolao_id, 'registro_pendente', 'bolao:'||bolao_id||':registro_pendente:'||<AAAA-MM-DDTHH no fuso do concurso>, jsonb_build_object('limite_registro', <limite exibido, D-15>), array['organizador','coorganizador'])` (uma vez por hora pela deduplicação da referência; sem `executar_idempotente`) e, se houve aviso novo, evento `registro_pendente_avisado` `{destino: 'organizacao', hora}`; a partir de `alerta_equipe_registro`, uma vez (só se ainda não existe o evento com `destino = 'equipe'`), `interno.abrir_ocorrencia_sistema(bolao_id, 'alerta_montado', 'alta', jsonb_build_object('registrados', ..., 'total_jogos', ..., 'sorteio_previsto_em', ...))` e evento `registro_pendente_avisado` `{destino: 'equipe', ocorrencia_id}`; a partir do sorteio, chama `interno.marcar_registro_nao_declarado`.
  - Job pg_cron `alertar_registro` a cada minuto (`* * * * *`; a deduplicação por hora fica na referência do aviso).
  - `interno.exigir_registro_declarado(p_bolao_id uuid) returns void` — erro `registro_nao_declarado` se `registro_nao_declarado_em` preenchido; a F12 chama em `calcular_rateio` e `confirmar_rateio`.

- [ ] **Step 1: Escrever o teste que falha** (asserções sobre `interno.*` com o papel `postgres`, depois de `testes.sair()`)

```sql
\ir _apoio/F09_cenarios.psql
select plan(11);
set local cota.agora = '2026-12-31 11:59:00-03';
select is(interno.alertar_registro_pendente(), 0, 'antes das 12:00 nada');
set local cota.agora = '2026-12-31 12:00:00-03';
select is(interno.alertar_registro_pendente(), 1, 'aviso às 12:00 (D-13.4)');
select is((select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'registro_pendente'), 2::bigint, 'organizador e co-organizador, pela F14.1');
set local cota.agora = '2026-12-31 12:30:00-03';
select is(interno.alertar_registro_pendente(), 0, 'uma vez por hora');
set local cota.agora = '2026-12-31 15:00:00-03'; -- alerta_equipe_registro dos cenários (D-15)
select lives_ok($$ select interno.alertar_registro_pendente() $$, 'roda no horário do alerta à equipe');
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'registro_pendente_avisado'
  and dados_publicaveis->>'destino' = 'equipe'), 1::bigint, 'alerta à equipe uma vez');
select is((select count(*) from public.ocorrencia where bolao_id = :'bolao' and tipo = 'alerta_montado' and prioridade = 'alta'), 1::bigint, 'ocorrência alerta_montado pela F15');
set local cota.agora = '2026-12-31 20:04:00-03'; -- job atrasado, sorteio às 20:00 de 31/12
select is(interno.marcar_registro_nao_declarado(:'bolao'), true, 'marca no sorteio');
select is((select (estado, registro_nao_declarado_em) from public.bolao where id = :'bolao'), ('montado', '2026-12-31 20:00:00-03'::timestamptz), 'continua montado, horário persistido');
select is((select count(*) from public.ocorrencia where bolao_id = :'bolao' and tipo = 'registro_nao_declarado' and prioridade = 'critica' and origem = 'sistema'), 1::bigint, 'ocorrência crítica por abrir_ocorrencia_sistema');
select throws_ok($$ select interno.exigir_registro_declarado(:'bolao') $$, 'P0001', 'registro_nao_declarado', 'rateio bloqueado');
```

Casos extras: bolão `registrado` não recebe aviso nem marca; segunda chamada de `marcar_registro_nao_declarado` devolve `false` e não abre outra ocorrência.

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL.

- [ ] **Step 3: Implementar** `0905_registro_nao_declarado.sql`.

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0905_registro_nao_declarado.sql supabase/tests/database/F09_registro_nao_declarado.test.sql
git commit -m "feat(f09): alertas de 31/12 e registro não declarado no sorteio"
```

---

### Tarefa F09.6: Edge `gerar_folha_pdf` (plano B offline)

**Files:**
- Create: `supabase/functions/gerar_folha_pdf/index.ts`
- Create: `supabase/functions/gerar_folha_pdf/folha.ts`
- Test: `supabase/functions/gerar_folha_pdf/folha.test.ts`

**Interfaces:**
- Consumes: `public.ler_folha_registro` chamada com o JWT de quem pediu (cliente Supabase com `Authorization` do pedido; a RPC decide o acesso).
- Produces:
  - `montarFolha(dados: FolhaRegistro, linhasPorPagina = 22): PaginaFolha[]` — `PaginaFolha = { numero: number; total: number; linhas: { ordem: number; dezenas: string; volante: number }[] }`; dezenas com dois dígitos separadas por espaço.
  - `textoTotalEsperado(dados: FolhaRegistro): string` → `"R$ 900,00 = 150 x R$ 6,00"` (só quando todos os jogos têm o mesmo custo; senão `"R$ 900,00"`).
  - `gerarPdf(dados: FolhaRegistro, urlChecklist: string): Promise<Uint8Array>` — A4; cabeçalho (organizador, bolão, concurso, data do selo, código), instruções em 3 passos, tabela `Nº | Dezenas | Volante | Reg. | Nº no bilhete`, total esperado, QR para `urlChecklist`, rodapé "Página N de M".
  - HTTP: `GET /gerar_folha_pdf?bolao_id=<uuid>` com JWT → `200 application/pdf` com `Content-Disposition: attachment; filename="folha-<codigo>.pdf"`; erros da RPC viram 403/409 com `{codigo}`.

- [ ] **Step 1: Escrever o teste que falha**

```ts
Deno.test("150 jogos ocupam 7 páginas de 22 linhas", () => {
  const p = montarFolha(folha150());
  assertEquals(p.length, 7);
  assertEquals(p[0].total, 7);
  assertEquals(p[6].linhas.length, 18);
  assertEquals(p[0].linhas[4], { ordem: 5, dezenas: "04 10 17 29 44 55", volante: 2 });
});
Deno.test("total esperado da Virada", () => assertEquals(textoTotalEsperado(folha150()), "R$ 900,00 = 150 x R$ 6,00"));
Deno.test("PDF válido com 7 páginas", async () => {
  const bytes = await gerarPdf(folha150(), "https://app.local/bolao/b1/registro/volante");
  assertEquals(new TextDecoder().decode(bytes.slice(0, 5)), "%PDF-");
  assertEquals((await PDFDocument.load(bytes)).getPageCount(), 7);
});
Deno.test("handler devolve 403 quando a RPC recusa", async () => { /* cliente falso lança sem_permissao */ });
```

- [ ] **Step 2: Rodar e ver falhar** — `deno test supabase/functions/gerar_folha_pdf`; Expected: FAIL ("Module not found folha.ts").

- [ ] **Step 3: Implementar** com `npm:pdf-lib` (fonte padrão Helvetica; dezenas em fonte grande) e `npm:qrcode` (PNG embutido). Formatação de dinheiro igual à do app (`R$ 1.234,56`).

- [ ] **Step 4: Rodar e ver passar** — `deno test supabase/functions/gerar_folha_pdf`; Expected: `ok | 4 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/gerar_folha_pdf
git commit -m "feat(f09): edge gerar_folha_pdf com a folha A4 da lotérica"
```

---

### Tarefa F09.7: App — repositório, folha guardada no navegador e fila de marcações

**Files:**
- Create: `app/lib/funcionalidades/registro/dados/registro_repositorio.dart`
- Create: `app/lib/funcionalidades/registro/dados/modelos.dart`
- Create: `app/lib/funcionalidades/registro/dados/folha_cache_local.dart`
- Create: `app/lib/funcionalidades/registro/dados/fila_registro_local.dart`
- Create: `app/lib/funcionalidades/registro/estado/registro_providers.dart`
- Test: `app/test/funcionalidades/registro/fila_registro_local_test.dart`, `registro_providers_test.dart`

**Interfaces:**
- Consumes: `chamarRpc`, `ErroApp`, `supabaseProvider`.
- Produces:
  - `class FolhaRegistro` (campos de `ler_folha_registro`), `class JogoFolha { String jogoId; int ordem; int volante; List<int> dezenas; String status; }`, `class MarcacaoPendente { String jogoId; int volante; String chave; DateTime criadaEm; }`.
  - `abstract class ArmazenamentoLocal { Future<String?> ler(String chave); Future<void> gravar(String chave, String valor); }` com implementação `ArmazenamentoPreferencias` (`shared_preferences`, que na Web usa o armazenamento do navegador).
  - `class FolhaCacheLocal { FolhaCacheLocal(ArmazenamentoLocal a); Future<void> guardar(FolhaRegistro f); Future<FolhaRegistro?> ler(String bolaoId); }` — chave `folha:<bolaoId>`.
  - `class FilaRegistroLocal { FilaRegistroLocal(ArmazenamentoLocal a); Future<void> enfileirar(MarcacaoPendente m); Future<List<MarcacaoPendente>> pendentes(String bolaoId); Future<void> remover(String chave); }`.
  - `class RegistroRepositorio { Future<FolhaRegistro> lerFolha(String bolaoId); Future<void> marcar(String jogoId, int volante, String chave); Future<void> corrigir(String jogoId, List<int>? dezenasReais, String motivo, String? provaArquivoId, String chave); Future<ResultadoConclusao> concluir(String bolaoId, int valorPagoCt, List<String> naoRegistrados, String? motivo, String chave); Uri urlPdf(String bolaoId); }`.
  - `final folhaProvider = AsyncNotifierProvider.autoDispose.family<FolhaNotifier, FolhaRegistro, String>` — lê da rede e guarda no cache; sem rede, devolve o cache (ou erro `folha_nao_baixada`); `marcar(jogoId, volante)` aplica na hora no estado, enfileira com chave `uuid v4` e sincroniza; `sincronizar()` reenvia a fila em ordem e remove cada item confirmado; erro de domínio (ex.: `prazo_encerrado`) tira o item da fila e mostra a mensagem.

- [ ] **Step 1: Escrever os testes que falham** — fila: enfileirar 2 marcações e reler devolve as 2 na ordem; `remover` tira só a pedida. Provider: com repositório falso offline e cache com 150 jogos, a folha abre e `marcar` deixa o jogo 5 `registrado` no estado e 1 item na fila; ao voltar a rede, `sincronizar` chama `marcar` do repositório 1 vez com a mesma chave e esvazia a fila; sem cache e sem rede, estado de erro com código `folha_nao_baixada`.

- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/funcionalidades/registro`; Expected: FAIL.

- [ ] **Step 3: Implementar** os arquivos. `urlPdf` monta `<SUPABASE_URL>/functions/v1/gerar_folha_pdf?bolao_id=…`; o download envia o JWT no cabeçalho (via `http`) e entrega os bytes ao navegador como arquivo.

- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test`; Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/registro app/test/funcionalidades/registro
git commit -m "feat(f09): folha guardada no navegador e fila de marcações do registro"
```

---

### Tarefa F09.8: App — E04 (volante) e E05 (digitação e ditado)

**Files:**
- Create: `app/lib/funcionalidades/registro/telas/tela_folha_volante.dart`
- Create: `app/lib/funcionalidades/registro/telas/tela_folha_digitacao.dart`
- Create: `app/lib/funcionalidades/registro/telas/abas_folha.dart` (abas `Volante | Digitação | PDF`)
- Create: `app/lib/funcionalidades/registro/telas/dialogo_valor_pago.dart`
- Modify: `app/lib/rotas.dart` (`/bolao/:id/registro/volante`, `/bolao/:id/registro/digitacao`)
- Test: `app/test/funcionalidades/registro/tela_folha_volante_test.dart`, `tela_folha_digitacao_test.dart`

**Interfaces:**
- Consumes: `folhaProvider`, `RegistroRepositorio.concluir`, `RegistroRepositorio.corrigir`.
- Produces:
  - `class TelaFolhaVolante extends ConsumerWidget` — "Registrados 4 de 150", "Volante 2", card `JOGO 05`, grade `01`–`60` com as dezenas destacadas, faixa "Abra a folha antes de sair de casa" (D-13.9), "Registre até 30/12" a partir de 28/12, botões `Jogo anterior`, `Marquei no volante`, `Próximo jogo`; menu `Jogo registrado errado` (diálogo com 6 a 15 dezenas e motivo) e `Informar valor pago na lotérica`; atalho `Baixar PDF`; ação `Alguns jogos não foram registrados` (X17). Com `pode_editar == false` (co-organizador): sem botões de marcar, corrigir, valor e X17; mostra `Ir para fotos dos bilhetes`.
  - `class TelaFolhaDigitacao extends ConsumerWidget` — "Jogo 05 de 150", dezenas em fonte grande (grade 3×2), `Ler em voz alta` (`flutter_tts`, `pt-BR`), `Copiar números` (texto `"04 10 17 29 44 55"`), `Registrei este jogo` com snackbar "Jogo 5 registrado" e ação `Desfazer` (chama `corrigir` com dezenas nulas); liga `wakelock_plus` ao entrar e desliga ao sair; sem suporte, mostra "Ajuste o tempo de tela para não apagar".
  - `class DialogoValorPago` — campo em reais; envia `concluir(bolaoId, valorCt, [], null, chave)`; erro `registro_incompleto` mostra "Faltam os jogos 150" (ordens do `detail`) e oferece X17; `nenhuma_aposta_registrada` oferece cancelar o bolão.

- [ ] **Step 1: Escrever os testes que falham** — E04 com folha falsa: "Registrados 4 de 150" e "Volante 2" no jogo 5; tocar `Marquei no volante` chama `marcar('jogo5', 2)` e avança para `JOGO 06`; co-organizador não vê `Marquei no volante` nem `Alguns jogos não foram registrados`; offline com cache mostra a folha e o aviso "Sem conexão. As marcações serão enviadas quando a rede voltar."; diálogo de valor com erro `registro_incompleto` e `detail` `[150]` mostra "Faltam os jogos 150". E05: `Copiar números` grava "04 10 17 29 44 55" na área de transferência; `Registrei este jogo` mostra "Jogo 5 registrado" com `Desfazer`.

- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/funcionalidades/registro`; Expected: FAIL.

- [ ] **Step 3: Implementar** as telas e as rotas. Bolas tocáveis com no mínimo 44 px.

- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test`; Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/registro app/lib/rotas.dart app/test/funcionalidades/registro
git commit -m "feat(f09): telas E04 e E05 da folha da lotérica com fila offline"
```

---

### Tarefa F09.9: App — E06 (PDF) e X17 (declarar jogos não registrados)

**Files:**
- Create: `app/lib/funcionalidades/registro/telas/tela_folha_pdf.dart`
- Create: `app/lib/funcionalidades/registro/telas/tela_nao_registrados.dart`
- Create: `app/lib/funcionalidades/registro/dominio/devolucao_previa.dart`
- Modify: `app/lib/rotas.dart` (`/bolao/:id/registro/pdf`, `/bolao/:id/registro/nao-registrados`)
- Test: `app/test/funcionalidades/registro/devolucao_previa_test.dart`, `tela_nao_registrados_test.dart`, `tela_folha_pdf_test.dart`

**Interfaces:**
- Consumes: `RegistroRepositorio.urlPdf`, `RegistroRepositorio.concluir`, `folhaProvider`; contagem e números das cotas elegíveis por `ler_fechamento` (F08).
- Produces:
  - `List<int> previaDevolucao(int totalCt, List<int> numerosCotas)` — maior resto com peso 1, desempate pelo número; só para mostrar a prévia (o valor que vale é o do servidor).
  - `class TelaFolhaPdf extends ConsumerWidget` — `Baixar PDF` (download do arquivo), texto "Baixe antes de sair de casa. O arquivo abre sem internet." (D-13.9); erro com `Tentar de novo` e atalho para `Volante`.
  - `class TelaNaoRegistrados extends ConsumerWidget` — só organizador (co-organizador é redirecionado para E04); checklist dos jogos com estado; marcar os não registrados; custo total; tabela "Cota 01 — R$ 0,17" com a prévia; aviso "Depois de confirmar, todos veem quais jogos valem; a devolução você faz pelo seu banco"; motivo obrigatório; `Confirmar declaração` chama `concluir`; sucesso vai para X15 (`/bolao/:id/devolucoes`).

- [ ] **Step 1: Escrever os testes que falham** — `previaDevolucao(600, [1..36])` dá 17 nas 24 primeiras e 16 nas 12 últimas, soma 600; X17 com o jogo 150 marcado como não registrado mostra "R$ 6,00" e "Cota 01 — R$ 0,17" e "Cota 36 — R$ 0,16"; `Confirmar declaração` sem motivo fica desabilitado; com motivo chama `concluir` com `naoRegistrados: ['jogo150']`; co-organizador que abre a rota é redirecionado; E06 mostra o texto de baixar antes de sair.

- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/funcionalidades/registro`; Expected: FAIL.

- [ ] **Step 3: Implementar** as telas, a prévia e as rotas.

- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test`; Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/registro app/lib/rotas.dart app/test/funcionalidades/registro
git commit -m "feat(f09): telas E06 do PDF e X17 de jogos não registrados"
```

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful.` com os arquivos `F09_*.test.sql` (inclusive a varredura de segurança da F02, que confere `search_path = ''` e o comentário `rpc:autenticado` das RPCs novas).
- `deno test supabase/functions/gerar_folha_pdf` → `ok | 4 passed | 0 failed`.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- Ensaio local: bolão selado da F08 com 150 jogos → abrir E04 com rede, desligar a rede no navegador (DevTools offline), marcar 3 jogos, religar e ver "Registrados 3 de 150" vindo do servidor; baixar o PDF (7 páginas, código do selo no cabeçalho); declarar o jogo 150 em X17 e ver 36 devoluções somando R$ 6,00 em X15; num segundo bolão `montado`, avançar `cota.agora` ao sorteio (31/12 20:00) e ver `registro_nao_declarado_em` preenchido, uma `ocorrencia` `registro_nao_declarado` `critica` aberta pela F15 e os avisos `registro_pendente` na lista de avisos do organizador.
- `select jobname from cron.job` inclui `alertar_registro`.

## Riscos e pontos de atenção

- **Chaves novas de configuração** (`limites_canal.loterica.jogos_por_volante`, `politicas_prazo.limite_registro`, `aviso_registro_desde`, `alerta_equipe_registro`): as três de `politicas_prazo` já estão no seed da Virada 2026 (F02, reconciliação, item 31); `jogos_por_volante` ainda precisa entrar no seed e em `propor_configuracao` (F15). Conferir o número real de jogos por volante da Mega-Sena antes do lançamento (fonte oficial CAIXA).
- **Horários do dia 31/12 (D-15, reconciliação, item 27).** Vêm da configuração do concurso, com estes padrões até a confirmação no calendário oficial na F17: apostas encerram 31/12 17:00 (`encerra_apostas_em`); aviso de registro pendente desde 12:00 (`aviso_registro_desde`); alerta à equipe às 15:00 (`alerta_equipe_registro`); `limite_registro` = encerramento das apostas; sorteio 20:00. O servidor exibe `least(limite_registro, concurso.encerra_apostas_em)`. Seed (F02), modelo `registro_pendente` (F14) e classificação de fotos (F10) seguem os mesmos valores.
- **Horário do sorteio.** Todos os prazos de servidor desta fase dependem de `concurso.sorteio_previsto_em`; se a CAIXA mudar o horário, a equipe atualiza o concurso e o evento registra a origem.
- **Fila offline só com a aba aberta.** O navegador não envia marcações com a aba fechada; a tela avisa. O PDF é o plano B (D-13.9).
- **Armazenamento local na Web.** `shared_preferences` usa o armazenamento do navegador, que pode ser apagado em modo privado; a faixa "Abra a folha antes de sair de casa" e o PDF cobrem esse caso.
- **Devolução proporcional × prêmio.** A devolução não muda o peso da cota no prêmio dos jogos registrados (04, fluxo 5). A F12 deve ler isso como regra, não recalcular.
- **Ocorrência à equipe.** F15.1–F15.2 rodam logo depois da F02 (ordem de execução do plano mestre), então `interno.abrir_ocorrencia_sistema` já existe quando a F09 roda. A F09 não cria tabela própria nem insere em `ocorrencia`; a idempotência por bolão e tipo é da F15.
