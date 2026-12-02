# F11 — Resultado e conferência: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Objetivo:** trazer o resultado do concurso para dentro do app (API sem documentação com fonte de reserva, ou entrada manual da equipe com duas pessoas sobre o mesmo hash), conferir todos os jogos registrados de todos os bolões do concurso com `conferirLista` do domínio, levar o bolão de `registrado` a `sorteado` só com o resultado oficial e avisar todos.

**Depende de:** F01 (`conferirLista`, `conferirJogo`), F10 (fotos, para o checklist de G01), F09 (`registro_jogo`, `registro_nao_declarado_em`), F08 (`lista_jogos`, `jogo`), F02 (`travar_bolao`, `registrar_evento`, `config_vigente`, `concurso`, `interno.jcs`, `public.equipe_papel`, papel de banco `cota_equipe`, `interno.eh_equipe()`, `interno.exigir_papel_equipe` nas formas `(p_papel text)` e `(p_operador_id uuid, p_papel text)`, apoio de teste `testes`), F14.1 (`interno.enfileirar_aviso`, `interno.enfileirar_aviso_membros`), F15.1–F15.2 (`interno.abrir_ocorrencia_sistema`). F14.1 e F15.1–F15.2 são executadas logo depois da F02 (ordem da reconciliação do plano mestre); a F11 roda depois do restante da F14.

**Sorteio:** a Mega da Virada 2026 é sorteada em **31/12/2026**. Até a confirmação na F17, o seed de desenvolvimento usa 31/12/2026 20:00 (`America/Sao_Paulo`) e concurso número 0. Nunca 01/01.

**Convenções (reconciliação do plano mestre):** funções `security definer` com `set search_path = ''` e objetos qualificados (`public.`, `interno.`, `extensions.`); funções chamáveis pelo app levam o comentário `rpc:autenticado`; RPCs da equipe ficam em `interno.*` com `p_operador_id`, chamadas pelo SQL da equipe ou por Edge que tira o operador do JWT; avisos só por `interno.enfileirar_aviso`/`interno.enfileirar_aviso_membros` (nunca insert direto em `notificacao`); alertas à equipe também abrem ocorrência por `interno.abrir_ocorrencia_sistema`; testes de banco usam o apoio comum `testes` (F02, `supabase/tests/database/F02_00_apoio.test.sql`) e os cenários da fase em `supabase/tests/database/_apoio/F11_cenarios.psql`, incluídos com `\ir`.

**Entrega:** tabelas `resultado`, `resultado_confirmacao`, `conferencia_jogo` (a F11 é dona delas); RPCs `propor_resultado`, `confirmar_resultado`, `aplicar_resultado` (internas) e `ler_resultado_bolao`; Edge `buscar_resultado`, `processar_resultado` e `painel_resultado`; tarefas pg_cron de busca e de processamento; painel interno X09; telas G01 e G02.

**Decisões aplicadas:** D-05 (prêmio só dos jogos registrados; "teria acertado"), D-10 (X09 na 1ª versão), D-13.4 (bolão em `montado` com `registro_nao_declarado_em` não é conferido para prêmio), D-14.1 / L-43 (aviso de prêmio só com o oficial; divergência API × manual mantém provisório e escala à equipe), D-14.1 / L-15 (bolão sem prêmio vai a `encerrado` — executado na F12), D-14.7 / L-70 (duas pessoas diferentes sobre o mesmo hash; o proponente conta como primeira; operador com vínculo pode confirmar, com o vínculo registrado), D-04 (avisos pela página, navegador e mensagem pronta).

**Telas:** G01 (`/bolao/:id/contagem`), G02 (`/bolao/:id/resultado`), X09 (painel interno, fora do `go_router` do app).

## Foco de revisão

- Resultado com dezenas repetidas, fora de 1..60 ou com menos de 6: recusar com `resultado_invalido`, nunca gravar.
- Mesmo operador confirmando duas vezes, ou confirmando versão antiga depois de uma edição: não promove (`operador_repetido`, `versao_desatualizada`).
- API muda o formato do JSON na noite do sorteio (31/12): a Edge não pode gravar lixo; vira "sem resultado da API" e alerta a equipe para o X09.
- Retificação do oficial depois do rateio: não pode mudar o estado de bolão já `rateado`; registra `resultado_corrigido` e deixa a F12 bloquear novos repasses.
- Reprocessamento (cron que roda duas vezes, Edge que cai no meio): `aplicar_resultado` idempotente, um aviso lógico por pessoa.

---

### Tarefa F11.1: Tabelas de resultado, confirmação e conferência

**Files:**
- Create: `supabase/migrations/1101_resultado.sql`
- Create: `supabase/tests/database/_apoio/F11_cenarios.psql` (fábrica de cenários incluída pelos testes da F11 e da F12 com `\ir`)
- Test: `supabase/tests/database/F11_resultado_tabelas.test.sql`

**Interfaces:**
- Consumes: `public.concurso` (F02; seed da Virada 2026 com número 0 e sorteio 2026-12-31 20:00-03), `public.jogo`, `public.lista_jogos` (F08), `public.registro_jogo` (F09), `public.perfil` (F02), `interno.jcs(jsonb) returns text` (F02), `public.equipe_papel (perfil_id, papel, ativo, db_role, concedido_por, revogado_em, motivo)` (F02 — não recriar; papel vigente = `ativo and revogado_em is null`), apoio de teste `testes.criar_usuario`, `testes.criar_bolao`, `testes.dar_papel`, `testes.entrar_como`, `testes.definir_claims`, `testes.sair` (F02).
- Produces:
  - `public.resultado (id uuid pk, concurso_id uuid fk, versao int, estado text check in ('provisorio','oficial','divergente','substituido','retificado'), origem text check in ('api_caixa','api_comunitaria','manual'), dezenas smallint[] not null, faixas jsonb not null default '{}', fonte_hash bytea null, conteudo_hash bytea not null, proposto_por uuid null, motivo_divergencia text null, criado_em timestamptz default now(), confirmado_em timestamptz null)`; `unique (concurso_id, versao)`; índice único parcial `(concurso_id) where estado = 'oficial'`.
  - `public.resultado_confirmacao (resultado_id uuid fk, operador_id uuid fk perfil, conteudo_hash bytea, confirmado_em timestamptz default now(), vinculo jsonb not null)`; `primary key (resultado_id, operador_id)`; append-only (trigger `BEFORE UPDATE OR DELETE` com `raise exception 'append_only'` e `revoke update, delete, truncate`).
  - `public.conferencia_jogo (resultado_id uuid, bolao_id uuid, jogo_id uuid, registro_versao int null, acertos smallint, contagens jsonb, vale_para_premio bool, criado_em timestamptz)`; `primary key (resultado_id, jogo_id)`; índice `(bolao_id, resultado_id)`.
  - `interno.hash_resultado(p_concurso_numero int, p_dezenas smallint[], p_faixas jsonb) returns bytea` = `extensions.digest('resultado-v1|' || numero || '|' || dezenas em ordem crescente separadas por vírgula || '|' || interno.jcs(coalesce(p_faixas, '{}')), 'sha256')` (faixas serializadas por JCS, como os demais hashes do plano).
  - `interno.validar_faixas(p_faixas jsonb) returns void`: chaves só `sena`, `quina`, `quadra`; cada uma `{"ganhadores": int >= 0, "valor_ct": int >= 0 ou null, "base": "bruto" | "liquido"}`; erro `faixas_invalidas`.
  - Cenários de teste em `_apoio/F11_cenarios.psql` (funções no esquema `testes` da F02, criadas dentro da transação do teste): `testes.concurso(p_numero int) returns uuid` (devolve o concurso com esse número; se não existir, cria um fictício com a configuração do seed e sorteio 2026-12-31 20:00-03; o número 0 é o do seed); `testes.operador(p_nome text) returns uuid` (perfil com papel `resultado` vigente em `public.equipe_papel`); `testes.perfil(p_nome text) returns uuid` (perfil sem papel de equipe); `testes.cenario_bolao(p_estado text, p_jogos jsonb, p_registrados int[]) returns uuid` (usa `testes.criar_bolao` da F02 no concurso número 0, bolão no estado pedido, lista selada com os jogos e `registro_jogo` registrado para as ordens em `p_registrados`, demais declarados não registrados; a operadora `bia` entra como participante); `testes.jogos_virada() returns jsonb`; `testes.membros(p_bolao_id uuid) returns setof uuid` (perfis distintos com papel ativo `organizador`, `coorganizador` ou `participante`). Login simulado usa `testes.entrar_como`/`testes.definir_claims` da F02 (não recriar).
- RLS: as três tabelas com RLS ligado e sem policy de escrita; leitura só pelas RPCs.

- [ ] **Step 1: Escrever o teste que falha**

```sql
-- F11_resultado_tabelas.test.sql
begin;
\ir _apoio/F11_cenarios.psql
select plan(6);
select has_table('public','resultado');
select is(
  interno.hash_resultado(0, '{55,4,10,17,29,44}', '{}'),
  interno.hash_resultado(0, '{4,10,17,29,44,55}', '{}'),
  'hash independe da ordem das dezenas');
select isnt(
  interno.hash_resultado(0, '{4,10,17,29,44,55}', '{}'),
  interno.hash_resultado(9001, '{4,10,17,29,44,55}', '{}'),
  'hash muda com o concurso');
select throws_ok($$ select interno.validar_faixas('{"terno":{"ganhadores":1,"valor_ct":1,"base":"bruto"}}') $$,
  'P0001', 'faixas_invalidas');
-- duas versões oficiais no mesmo concurso (concurso da Virada do seed, número 0)
select throws_ok($$ insert into public.resultado (concurso_id, versao, estado, origem, dezenas, conteudo_hash)
  select id, v, 'oficial', 'manual', '{1,2,3,4,5,6}', '\x00' from public.concurso, generate_series(1,2) v where numero = 0 $$,
  '23505');
select throws_ok($$ delete from public.resultado_confirmacao $$, 'P0001', 'append_only');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase db reset && supabase test db`
Expected: FAIL em `F11_resultado_tabelas.test.sql` (`relation "resultado" does not exist`).

- [ ] **Step 3: Implementar a migração `1101_resultado.sql`** com as tabelas, índices, triggers append-only, `interno.hash_resultado` e `interno.validar_faixas` (funções com `set search_path = ''`), e o arquivo de cenários `_apoio/F11_cenarios.psql`. Não criar `equipe_papel`, `cota_equipe` nem `interno.eh_equipe()`: vêm da F02.

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1101_resultado.sql supabase/tests/database/_apoio/F11_cenarios.psql supabase/tests/database/F11_resultado_tabelas.test.sql
git commit -m "feat(f11): tabelas de resultado, confirmacao e conferencia"
```

---

### Tarefa F11.2: `propor_resultado` (API e manual)

**Files:**
- Create: `supabase/migrations/1102_propor_resultado.sql`
- Test: `supabase/tests/database/F11_propor_resultado.test.sql`

**Interfaces:**
- Consumes: `interno.hash_resultado`, `interno.validar_faixas` (F11.1); `public.config_loteria.universo` via o concurso (F02); `public.equipe_papel`, `interno.eh_equipe()`, `interno.exigir_papel_equipe(p_papel text)` e `interno.exigir_papel_equipe(p_operador_id uuid, p_papel text)` (F02; reconciliação, item 28).
- Produces:
  - `interno.exigir_operador_resultado(p_operador_id uuid) returns void` — autorização única das RPCs de resultado da equipe: `p_operador_id` nulo → `sem_permissao`; chamada pela Edge (claims com `role = 'service_role'`; o operador foi tirado do JWT pela Edge): `perform interno.exigir_papel_equipe(p_operador_id, 'resultado')` (F02, forma do painel: papel `resultado` vigente em `public.equipe_papel`); qualquer outra chamada é o SQL da equipe: `perform interno.exigir_papel_equipe('resultado')` (F02) e `p_operador_id` precisa ser o perfil cuja linha vigente em `public.equipe_papel` tem `db_role = session_user`. Falha → `sem_permissao`.
  - `interno.propor_resultado(p_concurso_id uuid, p_origem text, p_dezenas smallint[], p_faixas jsonb, p_fonte_hash bytea default null, p_operador_id uuid default null, p_motivo_divergencia text default null) returns public.resultado` — `security definer`, `set search_path = ''`, execute só `service_role` e `cota_equipe`.
- Regras:
  - Trava a linha do concurso (`select … for update`). Erro `concurso_inexistente`.
  - Dezenas: exatamente `base` (6) distintas entre 1 e `universo` (60) da configuração do concurso; senão `resultado_invalido`. Grava ordenadas.
  - `p_origem = 'manual'` chama `interno.exigir_operador_resultado(p_operador_id)` e grava `proposto_por`; o proponente conta como primeira confirmação (L-70): insere `resultado_confirmacao` dele na mesma transação, com `vinculo` (ver F11.3).
  - Idempotência: se já existe versão não `substituido` do concurso com o mesmo `conteudo_hash` e mesma origem, devolve a existente sem nova versão.
  - Versão nova = `max(versao) + 1`. Versões anteriores em `provisorio` ou `divergente` do mesmo concurso passam a `substituido` só quando a nova é `manual` (edição pela equipe reinicia a dupla confirmação). Uma proposta da API nunca substitui uma manual.
  - Já existe `oficial` no concurso: a nova versão nasce `provisorio` e só vira `oficial` pela dupla confirmação (retificação, F11.3).

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
\ir _apoio/F11_cenarios.psql
select plan(6);
select testes.entrar_servico();  -- caminho da Edge (claims service_role)
select throws_ok($$ select interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,4,10,17,29,44}', '{}') $$,
  'P0001', 'resultado_invalido');
select throws_ok($$ select interno.propor_resultado(testes.concurso(0), 'api_caixa', '{0,4,10,17,29,44}', '{}') $$,
  'P0001', 'resultado_invalido');
select is((interno.propor_resultado(testes.concurso(0), 'api_caixa', '{55,4,10,17,29,44}', '{}')).dezenas,
  '{4,10,17,29,44,55}'::smallint[], 'grava ordenado');
select is((select count(*) from resultado where concurso_id = testes.concurso(0)), 1::bigint);
select interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,10,17,29,44,55}', '{}');
select is((select count(*) from resultado where concurso_id = testes.concurso(0)), 1::bigint, 'idempotente');
select interno.propor_resultado(testes.concurso(0), 'manual', '{4,10,17,29,44,55}', '{}', null, testes.operador('ana'));
select is((select count(*) from resultado_confirmacao rc join resultado r on r.id = rc.resultado_id
           where r.origem = 'manual'), 1::bigint, 'proponente conta como primeira confirmação');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` → FAIL (`function interno.propor_resultado does not exist`).
- [ ] **Step 3: Implementar `interno.exigir_operador_resultado` e `interno.propor_resultado`** com as regras acima.
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f11): propor_resultado com validacao e versoes"`

---

### Tarefa F11.3: `confirmar_resultado` com duas pessoas sobre o mesmo hash

**Files:**
- Create: `supabase/migrations/1103_confirmar_resultado.sql`
- Test: `supabase/tests/database/F11_confirmar_resultado.test.sql`

**Interfaces:**
- Consumes: `interno.propor_resultado`, `interno.exigir_operador_resultado` (F11.2), `public.equipe_papel` (F02), `public.bolao_papel` (F02), `public.participante` (F05); `interno.enfileirar_aviso` (F14.1); `interno.abrir_ocorrencia_sistema` (F15.2).
- Produces:
  - `interno.confirmar_resultado(p_resultado_id uuid, p_operador_id uuid, p_dezenas smallint[], p_faixas jsonb) returns public.resultado` — `security definer`, `set search_path = ''`, execute só `service_role` e `cota_equipe`.
  - `interno.vinculo_operador(p_operador_id uuid, p_concurso_id uuid) returns jsonb` = `{"tem_vinculo": bool, "boloes": int}` contando bolões do concurso em que o operador é `organizador`, `coorganizador` ou `participante` (D-14.7).
  - `interno.alertar_equipe_resultado(p_concurso_id uuid, p_motivo text, p_bolao_id uuid default null) returns void` — para cada perfil com papel `resultado` vigente em `public.equipe_papel`, `interno.enfileirar_aviso(perfil, 'alerta_resultado_equipe', p_bolao_id, 'concurso:<id>:alerta:<motivo>', jsonb_build_object('motivo', <texto do motivo>))` (a referência deduplica por concurso e motivo); e `interno.abrir_ocorrencia_sistema(p_bolao_id, 'resultado_equipe', 'critica', jsonb_build_object('concurso_id', p_concurso_id, 'motivo', p_motivo))`. Motivos: `fontes_divergentes`, `sem_resultado_api`, `api_manual_divergem`, `retificacao_apos_rateio`.
  - Linha `alerta_resultado_equipe` em `public.modelo_aviso` (`insert … on conflict do nothing`): título "Resultado precisa da equipe", corpo "{motivo} Abra o X09.", link `/` (o X09 fica fora do app), `envia_push = true`.
- Regras:
  - Trava o concurso. `interno.exigir_operador_resultado(p_operador_id)`; senão `sem_permissao`.
  - Versão em `substituido`, `retificado` ou já `oficial` → `versao_desatualizada`.
  - Recalcula `interno.hash_resultado` com as dezenas digitadas pelo operador; diferente do `conteudo_hash` da versão → `conteudo_diferente`.
  - Mesmo operador já confirmou a versão → `operador_repetido` (a PK também impede).
  - Grava a confirmação com `vinculo` (operador com vínculo pode confirmar; fica registrado — D-14.7).
  - Com 2 operadores distintos: se existe versão `origem like 'api_%'` não substituída do mesmo concurso com `conteudo_hash` diferente e a versão confirmada não tem `motivo_divergencia`, a versão vai a `divergente`, chama `alertar_equipe_resultado(…, 'api_manual_divergem')` e não promove (L-43). Senão: versão anterior `oficial` (se houver) vai a `retificado`, esta vira `oficial` com `confirmado_em = now()`.
  - Não chama Edge: a promoção é percebida pelo despacho da F11.5.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
\ir _apoio/F11_cenarios.psql
select plan(9);
select testes.cenario_bolao('registrado', testes.jogos_virada(), '{1}');  -- bia entra como participante
select testes.entrar_servico();  -- caminho da Edge (claims service_role)
-- ana propõe manual (conta como 1ª); bia confirma digitando as mesmas dezenas
select interno.propor_resultado(testes.concurso(0), 'manual', '{4,10,17,29,44,55}', '{}', null, testes.operador('ana')) \gset r_
select throws_ok(format($$ select interno.confirmar_resultado(%L, testes.operador('ana'), '{4,10,17,29,44,55}', '{}') $$, :'r_id'),
  'P0001', 'operador_repetido');
select throws_ok(format($$ select interno.confirmar_resultado(%L, testes.operador('bia'), '{4,10,17,29,44,56}', '{}') $$, :'r_id'),
  'P0001', 'conteudo_diferente');
select throws_ok(format($$ select interno.confirmar_resultado(%L, testes.perfil('carlos'), '{4,10,17,29,44,55}', '{}') $$, :'r_id'),
  'P0001', 'sem_permissao');
select is((interno.confirmar_resultado(:'r_id', testes.operador('bia'), '{4,10,17,29,44,55}', '{}')).estado, 'oficial');
-- vínculo registrado: bia é participante de um bolão do concurso 0 (cenário acima)
select is((select vinculo->>'tem_vinculo' from resultado_confirmacao where operador_id = testes.operador('bia')), 'true');
-- edição: nova proposta substitui a provisória e aprovação do hash antigo falha
select interno.propor_resultado(testes.concurso(9001), 'manual', '{1,2,3,4,5,6}', '{}', null, testes.operador('ana')) \gset v1_
select interno.propor_resultado(testes.concurso(9001), 'manual', '{1,2,3,4,5,7}', '{}', null, testes.operador('ana'));
select throws_ok(format($$ select interno.confirmar_resultado(%L, testes.operador('bia'), '{1,2,3,4,5,6}', '{}') $$, :'v1_id'),
  'P0001', 'versao_desatualizada');
-- API diz outra coisa e a manual não declarou divergência: fica divergente
select interno.propor_resultado(testes.concurso(9002), 'api_caixa', '{1,2,3,4,5,6}', '{}');
select interno.propor_resultado(testes.concurso(9002), 'manual', '{1,2,3,4,5,9}', '{}', null, testes.operador('ana')) \gset m_
select is((interno.confirmar_resultado(:'m_id', testes.operador('bia'), '{1,2,3,4,5,9}', '{}')).estado, 'divergente');
select is((select count(*) from resultado where concurso_id = testes.concurso(9002) and estado = 'oficial'), 0::bigint);
select is((select count(*) from notificacao where tipo = 'alerta_resultado_equipe'
           and referencia = format('concurso:%s:alerta:api_manual_divergem', testes.concurso(9002))), 2::bigint,
  'ana e bia (equipe de resultado) avisadas pelo enfileirar_aviso');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` → FAIL (`function interno.confirmar_resultado does not exist`).
- [ ] **Step 3: Implementar** `interno.confirmar_resultado`, `interno.vinculo_operador` e `interno.alertar_equipe_resultado` (avisos só por `interno.enfileirar_aviso`, nunca insert direto em `notificacao`; ocorrência por `interno.abrir_ocorrencia_sistema`), e o modelo `alerta_resultado_equipe`.
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f11): dupla confirmacao do resultado sobre o mesmo hash"`

---

### Tarefa F11.4: Edge `buscar_resultado` com fonte de reserva

**Files:**
- Create: `supabase/functions/buscar_resultado/index.ts`
- Create: `supabase/functions/buscar_resultado/fontes.ts`
- Create: `supabase/functions/buscar_resultado/fixtures/caixa_megasena.json`, `fixtures/comunitaria_megasena.json`, `fixtures/caixa_sem_rateio.json`
- Test: `supabase/functions/buscar_resultado/fontes_test.ts`, `supabase/functions/buscar_resultado/index_test.ts`

**Interfaces:**
- Consumes: cliente de serviço e verificação do token das tarefas agendadas em `supabase/functions/_shared/infra/` (F00/F10); `interno.propor_resultado` (F11.2) e `interno.alertar_equipe_resultado` (F11.3), chamadas por `rpc` com o cliente de serviço (o esquema `interno` é acessado só com `service_role`).
- Produces (`fontes.ts`):
  - `type ResultadoFonte = { concurso: number; dezenas: number[]; faixas: Partial<Record<"sena"|"quina"|"quadra", { ganhadores: number; valor_ct: number | null; base: "bruto" }>>; bruto: string }`
  - `lerCaixa(json: unknown, concurso: number): ResultadoFonte | null` — campos `numero`, `listaDezenas` (strings "04"), `listaRateioPremio[]` com `faixa` (1 = sena, 2 = quina, 3 = quadra), `numeroDeGanhadores`, `valorPremio`.
  - `lerComunitaria(json: unknown, concurso: number): ResultadoFonte | null` — campos `concurso`, `dezenas`, `premiacoes[]` com `faixa`, `ganhadores`, `valorPremio`.
  - `reaisParaCentavos(valor: number | string): number` — converte por texto (`Number(valor).toFixed(2)` sem o ponto), nunca `valor * 100`.
  - `buscarFonte(url: string, timeoutMs = 8000): Promise<unknown | null>` — `fetch` com `AbortSignal.timeout`, cabeçalho `Accept: application/json`; erro HTTP, timeout ou JSON inválido → `null`.
  - `decidir(caixa: ResultadoFonte | null, comunitaria: ResultadoFonte | null): { acao: "propor"; origem: "api_caixa" | "api_comunitaria"; resultado: ResultadoFonte } | { acao: "alertar"; motivo: "fontes_divergentes" | "sem_resultado_api" }` — as duas iguais nas dezenas: propõe a da Caixa; só uma: propõe a que veio; dezenas diferentes: alerta `fontes_divergentes`; nenhuma: alerta `sem_resultado_api`.
- `index.ts`: `POST {concurso_id, concurso_numero}` com o token das tarefas; URLs das fontes em variáveis de ambiente da Edge `RESULTADO_URL_CAIXA` e `RESULTADO_URL_COMUNITARIA` (com `{concurso}` no texto), não são segredo mas não ficam no código. `fonte_hash` = `sha256Hex` (F01) do corpo bruto. O alerta `sem_resultado_api` só é enviado quando o corpo pede (`alertar_sem_resultado: true`), para o cron mandar uma vez depois da janela.
- Resposta: `200 {acao, origem?, resultado_id?}`; `401` sem token.

- [ ] **Step 1: Escrever os testes que falham**

```ts
// fontes_test.ts
import { assertEquals } from "jsr:@std/assert";
import { decidir, lerCaixa, lerComunitaria, reaisParaCentavos } from "./fontes.ts";
const caixa = JSON.parse(await Deno.readTextFile(new URL("./fixtures/caixa_megasena.json", import.meta.url)));

Deno.test("reaisParaCentavos não perde centavo", () => {
  assertEquals(reaisParaCentavos(1234.56), 123456);
  assertEquals(reaisParaCentavos("0.1"), 10);
  assertEquals(reaisParaCentavos(588_891_021.48), 58_889_102_148);
});
Deno.test("lerCaixa normaliza dezenas e faixas", () => {
  const r = lerCaixa(caixa, 2950)!;
  assertEquals(r.dezenas, [4, 10, 17, 29, 44, 55]);
  assertEquals(r.faixas.quina?.base, "bruto");
});
Deno.test("lerCaixa recusa concurso errado e formato mudado", () => {
  assertEquals(lerCaixa(caixa, 2951), null);
  assertEquals(lerCaixa({ numero: 2950, dezenas: "x" }, 2950), null);
});
Deno.test("lerCaixa aceita resultado sem rateio ainda publicado", async () => {
  const sem = JSON.parse(await Deno.readTextFile(new URL("./fixtures/caixa_sem_rateio.json", import.meta.url)));
  assertEquals(lerCaixa(sem, 2950)!.faixas, {});
});
Deno.test("decidir: divergência alerta, ausência alerta, uma fonte propõe", () => {
  const a = lerCaixa(caixa, 2950)!;
  const b = { ...a, dezenas: [1, 2, 3, 4, 5, 6] };
  assertEquals(decidir(a, b), { acao: "alertar", motivo: "fontes_divergentes" });
  assertEquals(decidir(null, null), { acao: "alertar", motivo: "sem_resultado_api" });
  assertEquals(decidir(null, a).acao, "propor");
});
```

`index_test.ts`: com `fetch` substituído por stub, `POST` sem token → 401; com as duas fontes iguais → chama `propor_resultado` uma vez com `p_origem = 'api_caixa'` e `p_dezenas = [4,10,17,29,44,55]`.

- [ ] **Step 2: Rodar e ver falhar** — `deno test supabase/functions/buscar_resultado` → FAIL (`Module not found "./fontes.ts"`).
- [ ] **Step 3: Implementar `fontes.ts` e `index.ts`.** Capturar uma resposta real de cada fonte (concurso já sorteado) para as fixtures, trocando só o número para 2950 e as dezenas para 04 10 17 29 44 55 (valores fictícios dos testes; o número real da Virada 2026 é confirmado na F17 e chega à Edge por `concurso_numero`); a API da Caixa não é documentada, então o leitor valida cada campo e devolve `null` em qualquer forma inesperada.
- [ ] **Step 4: Rodar e ver passar** — `deno test supabase/functions/buscar_resultado` → `ok | 7 passed | 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat(f11): edge buscar_resultado com fonte de reserva"`

---

### Tarefa F11.5: Agendamento da busca e do processamento (pg_cron)

**Files:**
- Create: `supabase/migrations/1104_cron_resultado.sql`
- Test: `supabase/tests/database/F11_cron_resultado.test.sql`

**Interfaces:**
- Consumes: `public.concurso.sorteio_previsto_em` (seed: 2026-12-31 20:00-03), `pg_cron`, `pg_net`, segredos do Vault `url_funcoes` e `token_tarefas` (os mesmos das outras chamadas cron → Edge, F14; nunca no texto do job).
- Produces:
  - `interno.deve_buscar_resultado(p_concurso_id uuid, p_agora timestamptz) returns boolean` — verdadeiro de `sorteio_previsto_em - 5 min` até existir versão `oficial`; a cada minuto nas primeiras 2 h; depois a cada 15 min até 72 h; depois falso.
  - `interno.deve_alertar_sem_resultado(p_concurso_id uuid, p_agora timestamptz) returns boolean` — verdadeiro uma vez quando passaram 30 min do sorteio previsto sem nenhuma versão vinda da API.
  - `interno.boloes_para_processar(p_limite int default 50) returns table (bolao_id uuid, resultado_id uuid)` — bolões em `registrado` ou `sorteado` (e `rateado`/`encerrado`, para registrar retificação) do concurso cuja versão corrente (oficial; senão a última `provisorio`) ainda não tem linhas em `conferencia_jogo`. Exclui bolões com `registro_nao_declarado_em`.
  - Jobs: `resultado_buscar` (`* * * * *`) chama a Edge `buscar_resultado` por `net.http_post` para cada concurso com `deve_buscar_resultado`; `resultado_processar` (`* * * * *`) chama a Edge `processar_resultado` com o lote de `boloes_para_processar`.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
\ir _apoio/F11_cenarios.psql
select plan(6);
-- sorteio previsto (seed de dev) 2026-12-31 20:00 -03 = 23:00Z
select ok(not interno.deve_buscar_resultado(testes.concurso(0), '2026-12-31T22:50:00Z'));
select ok(interno.deve_buscar_resultado(testes.concurso(0), '2026-12-31T23:01:00Z'));
select ok(not interno.deve_buscar_resultado(testes.concurso(0), '2027-01-03T23:01:00Z'), 'para depois de 72 h');
select ok(interno.deve_alertar_sem_resultado(testes.concurso(0), '2026-12-31T23:31:00Z'));
select testes.cenario_bolao('registrado', testes.jogos_virada(), '{1,2,3}') \gset b_
select testes.entrar_servico();
select interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,10,17,29,44,55}', '{}');
select is((select count(*) from interno.boloes_para_processar() where bolao_id = :'b_cenario_bolao'), 1::bigint);
select testes.cenario_bolao('montado_nao_declarado', testes.jogos_virada(), '{}') \gset n_
select is((select count(*) from interno.boloes_para_processar() where bolao_id = :'n_cenario_bolao'), 0::bigint);
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` → FAIL (`function interno.deve_buscar_resultado does not exist`).
- [ ] **Step 3: Implementar** as três funções (`set search_path = ''`) e os dois jobs (`cron.schedule`), lendo `url_funcoes` e `token_tarefas` do Vault dentro da função chamada pelo job.
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f11): agendamento da busca e do processamento do resultado"`

---

### Tarefa F11.6: `aplicar_resultado` (gravação da conferência, transição e avisos)

**Files:**
- Create: `supabase/migrations/1105_aplicar_resultado.sql`
- Test: `supabase/tests/database/F11_aplicar_resultado.test.sql`

**Interfaces:**
- Consumes: `public.travar_bolao`, `public.registrar_evento` (F02); `public.registro_jogo` (F09, status `registrado` / `nao_registrado`, versão vigente); `interno.enfileirar_aviso_membros` (F14.1; modelo `resultado_conferido` do catálogo da F14); `interno.alertar_equipe_resultado` (F11.3); canal Broadcast privado do bolão (o mesmo que as fases anteriores usam, via `realtime.send`).
- Produces:
  - `interno.ler_entrada_conferencia(p_bolao_id uuid, p_resultado_id uuid) returns jsonb` = `{"bolao_id", "resultado_id", "sorteadas": int[], "jogos": [{"jogo_id", "ordem", "dezenas": int[], "registrado": bool, "dezenas_reais": int[] | null, "registro_versao": int | null}]}` — jogos da lista selada, com o registro vigente.
  - `interno.combinacoes(n int, k int) returns bigint` — C(n,k), 0 para k < 0 ou k > n.
  - `interno.aplicar_resultado(p_bolao_id uuid, p_resultado_id uuid, p_conferencia jsonb) returns jsonb` — `p_conferencia = [{"jogo_id", "registro_versao", "acertos", "contagens": {"sena","quina","quadra"}, "vale_para_premio"}]`; devolve `{"estado_bolao", "premiado": bool, "resumo": {"sena","quina","quadra"}}`. `security definer`, `set search_path = ''`, execute só `service_role`.
  - Linha `resultado_corrigido` em `public.modelo_aviso` (`insert … on conflict do nothing`): título "Resultado do {bolao} corrigido", corpo "{resumo}", link `/bolao/{bolao_id}/resultado`.
- Regras:
  - `travar_bolao`. Recusa bolão com `registro_nao_declarado_em` (`registro_nao_declarado`) e estados fora de `registrado`, `sorteado`, `rateado`, `encerrado` (`estado_invalido`).
  - Confere a entrada: cada jogo da lista selada aparece uma vez (`conferencia_inconsistente`); `acertos` = interseção das dezenas usadas (reais se registrado, planejadas se não) com as sorteadas; `contagens[j] = combinacoes(k, j) × combinacoes(n − k, 6 − j)` para j = 6, 5, 4; `vale_para_premio` só se o registro vigente é `registrado` (D-05). Diferença → `conferencia_inconsistente`.
  - Idempotente: `insert … on conflict (resultado_id, jogo_id) do nothing`; segunda chamada com a mesma versão devolve o mesmo resumo sem evento nem aviso novo.
  - Resultado `provisorio`: grava as linhas, evento `resultado_provisorio`, Broadcast `resultado`; sem aviso de prêmio (L-43) e sem mudar estado.
  - Resultado `oficial` e bolão `registrado`: estado → `sorteado`; eventos `resultado_oficial` (dados: versão, origem, `conteudo_hash` hex, número de confirmações e quantas com vínculo, sem identificar operador) e `resultado_aplicado` (resumo); depois dos eventos, `interno.enfileirar_aviso_membros(p_bolao_id, 'resultado_conferido', format('resultado:%s:bolao:%s', p_resultado_id, p_bolao_id), jsonb_build_object('resumo', <"O bolão foi premiado! 1 quina · 3 quadras" ou "Não foi dessa vez — N jogos conferidos">), array['participante','organizador','coorganizador'])` (um aviso por pessoa; a referência deduplica no reprocessamento); Broadcast.
  - Resultado `oficial` com bolão já `sorteado` de versão anterior (retificação): grava as novas linhas, evento `resultado_corrigido` com `{"dezenas_mudaram": bool}`, aviso `resultado_corrigido` pelo mesmo `interno.enfileirar_aviso_membros` (referência `resultado:<id>:bolao:<id>:corrigido`). Bolão `rateado` ou `encerrado`: só evento `resultado_corrigido` e, se as dezenas mudaram, `interno.alertar_equipe_resultado(<concurso>, 'retificacao_apos_rateio', p_bolao_id)`; estado não muda (o bloqueio de repasses é da F12).

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
\ir _apoio/F11_cenarios.psql
select plan(8);
-- jogo 1: 6 dezenas com 4 acertos; jogo 2: 8 dezenas com 5; jogo 3: 8 dezenas com 6;
-- jogo 5 registrado com dezenas reais 04,10,17,22,44,55 (5 acertos); jogo 4 = mesmo do 5, não registrado
select testes.cenario_bolao('registrado', testes.jogos_casos_8_3(), '{1,2,3,5}') \gset b_
select testes.entrar_servico();
select interno.propor_resultado(testes.concurso(0), 'manual', '{4,10,17,29,44,55}', '{}', null, testes.operador('ana')) \gset r_
select interno.confirmar_resultado(:'r_id', testes.operador('bia'), '{4,10,17,29,44,55}', '{}');
select throws_ok(format($$ select interno.aplicar_resultado(%L, %L, '[]') $$, :'b_cenario_bolao', :'r_id'),
  'P0001', 'conferencia_inconsistente');
select is(interno.aplicar_resultado(:'b_cenario_bolao', :'r_id', testes.conferencia_esperada_8_3(:'b_cenario_bolao'))->>'estado_bolao', 'sorteado');
select is((select contagens from conferencia_jogo c join jogo j on j.id = c.jogo_id where j.ordem = 2),
  '{"sena":0,"quina":3,"quadra":15}'::jsonb);
select is((select contagens from conferencia_jogo c join jogo j on j.id = c.jogo_id where j.ordem = 3),
  '{"sena":1,"quina":12,"quadra":15}'::jsonb);
select is((select vale_para_premio from conferencia_jogo c join jogo j on j.id = c.jogo_id where j.ordem = 4), false,
  'não registrado: teria acertado, sem prêmio');
-- idempotente
select interno.aplicar_resultado(:'b_cenario_bolao', :'r_id', testes.conferencia_esperada_8_3(:'b_cenario_bolao'));
select is((select count(*) from evento_auditoria where bolao_id = :'b_cenario_bolao' and tipo = 'resultado_aplicado'), 1::bigint);
select is((select count(*) from notificacao where tipo = 'resultado_conferido' and bolao_id = :'b_cenario_bolao'),
  (select count(*) from testes.membros(:'b_cenario_bolao')));
-- provisório não avisa prêmio
select testes.cenario_bolao('registrado', testes.jogos_casos_8_3(), '{1}') \gset p_
select interno.aplicar_resultado(:'p_cenario_bolao', testes.resultado_provisorio(0), testes.conferencia_esperada_8_3(:'p_cenario_bolao'));
select is((select count(*) from notificacao where bolao_id = :'p_cenario_bolao' and tipo like 'resultado_%'), 0::bigint);
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` → FAIL (`function interno.aplicar_resultado does not exist`).
- [ ] **Step 3: Implementar** `interno.ler_entrada_conferencia`, `interno.combinacoes` e `interno.aplicar_resultado` (avisos só por `interno.enfileirar_aviso_membros`) e o modelo `resultado_corrigido`; acrescentar a `_apoio/F11_cenarios.psql` `testes.jogos_casos_8_3()`, `testes.conferencia_esperada_8_3()` e `testes.resultado_provisorio(p_numero int)` com os valores do §8.3.
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f11): aplicar_resultado com conferencia validada e avisos"`

---

### Tarefa F11.7: Edge `processar_resultado` com `conferirLista`

**Files:**
- Create: `supabase/functions/processar_resultado/index.ts`
- Create: `supabase/functions/processar_resultado/processar.ts`
- Test: `supabase/functions/processar_resultado/processar_test.ts`

**Interfaces:**
- Consumes: `conferirLista(jogos: JogoSelado[], sorteadas: number[]): ConferenciaLista` de `_shared/dominio/conferencia.ts` (F01); `interno.ler_entrada_conferencia` e `interno.aplicar_resultado` (F11.6); token das tarefas (F11.5 chama).
- Produces:
  - `paraJogosSelados(entrada: EntradaConferencia): JogoSelado[]` — mapeia cada jogo: registrado usa `dezenas_reais`; não registrado usa as planejadas e é marcado como não registrado (o tipo `JogoSelado` é o da F01; o mapeamento fica neste arquivo).
  - `paraConferenciaRpc(entrada: EntradaConferencia, c: ConferenciaLista): ConferenciaRpc[]` — formato do `p_conferencia` da F11.6.
  - `processarBolao(rpc: RpcServico, bolaoId: string, resultadoId: string): Promise<{ bolaoId: string; ok: boolean; erro?: string }>`.
  - `index.ts`: `POST {itens: [{bolao_id, resultado_id}]}`; processa em sequência; erro de um bolão não para o lote (o cron repete no minuto seguinte).

- [ ] **Step 1: Escrever o teste que falha**

```ts
import { assertEquals } from "jsr:@std/assert";
import { paraConferenciaRpc, paraJogosSelados, processarBolao } from "./processar.ts";
import { conferirLista } from "../_shared/dominio/conferencia.ts";

const entrada = {
  bolao_id: "b1", resultado_id: "r1", sorteadas: [4, 10, 17, 29, 44, 55],
  jogos: [
    { jogo_id: "j5", ordem: 5, dezenas: [4, 10, 17, 22, 44, 55], registrado: true, dezenas_reais: [4, 10, 17, 22, 44, 55], registro_versao: 1 },
    { jogo_id: "j4", ordem: 4, dezenas: [4, 10, 17, 22, 44, 55], registrado: false, dezenas_reais: null, registro_versao: null },
    { jogo_id: "j2", ordem: 2, dezenas: [4, 10, 17, 29, 44, 1, 2, 3], registrado: true, dezenas_reais: [1, 2, 3, 4, 10, 17, 29, 44], registro_versao: 1 },
  ],
};
Deno.test("jogo corrigido usa o bilhete real e vale prêmio; omitido só 'teria acertado'", () => {
  const c = paraConferenciaRpc(entrada, conferirLista(paraJogosSelados(entrada), entrada.sorteadas));
  assertEquals(c.find((x) => x.jogo_id === "j5"), { jogo_id: "j5", registro_versao: 1, acertos: 5,
    contagens: { sena: 0, quina: 1, quadra: 0 }, vale_para_premio: true });
  assertEquals(c.find((x) => x.jogo_id === "j4")!.vale_para_premio, false);
  assertEquals(c.find((x) => x.jogo_id === "j2")!.contagens, { sena: 0, quina: 3, quadra: 15 });
});
Deno.test("processarBolao chama aplicar_resultado uma vez com a conferência", async () => {
  const chamadas: string[] = [];
  const rpc = async (nome: string) => { chamadas.push(nome); return nome === "ler_entrada_conferencia" ? entrada : { estado_bolao: "sorteado" }; };
  assertEquals((await processarBolao(rpc, "b1", "r1")).ok, true);
  assertEquals(chamadas, ["ler_entrada_conferencia", "aplicar_resultado"]);
});
```

- [ ] **Step 2: Rodar e ver falhar** — `deno test supabase/functions/processar_resultado` → FAIL (`Module not found "./processar.ts"`).
- [ ] **Step 3: Implementar** `processar.ts` e `index.ts`.
- [ ] **Step 4: Rodar e ver passar** — `deno test supabase/functions/processar_resultado` → `ok | 2 passed | 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat(f11): edge processar_resultado com conferirLista"`

---

### Tarefa F11.8: `ler_resultado_bolao` (projeção para G01 e G02)

**Files:**
- Create: `supabase/migrations/1106_ler_resultado_bolao.sql`
- Test: `supabase/tests/database/F11_ler_resultado_bolao.test.sql`

**Interfaces:**
- Consumes: `public.exigir_papel` (F02), `conferencia_jogo`, `resultado`, `bilhete` (F10), `cota_elegivel` / `fechamento` (F08).
- Produces: `public.ler_resultado_bolao(p_bolao_id uuid) returns jsonb` — `security definer`, `stable`, `set search_path = ''`, comentário `rpc:autenticado`, execute para `authenticated`; começa com `public.exigir_papel(p_bolao_id, array['organizador','coorganizador','participante'])`. Forma:

```json
{"estado_bolao": "registrado", "registro_nao_declarado": false,
 "contagem": {"sorteio_previsto_em": "...", "jogos_registrados": 150, "jogos_nao_registrados": 0,
              "codigo_publico": "A3F9-77C2", "fotos_com_hash": 30, "cotas_pagas": 36, "total_pago_ct": 90000},
 "resultado": null | {"versao": 1, "estado": "provisorio|oficial", "origem": "api_caixa|api_comunitaria|manual",
              "dezenas": [4,10,17,29,44,55], "oficial_em": null, "faixas": {}},
 "premiado": false, "resumo": {"sena": 0, "quina": 0, "quadra": 0},
 "jogos": [{"ordem": 5, "dezenas": [4,10,17,22,44,55], "acertadas": [4,10,17,44,55],
            "contagens": {"sena":0,"quina":1,"quadra":0}, "vale_para_premio": true, "teria_acertado": false, "corrigido": true}]}
```

- Regras: resultado mostrado = versão `oficial` corrente; sem ela, a última `provisorio` (G02 marca "Provisório · aguardando confirmação"). `divergente` e `substituido` nunca aparecem. `jogos` lista só os que têm alguma contagem > 0, ordenados por ordem. `teria_acertado` = não vale para prêmio e alguma contagem > 0. Sem dados pessoais. Não membro → `sem_permissao`.

- [ ] **Step 1: Escrever o teste que falha** (`\ir _apoio/F11_cenarios.psql`; login por `testes.entrar_como`/`testes.entrar_anonimo` da F02) — com a fábrica: (a) visitante e perfil de outro bolão → `throws_ok … 'sem_permissao'`; (b) antes do resultado, `resultado` é `null` e `contagem.jogos_registrados` = 4 no cenário `jogos_casos_8_3` com `{1,2,3,5}`; (c) com provisório, `resultado.estado` = `provisorio`; (d) com oficial, `resumo` = `{"sena":1,"quina":16,"quadra":31}` (jogo 1: 1 quadra; jogo 2: 3 quinas e 15 quadras; jogo 3: 1 sena, 12 quinas e 15 quadras; jogo 5: 1 quina) e o jogo 4 com `teria_acertado = true`; (e) bolão com `registro_nao_declarado_em` → `registro_nao_declarado = true` e `jogos = []`.
- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` → FAIL (`function public.ler_resultado_bolao does not exist`).
- [ ] **Step 3: Implementar `public.ler_resultado_bolao`.**
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f11): leitura do resultado e da conferencia por bolao"`

---

### Tarefa F11.9: Edge `painel_resultado` (porta da equipe para X09)

**Files:**
- Create: `supabase/functions/painel_resultado/index.ts`
- Create: `supabase/functions/painel_resultado/acoes.ts`
- Test: `supabase/functions/painel_resultado/acoes_test.ts`

**Interfaces:**
- Consumes: `interno.propor_resultado`, `interno.exigir_operador_resultado` (F11.2), `interno.confirmar_resultado` (F11.3), `public.equipe_papel` (F02; papel vigente = `ativo and revogado_em is null`). Edge publicada com verificação de JWT do Supabase. Padrão da reconciliação (item 7): a Edge tira o operador do JWT e chama as RPCs `interno.*` com `p_operador_id`; a F15 reusa este padrão no X06.
- Produces: `POST` com `Authorization: Bearer <JWT da pessoa da equipe>` e corpo:
  - `{"acao": "listar", "concurso_id"}` → versões do concurso (`versao`, `estado`, `origem`, `criado_em`, `confirmacoes`, `faixas`) **sem** as dezenas das versões que o operador ainda não confirmou (L-70: a segunda pessoa digita antes de ver).
  - `{"acao": "propor", "concurso_id", "dezenas", "faixas", "motivo_divergencia"?}` → `resultado`.
  - `{"acao": "confirmar", "resultado_id", "dezenas", "faixas"}` → `resultado`; se virou `oficial`, chama a Edge `processar_resultado` com os bolões do concurso (mesmo lote da F11.5) para não esperar o cron.
  - `autorizar(cliente, jwt): Promise<{ operadorId: string }>` em `acoes.ts`: lê `auth.getUser(jwt)`, resolve o `perfil.id` do usuário e exige papel `resultado` vigente em `public.equipe_papel` (a RPC confere de novo por `interno.exigir_operador_resultado`); senão `403 {"codigo":"sem_permissao"}`. O operador vem do JWT, nunca do corpo.
  - Erros das RPCs devolvidos como `409 {"codigo": "<codigo_snake>"}`.

- [ ] **Step 1: Escrever o teste que falha** — `acoes_test.ts` com cliente falso: JWT sem papel → 403 `sem_permissao`; `listar` não devolve `dezenas` de versão sem confirmação do operador e devolve para versão que ele propôs; `confirmar` repassa `p_operador_id` do JWT mesmo com `operador_id` forjado no corpo; erro `conteudo_diferente` da RPC → 409 com o código.
- [ ] **Step 2: Rodar e ver falhar** — `deno test supabase/functions/painel_resultado` → FAIL (`Module not found "./acoes.ts"`).
- [ ] **Step 3: Implementar `acoes.ts` e `index.ts`.**
- [ ] **Step 4: Rodar e ver passar** — `deno test supabase/functions/painel_resultado` → `ok | 4 passed | 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat(f11): edge painel_resultado para a equipe"`

---

### Tarefa F11.10: Painel interno X09 — resultado manual com duas pessoas

**Files:**
- Create: `app/lib/painel/main_painel.dart` (ponto de entrada separado, fora do `go_router` do app)
- Create: `app/lib/painel/resultado/painel_resultado_repositorio.dart`
- Create: `app/lib/painel/resultado/tela_x09_resultado.dart`
- Test: `app/test/painel/resultado/tela_x09_resultado_test.dart`

**Interfaces:**
- Consumes: `supabaseProvider`, `ErroApp`, `mensagemDoCodigo`, `temaCotaCerta()` (F00); login por telefone (F03); Edge `painel_resultado` (F11.9).
- Produces:
  - `class PainelResultadoRepositorio { Future<List<VersaoResultado>> listar(String concursoId); Future<VersaoResultado> propor(String concursoId, List<int> dezenas, Map<String, dynamic> faixas, {String? motivoDivergencia}); Future<VersaoResultado> confirmar(String resultadoId, List<int> dezenas, Map<String, dynamic> faixas); }` e `final painelResultadoRepositorioProvider`.
  - `class TelaX09Resultado extends ConsumerWidget` — lista as versões do concurso; "Propor resultado" (6 campos de dezena, faixas sena/quina/quadra com ganhadores e valor em reais convertido para centavos, motivo se houver API divergente); "Confirmar" em dois passos: (1) digitar as 6 dezenas sem ver a proposta; (2) ver as faixas propostas, conferir com a fonte e tocar "Confirmar".
  - Build: `flutter build web -t lib/painel/main_painel.dart --output build/painel` (publicado em endereço separado, só para a equipe: proposta `equipe.cotacerta.app` atrás do Cloudflare Access, item 25 da reconciliação; confirmar com o Gava).
- Textos: "Digite as dezenas como estão na fonte oficial.", "Outra pessoa da equipe precisa confirmar.", "Resultado oficial. Os bolões estão sendo conferidos.", erros por `mensagemDoCodigo` (`conteudo_diferente` → "As dezenas não batem com a proposta. Confira a fonte.").

- [ ] **Step 1: Escrever o teste que falha** — widget test com repositório falso: no passo 1 da confirmação, nenhum texto com as dezenas propostas aparece na árvore; dezena repetida desabilita "Continuar"; resposta `ErroApp('conteudo_diferente')` mostra a mensagem acima; sucesso com estado `oficial` mostra "Resultado oficial. Os bolões estão sendo conferidos."
- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/painel/resultado` → FAIL (arquivo inexistente).
- [ ] **Step 3: Implementar** repositório, tela e `main_painel.dart`.
- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test test/painel` → `No issues found!` e `All tests passed!`
- [ ] **Step 5: Commit** — `git commit -m "feat(f11): painel interno X09 de resultado manual"`

---

### Tarefa F11.11: Telas G01 (contagem) e G02 (resultado)

**Files:**
- Create: `app/lib/funcionalidades/resultado/dados/resultado_repositorio.dart`
- Create: `app/lib/funcionalidades/resultado/estado/resultado_providers.dart`
- Create: `app/lib/funcionalidades/resultado/telas/tela_g01_contagem.dart`
- Create: `app/lib/funcionalidades/resultado/telas/tela_g02_resultado.dart`
- Create: `app/lib/funcionalidades/resultado/telas/mensagem_resultado.dart`
- Modify: `app/lib/rotas.dart` (rotas `/bolao/:id/contagem` e `/bolao/:id/resultado`)
- Test: `app/test/funcionalidades/resultado/tela_g01_contagem_test.dart`, `tela_g02_resultado_test.dart`, `mensagem_resultado_test.dart`

**Interfaces:**
- Consumes: `chamarRpc`, `formatarCentavos`, `formatarDataHora`, `rotasProvider` (F00); `ler_resultado_bolao` (F11.8); canal Broadcast do bolão (evento `resultado`) já usado pelas fases anteriores.
- Produces:
  - `class ResultadoBolao` (espelha o JSON da F11.8) com `factory ResultadoBolao.fromJson(Map<String, dynamic>)`.
  - `class ResultadoRepositorio { Future<ResultadoBolao> ler(String bolaoId); }`; `final resultadoBolaoProvider = FutureProvider.family<ResultadoBolao, String>` que se invalida ao receber o evento `resultado` no canal do bolão.
  - `String mensagemResultado(ResultadoBolao r, String nomeBolao)` — texto do botão "Avisar o grupo" (WhatsApp).
  - `TelaG01Contagem`, `TelaG02Resultado` (`ConsumerWidget`).
- Regras de tela (02 §G01/G02): G01 com relógio até `sorteio_previsto_em`, checklist (jogos registrados, lista selada com código, fotos com hash, cotas pagas e total), item vermelho "Registro não declarado" quando a flag vem verdadeira (D-13.4), "fora do prêmio, devolução registrada" para jogos não registrados (D-05); ao zerar, "Aguardando apuração oficial das dezenas..."; evento `resultado` oferece ir para G02. G02 com selo `Resultado oficial · conferido às HH:MM` ou `Provisório · aguardando confirmação`, fonte "Conferido pela equipe" quando `origem = manual`, banner "O bolão foi premiado! 1 quina · 3 quadras" ou "Não foi dessa vez — N jogos conferidos", jogos premiados com acertos destacados, "Teria acertado, mas não foi registrado" e, se provisório, "Valores oficiais entram após confirmação" e botão de rateio desabilitado. Botões: `Ver divisão do prêmio` (G03, só oficial e premiado), `Ver resumo e encerrar` (G06, oficial sem prêmio), `Avisar o grupo`.

- [ ] **Step 1: Escrever os testes que falham**

```dart
test('mensagemResultado resume as faixas do oficial', () {
  final r = ResultadoBolao.fromJson(fixtureOficialPremiado); // resumo {sena:0, quina:1, quadra:3}
  expect(mensagemResultado(r, 'Bolão da Firma'),
      contains('O bolão foi premiado! 1 quina · 3 quadras'));
});
testWidgets('G02 provisório não libera o rateio', (t) async {
  await t.pumpWidget(comResultado(fixtureProvisorio, const TelaG02Resultado(bolaoId: 'b1')));
  expect(find.text('Provisório · aguardando confirmação'), findsOneWidget);
  expect(find.text('Valores oficiais entram após confirmação'), findsOneWidget);
  expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Ver divisão do prêmio')).onPressed, isNull);
});
testWidgets('G02 mostra jogo não registrado como teria acertado', (t) async {
  await t.pumpWidget(comResultado(fixtureOficialComOmitido, const TelaG02Resultado(bolaoId: 'b1')));
  expect(find.text('Teria acertado, mas não foi registrado'), findsOneWidget);
});
testWidgets('G01 mostra registro não declarado em vermelho', (t) async {
  await t.pumpWidget(comResultado(fixtureNaoDeclarado, const TelaG01Contagem(bolaoId: 'b1')));
  expect(find.text('Registro não declarado'), findsOneWidget);
});
```

- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/funcionalidades/resultado` → FAIL (arquivos inexistentes).
- [ ] **Step 3: Implementar** modelo, repositório, providers, as duas telas, `mensagemResultado` e as rotas.
- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- [ ] **Step 5: Commit** — `git commit -m "feat(f11): telas G01 e G02"`

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful.` (arquivos `F11_*.test.sql`).
- `deno test supabase/functions/buscar_resultado supabase/functions/processar_resultado supabase/functions/painel_resultado` → `ok | 13 passed | 0 failed`.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`.
- Ensaio local (`supabase start`): com o cenário da fábrica em `registrado` no concurso do seed (número 0, sorteio 31/12/2026 20:00), a API simulada propõe o provisório, G02 mostra "Provisório"; duas contas da equipe (papel `resultado` em `equipe_papel`) confirmam no X09; em até 1 minuto o bolão está `sorteado`, G02 mostra "Resultado oficial" e cada membro tem um aviso `resultado_conferido`.
- Nenhuma migração da F11 cria `equipe_papel`, `cota_equipe`, `interno.eh_equipe()` ou `interno.exigir_papel_equipe` (vêm da F02), nem insere direto em `notificacao`: `grep -nE "create table (public\.)?equipe_papel|insert into (public\.)?notificacao" supabase/migrations/11*.sql` → sem saída.

## Riscos e pontos de atenção

- A API da Caixa não é documentada e pode bloquear chamadas de fora do Brasil ou exigir cabeçalhos; testar a partir do projeto em sa-east-1 antes de 20/12 e manter o X09 ensaiado como caminho principal da noite do sorteio (31/12/2026). Horário e número do concurso são confirmados na F17; até lá o seed usa 31/12 20:00 e número 0.
- A Caixa costuma publicar as dezenas antes do rateio por faixa: o oficial pode sair sem `faixas`; a atualização das faixas é uma nova versão com nova dupla confirmação (a conferência não muda; só a estimativa da F12).
- `equipe_papel`, o papel de banco `cota_equipe`, `interno.eh_equipe()` e `interno.exigir_papel_equipe(p_papel text)` vêm da F02 (reconciliação, item 7); a F11 só consome. Se a F02 mudar a forma de ligar `session_user` ao perfil (hoje `equipe_papel.db_role`), ajustar só `interno.exigir_operador_resultado`.
- A ocorrência de sistema do tipo `resultado_equipe` consta no `check` de `ocorrencia.tipo` (F15.2; reconciliação, item 30).
- O formato de `JogoSelado` e `ConferenciaLista` é da F01; se os campos tiverem outros nomes, ajustar só `paraJogosSelados`/`paraConferenciaRpc`.
- Conferência de resultado provisório também é gravada (linhas por `resultado_id`), para G02 mostrar a simulação identificada; só o oficial muda estado e avisa prêmio.
- MFA da equipe é proposta no `04`; nesta fase o controle é o papel vigente em `equipe_papel` mais as duas pessoas. Ligar MFA (aal2, como a F15 exige no X06) no `painel_resultado` antes do lançamento se a equipe já tiver TOTP.
