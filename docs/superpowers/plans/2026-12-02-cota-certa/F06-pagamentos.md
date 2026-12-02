# F06 — Pagamentos no modo simples: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** o participante paga a reserva por Pix direto na chave do organizador (BR Code e QR gerados pelo app), avisa "Já paguei", e o organizador confirma, recusa ou marca divergência, troca a chave só até o fechamento, registra desistência, devolução e transferência de cota.

**Architecture:** tabelas `pagamento`, `pagamento_cota`, `ajuste_cota` e `ciencia_chave_pix` com RLS fechada; toda mudança é RPC `security definer` que trava o bolão (`travar_bolao`) e grava evento (`registrar_evento`) e aviso (`interno.enfileirar_aviso`/`interno.enfileirar_aviso_membros`, F14.1) na mesma transação. O BR Code é uma função TS pura em `_shared/dominio/pix_brcode.ts`, implementada e testada na Tarefa F04.8 (a F06 só confere os vetores e consome); a Edge `gerar_pix_cota` decifra a chave pela RPC interna `interno.preparar_pagamento` e monta o copia e cola. App Flutter em `app/lib/funcionalidades/pagamentos/`.

**Tech Stack:** Postgres 15 + pgTAP + pg_cron, Deno 2 (`deno test`), Flutter Web (`flutter_riverpod`, `go_router`, `qr_flutter`, `url_launcher`).

**Spec:** `docs/fluxo/DECISOES.md`; `docs/fluxo/01-backend.md` §2 (`pagamento`, `pagamento_cota`, `ajuste_cota`, `chave_pix_historico`), §3 (estados da cota, reserva e pagamento), §4 (catálogo), §5 (Pix de cotas, item 6 e 7), §6 (expirar reservas), §7 (RLS); `02-frontend.md` D01, D03, D05, D06, "Trocar chave Pix", §4; `03-passo-a-passo.md` Etapas 4 e 5 e L-06, L-07, L-09, L-29, L-30, L-31, L-56; `04-fluxos-de-apoio.md` fluxo 5.

## Cabeçalho da fase

- **Objetivo:** fechar as etapas 4 e 5 do modo simples (D-07): instrução de Pix, declaração do participante, conciliação manual pelo organizador e exceções (desistência, devolução, transferência, troca de chave).
- **Depende de:** F05 (reserva, cota, participante, verificacao_cota, `interno.ofertar_vaga`, `interno.emitir_verificacao_cota`, `interno.revogar_verificacao_cota`), F04 (`chave_pix_historico`, `combinado_versao`, `convite`, `interno.cifrar_chave_pix`/`interno.decifrar_chave_pix`, `interno.normalizar_chave_pix`, `public.mascarar_chave_pix`; Tarefa F04.8 com o BR Code `pix_brcode.ts`), F02 (helpers, apoio de teste `testes`, `public.executar_idempotente`, gancho `interno.exigir_sem_suspensao`). **Pré-requisito antecipado:** a Tarefa F14.1 (`notificacao`, `interno.enfileirar_aviso` e `interno.enfileirar_aviso_membros`) só depende da F02 e é executada antes desta fase; todas as RPCs abaixo gravam avisos só por ela (nunca insert direto em `notificacao`), com tipos, referências e params da tabela de `F14-avisos.md`.
- **Entrega:** RPCs `informar_pagamento`, `conciliar_pagamentos_manuais`, `alterar_recebedor_pix`, `confirmar_aviso_pix`, `registrar_desistencia`, `registrar_devolucao`, `transferir_cota`, `listar_pessoas`, `gerar_texto_lembrete`; RPCs internas `interno.preparar_pagamento` e `interno.expirar_reservas` (pg_cron a cada minuto); Edge `gerar_pix_cota`; telas D01, D03, D05, D06 e "Trocar chave Pix".
- **Decisões aplicadas:** D-01 (confirmação até `conciliacao_ate`; desfazer até lá), D-04 (avisos), D-07 (só modo simples), D-13.11 (pendência de verificação: "Achei o Pix" ou "Não encontrei"), D-13.24 (troca de chave só até o fechamento), D-13.27 (sem pausa de 24 h; Pix na chave antiga conferido pelo organizador), D-13.28 (nome do recebedor com aviso), D-13.30 (sem devolução por desistência depois do fechamento; transferência até o sorteio), D-14.1 (L-06, L-07, L-08, L-09, L-31, L-36), D-14.3 (telefone só para o organizador).
- **Telas:** D01 (`/bolao/:id/pix/:reservaId`), D03 (`/bolao/:id/pessoas`, organizador e visão de membro), D05 (`/bolao/:id/cobrar`), D06 (`/bolao/:id/alerta-chave`), Trocar chave Pix (`/bolao/:id/chave-pix`). D02 e D04 (modo automático) ficam na F16; X14 e a tela X15 completa ficam na F08, reusando as RPCs desta fase.

## Review Focus

1. Duas confirmações simultâneas da mesma reserva (organizador com duas abas): uma confirma, a outra devolve `pagamento_ja_confirmado` no item; nunca duas alocações ativas para a mesma cota (teste em F06.4).
2. Confirmação no limite de `conciliacao_ate`: vale o relógio do servidor sob lock; um segundo depois, o item volta `prazo_conciliacao_encerrado` (teste em F06.5).
3. Troca de chave com reserva aberta: o QR seguinte já sai com a chave nova, a tentativa antiga continua conciliável e aparece com `possivel_chave_antiga` (testes em F06.7 e F06.10).
4. Participante tentando confirmar a própria cota chamando a RPC: recusa `sem_permissao`; `interno.*` não é executável por `authenticated` (testes em F06.1 e F06.4).
5. Registro de devolução repetido (toque duplo): a soma devolvida nunca passa do devido e a mesma chave de comando não grava duas vezes (teste em F06.8).

## Convenções desta fase

- Apoio comum de teste: o esquema `testes` da F02 (`supabase/tests/database/F02_00_apoio.test.sql`): `testes.criar_usuario`, `testes.criar_bolao`, `testes.dar_papel`, `testes.entrar_como`, `testes.entrar_servico`, `testes.sair`. Cenários desta fase em `supabase/tests/database/_apoio/F06_cenarios.psql` (extensão `.psql` para não rodar como teste; inclui os cenários da F05 com `\ir`), incluídos em cada teste com `\ir _apoio/F06_cenarios.psql`. Funções de cenário acrescentadas em `testes`: `testes.bolao_aberto(p_cotas int default 10, p_cota_ct bigint default 2500) returns uuid` (sobre `testes.criar_bolao`, com convite `FIRMA26` e chave Pix vigente), `testes.reservar(p_bolao uuid, p_perfil uuid, p_qtd int) returns uuid` (reserva `ativa`, cotas `reservada`), `testes.organizador(p_bolao uuid) returns uuid`, `testes.fechar`, `testes.definir_conciliacao_ate`, `testes.definir_estado`, `testes.trocar_chave` e `testes.cenario_pagamento_informado`. Todo teste abre com `\ir _apoio/F06_cenarios.psql` e `begin;` e termina com `select * from finish(); rollback;` (omitidos nos trechos abaixo quando não aparecem); `testes.sair()` volta ao papel `postgres`.
- Esquema `interno` (01 §7): criado na F02 (sem acesso do cliente).
- Toda RPC pública: `security definer`, `set search_path = ''`, objetos qualificados (`public.`, `interno.`, `extensions.`), ator por `auth.uid()`, comentário `rpc:autenticado` (`comment on function ... is 'rpc:autenticado'`), `revoke execute ... from public, anon` e `grant execute ... to authenticated`. Toda função `interno.*`: `grant execute` só a `service_role`.
- Gancho de suspensão (reconciliação item 9): as RPCs em que alguém age sobre o bolão chamam `perform interno.exigir_sem_suspensao(<perfil do ator>, p_bolao_id)` logo depois de `public.travar_bolao`: `interno.preparar_pagamento` (só ao criar tentativa nova), `informar_pagamento`, `alterar_recebedor_pix`, `registrar_desistencia` e `transferir_cota`. Não chamam: `conciliar_pagamentos_manuais` e `registrar_devolucao` (resolver pagamento e devolver dinheiro nunca ficam bloqueados), `confirmar_aviso_pix`, `listar_pessoas`, `gerar_texto_lembrete` e `interno.expirar_reservas`. Na F02 o gancho é vazio; a F15 só troca o corpo.
- Comandos reenviáveis recebem `p_chave text` (8 a 200 caracteres, check da F02) e usam `public.executar_idempotente(p_chave, '<nome_da_rpc>:<bolao_id>', <entrada jsonb>)`; repetição devolve o resultado gravado por `interno.gravar_resultado_comando` (lido com `interno.resultado_comando`); mesma chave com entrada diferente → `idempotencia_conflito` (F02.9).
- Estado ativo da reserva: o nome é o da F05 (aqui escrito `ativa`); estados de cota: `livre`, `reservada`, `aguardando_pagamento`, `paga` (01 §3).

---

### Tarefa F06.1: Tabelas de pagamento, ajuste e ciência da chave, com RLS fechada

**Files:**
- Create: `supabase/migrations/0601_pagamento.sql`
- Create: `supabase/tests/database/_apoio/F06_cenarios.psql`
- Test: `supabase/tests/database/F06_tabelas.test.sql`

**Interfaces:**
- Consumes: `public.bolao` (F02), `public.chave_pix_historico` (F04), `public.reserva`, `public.cota`, `public.participante` (F05); apoio `testes.*` (F02).
- Produces:
  - `public.pagamento` (01 §2) com colunas extras: `informado_em timestamptz`, `confirmado_em timestamptz`, `nota text`, `chave_repeticao text`, `criado_em timestamptz default now()`. `meio` ∈ `pix_chave | pix_abacatepay | dinheiro | autodeclarado`. `estado` ∈ `criado | aguardando | informado | verificando | confirmado | divergente | expirado | cancelado | verificacao_pendente | nao_localizado | devolvido_parcial | devolvido`. Únicos: `(bolao_id, txid)` quando `txid` não nulo; `(reserva_id, chave_repeticao)` quando não nulo.
  - `public.pagamento_cota (pagamento_id, cota_id, valor_alocado_ct, ativo bool)`; PK composta; índice único parcial `(cota_id) where ativo` (uma alocação confirmada por cota).
  - `public.ajuste_cota` (01 §2) com colunas extras: `reserva_id uuid`, `valor_devolvido_ct bigint not null default 0`, `motivo text`, `chave_fato text not null`, `criado_em`, `atualizado_em`. `tipo` ∈ `desistencia | fora_do_jogo | verificacao | excesso | duplicidade | transferencia | cancelamento | nao_registrado`. `estado` ∈ `pendente | parcial | devolvido | registrado | nao_localizado | cancelado`. Único `(bolao_id, chave_fato)`. Check `valor_devolvido_ct <= valor_ct`. `comprovante_id uuid` sem FK (a F10 acrescenta a FK para `arquivo`).
  - `public.ciencia_chave_pix (participante_id uuid, chave_versao_id uuid, confirmada_em timestamptz default now())`, PK composta.
  - RLS ligada nas quatro. `revoke insert, update, delete` de `anon, authenticated`. Políticas de leitura: titular lê o próprio `pagamento` e o próprio `ajuste_cota` (via `reserva.participante_id → participante.perfil_id = auth.uid()` ou `titular_origem_id/titular_destino_id`); nenhuma outra leitura direta.
  - Nenhuma das quatro tabelas entra na publicação `supabase_realtime` (01 §7).

- [ ] **Step 1: Write the failing test** `F06_tabelas.test.sql`

```sql
\ir _apoio/F06_cenarios.psql
begin;
select plan(9);
select has_table('public','pagamento','pagamento existe');
select has_table('public','ajuste_cota','ajuste_cota existe');
select has_table('public','ciencia_chave_pix','ciencia existe');
select col_type_is('public','pagamento','valor_esperado_ct','bigint','dinheiro em bigint');
select ok((select relrowsecurity from pg_class where oid='public.pagamento'::regclass),'RLS ligada');
-- participante B não lê o pagamento de A
select testes.cenario_pagamento_informado() as c \gset
select testes.entrar_como(:'c'::jsonb->>'perfil_b');
select is((select count(*) from public.pagamento)::int, 0, 'B não vê pagamento de A');
select throws_ok($$ insert into public.pagamento(bolao_id) values (gen_random_uuid()) $$, '42501', null, 'cliente não insere');
select testes.sair();
select throws_ok($$ insert into public.pagamento_cota select pagamento_id, cota_id, valor_alocado_ct, true from public.pagamento_cota limit 1 $$, '23505', null, 'uma alocação ativa por cota');
select ok(not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and tablename in ('pagamento','ajuste_cota')),'fora do realtime');
select * from finish();
rollback;
```

`testes.cenario_pagamento_informado() returns jsonb` (em `_apoio/F06_cenarios.psql`): bolão aberto de 10 cotas de 2.500, perfil A com reserva de 2 cotas, pagamento `informado` de 5.000 com txid `FIRMA26C07` e uma alocação ativa; devolve `{bolao, perfil_a, perfil_b, reserva, pagamento, organizador}`.

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL em `F06_tabelas.test.sql` com `relation "public.pagamento" does not exist`.

- [ ] **Step 3: Implement** `0601_pagamento.sql` e os cenários com as colunas, checks, índices e políticas listados em Interfaces.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0601_pagamento.sql supabase/tests/database/_apoio/F06_cenarios.psql supabase/tests/database/F06_tabelas.test.sql
git commit -m "feat(f06): tabelas de pagamento, ajuste e ciencia da chave com RLS"
```

---

### Tarefa F06.2: Conferir o BR Code (F04.8), `interno.preparar_pagamento` e Edge `gerar_pix_cota`

**Files:**
- Create: `supabase/migrations/0602_preparar_pagamento.sql`
- Create: `supabase/functions/gerar_pix_cota/index.ts`
- Create: `supabase/functions/gerar_pix_cota/handler.ts`
- Test: `supabase/tests/database/F06_preparar_pagamento.test.sql`
- Test: `supabase/functions/gerar_pix_cota/handler_test.ts`
- Só conferir (criados na Tarefa F04.8, não recriar): `supabase/functions/_shared/dominio/pix_brcode.ts`, `supabase/functions/_shared/dominio/pix_brcode_test.ts`, `vetores/pix_brcode.json`

**Referência do BR Code (produzido e testado pela Tarefa F04.8; mantido aqui porque a F04.8 aponta para esta especificação):**
  - `crc16Ccitt(texto: string): string` — CRC-16/CCITT-FALSE (polinômio 0x1021, inicial 0xFFFF), 4 hex maiúsculos.
  - `normalizarNomeRecebedor(nome: string): string` — maiúsculas, sem acentos, só `[A-Z0-9 ]`, espaços colapsados, no máximo 25 caracteres, sem espaço no fim.
  - `montarBrCode(e: { chave: string; nomeRecebedor: string; cidade: string; valorCt: number; txid: string }): string` — EMV estático do BCB: `00`=`01`; `26` com `00`=`br.gov.bcb.pix` e `01`=chave; `52`=`0000`; `53`=`986`; `54`=valor com ponto e 2 casas (omitido se `valorCt` = 0); `58`=`BR`; `59`=nome normalizado; `60`=cidade normalizada (máx. 15); `62` com `05`=txid; `63`=CRC sobre a string com `6304`.
  - Erros (lança `Error` com a mensagem): `txid_invalido` (fora de `[A-Za-z0-9]{1,25}`), `valor_invalido` (negativo ou não inteiro).

Testes da F04.8 com os vetores (o primeiro é o exemplo do manual do BCB; os outros foram calculados com o mesmo CRC):

```ts
import { assertEquals, assertThrows } from "jsr:@std/assert";
import { crc16Ccitt, montarBrCode, normalizarNomeRecebedor } from "./pix_brcode.ts";

Deno.test("crc do exemplo do BCB", () => {
  const semCrc = "00020126580014br.gov.bcb.pix0136123e4567-e12b-12d1-a456-4266554400005204000053039865802BR5913Fulano de Tal6008BRASILIA62070503***6304";
  assertEquals(crc16Ccitt(semCrc), "1D3D");
});
Deno.test("reserva de 2 cotas, chave celular", () => {
  assertEquals(
    montarBrCode({ chave: "+5511987654321", nomeRecebedor: "Carlos A. Silva", cidade: "São Paulo", valorCt: 5000, txid: "FIRMA26C07" }),
    "00020126360014br.gov.bcb.pix0114+5511987654321520400005303986540550.005802BR5914CARLOS A SILVA6009SAO PAULO62140510FIRMA26C07630495A1",
  );
});
Deno.test("chave e-mail e txid com sufixo de tentativa", () => {
  assertEquals(
    montarBrCode({ chave: "carlos@email.com", nomeRecebedor: "CARLOS A SILVA", cidade: "SAO PAULO", valorCt: 2500, txid: "FIRMA26C07R2" }),
    "00020126380014br.gov.bcb.pix0116carlos@email.com520400005303986540525.005802BR5914CARLOS A SILVA6009SAO PAULO62160512FIRMA26C07R2630432DD",
  );
});
Deno.test("nome longo com acento corta em 25", () => {
  assertEquals(normalizarNomeRecebedor("João da Conceição Albuquerque Neto"), "JOAO DA CONCEICAO ALBUQUE");
});
Deno.test("txid inválido", () => {
  assertThrows(() => montarBrCode({ chave: "x", nomeRecebedor: "A", cidade: "B", valorCt: 100, txid: "FIRMA-26" }), Error, "txid_invalido");
});
```

Os mesmos casos ficam em `vetores/pix_brcode.json` (`[{entrada, esperado}]`) e o teste também os percorre. Implementação (F04.8): sem I/O, bytes UTF-8 no CRC, remoção de acento por `normalize("NFD")` e descarte de `\p{M}`.

**Interfaces:**
- Consumes: `crc16Ccitt`, `normalizarNomeRecebedor`, `montarBrCode` de `_shared/dominio/pix_brcode.ts` (F04.8); `interno.decifrar_chave_pix(p_cifrada bytea) returns text` (F04, segredo do Vault `cifra_chave_pix`); `public.chave_pix_historico` e `convite` ativo de participação (F04) para o prefixo do txid; `public.travar_bolao`, `public.registrar_evento`, `interno.exigir_sem_suspensao` (F02).
- Produces:
  - `interno.preparar_pagamento(p_reserva_id uuid, p_ator uuid, p_chave_repeticao text) returns jsonb` — só `service_role` (o ator vem do JWT verificado pela Edge). Retorno: `{pagamento_id, txid, valor_ct, chave, nome_recebedor, mascara_chave, expira_em, estado, reutilizado bool, aviso_chave_pendente: {versao_id, mascara_anterior, mascara_nova, alterada_em} | null}`.
  - Erros: `reserva_inexistente`, `sem_permissao` (ator não é o titular), `reserva_nao_ativa`, `bolao_fechado` (depois de `fecha_em` e sem tentativa existente), `sem_recebedor_pix`.
  - Evento `pix_instruido` (só na criação de tentativa nova), dados `{cotas: n}`. Cotas `reservada` → `aguardando_pagamento`.
  - Edge `POST /functions/v1/gerar_pix_cota`, corpo `{reserva_id, chave_repeticao}`, cabeçalho `Authorization: Bearer <jwt do usuário>` → `200 {pagamento_id, txid, valor_ct, br_code, nome_recebedor, mascara_chave, expira_em, estado, aviso_chave_pendente}`; erros `4xx {codigo}` com o código da RPC; `401 {codigo:"nao_autenticado"}`.

Regras de `preparar_pagamento` (trava o bolão primeiro):
- Reutiliza a tentativa mais recente da reserva em `aguardando | informado | divergente` quando ela usa a versão vigente do recebedor (`reutilizado = true`); mesma `p_chave_repeticao` devolve o mesmo resultado.
- Se a vigente é outra (troca de chave, D-13.27), cria nova tentativa com a versão nova; a antiga continua no estado em que estava (conciliável no destino original).
- Txid: código ativo do convite em maiúsculas + `C` + número da menor cota da reserva com 2 dígitos (`FIRMA26C07`); se já usado no bolão, sufixo `R<k>` com o menor k ≥ 2 livre.
- `aviso_chave_pendente` preenchido quando existe versão do recebedor criada depois da reserva e o titular não tem linha em `ciencia_chave_pix` para ela.
- Depois de `fecha_em` só devolve tentativa existente.
- Ao criar tentativa nova, chama `interno.exigir_sem_suspensao(p_ator, bolao_id)` (F02) logo depois do lock; reutilizar tentativa existente não passa pelo gancho.

- [ ] **Step 1: Conferir o BR Code da F04.8 (sem recriar os arquivos)**

Run: `deno test supabase/functions/_shared/dominio/pix_brcode_test.ts`
Expected: `ok | N passed | 0 failed` (os cinco testes acima; inclui o CRC `1D3D` do exemplo do BCB e os casos de `vetores/pix_brcode.json`). Se falhar ou o arquivo não existir, parar e voltar à Tarefa F04.8; esta tarefa não reimplementa o BR Code.

- [ ] **Step 2: Write the failing tests**

pgTAP (`F06_preparar_pagamento.test.sql`, como `service_role` com `testes.entrar_servico()`):
```sql
select plan(7);
-- reserva de A com cotas 7 e 8, convite FIRMA26, cota de 2.500
select is((interno.preparar_pagamento(:'reserva', :'perfil_a', 'k1'))->>'txid', 'FIRMA26C07', 'txid pelo convite e menor cota');
select is((interno.preparar_pagamento(:'reserva', :'perfil_a', 'k1'))->>'valor_ct', '5000', 'um Pix cobre a reserva inteira');
select is((select count(*) from public.pagamento where reserva_id = :'reserva')::int, 1, 'repetição não cria tentativa');
select is((select estado from public.cota where numero = 7 and bolao_id = :'bolao'), 'aguardando_pagamento', 'cota aguardando');
select throws_ok(format('select interno.preparar_pagamento(%L, %L, %L)', :'reserva', :'perfil_b', 'k2'), 'P0001', 'sem_permissao');
-- troca de chave e nova chamada: nova tentativa, antiga preservada
select testes.trocar_chave(:'bolao', 'email', 'carlos@email.com');
select is((interno.preparar_pagamento(:'reserva', :'perfil_a', 'k3'))->>'txid', 'FIRMA26C07R2', 'nova tentativa com sufixo');
select is((select count(*) from public.pagamento where reserva_id = :'reserva' and estado = 'aguardando')::int, 2, 'antiga continua conciliável');
```
Deno (`handler_test.ts`): `criarHandler({ verificarJwt, chamarRpc })` com dublês; casos `401` sem JWT, `200` com `br_code` igual a `montarBrCode` do retorno da RPC, e erro `P0001 reserva_nao_ativa` → `409 {codigo:"reserva_nao_ativa"}`.

- [ ] **Step 3: Run tests to verify they fail**

Run: `supabase db reset && supabase test db` e `deno test supabase/functions/gerar_pix_cota`
Expected: FAIL com `function interno.preparar_pagamento(...) does not exist` e `Module not found "handler.ts"`.

- [ ] **Step 4: Implement**
- `0602_preparar_pagamento.sql`: a função com as regras acima; `grant execute ... to service_role` apenas.
- `handler.ts`: `export function criarHandler(dep: { verificarJwt(jwt: string): Promise<string | null>; chamarRpc(nome: string, params: Record<string, unknown>): Promise<unknown> }): (req: Request) => Promise<Response>`; monta `br_code` com `montarBrCode({ chave, nomeRecebedor, cidade: "BRASIL", valorCt, txid })` importado de `../_shared/dominio/pix_brcode.ts` (F04.8) e nunca devolve `chave` em claro fora do `br_code`; nunca registra a chave em log. Mapeamento de códigos: `sem_permissao` 403, `reserva_inexistente` 404, demais `P0001` 409.
- `index.ts`: `Deno.serve(criarHandler(...))` com cliente de serviço de `_shared/infra` (segredo `SUPABASE_SERVICE_ROLE_KEY` dos secrets da Edge — D-11).

- [ ] **Step 5: Run tests to verify they pass**

Run: `supabase db reset && supabase test db && deno test supabase/functions/gerar_pix_cota supabase/functions/_shared/dominio/pix_brcode_test.ts`
Expected: `All tests successful.` e `ok | N passed | 0 failed` (3 do handler mais os do BR Code, 0 falhas).

- [ ] **Step 6: Commit**

```bash
git add supabase/migrations/0602_preparar_pagamento.sql supabase/functions/gerar_pix_cota supabase/tests/database/F06_preparar_pagamento.test.sql
git commit -m "feat(f06): preparar_pagamento e Edge gerar_pix_cota com BR Code"
```

---

### Tarefa F06.3: `informar_pagamento` ("Já paguei")

**Files:**
- Create: `supabase/migrations/0603_informar_pagamento.sql`
- Test: `supabase/tests/database/F06_informar_pagamento.test.sql`

**Interfaces:**
- Consumes: `interno.enfileirar_aviso` (F14.1), `public.travar_bolao`, `public.registrar_evento`, `interno.exigir_sem_suspensao` (F02).
- Produces: `public.informar_pagamento(p_reserva_id uuid) returns jsonb` (`rpc:autenticado`) → `{pagamento_id, estado:"informado", informado_em}`.
  - Regras: só o titular da reserva; bolão `aberto`, ou `fechado` com `now() < conciliacao_ate` (Pix feito em cima da hora — D-01); marca a tentativa mais recente em `aguardando` (de preferência a da versão vigente); se a reserva não tem tentativa, cria uma `pix_chave` com a versão vigente e já a marca; repetir com o pagamento já `informado` devolve o mesmo resultado (idempotente pelo estado). Chama `interno.exigir_sem_suspensao(<perfil do titular>, bolao_id)` depois do lock. A reserva continua `ativa` e, com o pagamento `informado`, não vence antes do fechamento (reconciliação item 22; ver F06.6).
  - Erros: `reserva_inexistente`, `sem_permissao`, `reserva_nao_ativa`, `pagamento_ja_confirmado`, `prazo_conciliacao_encerrado`.
  - Evento `pagamento_informado` `{cotas: n}`. Aviso `pagamento_informado` ao organizador, referência `pagamento:<id>:informado`, params `{nome, valor_ct, txid}` (tabela da F14).

- [ ] **Step 1: Write the failing test**

```sql
select plan(7);
select testes.entrar_como(:'perfil_a');
select is((public.informar_pagamento(:'reserva'))->>'estado', 'informado', 'titular informa');
select is((public.informar_pagamento(:'reserva'))->>'estado', 'informado', 'repetir é idempotente');
select testes.sair();
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'pagamento_informado')::int, 1, 'um evento');
select is((select count(*) from public.notificacao where destinatario_id = :'organizador' and tipo = 'pagamento_informado')::int, 1, 'um aviso ao organizador');
select testes.entrar_como(:'perfil_b');
select throws_ok(format('select public.informar_pagamento(%L)', :'reserva'), 'P0001', 'sem_permissao');
select testes.sair();
-- bolão fechado com prazo de 2 h já vencido
select testes.fechar(:'bolao', conciliacao_ate => now() - interval '1 minute');
select testes.entrar_como(:'perfil_c');
select throws_ok(format('select public.informar_pagamento(%L)', :'reserva_c'), 'P0001', 'prazo_conciliacao_encerrado');
select testes.sair();
select is((select estado from public.reserva where id = :'reserva')::text, 'ativa', 'informar não altera a reserva');
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.informar_pagamento(uuid) does not exist`.

- [ ] **Step 3: Implement** `public.informar_pagamento(p_reserva_id uuid) returns jsonb` com as regras acima; grava `informado_em = now()`.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0603_informar_pagamento.sql supabase/tests/database/F06_informar_pagamento.test.sql
git commit -m "feat(f06): informar_pagamento com evento e aviso ao organizador"
```

---

### Tarefa F06.4: `conciliar_pagamentos_manuais` — confirmar, não encontrei, divergente

**Files:**
- Create: `supabase/migrations/0604_conciliar_pagamentos.sql`
- Test: `supabase/tests/database/F06_conciliar.test.sql`

**Interfaces:**
- Consumes: `combinado_versao` (F04), `public.exigir_papel`, `public.executar_idempotente` (3 argumentos), `interno.gravar_resultado_comando`, `interno.resultado_comando` (F02), `interno.enfileirar_aviso` (F14.1).
- Produces: `public.conciliar_pagamentos_manuais(p_bolao_id uuid, p_itens jsonb, p_chave text) returns jsonb` (`rpc:autenticado`). Não chama `interno.exigir_sem_suspensao` (resolver pagamento nunca fica bloqueado).
  - Item: `{"reserva_id": uuid, "decisao": "confirmar"|"nao_encontrei"|"divergente"|"desfazer"|"achei_pix", "meio"?: "pix_chave"|"dinheiro"|"autodeclarado", "valor_recebido_ct"?: int, "nota"?: text}`.
  - Retorno: `{"itens": [{"reserva_id", "ok": true, "estado": "<estado do pagamento>"} | {"reserva_id", "ok": false, "erro": "<codigo>"}]}`. Cada item roda num bloco com exceção própria: um item ruim não desfaz os outros.
  - Só o organizador (`exigir_papel(p_bolao_id, array['organizador'])`); co-organizador recebe `sem_permissao` (D-13.7).
  - Janela de `confirmar` e `divergente`: bolão `aberto`, ou `fechado` com `now() < conciliacao_ate`; fora dela, item `prazo_conciliacao_encerrado`.
  - `confirmar`: alvo = tentativa mais recente em `aguardando | informado | divergente`; sem tentativa, cria uma com o `meio` dado (padrão `pix_chave`). `valor_recebido_ct` padrão = esperado; menor que o esperado → item `valor_menor_que_esperado`; maior → confirma e cria `ajuste_cota` `excesso` `pendente` da diferença (L-07). `autodeclarado` só para a reserva do próprio organizador (`autodeclaracao_so_do_organizador`, L-36). Efeitos: pagamento `confirmado` (`confirmado_por`, `confirmado_em`, `pago_em`), alocações `ativo = true`, cotas `paga`, outras tentativas da reserva `cancelado`. Primeira confirmação do bolão grava `combinado_versao.travado_em` e evento `regras_travadas`. Evento `pagamento_confirmado` `{cotas: [números], meio, origem: "manual"}`. Aviso `cota_confirmada` ao titular (referência `pagamento:<id>:confirmado`, sem params). Já confirmado → item `pagamento_ja_confirmado`.
  - `nao_encontrei` (antes do corte): `informado` → `aguardando`, sem mexer em `reserva.expira_em` (L-09). Evento `pagamento_nao_localizado`; aviso `pagamento_nao_localizado` ao titular (referência `pagamento:<id>:nao_localizado:<n>`, n = ocorrência, params `{valor_ct, reserva_id}`).
  - `divergente`: exige `valor_recebido_ct` (senão `valor_recebido_obrigatorio`); `aguardando | informado` → `divergente` com `nota`. Evento `pagamento_divergente`; aviso `pagamento_divergente` ao titular (referência `pagamento:<id>:divergente:<n>`, params `{valor_ct, reserva_id}`).
  - `desfazer` e `achei_pix`: Tarefa F06.5.
  - Chave repetida com o mesmo `p_itens` devolve o retorno gravado (`interno.resultado_comando`); com itens diferentes, `idempotencia_conflito` (F02.9).

- [ ] **Step 1: Write the failing test**

```sql
select plan(10);
select testes.entrar_como(:'organizador');
select is(public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva', 'decisao','confirmar')), 'conc-0001') #>> '{itens,0,estado}', 'confirmado', 'confirma');
select is((select count(*) from public.cota where reserva_id = :'reserva' and estado = 'paga')::int, 2, 'duas cotas pagas');
select is(public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva', 'decisao','confirmar')), 'conc-0002') #>> '{itens,0,erro}', 'pagamento_ja_confirmado', 'segunda confirmação recusada no item');
select is(public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(
  jsonb_build_object('reserva_id', :'reserva_x', 'decisao','divergente'),
  jsonb_build_object('reserva_id', :'reserva_y', 'decisao','nao_encontrei')), 'conc-0003') #>> '{itens,0,erro}', 'valor_recebido_obrigatorio', 'item ruim não derruba o lote');
select is((select estado from public.pagamento where reserva_id = :'reserva_y' order by criado_em desc limit 1), 'aguardando', 'não encontrei volta a aguardando');
select is((select expira_em from public.reserva where id = :'reserva_y'), :'expira_y'::timestamptz, 'prazo original mantido (L-09)');
-- Pix de 5.100 numa reserva de 5.000: confirma e gera excesso de 100
select is(public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva_z', 'decisao','confirmar','valor_recebido_ct',5100)), 'conc-0004') #>> '{itens,0,estado}', 'confirmado', 'confirma a maior');
select is((select valor_ct from public.ajuste_cota where tipo = 'excesso' and reserva_id = :'reserva_z'), 100::bigint, 'excesso pendente de 100');
select testes.sair();
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'regras_travadas')::int, 1, 'regras travam uma vez');
select testes.entrar_como(:'coorganizador');
select throws_ok(format('select public.conciliar_pagamentos_manuais(%L, %L, %L)', :'bolao', '[]', 'conc-0005'), 'P0001', 'sem_permissao');
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.conciliar_pagamentos_manuais(uuid, jsonb, text) does not exist`.

- [ ] **Step 3: Implement** a função com o despacho por `decisao` em funções privadas (`interno.conciliar_confirmar`, `interno.conciliar_nao_encontrei`, `interno.conciliar_divergente`, cada uma `(p_bolao public.bolao, p_item jsonb, p_ator uuid) returns jsonb`), todas sob o lock tomado uma vez no início.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0604_conciliar_pagamentos.sql supabase/tests/database/F06_conciliar.test.sql
git commit -m "feat(f06): conciliacao manual em lote com confirmar, nao encontrei e divergente"
```

---

### Tarefa F06.5: Desfazer até o fim das 2 h e pendências de verificação

**Files:**
- Create: `supabase/migrations/0605_conciliar_desfazer_verificacao.sql` (`create or replace` do despacho de `conciliar_pagamentos_manuais` com os dois ramos novos)
- Test: `supabase/tests/database/F06_desfazer_verificacao.test.sql`

**Interfaces:**
- Produces (mesma RPC `conciliar_pagamentos_manuais`):
  - `desfazer` (L-31): pagamento `confirmado` → `informado` (meio `pix_chave`) ou `cancelado` (`dinheiro`, `autodeclarado`); alocações `ativo = false`; cotas → `reservada` se a reserva ainda está ativa; `ajuste_cota` `excesso` pendente do mesmo pagamento → `cancelado`. Janela: bolão `aberto`, ou `fechado` com `now() < conciliacao_ate`; fora, item `prazo_desfazer_encerrado`. `combinado_versao.travado_em` não volta (regra travada continua). Evento `pagamento_desfeito` `{cotas: [números]}` (visível no histórico).
  - `achei_pix` (D-13.11): só para pagamento em `verificacao_pendente` (estado gravado pela F08 em `finalizar_conciliacao`); cria `ajuste_cota` `verificacao` `pendente` com `valor_ct` = `valor_recebido_ct` informado ou o esperado, `chave_fato = 'verificacao:<pagamento_id>'`; pagamento continua `verificacao_pendente` até a devolução. Evento `devolucao_pendente`. Outro estado → item `estado_pagamento_invalido`.
  - `nao_encontrei` sobre `verificacao_pendente`: → `nao_localizado` (visível ao titular), evento `pagamento_nao_localizado`, aviso `pagamento_nao_localizado` (mesma referência e params da F06.4).
  - `achei_pix` e `nao_encontrei` em verificação não dependem da janela (valem depois do corte, sem reabrir a base — D-13.11).

- [ ] **Step 1: Write the failing test**

```sql
select plan(6);
select testes.entrar_como(:'organizador');
-- confirmado em bolão fechado com prazo aberto
select is(public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva', 'decisao','desfazer')), 'desf-0001') #>> '{itens,0,estado}', 'informado', 'desfaz dentro das 2 h');
select is((select count(*) from public.cota where reserva_id = :'reserva' and estado = 'paga')::int, 0, 'cotas deixam de estar pagas');
select testes.sair();
select testes.definir_conciliacao_ate(:'bolao', now() - interval '1 second');
select testes.entrar_como(:'organizador');
select is(public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva_paga', 'decisao','desfazer')), 'desf-0002') #>> '{itens,0,erro}', 'prazo_desfazer_encerrado', 'um segundo depois do corte, não desfaz');
select is(public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva_paga', 'decisao','confirmar')), 'desf-0003') #>> '{itens,0,erro}', 'prazo_conciliacao_encerrado', 'nem confirma');
select is(public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva_verif', 'decisao','achei_pix')), 'desf-0004') #>> '{itens,0,ok}', 'true', 'achei o Pix depois do corte');
select is((select tipo || ':' || estado || ':' || valor_ct from public.ajuste_cota where reserva_id = :'reserva_verif'), 'verificacao:pendente:5000', 'devolução pendente de 5.000');
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com item `decisao_invalida` em `desfazer` e `achei_pix`.

- [ ] **Step 3: Implement** `interno.conciliar_desfazer` e `interno.conciliar_achei_pix` (mesma assinatura das de F06.4) e o ramo de `verificacao_pendente` em `interno.conciliar_nao_encontrei`.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0605_conciliar_desfazer_verificacao.sql supabase/tests/database/F06_desfazer_verificacao.test.sql
git commit -m "feat(f06): desfazer confirmacao ate o corte e pendencias de verificacao"
```

---

### Tarefa F06.6: `interno.expirar_reservas` com pg_cron

**Files:**
- Create: `supabase/migrations/0606_expirar_reservas.sql`
- Test: `supabase/tests/database/F06_expirar_reservas.test.sql`

**Interfaces:**
- Consumes: `interno.ofertar_vaga(p_bolao_id uuid) returns int` e `interno.revogar_verificacao_cota(p_cota_id uuid) returns void` (F05), `interno.enfileirar_aviso` (F14.1).
- Produces: `interno.expirar_reservas(p_limite int default 500, p_agora timestamptz default now()) returns int` (quantas reservas venceram); job `cron.schedule('expirar-reservas', '* * * * *', $$select interno.expirar_reservas()$$)`.
  - Alvo: reserva `ativa` com `expira_em <= p_agora`, bolão `aberto` e `expira_em < bolao.fecha_em` (a reserva que vence no fechamento fica protegida até `conciliacao_ate` e é tratada pela F08 — D-01, L-08), sem pagamento em `informado | divergente | confirmado` (reconciliação item 22: reserva com "Já paguei" não vence antes do fechamento; quem avisou que pagou espera o organizador; "Não encontrei" devolve a reserva ao relógio original).
  - Efeitos por reserva, sob `travar_bolao`: reserva `expirada`; cotas → `livre` (`reserva_id`, `titular_id` nulos); tokens de `verificacao_cota` revogados com `interno.revogar_verificacao_cota`; tentativas `aguardando` → `expirado`. Eventos `reserva_expirada` `{cotas: n}` e `pagamento_expirado` quando houver tentativa. Aviso `reserva_expirada` ao titular (referência `reserva:<id>:expirada`, sem params). Job de sistema: não chama `interno.exigir_sem_suspensao`. Ao fim de cada bolão, `interno.ofertar_vaga(bolao_id)`.
  - Idempotente: segunda execução no mesmo instante devolve 0.

- [ ] **Step 1: Write the failing test**

```sql
select plan(6);
select is(interno.expirar_reservas(500, now()), 1, 'só a reserva vencida e sem aviso de pagamento');
select is((select estado from public.reserva where id = :'reserva_vencida')::text, 'expirada', 'reserva expirada');
select is((select count(*) from public.cota where bolao_id = :'bolao' and estado = 'livre')::int, :'livres_antes'::int + 2, 'duas cotas voltam');
select is((select estado from public.reserva where id = :'reserva_informada')::text, 'ativa', 'reserva com Já paguei não vence');
select is((select estado from public.reserva where id = :'reserva_no_fechamento')::text, 'ativa', 'reserva que vence no fechamento fica protegida');
select is(interno.expirar_reservas(500, now()), 0, 'idempotente');
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function interno.expirar_reservas(integer, timestamp with time zone) does not exist`.

- [ ] **Step 3: Implement** a função (lote ordenado por `expira_em`, agrupado por bolão, um lock por bolão) e o `cron.schedule`.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0606_expirar_reservas.sql supabase/tests/database/F06_expirar_reservas.test.sql
git commit -m "feat(f06): expirar reservas vencidas por pg_cron e liberar cotas"
```

---

### Tarefa F06.7: `alterar_recebedor_pix` e `confirmar_aviso_pix`

**Files:**
- Create: `supabase/migrations/0607_recebedor_pix.sql`
- Test: `supabase/tests/database/F06_recebedor_pix.test.sql`

**Interfaces:**
- Consumes (F04, só consumir): `public.chave_pix_historico`, `interno.normalizar_chave_pix(p_tipo text, p_chave text) returns text`, `interno.cifrar_chave_pix(p_chave text) returns bytea`, `public.mascarar_chave_pix(p_tipo text, p_chave text) returns text` (máscaras da F04: celular `(11) *****-4321`, e-mail `c***@email.com`, CPF `***.982.247-**`, CNPJ `**.222.333/0001-**`, aleatória `abcd…wxyz`; tipos `cpf|cnpj|celular|email|aleatoria`, reconciliação, item 33); `public.executar_idempotente` (F02), `interno.exigir_sem_suspensao` (F02), `interno.enfileirar_aviso_membros` (F14.1).
- Produces:
  - `public.alterar_recebedor_pix(p_bolao_id uuid, p_tipo text, p_chave text, p_nome_recebedor text, p_motivo text, p_chave_comando text) returns jsonb` (`rpc:autenticado`) → `{versao_id, versao, mascara}`.
    - Só organizador; chama `interno.exigir_sem_suspensao(<perfil do organizador>, p_bolao_id)` depois do lock. Só com bolão `aberto` e `now() < fecha_em`; depois, `chave_pix_bloqueada_apos_fechamento` (D-13.24). Rascunho troca pela edição da F04.
    - Valida tipo e formato com `interno.normalizar_chave_pix` da F04 (mesmos tipos aceitos na criação; inválido → `chave_pix_invalida`); `p_nome_recebedor` com 2 a 60 caracteres (`nome_recebedor_invalido`); `p_motivo` obrigatório (`motivo_obrigatorio`).
    - Fecha a versão vigente (`vigente_ate = now()`), grava `versao + 1` com `vigente_desde = now()`, `chave_cifrada = interno.cifrar_chave_pix(...)` e `mascara`; sem pausa (D-13.27). Tentativas antigas não mudam.
    - Evento `chave_pix_alterada` `{versao, mascara_anterior, mascara_nova}`. Aviso `chave_pix_alterada` aos participantes do bolão por `interno.enfileirar_aviso_membros(p_bolao_id, 'chave_pix_alterada', 'chave:<versao_id>')` (papéis padrão `participante`, sem params).
  - `public.confirmar_aviso_pix(p_bolao_id uuid, p_versao_chave_id uuid) returns void` (`rpc:autenticado`) — membro com participante no bolão grava `ciencia_chave_pix` (idempotente); versão de outro bolão → `versao_chave_inexistente`.

- [ ] **Step 1: Write the failing test**

```sql
select plan(7);
select testes.entrar_como(:'organizador');
select is((public.alterar_recebedor_pix(:'bolao','email','carlos@email.com','Carlos A. Silva','troquei de banco','chave-0001'))->>'mascara', 'c***@email.com', 'máscara do e-mail (F04)');
select testes.sair();
select is((select count(*) from public.chave_pix_historico where bolao_id = :'bolao' and vigente_ate is null)::int, 1, 'uma versão vigente');
select is((select count(*) from public.notificacao where tipo = 'chave_pix_alterada' and bolao_id = :'bolao')::int, 3, 'três participantes avisados');
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'chave_pix_alterada')::int, 1, 'no histórico');
select testes.entrar_como(:'organizador');
select throws_ok(format('select public.alterar_recebedor_pix(%L,%L,%L,%L,%L,%L)', :'bolao','celular','123','Carlos','x','chave-0002'), 'P0001', 'chave_pix_invalida');
select testes.sair();
select testes.fechar(:'bolao', conciliacao_ate => now() + interval '2 hours');
select testes.entrar_como(:'organizador');
select throws_ok(format('select public.alterar_recebedor_pix(%L,%L,%L,%L,%L,%L)', :'bolao','email','x@y.com','Carlos','x','chave-0003'), 'P0001', 'chave_pix_bloqueada_apos_fechamento');
select testes.entrar_como(:'perfil_a');
select lives_ok(format('select public.confirmar_aviso_pix(%L,%L); select public.confirmar_aviso_pix(%L,%L)', :'bolao', :'versao_nova', :'bolao', :'versao_nova'), 'ciência idempotente');
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.alterar_recebedor_pix(...) does not exist`.

- [ ] **Step 3: Implement** as duas RPCs com as regras acima.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0607_recebedor_pix.sql supabase/tests/database/F06_recebedor_pix.test.sql
git commit -m "feat(f06): troca de chave Pix ate o fechamento com alerta D06 e ciencia"
```

---

### Tarefa F06.8: `registrar_desistencia` e `registrar_devolucao`

**Files:**
- Create: `supabase/migrations/0608_desistencia_devolucao.sql`
- Test: `supabase/tests/database/F06_desistencia_devolucao.test.sql`

**Interfaces:**
- Consumes: `public.travar_bolao`, `public.exigir_papel`, `public.registrar_evento`, `public.executar_idempotente`, `interno.exigir_sem_suspensao` (F02); `interno.ofertar_vaga`, `interno.revogar_verificacao_cota` (F05); `interno.enfileirar_aviso` (F14.1).
- Produces:
  - `public.registrar_desistencia(p_reserva_id uuid, p_motivo text, p_chave text) returns jsonb` (`rpc:autenticado`) → `{reserva_id, estado:"desistente", devolucao_pendente_ct}`.
    - Só o titular; chama `interno.exigir_sem_suspensao(<perfil do titular>, bolao_id)` depois do lock. Bolão `aberto` e `now() < fecha_em`; depois do fechamento, `desistencia_apos_fechamento` (D-13.30 e reconciliação item 22: não há devolução; o app orienta pedir transferência ao organizador).
    - Reserva → `desistente`. Cotas sem pagamento confirmado → `livre` na hora e `interno.ofertar_vaga`. Tentativas `aguardando` → `cancelado`; `informado | divergente` → `verificacao_pendente` (o organizador resolve com "Achei o Pix" ou "Não encontrei", F06.5). Cotas pagas continuam `paga` e geram `ajuste_cota` `desistencia` `pendente` com o valor delas (`chave_fato = 'desistencia:<reserva_id>'`).
    - Evento `desistencia_registrada` `{cotas: n}`. Aviso `desistencia_registrada` ao organizador (referência `reserva:<id>:desistencia`, params `{nome}`).
  - `public.registrar_devolucao(p_ajuste_id uuid, p_valor_ct bigint, p_comprovante_id uuid default null, p_chave text) returns jsonb` (`rpc:autenticado`) → `{ajuste_id, estado, valor_devolvido_ct, saldo_ct}`.
    - Só o organizador; não chama `interno.exigir_sem_suspensao` (devolver dinheiro nunca fica bloqueado). `p_valor_ct > 0` e `valor_devolvido_ct + p_valor_ct <= valor_ct` (`valor_excede_devido`); ajuste `devolvido`/`cancelado` → `ajuste_ja_quitado`; inexistente ou de outro bolão → `ajuste_inexistente`.
    - Estado `parcial` ou `devolvido`. Ao quitar `desistencia`: alocações `ativo = false`, pagamento `devolvido`, cotas → `livre`, tokens revogados (`interno.revogar_verificacao_cota`), evento `cota_liberada` e `interno.ofertar_vaga` (D-14.1: a cota volta a ficar livre quando o organizador registra a devolução). Ao quitar `verificacao`: pagamento `devolvido`.
    - Evento `devolucao_registrada` `{tipo, valor_ct}`. Aviso `devolucao_registrada` ao titular (referência `ajuste:<id>:devolucao:<n>`, n = ordem do registro, params `{valor_ct}`).
    - Serve aos tipos `desistencia`, `verificacao`, `excesso`, `duplicidade`, `fora_do_jogo`, `cancelamento`, `nao_registrado` (os três últimos são criados pela F08/F09).

- [ ] **Step 1: Write the failing test**

```sql
select plan(8);
select testes.entrar_como(:'perfil_a'); -- reserva com 2 cotas pagas de 2.500
select is((public.registrar_desistencia(:'reserva','mudei de ideia','desist-0001'))->>'devolucao_pendente_ct', '5000', 'devolução pendente de 5.000');
select testes.entrar_como(:'perfil_b'); -- reserva sem pagamento
select lives_ok(format('select public.registrar_desistencia(%L,%L,%L)', :'reserva_b','x','desist-0002'), 'desiste sem pagamento');
select testes.sair();
select is((select count(*) from public.cota where reserva_id = :'reserva_b')::int, 0, 'cotas de B livres na hora');
select testes.entrar_como(:'organizador');
select is((public.registrar_devolucao(:'ajuste_a', 3000, null, 'devol-0001'))->>'estado', 'parcial', 'devolução parcial');
select is((public.registrar_devolucao(:'ajuste_a', 3000, null, 'devol-0001'))->>'valor_devolvido_ct', '3000', 'mesma chave não duplica');
select throws_ok(format('select public.registrar_devolucao(%L, 2001, null, %L)', :'ajuste_a', 'devol-0002'), 'P0001', 'valor_excede_devido');
select is((public.registrar_devolucao(:'ajuste_a', 2000, null, 'devol-0003'))->>'estado', 'devolvido', 'quitado');
select testes.sair();
select is((select count(*) from public.cota where reserva_id = :'reserva')::int, 0, 'cotas pagas livres só depois da devolução');
```

Caso extra no mesmo arquivo (plan + 1, reconciliação item 22): com o bolão `fechado`, `registrar_desistencia` lança `desistencia_apos_fechamento`.

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.registrar_desistencia(uuid, text, text) does not exist`.

- [ ] **Step 3: Implement** as duas RPCs.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0608_desistencia_devolucao.sql supabase/tests/database/F06_desistencia_devolucao.test.sql
git commit -m "feat(f06): desistencia antes do fechamento e registro de devolucao"
```

---

### Tarefa F06.9: `transferir_cota` (D-13.30)

**Files:**
- Create: `supabase/migrations/0609_transferir_cota.sql`
- Test: `supabase/tests/database/F06_transferir_cota.test.sql`

**Interfaces:**
- Consumes: `interno.revogar_verificacao_cota(p_cota_id uuid)` e `interno.emitir_verificacao_cota(p_cota_id uuid, p_reserva_id uuid)` (F05; o token novo é emitido para a mesma reserva e o antigo é revogado); `public.exigir_papel`, `public.executar_idempotente`, `interno.exigir_sem_suspensao` (F02); `interno.enfileirar_aviso` (F14.1).
- Produces: `public.transferir_cota(p_cota_id uuid, p_novo_participante_id uuid, p_motivo text, p_chave text) returns jsonb` (`rpc:autenticado`) → `{cota_id, numero, titular_anterior_id, titular_novo_id}`.
  - Só o organizador (co-organizador `sem_permissao`); chama `interno.exigir_sem_suspensao(<perfil do organizador>, bolao_id)` depois do lock.
  - Bolão em `aberto | fechado | montado | registrado` e `now() < concurso.sorteio_previsto_em` (Virada 2026: 31/12/2026; seed de desenvolvimento 31/12 20:00); senão `transferencia_encerrada`.
  - Cota `paga` (`cota_nao_paga`); novo participante do mesmo bolão, ativo e diferente do titular (`novo_titular_invalido`). O máximo por pessoa não se aplica à transferência (reconciliação item 22).
  - Mantém número, valor e alocação; troca `cota.titular_id`; revoga o token antigo e emite novo; grava `ajuste_cota` `transferencia` `registrado`, `valor_ct = 0`, `titular_origem_id`, `titular_destino_id`, `chave_fato = 'transferencia:<cota_id>:<n>'`. Sem devolução nem cobrança.
  - Evento `cota_transferida` `{numero, motivo}`. Avisos `cota_transferida` aos dois titulares (referência `transferencia:<ajuste_id>`, params `{numero, novo_titular}`).

- [ ] **Step 1: Write the failing test**

```sql
select plan(6);
select testes.entrar_como(:'organizador');
select is((public.transferir_cota(:'cota_7', :'participante_b', 'Ana passou para o Bruno', 'transf-0001'))->>'numero', '7', 'mantém o número');
select testes.sair();
select is((select titular_id from public.cota where id = :'cota_7'), :'participante_b'::uuid, 'novo titular');
select is((select count(*) from public.verificacao_cota where cota_id = :'cota_7' and revogado_em is null)::int, 1, 'um token válido');
select is((select count(*) from public.notificacao where tipo = 'cota_transferida')::int, 2, 'avisa os dois');
select testes.definir_estado(:'bolao', 'sorteado');
select testes.entrar_como(:'organizador');
select throws_ok(format('select public.transferir_cota(%L,%L,%L,%L)', :'cota_8', :'participante_b', 'x', 'transf-0002'), 'P0001', 'transferencia_encerrada');
select testes.entrar_como(:'coorganizador');
select throws_ok(format('select public.transferir_cota(%L,%L,%L,%L)', :'cota_8', :'participante_b', 'x', 'transf-0003'), 'P0001', 'sem_permissao');
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.transferir_cota(uuid, uuid, text, text) does not exist`.

- [ ] **Step 3: Implement** a RPC com as regras acima.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0609_transferir_cota.sql supabase/tests/database/F06_transferir_cota.test.sql
git commit -m "feat(f06): transferir cota ate o sorteio com aviso aos dois titulares"
```

---

### Tarefa F06.10: `listar_pessoas` e `gerar_texto_lembrete`

**Files:**
- Create: `supabase/migrations/0610_listar_pessoas.sql`
- Test: `supabase/tests/database/F06_listar_pessoas.test.sql`

**Interfaces:**
- Produces:
  - `public.listar_pessoas(p_bolao_id uuid, p_filtro text default 'todos') returns jsonb` (`rpc:autenticado`). `p_filtro` ∈ `todos | informados | reservados | pagos | divergentes | verificacao`.
    - Organizador: `{"visao":"organizador","resumo":{"cotas_pagas","total_cotas","valor_pago_ct","informados"},"pessoas":[{"participante_id","reserva_id","nome_curto","telefone","cotas":[n],"valor_ct","txid","estado_exibicao","meio","expira_em","possivel_chave_antiga","mascara_chave_antiga","ajuste_pendente_id"}]}`. Uma linha por reserva. `telefone` vem de `auth.users.phone` (nulo no cadastro manual sem conta) — só o organizador recebe (D-14.3). `estado_exibicao` ∈ `reservada | informado | pago | divergente | dinheiro | autodeclarada | verificacao_pendente | nao_localizado | desistente`. `possivel_chave_antiga` = a reserva tem tentativa com versão de recebedor diferente da vigente (D-13.27; mostrar "chave antiga ((11) *****-4321)" com a máscara da F04).
    - Co-organizador e participante: `{"visao":"membro","resumo":{"cotas_pagas","total_cotas"},"pagos":[{"nome_curto","cotas_pagas"}]}`, só quem tem cota paga, sem telefone, valor, txid nem quem não pagou.
    - Não membro: `sem_permissao`.
  - `interno.url_publica() returns text` (sem acesso do cliente) — `coalesce(current_setting('app.url_publica', true), 'https://cotacerta.app')`.
  - `public.gerar_texto_lembrete(p_bolao_id uuid, p_incluir_pagos boolean default false) returns text` (`rpc:autenticado`) — organizador e co-organizador. Texto (D05, 02 §4.2): `"<X> de <Y> cotas pagas no <Nome>. Faltam <Z> cotas e fecha em <dd/MM às HH:mm>." + (se p_incluir_pagos: " Já pagaram: Ana (2), Bruno (1).") + " Reserve ou acompanhe: <interno.url_publica()>/b/<CODIGO>"`, horário no fuso do concurso. Com tudo pago: `"Todas as cotas do <Nome> já foram pagas! Acompanhe: <url>/b/<CODIGO>"`.

- [ ] **Step 1: Write the failing test**

```sql
select plan(6);
select testes.entrar_como(:'organizador');
select is(public.listar_pessoas(:'bolao') #>> '{pessoas,0,telefone}', '+5511987650001', 'organizador vê telefone');
select is(jsonb_array_length(public.listar_pessoas(:'bolao','informados')->'pessoas'), 1, 'filtro informados');
select is((public.listar_pessoas(:'bolao') -> 'pessoas') @? '$[*] ? (@.possivel_chave_antiga == true)', true, 'marca chave antiga');
select is(public.gerar_texto_lembrete(:'bolao', true), '3 de 10 cotas pagas no Bolão da Firma. Faltam 7 cotas e fecha em 30/12 às 18:00. Já pagaram: Ana (2), Bruno (1). Reserve ou acompanhe: https://cotacerta.app/b/FIRMA26', 'texto com pagos');
select testes.entrar_como(:'coorganizador');
select ok(public.listar_pessoas(:'bolao')::text !~ 'telefone', 'co-organizador sem telefone (D-14.3)');
select testes.entrar_como(:'perfil_c');
select is(public.listar_pessoas(:'bolao') -> 'pagos', '[{"nome_curto":"Ana","cotas_pagas":2},{"nome_curto":"Bruno","cotas_pagas":1}]'::jsonb, 'membro vê só pagos');
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.listar_pessoas(uuid, text) does not exist`.

- [ ] **Step 3: Implement** as três funções. Ordem de `pessoas`: estado (`informado`, `divergente`, `verificacao_pendente`, `reservada`, demais) e depois `nome_curto`; `pagos` por `nome_curto`.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0610_listar_pessoas.sql supabase/tests/database/F06_listar_pessoas.test.sql
git commit -m "feat(f06): listar_pessoas por papel e texto de cobranca no grupo"
```

---

### Tarefa F06.11: App — repositório de pagamentos e tela D01 (Pix simples)

**Files:**
- Create: `app/lib/funcionalidades/pagamentos/dados/pagamentos_repositorio.dart`
- Create: `app/lib/funcionalidades/pagamentos/dados/modelos.dart`
- Create: `app/lib/funcionalidades/pagamentos/estado/pagamentos_providers.dart`
- Create: `app/lib/funcionalidades/pagamentos/telas/tela_pix_simples.dart`
- Modify: `app/lib/rotas.dart` (rota `/bolao/:id/pix/:reservaId`)
- Modify: `app/lib/nucleo/erros.dart` (mensagens dos códigos desta fase)
- Modify: `app/pubspec.yaml` (`qr_flutter`)
- Test: `app/test/funcionalidades/pagamentos/tela_pix_simples_test.dart`
- Test: `app/test/funcionalidades/pagamentos/pagamentos_repositorio_test.dart`

**Interfaces:**
- Consumes: `chamarRpc`, `supabaseProvider`, `ErroApp`, `formatarCentavos`, `formatarDataHora` (F00); Edge `gerar_pix_cota` (F06.2) via `supabase.functions.invoke('gerar_pix_cota', body: {...})`.
- Produces:
  - `class PixCota { final String pagamentoId, txid, brCode, nomeRecebedor, mascaraChave, estado; final int valorCt; final DateTime expiraEm; final AvisoChavePendente? avisoChave; }` e `class AvisoChavePendente { final String versaoId, mascaraAnterior, mascaraNova; final DateTime alteradaEm; }` (em `modelos.dart`, com `fromJson`).
  - `class PagamentosRepositorio { Future<PixCota> gerarPix(String reservaId, String chaveRepeticao); Future<String> informarPagamento(String reservaId); Future<Map<String, dynamic>> conciliar(String bolaoId, List<Map<String, dynamic>> itens, String chave); Future<void> confirmarAvisoPix(String bolaoId, String versaoId); Future<Map<String, dynamic>> alterarRecebedor({required String bolaoId, required String tipo, required String chave, required String nome, required String motivo, required String chaveComando}); Future<void> registrarDesistencia(String reservaId, String motivo, String chave); Future<Map<String, dynamic>> registrarDevolucao(String ajusteId, int valorCt, String chave); Future<void> transferirCota(String cotaId, String novoParticipanteId, String motivo, String chave); Future<Map<String, dynamic>> listarPessoas(String bolaoId, {String filtro = 'todos'}); Future<String> gerarTextoLembrete(String bolaoId, {bool incluirPagos = false}); }`
  - `final pagamentosRepositorioProvider = Provider<PagamentosRepositorio>`; `final pixCotaProvider = FutureProvider.family<PixCota, String>` (chave `reservaId`; chave de repetição = `reservaId` + versão local).
  - `class TelaPixSimples extends ConsumerWidget` (`bolaoId`, `reservaId`).

Regras da tela D01 (02 §3): faixa "Reserva válida por HH:MM" (contagem a partir de `expiraEm`); valor e quantidade; card "Para" com `nomeRecebedor` e sempre o texto "Confira no seu banco se o nome do recebedor é este antes de confirmar" (D-13.28); QR (`QrImageView(data: brCode)`); botão "Copiar Pix copia e cola" (`Clipboard`, mostra "Pix copiado"); botão "Já paguei" → `informarPagamento` → card "Você avisou que pagou. O <organizador> vai conferir no extrato" e botão "Ver meu bilhete"; rodapé fixo "O pagamento vai direto para o organizador. O Cota Certa não recebe nem guarda dinheiro."; se `avisoChave != null`, abre D06 antes do QR; menu "Desistir da reserva" → `registrarDesistencia` com confirmação. Estados: carregando, reserva vencida ("Sua reserva de 48h venceu e a cota voltou para o bolão" + "Reservar novamente"), "Não encontrei"/"Divergente" com faixa explicativa, sem conexão (QR em cache visível; "Já paguei" desabilitado).

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('D01 mostra recebedor, aviso e QR', (t) async {
  await t.pumpWidget(appDeTeste(rota: '/bolao/b1/pix/r1', repo: RepoFalso(pix: pixDeTeste(nome: 'Carlos A. Silva', valorCt: 5000))));
  await t.pumpAndSettle();
  expect(find.text('Carlos A. Silva'), findsOneWidget);
  expect(find.text('Confira no seu banco se o nome do recebedor é este antes de confirmar'), findsOneWidget);
  expect(find.text('R\$ 50,00'), findsOneWidget);
  expect(find.byType(QrImageView), findsOneWidget);
  expect(find.textContaining('O Cota Certa não recebe nem guarda dinheiro'), findsOneWidget);
});
testWidgets('Já paguei chama informarPagamento e mostra confirmação', (t) async { /* toca, verifica repo.chamadas == ['informar:r1'] e o card */ });
testWidgets('aviso de chave pendente abre D06 antes do QR', (t) async { /* avisoChave != null → find.text('A chave Pix mudou') */ });
testWidgets('erro reserva_nao_ativa mostra reserva vencida', (t) async { /* repo lança ErroApp('reserva_nao_ativa', ...) */ });
```
Teste de repositório: `informarPagamento` chama `informar_pagamento` com `{'p_reserva_id': 'r1'}` e converte `estado`; erro `P0001` vira `ErroApp`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd app && flutter test test/funcionalidades/pagamentos`
Expected: FAIL com `Target of URI doesn't exist: 'package:cota_certa/funcionalidades/pagamentos/...'`.

- [ ] **Step 3: Implement** modelos, repositório (um método por RPC, parâmetros `p_*` exatamente como nas tarefas F06.2–F06.10), providers, tela e rota. Nenhum texto com "checkout" ou "compre".

- [ ] **Step 4: Run tests to verify they pass**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/pagamentos app/lib/rotas.dart app/lib/nucleo/erros.dart app/pubspec.yaml app/test/funcionalidades/pagamentos
git commit -m "feat(f06): tela D01 com Pix copia e cola, QR e Ja paguei"
```

---

### Tarefa F06.12: App — D03 Pessoas (organizador e membro), desfazer, transferir e devolução

**Files:**
- Create: `app/lib/funcionalidades/pagamentos/telas/tela_pessoas.dart`
- Create: `app/lib/funcionalidades/pagamentos/telas/dialogo_transferir_cota.dart`
- Create: `app/lib/funcionalidades/pagamentos/telas/dialogo_registrar_devolucao.dart`
- Modify: `app/lib/funcionalidades/pagamentos/estado/pagamentos_providers.dart`
- Modify: `app/lib/rotas.dart` (rota `/bolao/:id/pessoas`)
- Test: `app/test/funcionalidades/pagamentos/tela_pessoas_test.dart`

**Interfaces:**
- Consumes: `PagamentosRepositorio.listarPessoas`, `.conciliar`, `.transferirCota`, `.registrarDevolucao` (F06.11).
- Produces:
  - `final pessoasProvider = FutureProvider.family<Map<String, dynamic>, ({String bolaoId, String filtro})>`; invalidado após cada ação e ao receber broadcast do canal `bolao:<id>` (evento `pagamentos`).
  - `class TelaPessoas extends ConsumerWidget` (`bolaoId`). Com `visao == 'organizador'`: resumo "22 de 40 cotas pagas · R$ 550 · 55%", faixa "Confirme N pagamentos informados", filtros `Todos | Informados | Reservados | Pagos | Divergentes`, item com nome curto, telefone, cotas, txid e selo de estado (cor + texto), ações por item `Confirmar`, `Não encontrei`, `Marcar divergente` (pede valor em centavos e nota), `Desfazer confirmação` (só em pagos e enquanto a janela estiver aberta), `Marcar como pago em dinheiro`, `Marcar minhas cotas` (autodeclarada), `Transferir cota` (até o sorteio; texto "O acerto de dinheiro entre vocês é fora do app. O prêmio vai para quem for o titular no momento do sorteio."), `Registrar devolução` (itens com `ajuste_pendente_id`); seleção múltipla para `Confirmar` em lote; botão `Cobrar no grupo` → D05. Com `visao == 'membro'`: só a lista "Quem já pagou" (nome curto e quantidade).
  - Cada envio gera `p_chave` nova (`uuid v4`) e mostra o resultado por item (erro do item traduzido por `mensagemDoCodigo`).

- [ ] **Step 1: Write the failing test**

```dart
testWidgets('organizador confirma em lote dois informados', (t) async {
  final repo = RepoFalso(pessoas: pessoasOrganizador(informados: ['r1', 'r2']));
  await t.pumpWidget(appDeTeste(rota: '/bolao/b1/pessoas', repo: repo));
  await t.pumpAndSettle();
  await t.tap(find.text('Informados'));
  await t.tap(find.byKey(const Key('selecionar_r1')));
  await t.tap(find.byKey(const Key('selecionar_r2')));
  await t.tap(find.text('Confirmar selecionados'));
  await t.pumpAndSettle();
  expect(repo.ultimoLote.map((i) => i['decisao']), ['confirmar', 'confirmar']);
});
testWidgets('membro vê só nome curto e quantidade', (t) async {
  await t.pumpWidget(appDeTeste(rota: '/bolao/b1/pessoas', repo: RepoFalso(pessoas: pessoasMembro())));
  await t.pumpAndSettle();
  expect(find.text('Ana · 2 cotas'), findsOneWidget);
  expect(find.textContaining('+55'), findsNothing);
  expect(find.text('Confirmar'), findsNothing);
});
testWidgets('item com erro mostra a mensagem do código', (t) async { /* lote devolve erro pagamento_ja_confirmado */ });
testWidgets('transferir cota pede confirmação com o texto da D-13.30', (t) async { /* abre diálogo e verifica texto */ });
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd app && flutter test test/funcionalidades/pagamentos/tela_pessoas_test.dart`
Expected: FAIL com `TelaPessoas isn't defined`.

- [ ] **Step 3: Implement** a tela, os dois diálogos e o provider.

- [ ] **Step 4: Run tests to verify they pass**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/pagamentos app/lib/rotas.dart app/test/funcionalidades/pagamentos/tela_pessoas_test.dart
git commit -m "feat(f06): tela D03 de pessoas com conciliacao, transferencia e devolucao"
```

---

### Tarefa F06.13: App — D05 Cobrar no grupo, D06 Alerta de chave e Trocar chave Pix

**Files:**
- Create: `app/lib/nucleo/whatsapp.dart`
- Create: `app/lib/funcionalidades/pagamentos/telas/tela_cobrar_grupo.dart`
- Create: `app/lib/funcionalidades/pagamentos/telas/tela_alerta_chave.dart`
- Create: `app/lib/funcionalidades/pagamentos/telas/tela_trocar_chave_pix.dart`
- Modify: `app/lib/rotas.dart` (`/bolao/:id/cobrar`, `/bolao/:id/alerta-chave`, `/bolao/:id/chave-pix`)
- Test: `app/test/nucleo/whatsapp_test.dart`
- Test: `app/test/funcionalidades/pagamentos/telas_chave_e_cobrar_test.dart`

**Interfaces:**
- Produces:
  - `Uri linkWhatsApp(String texto, {String? telefone})` — `https://wa.me/?text=<texto codificado>` ou `https://wa.me/<telefone só dígitos>?text=...`. Usado também pela F14.
  - `class TelaCobrarGrupo` — campo editável com o texto de `gerarTextoLembrete`, chave "Incluir lista de quem já pagou" (começa desligada; busca as duas versões ao abrir para funcionar sem conexão), nota "Por padrão ninguém é exposto", botões `Enviar no WhatsApp` (`launchUrl(linkWhatsApp(texto))`; se falhar, mantém `Copiar texto`) e `Copiar texto`.
  - `class TelaAlertaChave` — "A chave Pix mudou", data e hora da troca, `Antes` e `Agora` mascarados, nome do recebedor novo com o aviso D-13.28; botões `Confirmar com o organizador no WhatsApp` (texto "Oi <Organizador>, recebi no Cota Certa o aviso de que a chave Pix do <Bolão> mudou para <máscara>. Foi você mesmo quem trocou?"), `Está tudo certo` (`confirmarAvisoPix` e volta para D01) e `Algo estranho? Denunciar` (`/bolao/:id/denuncia`, F15). Sem contagem de pausa de 24 h (D-13.27).
  - `class TelaTrocarChavePix` — tipo, chave, nome do recebedor e motivo; aviso "Todos os participantes serão avisados agora com o alerta de troca de chave."; confirmação forte (digitar a chave de novo); chama `alterarRecebedor`. Com o erro `chave_pix_bloqueada_apos_fechamento` ou bolão fora de `aberto`: "A chave não pode mais ser trocada".

- [ ] **Step 1: Write the failing tests**

```dart
test('link do WhatsApp codifica o texto', () {
  expect(linkWhatsApp('3 de 10 cotas pagas').toString(), 'https://wa.me/?text=3%20de%2010%20cotas%20pagas');
  expect(linkWhatsApp('Oi', telefone: '+55 11 98765-4321').toString(), 'https://wa.me/5511987654321?text=Oi');
});
testWidgets('D06 sem contagem de 24h e com aviso do recebedor', (t) async {
  // ...
  expect(find.textContaining('Pagamentos voltam'), findsNothing);
  expect(find.text('Confira no seu banco se o nome do recebedor é este antes de confirmar'), findsOneWidget);
});
testWidgets('trocar chave depois do fechamento mostra bloqueio', (t) async { /* repo lança chave_pix_bloqueada_apos_fechamento */ });
testWidgets('D05 alterna a lista de pagos sem rede', (t) async { /* duas versões carregadas; offline alterna */ });
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd app && flutter test test/nucleo/whatsapp_test.dart test/funcionalidades/pagamentos/telas_chave_e_cobrar_test.dart`
Expected: FAIL com `linkWhatsApp isn't defined`.

- [ ] **Step 3: Implement** `linkWhatsApp` e as três telas.

- [ ] **Step 4: Run tests to verify they pass**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/nucleo/whatsapp.dart app/lib/funcionalidades/pagamentos/telas app/lib/rotas.dart app/test
git commit -m "feat(f06): telas D05, D06 e trocar chave Pix"
```

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful.` (inclui `F06_*.test.sql`).
- `deno test supabase/functions/_shared/dominio supabase/functions/gerar_pix_cota` → `ok | N passed | 0 failed`, com o vetor do BCB (`1D3D`) e os de `vetores/pix_brcode.json` (BR Code entregue pela F04.8 e conferido na F06.2).
- `select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and obj_description(p.oid, 'pg_proc') = 'rpc:autenticado' and p.proname in ('informar_pagamento','conciliar_pagamentos_manuais','alterar_recebedor_pix','confirmar_aviso_pix','registrar_desistencia','registrar_devolucao','transferir_cota','listar_pessoas','gerar_texto_lembrete')` → `9`.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`.
- `select jobname from cron.job` mostra `expirar-reservas`.
- Roteiro manual no Supabase local: reservar 2 cotas, abrir D01, copiar o código e colar num leitor de BR Code (nome, valor 50.00 e txid corretos), tocar "Já paguei", confirmar em D03, ver o bilhete pago; trocar a chave e ver D06 no participante; desistir e registrar a devolução.

## Riscos e pontos de atenção

- **Ordem com a F14.** As RPCs desta fase chamam `interno.enfileirar_aviso`; a Tarefa F14.1 tem de estar pronta antes (só depende da F02). Funções plpgsql resolvem a chamada em tempo de execução, então o número da migração (1401) não atrapalha.
- **Nomes da F04/F05 consumidos:** estado `ativa` da reserva, `interno.ofertar_vaga(p_bolao_id uuid)`, `interno.emitir_verificacao_cota`/`interno.revogar_verificacao_cota`, `interno.cifrar_chave_pix`/`interno.decifrar_chave_pix`, `interno.normalizar_chave_pix`, `public.mascarar_chave_pix` e `convite.codigo` vêm dos arquivos F04/F05; se algum mudar lá, trocar só o nome aqui.
- **Gancho de suspensão:** a F06 chama `interno.exigir_sem_suspensao(p_perfil_id, p_bolao_id)` da F02 (vazio até a F15 trocar o corpo); não reescrever as RPCs na F15.
- **Cidade no BR Code:** o campo 60 é obrigatório e o app não pede a cidade do organizador; usamos `BRASIL`. Alguns bancos mostram esse campo; conferir num banco real antes de 10/12.
- **Reserva com "Já paguei" não vence antes do fechamento.** Evita perder cota de quem pagou, mas permite segurar cota com aviso falso; o organizador resolve com "Não encontrei" (o relógio original volta a valer).
- **Remontagem da candidata** a cada confirmação entre o fechamento e `conciliacao_ate` é da F08: esta fase só aceita a confirmação na janela e grava `pagamento_confirmado`.
- **`app.url_publica`** precisa ser definido no projeto Pro (F17); localmente vale o padrão `https://cotacerta.app`.
- **Telefone no D03** vem de `auth.users`; ler essa tabela exige a função `security definer` (já é) e nunca expor a coluna em outra projeção.
