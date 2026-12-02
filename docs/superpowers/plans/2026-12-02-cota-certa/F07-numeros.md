# F07 — Números: sugestões, ranking e surpresinha — plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** o participante com cota paga sugere até 6 dezenas (ou deixa no surpresinha) sem que ninguém, nem o organizador, veja a sugestão dele; o grupo vê só agregados e, depois do fechamento, o ranking; a ordem do ranking com desempate pela semente comprometida é uma função pura reproduzível em TS e em Dart.

**Architecture:** tabela `sugestao` com RLS que só deixa o próprio participante ler a sua linha; gravação só pela RPC `salvar_sugestao`; leitura agregada por `ler_resumo_sugestoes`; a contagem de votos que a F08 congela em `fechar_bolao` vem de `interno.ranking_sugestoes`. A ordenação final (votos e desempate pela semente) fica em `_shared/dominio/ranking.ts`, com port em `app/lib/dominio/verificacao/ranking.dart` e vetores em `vetores/ranking.json`, porque a semente só é revelada no selo.

**Tech Stack:** Postgres 15 + pgTAP, Deno 2 (`deno test`), Flutter Web (`flutter_riverpod`).

**Spec:** `docs/fluxo/DECISOES.md` (D-13.12, D-14.1); `01-backend.md` §2 (`sugestao`), §4 (`salvar_sugestao`, `ler_resumo_sugestoes`), §7 (sugestões invisíveis a todos), §8.2 (semente, `entrada_hash`); `02-frontend.md` E01; `03-passo-a-passo.md` Etapa 6 e L-33, L-34, L-35.

## Cabeçalho da fase

- **Objetivo:** etapa 6 do passo a passo: sugestões secretas, surpresinha, ranking congelável e desempate reproduzível.
- **Depende de:** F06 (cota `paga`, reserva `desistente`, devolução registrada, cenários `_apoio/F06_cenarios.psql`), F04 (`bolao.modo_numeros`, compromisso da semente), F02 (`travar_bolao`, `exigir_papel`, `registrar_evento`, `config_vigente`, gancho `interno.exigir_sem_suspensao`, esquema `testes`), F01 (`canonicalizar`, `sha256Hex` em TS e Dart). O lembrete de sugerir (D-04) é da F14 (`interno.lembrar_sugerir_dezenas`); esta fase não enfileira aviso.
- **Entrega:** tabela `sugestao`; RPCs `salvar_sugestao`, `ler_resumo_sugestoes`; RPC interna `interno.ranking_sugestoes`; `ordenarRanking` em TS e Dart com vetores; tela E01 com a visão do ranking depois do fechamento.
- **Decisões aplicadas:** D-13.12 (compromisso publicado antes de qualquer sugestão; ranking vinculado no fechamento), D-14.1 com L-33 (organizador não vê sugestões), L-34 (sugestão de cota reembolsada sai do ranking), L-35 (desempate pela semente comprometida), D-04 (lembrete de sugerir é aviso da F14).
- **Telas:** E01 (`/bolao/:id/sugerir`). A exibição do ranking dentro de E02 é da F08 e usa `ler_resumo_sugestoes`.

## Review Focus

1. Organizador tentando ler sugestões por `select` direto ou por RPC: nunca recebe dezenas de outra pessoa, nem antes nem depois do fechamento (teste em F07.1 e F07.3).
2. Sugestão salva no último segundo antes de `fecha_em` e outra um segundo depois: vale o relógio do servidor; a segunda recebe `sugestoes_encerradas` mesmo que o cron de fechamento ainda não tenha rodado (teste em F07.2).
3. Participante que desistiu e teve a devolução registrada depois de sugerir: a sugestão continua gravada, mas sai da contagem e do ranking (teste em F07.3).
4. Dezena repetida, fora de 1..60, lista vazia ou 7 dezenas enviadas direto à RPC: recusa `dezenas_invalidas` (teste em F07.2).
5. Empate entre dezenas: a mesma semente sempre gera a mesma ordem em TS e em Dart (vetor compartilhado em F07.4 e F07.5).

## Convenções desta fase

- Cenários de teste: `supabase/tests/database/_apoio/F07_cenarios.psql` (extensão `.psql` para não rodar como teste), incluído com `\ir _apoio/F07_cenarios.psql`; ele inclui `\ir F06_cenarios.psql` e usa o apoio comum do esquema `testes` (F02, `F02_00_apoio.test.sql`: `testes.criar_usuario`, `testes.entrar_como`, `testes.sair`). Acrescenta só o que falta: `testes.bolao_sugestoes()` (bolão `aberto`, `modo_numeros = 'sugestoes'`, fecha em `now() + 1 day`, sugestões A–F do teste da F07.3), `testes.pagar(p_reserva uuid)`, `testes.definir_fecha_em(p_bolao uuid, p_fecha_em timestamptz)` e `testes.definir_estado(p_bolao uuid, p_estado text)` (se a F06 ainda não os tiver). Arquivos de teste `supabase/tests/database/F07_<assunto>.test.sql`.
- Migrações `supabase/migrations/07NN_<assunto>.sql` (0701, 0702, 0703).
- Funções `security definer` com `set search_path = ''` e todos os objetos qualificados (`public.`, `interno.`, `extensions.`). As chamáveis pelo app levam o comentário `rpc:autenticado` (`comment on function … is 'rpc:autenticado'`); `interno.*` sem grant ao cliente.
- Valores de `bolao.modo_numeros` (check da F04): `sugestoes`, `surpresinha`, `manual`.
- Papéis do bolão: `organizador`, `coorganizador`, `participante` (sem sublinhado).
- Ranking (reconciliação, item 20): um voto por participante por dezena, sem peso por cota; desempate pela chave `ranking-desempate-v1` com a semente (F07.4).

---

### Tarefa F07.1: Tabela `sugestao` com RLS do próprio participante

**Files:**
- Create: `supabase/migrations/0701_sugestao.sql`
- Create: `supabase/tests/database/_apoio/F07_cenarios.psql`
- Test: `supabase/tests/database/F07_sugestao_tabela.test.sql`

**Interfaces:**
- Produces: `public.sugestao (id uuid pk, bolao_id uuid not null, participante_id uuid not null, dezenas smallint[] null, surpresinha boolean not null default false, atualizada_em timestamptz not null default now())`.
  - Único `(bolao_id, participante_id)`. Check: `surpresinha` e `dezenas is null`, ou `not surpresinha` e `array_length(dezenas,1) between 1 and 6`. FK `participante_id` → `participante`.
  - RLS ligada; `revoke all` de `anon` e `revoke insert, update, delete` de `authenticated`; política de leitura única para `authenticated`: `exists (select 1 from public.participante p where p.id = participante_id and p.perfil_id = (select auth.uid()))`. Sem política para organizador ou co-organizador (L-33). Fora da publicação `supabase_realtime`.

- [ ] **Step 1: Write the failing test**

```sql
\ir _apoio/F07_cenarios.psql
begin;
select plan(5);
select has_table('public','sugestao','sugestao existe');
-- A e B sugeriram (os cenários inserem como superusuário)
select testes.entrar_como(:'perfil_a');
select is((select count(*) from public.sugestao)::int, 1, 'A lê só a própria');
select testes.entrar_como(:'organizador');
select is((select count(*) from public.sugestao)::int, 0, 'organizador não lê sugestões (L-33)');
select throws_ok($$ update public.sugestao set dezenas = '{1}' $$, '42501', null, 'cliente não escreve');
reset role;
select throws_ok($$ insert into public.sugestao(bolao_id, participante_id, dezenas) select bolao_id, participante_id, '{1,2,3,4,5,6,7}' from public.sugestao limit 1 $$, '23514', null, 'no máximo 6');
select * from finish();
rollback;
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `relation "public.sugestao" does not exist`.

- [ ] **Step 3: Implement** a migração e os cenários.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0701_sugestao.sql supabase/tests/database/_apoio/F07_cenarios.psql supabase/tests/database/F07_sugestao_tabela.test.sql
git commit -m "feat(f07): tabela sugestao visivel so ao proprio participante"
```

---

### Tarefa F07.2: `salvar_sugestao` (dezenas ou surpresinha)

**Files:**
- Create: `supabase/migrations/0702_salvar_sugestao.sql`
- Test: `supabase/tests/database/F07_salvar_sugestao.test.sql`

**Interfaces:**
- Consumes: `public.travar_bolao`, `public.config_vigente` (campos `universo` e `base`), `public.registrar_evento` (F02); `interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid)` (gancho da F02, corpo da F15).
- Produces: `public.salvar_sugestao(p_bolao_id uuid, p_dezenas smallint[] default null, p_surpresinha boolean default false) returns jsonb` → `{"dezenas":[...]|null,"surpresinha":bool,"atualizada_em","pode_alterar_ate"}`. Comentário `rpc:autenticado`.
  - Ator por `auth.uid()` (`nao_autenticado` sem sessão); chama `interno.exigir_sem_suspensao(auth.uid(), p_bolao_id)` logo depois de `public.travar_bolao`; precisa ser participante do bolão com ao menos uma cota `paga` cuja reserva não esteja `desistente` (`cota_nao_paga`).
  - Bolão `aberto` e `now() < fecha_em` (`sugestoes_encerradas`; o relógio vale mesmo antes do cron de fechamento). `modo_numeros = 'sugestoes'` (`modo_sem_sugestoes`).
  - `p_surpresinha = true` grava `dezenas = null`. Senão, `p_dezenas` com 1 a `config.base` (6) dezenas distintas em `1..config.universo` (60) (`dezenas_invalidas`); gravadas em ordem crescente.
  - Upsert por `(bolao_id, participante_id)`; `atualizada_em = now()`.
  - Evento `sugestao_salva` com `dados = '{}'` (sem dezenas, sem participante — 03 Etapa 6). Nenhum aviso.

- [ ] **Step 1: Write the failing test**

```sql
\ir _apoio/F07_cenarios.psql
begin;
select plan(8);
select testes.entrar_como(:'perfil_a');
select is(public.salvar_sugestao(:'bolao', '{58,6,10,17,23,41}') -> 'dezenas', '[6,10,17,23,41,58]'::jsonb, 'grava em ordem crescente');
select is((public.salvar_sugestao(:'bolao', null, true)) -> 'dezenas', 'null'::jsonb, 'surpresinha limpa as dezenas');
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{1,2,3,4,5,6,7}'), 'P0001', 'dezenas_invalidas');
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{10,10}'), 'P0001', 'dezenas_invalidas');
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{0,61}'), 'P0001', 'dezenas_invalidas');
select testes.entrar_como(:'perfil_nao_pago');
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{1}'), 'P0001', 'cota_nao_paga');
reset role;
select testes.definir_fecha_em(:'bolao', now() - interval '1 second'); -- estado ainda aberto
select testes.entrar_como(:'perfil_a');
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{1}'), 'P0001', 'sugestoes_encerradas');
reset role;
select is((select dados from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'sugestao_salva' order by seq desc limit 1), '{}'::jsonb, 'evento sem dezenas');
select * from finish();
rollback;
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.salvar_sugestao(uuid, smallint[], boolean) does not exist`.

- [ ] **Step 3: Implement** a RPC (`security definer`, `set search_path = ''` com objetos qualificados, `revoke execute` de `public, anon`, `grant execute` a `authenticated`, `comment on function public.salvar_sugestao(uuid, smallint[], boolean) is 'rpc:autenticado'`).

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0702_salvar_sugestao.sql supabase/tests/database/F07_salvar_sugestao.test.sql
git commit -m "feat(f07): salvar_sugestao com validacao de dezenas, prazo e cota paga"
```

---

### Tarefa F07.3: `ler_resumo_sugestoes` e `interno.ranking_sugestoes`

**Files:**
- Create: `supabase/migrations/0703_resumo_ranking.sql`
- Test: `supabase/tests/database/F07_resumo_ranking.test.sql`

**Interfaces:**
- Produces:
  - `interno.ranking_sugestoes(p_bolao_id uuid) returns jsonb` (`security definer`, `set search_path = ''`; sem grant a `anon`/`authenticated`, só `service_role` e funções internas; é a fonte dos votos que a F08 congela no fechamento e põe em `interno.canonico_entrada_v1`). Conta, para cada dezena, quantos participantes elegíveis a sugeriram: um voto por participante por dezena, sem peso por cota (reconciliação, item 20). Elegível = tem cota `paga` com reserva não `desistente` e sugestão com `surpresinha = false` (L-34: devolução registrada libera a cota e a pessoa sai). Retorno: `[{"dezena":10,"votos":4}, ...]` ordenado por `votos` desc e `dezena` asc (ordem de transporte, sem semente; o desempate real é da F07.4, pela chave `ranking-desempate-v1`). Sem sugestões: `[]`. A F08 converte para `[[dezena,votos],...]` por dezena crescente no `canonico_entrada_v1`.
  - `public.ler_resumo_sugestoes(p_bolao_id uuid) returns jsonb` (comentário `rpc:autenticado`; `security definer`, `set search_path = ''`; acesso por `public.exigir_papel(p_bolao_id, array['organizador','coorganizador','participante'])`, não membro `sem_permissao`):
    - Sempre: `{"pessoas_que_sugeriram": n, "total_dezenas": n, "pode_alterar_ate": fecha_em, "modo": modo_numeros, "minha": {"dezenas", "surpresinha", "atualizada_em"} | null, "posso_sugerir": bool}`. `minha` só do próprio usuário; contagens só de elegíveis.
    - Com o bolão em `fechado` ou depois: acrescenta `"ranking": <interno.ranking_sugestoes>` (agregado por dezena; nunca quem sugeriu o quê).
    - O organizador e o `coorganizador` recebem o mesmo formato; `minha` é a do próprio usuário só se ele for participante pago.

- [ ] **Step 1: Write the failing test** (sugestões dos cenários: A `{4,10,17,23,41,58}` com 2 cotas pagas, B `{10,17,23,30,41,55}`, C `{10,17,44,51,58,60}`, D `{3,10,23}`, E surpresinha, F `{1,2,3}` com devolução registrada)

```sql
\ir _apoio/F07_cenarios.psql
begin;
select plan(7);
select testes.entrar_como(:'perfil_a');
select is((public.ler_resumo_sugestoes(:'bolao'))->>'pessoas_que_sugeriram', '4', 'F saiu (L-34), E é surpresinha');
select is((public.ler_resumo_sugestoes(:'bolao'))->>'total_dezenas', '21', '6+6+6+3');
select ok(not (public.ler_resumo_sugestoes(:'bolao') ? 'ranking'), 'sem ranking antes do fechamento');
select testes.entrar_como(:'organizador');
select is((public.ler_resumo_sugestoes(:'bolao'))->'minha', 'null'::jsonb, 'organizador não vê sugestões alheias');
select throws_ok(format('select interno.ranking_sugestoes(%L)', :'bolao'), '42501', null, 'cliente não chama a contagem interna');
reset role;
select is(interno.ranking_sugestoes(:'bolao') -> 0, '{"dezena":10,"votos":4}'::jsonb, 'dezena 10 com 4 votos (A tem 2 cotas e vale 1 voto)');
select testes.definir_estado(:'bolao', 'fechado');
select testes.entrar_como(:'perfil_b');
select is(jsonb_array_length(public.ler_resumo_sugestoes(:'bolao') -> 'ranking'), 12, 'ranking com 12 dezenas depois do fechamento');
select * from finish();
rollback;
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.ler_resumo_sugestoes(uuid) does not exist`.

- [ ] **Step 3: Implement** as duas funções (`security definer`, `set search_path = ''`; `revoke execute on function interno.ranking_sugestoes(uuid) from public, anon, authenticated`; `grant execute` de `public.ler_resumo_sugestoes` a `authenticated` com `comment … is 'rpc:autenticado'`).

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0703_resumo_ranking.sql supabase/tests/database/F07_resumo_ranking.test.sql
git commit -m "feat(f07): resumo agregado das sugestoes e contagem de votos para o fechamento"
```

---

### Tarefa F07.4: `ordenarRanking` com desempate pela semente (TS) e vetores

**Files:**
- Create: `supabase/functions/_shared/dominio/ranking.ts`
- Create: `vetores/ranking.json`
- Test: `supabase/functions/_shared/dominio/ranking_test.ts`

**Interfaces:**
- Consumes: `canonicalizar` (`jcs.ts`), `sha256Hex` (`hash.ts`) — F01.
- Produces:
  - `export type VotoDezena = { dezena: number; votos: number };`
  - `export function contarVotos(sugestoes: number[][]): VotoDezena[]` — uma sugestão por participante (único no banco), um voto por participante por dezena, sem peso por cota (reconciliação, item 20); saída em ordem de transporte (votos desc, dezena asc).
  - `export async function chaveDesempate(sementeHex: string, dezena: number): Promise<string>` = `sha256Hex(canonicalizar({ dezena, semente: sementeHex, v: "ranking-desempate-v1" }))`.
  - `export async function ordenarRanking(votos: VotoDezena[], sementeHex: string): Promise<number[]>` — ordena por `votos` desc e, no empate, por `chaveDesempate` asc (comparação de strings hex). Devolve só as dezenas. A Edge `processar_lista` (F08) aplica `ordenarRanking` aos votos de `interno.ler_entrada_montagem` com a semente decifrada e passa o resultado a `await montarJogos(...)` (F01, `Promise<ListaMontada>`) como ranking já ordenado.
  - Erro `semente_invalida` se `sementeHex` não tem 64 hex minúsculos.

- [ ] **Step 1: Write the failing test** (valores calculados com SHA-256 sobre o JSON canônico)

```ts
import { assertEquals, assertRejects } from "jsr:@std/assert";
import { chaveDesempate, contarVotos, ordenarRanking } from "./ranking.ts";

const SEMENTE = "0000000000000000000000000000000000000000000000000000000000000001";
const SUGESTOES = [[4, 10, 17, 23, 41, 58], [10, 17, 23, 30, 41, 55], [10, 17, 44, 51, 58, 60], [3, 10, 23]];

Deno.test("chave de desempate da dezena 10", async () => {
  assertEquals(await chaveDesempate(SEMENTE, 10), "ba0f27fdb528424278d8170e74622fe386eab93fcb1244955443a2fcffad0b9c");
});
Deno.test("contagem", () => {
  assertEquals(contarVotos(SUGESTOES).slice(0, 3), [{ dezena: 10, votos: 4 }, { dezena: 17, votos: 3 }, { dezena: 23, votos: 3 }]);
});
Deno.test("ordem com empates resolvidos pela semente", async () => {
  assertEquals(await ordenarRanking(contarVotos(SUGESTOES), SEMENTE), [10, 17, 23, 58, 41, 60, 30, 51, 3, 44, 55, 4]);
});
Deno.test("sem sugestões", async () => {
  assertEquals(await ordenarRanking([], SEMENTE), []);
});
Deno.test("semente inválida", async () => {
  await assertRejects(() => ordenarRanking([], "xyz"), Error, "semente_invalida");
});
```

`vetores/ranking.json`: `[{"semente": SEMENTE, "sugestoes": SUGESTOES, "ordem": [10,17,23,58,41,60,30,51,3,44,55,4]}]`, percorrido pelo mesmo teste.

- [ ] **Step 2: Run test to verify it fails**

Run: `deno test supabase/functions/_shared/dominio/ranking_test.ts`
Expected: FAIL com `Module not found "ranking.ts"`.

- [ ] **Step 3: Implement** `ranking.ts` (calcula todas as chaves com `Promise.all` e depois ordena de forma síncrona).

- [ ] **Step 4: Run test to verify it passes**

Run: `deno test supabase/functions/_shared/dominio`
Expected: `ok | N passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/_shared/dominio/ranking.ts supabase/functions/_shared/dominio/ranking_test.ts vetores/ranking.json
git commit -m "feat(f07): ranking de dezenas com desempate pela semente e vetores"
```

---

### Tarefa F07.5: Port Dart de `ordenarRanking` (verificação pública)

**Files:**
- Create: `app/lib/dominio/verificacao/ranking.dart`
- Test: `app/test/dominio/verificacao/ranking_test.dart`

**Interfaces:**
- Consumes: `canonicalizar`, `sha256Hex` em Dart (F01, `app/lib/dominio/verificacao/`); `vetores/ranking.json` (lido no teste por caminho relativo `../vetores/ranking.json`, como os demais vetores da F01).
- Produces: `class VotoDezena { final int dezena; final int votos; }`, `List<VotoDezena> contarVotos(List<List<int>> sugestoes)`, `String chaveDesempate(String sementeHex, int dezena)`, `List<int> ordenarRanking(List<VotoDezena> votos, String sementeHex)` — mesma regra da F07.4. A F13 usa em "Refaça o sorteio".

- [ ] **Step 1: Write the failing test**

```dart
test('mesma ordem do vetor compartilhado', () {
  final vetores = jsonDecode(File('../vetores/ranking.json').readAsStringSync()) as List;
  for (final v in vetores) {
    final sugestoes = (v['sugestoes'] as List).map((s) => (s as List).cast<int>()).toList();
    expect(ordenarRanking(contarVotos(sugestoes), v['semente'] as String), (v['ordem'] as List).cast<int>());
  }
});
test('chave da dezena 10', () {
  expect(chaveDesempate('0' * 63 + '1', 10), 'ba0f27fdb528424278d8170e74622fe386eab93fcb1244955443a2fcffad0b9c');
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd app && flutter test test/dominio/verificacao/ranking_test.dart`
Expected: FAIL com `Undefined name 'ordenarRanking'`.

- [ ] **Step 3: Implement** `ranking.dart`.

- [ ] **Step 4: Run test to verify it passes**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/dominio/verificacao/ranking.dart app/test/dominio/verificacao/ranking_test.dart
git commit -m "feat(f07): port Dart do ranking com os mesmos vetores"
```

---

### Tarefa F07.6: App — tela E01 Sugerir números

**Files:**
- Create: `app/lib/funcionalidades/numeros/dados/numeros_repositorio.dart`
- Create: `app/lib/funcionalidades/numeros/estado/numeros_providers.dart`
- Create: `app/lib/funcionalidades/numeros/telas/tela_sugerir.dart`
- Create: `app/lib/funcionalidades/numeros/telas/grade_dezenas.dart`
- Modify: `app/lib/rotas.dart` (rota `/bolao/:id/sugerir`)
- Modify: `app/lib/nucleo/erros.dart` (`cota_nao_paga`: "Pague sua cota primeiro para sugerir números"; `sugestoes_encerradas`: "O bolão já fechou"; `modo_sem_sugestoes`: "Neste bolão os números não vêm de sugestões"; `dezenas_invalidas`: "Escolha de 1 a 6 dezenas diferentes, de 01 a 60")
- Test: `app/test/funcionalidades/numeros/tela_sugerir_test.dart`

**Interfaces:**
- Consumes: `chamarRpc` (F00); RPCs `salvar_sugestao`, `ler_resumo_sugestoes` (F07.2, F07.3).
- Produces:
  - `class ResumoSugestoes { final int pessoas, totalDezenas; final DateTime podeAlterarAte; final List<int>? minhas; final bool surpresinha, possoSugerir; final List<({int dezena, int votos})>? ranking; }`
  - `class NumerosRepositorio { Future<ResumoSugestoes> lerResumo(String bolaoId); Future<ResumoSugestoes> salvar(String bolaoId, List<int> dezenas); Future<ResumoSugestoes> deixarNoSurpresinha(String bolaoId); }` (`salvar` envia `p_dezenas`; `deixarNoSurpresinha` envia `p_surpresinha: true`; depois relê o resumo).
  - `final resumoSugestoesProvider = FutureProvider.family<ResumoSugestoes, String>`.
  - `class GradeDezenas extends StatelessWidget` (`selecionadas`, `onAlternar`, `maximo = 6`; bolas `01`–`60` com área de toque ≥ 44 px e rótulo de acessibilidade "Dezena 07, selecionada").
  - `class TelaSugerir extends ConsumerStatefulWidget` (`bolaoId`).

Regras da tela (02 E01): instrução "Sugira até 6 dezenas. Ninguém vê as dos outros antes do fechamento."; contador "18 pessoas já sugeriram · 108 dezenas"; resumo "N de 6"; "Dá para trocar até 30/12 às 18:00" (`formatarDataHora`); ao tentar a 7ª: "Já tem 6 dezenas escolhidas"; `Salvar minhas dezenas` desabilitado com 0 selecionadas; `Deixar no surpresinha`; sucesso: "Dezenas salvas. Dá para trocar até <data/hora>"; sem conexão: mantém a seleção e pede conexão para salvar; erros pelos códigos acima. Com `ranking != null` (bolão fechado): grade só leitura com as próprias dezenas marcadas e a lista "Ranking do grupo" (dezena e votos), sem nomes.

- [ ] **Step 1: Write the failing test**

```dart
testWidgets('bloqueia a sétima dezena', (t) async {
  await t.pumpWidget(appDeTeste(rota: '/bolao/b1/sugerir', numeros: RepoNumerosFalso(resumo: resumoAberto())));
  await t.pumpAndSettle();
  for (final d in ['01', '02', '03', '04', '05', '06']) { await t.tap(find.text(d)); }
  await t.tap(find.text('07'));
  await t.pump();
  expect(find.text('Já tem 6 dezenas escolhidas'), findsOneWidget);
  expect(find.text('6 de 6'), findsOneWidget);
});
testWidgets('salvar envia as dezenas e mostra o prazo', (t) async { /* repo.salvas == [1,2,3]; texto 'Dezenas salvas. Dá para trocar até 30/12 às 18:00' */ });
testWidgets('surpresinha chama deixarNoSurpresinha', (t) async { /* ... */ });
testWidgets('cota não paga mostra a mensagem do código', (t) async { /* ErroApp('cota_nao_paga') */ });
testWidgets('depois do fechamento mostra o ranking sem nomes', (t) async { /* ranking [(10,4),(17,3)] → '10 · 4 votos' */ });
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd app && flutter test test/funcionalidades/numeros`
Expected: FAIL com `TelaSugerir isn't defined`.

- [ ] **Step 3: Implement** repositório, provider, grade, tela e rota.

- [ ] **Step 4: Run tests to verify they pass**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/numeros app/lib/rotas.dart app/lib/nucleo/erros.dart app/test/funcionalidades/numeros
git commit -m "feat(f07): tela E01 de sugestao de dezenas com surpresinha e ranking"
```

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful.` (inclui `F07_*.test.sql` e a varredura de segurança da F02: `salvar_sugestao` e `ler_resumo_sugestoes` com `rpc:autenticado`, `interno.ranking_sugestoes` sem grant ao cliente, todas com `search_path = ''`).
- `deno test supabase/functions/_shared/dominio` → `ok | N passed | 0 failed`, com `ranking_test.ts`.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`, com o teste Dart lendo `vetores/ranking.json`.
- Roteiro manual: dois participantes pagos sugerem; o organizador abre E01 e vê só as contagens; um terceiro não pago recebe "Pague sua cota primeiro para sugerir números"; com `fecha_em` no passado, salvar mostra "O bolão já fechou".

## Riscos e pontos de atenção

- **Encaixe com a F01 e a F08.** `montarJogos` (F01, `Promise<ListaMontada>`) recebe `EntradaMontagem.ranking: number[]` já ordenado; a Edge `processar_lista` (F08) monta esse campo com `ordenarRanking`. O `entrada_hash` da F08 (`interno.canonico_entrada_v1`) usa os votos `[[dezena,votos]]` por dezena crescente, derivados de `interno.ranking_sugestoes` (sem semente), porque a semente só é revelada no selo (D-13.12). A F01 (`calcularEntradaHash`, F01.4) usa a mesma forma e o mesmo vetor (reconciliação, item 32).
- **Peso do voto (reconciliação, item 20).** Um voto por participante por dezena, independentemente de quantas cotas ele tem; desempate pela chave `ranking-desempate-v1` com a semente. Se o Gava quiser peso por cota, muda só `interno.ranking_sugestoes` e `contarVotos`, com novos vetores.
- **Participante pago depois de sugerir que tem o pagamento desfeito** (F06.5): a sugestão fica gravada e sai da contagem enquanto ele não tiver cota paga; volta se pagar de novo antes do fechamento.
- **Evento `sugestao_salva` a cada troca** aumenta a cadeia de auditoria; o evento não leva dezenas nem participante, para não vazar quem sugeriu quando.
- **Nomes de `modo_numeros`** vêm do check da F04 (`sugestoes|surpresinha|manual`).
- **Suspensão.** `salvar_sugestao` chama o gancho `interno.exigir_sem_suspensao` (F02); a F15 só troca o corpo do gancho.
