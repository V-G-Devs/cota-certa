# F04 — Criar e publicar bolão (plano de implementação)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** o organizador cria um rascunho no servidor, ajusta cotas, chave Pix e prazo, vê a simulação dos jogos, publica (configuração congelada e compromisso da semente publicado) e acompanha o bolão no painel.

**Architecture:** RPCs `security definer` em `public` para cada comando do organizador; regras de prazo e limites lidas de um único ponto (`interno.regras_bolao`) sobre a configuração; simulação e Pix de teste em Edge Functions que usam módulos TS puros (o BR Code do Pix, Tarefa F06.2, é implementado aqui na F04.8); app com assistente B01–B03, B05, B06 e o painel A06 sobre um repositório que só chama RPC/Edge. A05 (início) é da F03; esta fase preenche `contagens` e `passo_rascunho` de `listar_meus_boloes` para a A05 mostrar as contagens e reabrir o rascunho no passo certo.

**Tech Stack:** Postgres (pgTAP, pgcrypto, Vault, pg_cron), Deno 2 (`deno test`), Flutter Web (`flutter_riverpod`, `go_router`, `qr_flutter`, `url_launcher`).

**Spec:** `docs/fluxo/` — `DECISOES.md`, `01-backend.md` (§2 `bolao`, `combinado_versao`, `convite`, `chave_pix_historico`, `grupo`; §3 `criar_bolao`, `publicar_bolao`; §4; §8.1; §8.2), `02-frontend.md` (A05, A06, B01–B06, §4.2), `03-passo-a-passo.md` (Etapa 1).

| Item | Valor |
|---|---|
| Objetivo da fase | Bolão criado em rascunho, publicado em `aberto`, com painel do organizador |
| Depende de | F01 (`montarJogos`, `compromissoSemente` e vetores), F02 (helpers, tabelas base, `interno.jcs`, `interno.recurso_ligado`, gancho `interno.exigir_sem_suspensao`, apoio de teste `testes`), F03 (sessão, `interno.exigir_conta_apta`, `listar_meus_boloes`, A05), F14.1 (`interno.enfileirar_aviso`, executada antes) |
| Entrega | Migrações `0401`–`0408`, Edges `simular_jogos` e `gerar_pix_teste`, BR Code do Pix (`_shared/dominio/pix_brcode.ts`, Tarefa F06.2 executada na F04.8), telas A06, B01, B02, B03, B05, B06 |
| Decisões aplicadas | D-02, D-03, D-07, D-08, D-13.1, D-13.2, D-13.3, D-13.10, D-13.12, D-13.20, D-13.26, D-13.28, D-14.1 (L-12, L-18, L-24), D-14.4, D-14.7 |
| Telas | A06 (painel), B01, B02, B03, B05, B06. A01–A05 são da F03 (aqui a A05 só ganha contagens e o retorno do rascunho no passo certo, F04.7 e F04.11); B04 (AbacatePay) fica na F16 e não aparece em 2026 |

## Global Constraints

Valem todas as do plano mestre. Repetidas aqui as que mais pesam nesta fase:
- Dinheiro em centavos `bigint` (`_ct`); nada de `double` para dinheiro no Dart.
- Toda RPC de transição começa com `public.travar_bolao(p_bolao_id)`; erros por `interno.falhar('<codigo>', <detalhe>)` (F02), que levanta `P0001`.
- Funções `security definer` com `set search_path = ''` e todos os objetos qualificados (`public.`, `interno.`, `extensions.` para `digest`/`gen_random_bytes`/`pgp_sym_*`); `revoke execute ... from public, anon`; `grant execute ... to authenticated` só nas RPCs do app, que levam `comment on function ... is 'rpc:autenticado'` (varredura da F02); funções `interno.*` só para `service_role`.
- O ator é sempre `v_perfil := interno.perfil_atual()` (F02); `bolao.organizador_id` e `bolao_papel.perfil_id` guardam `perfil.id`, nunca `auth.uid()`.
- Conta apta: `criar_bolao` e `publicar_bolao` chamam `interno.exigir_conta_apta(v_perfil)` (F03; erros dela, como `aceite_pendente` e `telefone_nao_verificado`, sobem sem tradução). Suspensão: as mesmas RPCs chamam o gancho `interno.exigir_sem_suspensao(v_perfil, p_bolao_id)` da F02 (`null` como bolão em `criar_bolao`); a F15 só troca o corpo do gancho.
- Interruptores por `interno.recurso_ligado(p_bolao_id, '<flag>')` sobre `config_loteria.flags` (`passe_ligado`, `abacatepay_beta`, `otp_whatsapp`).
- Avisos, se alguma tarefa precisar, só por `interno.enfileirar_aviso(...)`/`interno.enfileirar_aviso_membros(...)` (F14.1); nunca `insert` em `notificacao`. Esta fase não envia avisos.
- Testes de banco: apoio comum `testes` (`supabase/tests/database/F02_00_apoio.test.sql`, mais `testes.aceitar_documentos` da F03); cenários da fase em `supabase/tests/database/_apoio/F04_cenarios.psql`, incluídos com `\ir`. Migrações `supabase/migrations/04NN_<assunto>.sql`.
- Limites iniciais (`limites_canal.amigos`): `cota_min_ct` 100, `total_cotas_max` 100, `dezenas_max` 15, `participantes_max` 50.
- Valores iniciais da criação: R$ 25 por cota (2500), 40 cotas, até 4 por pessoa; nome com 3 a 40 caracteres (D-14.7).
- Fechamento padrão 30/12 18:00, máximo 30/12 20:00; `conciliacao_ate` = fechamento + 2 h; `selo_limite_em` = fechamento + 4 h, posterior a `conciliacao_ate` e anterior à abertura das lotéricas (31/12 08:00) (D-13.2, D-13.20). Todos lidos da configuração.
- Configuração congelada em `publicar_bolao` (D-13.10); rascunho mostra a vigente (`config_vigente`).
- Compromisso da semente publicado em `publicar_bolao`, antes de qualquer sugestão (D-13.12).
- Tipo 2026 = bolão entre amigos (`tipo = 'amigos'`, D-03); `modo_pix = 'simples'` (D-07); Passe desligado (D-08).
- Textos sem "checkout"/"compre"; nota fixa "Jogos com mais dezenas não aumentam a chance por real".

## Review Focus

1. Fechamento exatamente no máximo (30/12 20:00) é aceito; 20:01 é recusado; a validação usa o fuso `America/Sao_Paulo` e não o UTC do servidor — teste em F04.3 com os dois horários.
2. Configuração publicada nova depois da publicação não muda o bolão publicado, mas muda o rascunho — teste em F04.5.
3. Organizador volta ao rascunho dias depois (A05) e o assistente reabre no passo certo, sem perder a chave — teste em F04.7 (`passo_rascunho` em `listar_meus_boloes`, que a A05 da F03 usa para abrir `/bolao/novo/<passo>?rascunho=<id>`) e F04.11.
4. Duplo toque em "Publicar" ou rede que cai depois do envio não gera duas sementes nem dois eventos — teste de idempotência em F04.5.
5. Chave Pix com espaços, pontos e traços (CPF `529.982.247-25`, CNPJ `11.222.333/0001-81`, celular `(11) 98765-4321`) é normalizada antes de validar e nunca aparece em texto claro fora do fluxo do organizador — teste em F04.3.

---

### Tarefa F04.1: Tabelas da fase, cifra e pontos de extensão

**Files:**
- Create: `supabase/migrations/0401_tabelas_bolao.sql`
- Create: `supabase/tests/database/_apoio/F04_cenarios.psql`
- Test: `supabase/tests/database/F04_tabelas.test.sql`

**Interfaces:**
- Consumes (F02): tabelas `bolao` (inclui `atualizado_em`), `bolao_papel`, `concurso`, `config_loteria`, `perfil`; `public.config_vigente(p_bolao_id uuid) returns public.config_loteria`; `interno.config_atual(p_modalidade text)`, `interno.cfg_instante(p_config, p_chave)`, `interno.cfg_intervalo(p_config, p_chave)`, `interno.falhar(p_codigo text, p_detalhe text default null)`, `interno.tem_papel`, `interno.perfil_atual()`, `interno.recurso_ligado(p_bolao_id uuid, p_flag text) returns boolean`; schema `interno`. Apoio de teste da F02 (schema `testes`, `F02_00_apoio.test.sql`): `testes.criar_usuario(p_telefone text, p_nome text default null) returns uuid`, `testes.entrar_como(p_perfil_id uuid)`, `testes.entrar_servico()`, `testes.sair()`, `testes.config_padrao_json()`, `testes.inserir_config(...)`; da F03: `testes.aceitar_documentos(p_perfil_id uuid)`.
- Produces:
  - Tabelas `grupo(id, organizador_id, nome)`, `grupo_membro(grupo_id, perfil_id, status, consentido_em)` (e a FK `bolao.grupo_id → grupo.id`, que a F02 deixou para cá), `combinado_versao(id, bolao_id, versao, conteudo jsonb, hash bytea, publicado_em, travado_em)` único `(bolao_id, versao)`, `convite(id, bolao_id, codigo, finalidade text default 'participacao' check in ('participacao','coorganizacao'), criado_em, revogado_em, expira_em)` com `codigo` único e índice parcial de ativos `(bolao_id, finalidade) where revogado_em is null`, `chave_pix_historico(id, bolao_id, versao, tipo, chave_cifrada, mascara, nome_recebedor, conexao_id, vigente_desde, vigente_ate, motivo)` único `(bolao_id, versao)` e índice único parcial de uma corrente `where vigente_ate is null and vigente_desde is not null`. `check` dos valores de `bolao.modo_pix` (`simples|automatico`), `modo_numeros` (`sugestoes|surpresinha|manual`), `formato` (`so6|equilibrado|concentrado`), `canal_registro` (`loterica`) e `cor` (`floresta|esmeralda|ouro|menta`), que a F02 deixou para a F04.
  - Cifra (nomes que a F06 já consome): `interno.cifrar_chave_pix(p_chave text) returns bytea` e `interno.decifrar_chave_pix(p_cifrada bytea) returns text` — `pgp_sym_encrypt/decrypt` com o segredo do Vault `cifra_chave_pix`; `interno.cifrar(p_texto text) returns bytea` e `interno.decifrar(p_dado bytea) returns text`, iguais com o segredo `chave_dados_v1` (semente e dados privados de participante).
  - `interno.regras_bolao(p_bolao_id uuid) returns jsonb` — único lugar que traduz a configuração (`config_vigente`) em: `fechamento_padrao`, `fechamento_maximo`, `abertura_lotericas` (de `cfg_instante`), `conciliacao` (`conciliacao_duracao`), `selo` (`selo_apos_fechamento`), `reserva` (`reserva_validade`), `oferta_fila` (`oferta_fila_validade`), `rascunho_expira` (de `cfg_intervalo`, como texto de `interval`), `preco_base_ct`, `nome_min`, `nome_max`, `cota_min_ct`, `total_cotas_max`, `dezenas_max`, `cota_padrao_ct`, `total_cotas_padrao`, `max_por_pessoa_padrao` (de `limites_canal.amigos`), `passe_ligado` e `abacatepay_beta` (por `interno.recurso_ligado(p_bolao_id, ...)`, sobre `config_loteria.flags`). Na Virada: 30/12 18:00, 30/12 20:00, 31/12 08:00, 2 h, 4 h, 48 h, 6 h, 30 dias, 600, 3, 40, 100, 100, 15, 2500, 40, 4, `false`, `false`.
  - `interno.regras_concurso(p_concurso_id uuid) returns jsonb` — o mesmo, para quando ainda não há bolão (configuração `config_atual` da modalidade do concurso; as duas flags lidas direto de `flags` dessa versão).
  - Pontos de extensão vazios, substituídos por fases seguintes com `create or replace`: `interno.apos_publicar(p_bolao_id uuid) returns void` (no-op), `interno.contagens_cotas(p_bolao_id uuid) returns jsonb` (`{"livres": total_cotas, "reservadas": 0, "pagas": 0, "total_pago_ct": 0}`), `interno.pendencias_painel(p_bolao_id uuid) returns jsonb` (`[]`).
  - Cenários de teste `supabase/tests/database/_apoio/F04_cenarios.psql` (incluídos com `\ir`): modalidade `teste_f04` com concurso e versão de configuração criados por `testes.inserir_config` a partir de `testes.config_padrao_json()` com o ano trocado para 2099 (fechamento padrão `2099-12-30 18:00-03`, máximo `20:00-03`, abertura `2099-12-31 08:00-03`), para os testes não vencerem, com os ids em variáveis psql `concurso_teste` e `config_teste` (`\gset`); funções `pg_temp.usuario(p_rotulo text) returns uuid` (chama `testes.criar_usuario` com telefone `+5569` + 9 dígitos derivados do rótulo e o rótulo como nome; os aceites de conta vêm de `testes.aceitar_documentos` da F03), `pg_temp.rascunho_valido(p_org uuid) returns uuid` (cria e completa um rascunho publicável via RPC), `pg_temp.publicar_config_teste(p_alteracoes jsonb)` e `pg_temp.envelhecer_rascunho(p_bolao_id uuid, p_dias int)`; segredos de teste `cifra_chave_pix`, `chave_dados_v1` e `chave_token_cota_v1` via `vault.create_secret(encode(gen_random_bytes(32),'hex'), ...)` (nenhum valor literal).

- [ ] **Step 1: Write the failing test**

```sql
-- supabase/tests/database/F04_tabelas.test.sql
begin;
\ir _apoio/F04_cenarios.psql
select plan(11);
select has_table('public', 'combinado_versao', 'combinado_versao existe');
select ok(interno.regras_concurso(:'concurso_teste') @> '{"cota_min_ct":100,"total_cotas_max":100,"dezenas_max":15,"passe_ligado":false,"abacatepay_beta":false}',
          'limites iniciais e flags desligadas');
select has_table('public', 'convite', 'convite existe');
select has_table('public', 'chave_pix_historico', 'chave_pix_historico existe');
select is(interno.decifrar(interno.cifrar('52998224725')), '52998224725', 'cifra ida e volta');
select isnt(interno.cifrar('x'), interno.cifrar('x'), 'cifra com sal aleatório');
select is((interno.regras_concurso(:'concurso_teste')->>'selo')::interval, interval '4 hours', 'selo = fechamento + 4 h');
select is(interno.decifrar_chave_pix(interno.cifrar_chave_pix('+5511987654321')), '+5511987654321', 'cifra da chave Pix');
select is((interno.regras_concurso(:'concurso_teste')->>'fechamento_maximo')::timestamptz,
          '2099-12-30 20:00-03'::timestamptz, 'máximo 30/12 20:00');
select testes.entrar_como(pg_temp.usuario('curioso'));
select throws_ok('select * from public.chave_pix_historico', '42501', null, 'cliente não lê chave');
select throws_ok('select interno.decifrar(null)', '42501', null, 'cliente não executa interno');
select * from finish();
rollback;
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL em `F04_tabelas.test.sql` ("relation combinado_versao does not exist").

- [ ] **Step 3: Implement `0401_tabelas_bolao.sql`**

RLS ligado em todas as tabelas; `revoke all on ... from anon, authenticated`; `grupo`/`grupo_membro` com política de `select` só para o organizador (`organizador_id = (select p.id from public.perfil p where p.auth_id = auth.uid())`; o grupo só ganha uso com X18, depois). Funções `interno.*` com `set search_path = ''`, `revoke execute ... from public, anon, authenticated` e `grant execute ... to service_role`. `interno.regras_*` é a única função que conhece o formato de `politicas_prazo`/`limites_canal` da F02; se a F02 usar outras chaves, só ela muda.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0401_tabelas_bolao.sql supabase/tests/database/_apoio/F04_cenarios.psql supabase/tests/database/F04_tabelas.test.sql
git commit -m "feat(F04): tabelas de combinados, convite e chave Pix, cifra e regras do bolão"
```

---

### Tarefa F04.2: `criar_bolao` e código do convite

**Files:**
- Create: `supabase/migrations/0402_criar_bolao.sql`
- Test: `supabase/tests/database/F04_criar_bolao.test.sql`

**Interfaces:**
- Consumes: F02 `public.registrar_evento`, `public.executar_idempotente`, `interno.perfil_atual()`, gancho `interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid) returns void` (vazio até a F15; não criar aqui); F03 `interno.exigir_conta_apta(p_perfil_id uuid) returns void` (telefone verificado, termos vigentes e 18+; não criar aqui).
- Produces:
  - `public.listar_concursos_disponiveis() returns jsonb` (`rpc:autenticado`) — `[{"id","numero","modalidade","sorteio_previsto_em","fechamento_padrao","fechamento_maximo"}]`, só concursos com `status = 'aberto'` e `encerra_apostas_em > now()`. Na Virada 2026, `sorteio_previsto_em` = 31/12/2026 20:00 (seed de dev; número 0 até a F17).
  - `public.criar_bolao(p_nome text, p_concurso_id uuid, p_cor text, p_chave_idempotencia text) returns jsonb` (`rpc:autenticado`) → `{"bolao_id": uuid, "codigo": text}`.
  - `interno.prefixo_codigo(p_nome text) returns text`; `interno.gerar_codigo_convite(p_nome text) returns text`.
  - Erros: `nome_bolao_invalido` (nome próprio desta fase; `nome_invalido` já é o do perfil na F03), `cor_invalida`, `concurso_indisponivel`; e os de `interno.exigir_conta_apta` (F03) e do gancho de suspensão, repassados.
  - Evento: `bolao_criado` com `{"concurso": numero}`.

Regras: `v_perfil := interno.perfil_atual()`; `perform interno.exigir_conta_apta(v_perfil)`; `perform interno.exigir_sem_suspensao(v_perfil, null)`; nome aparado, entre `nome_min` e `nome_max` (3 a 40, D-14.7); cor em `('floresta','esmeralda','ouro','menta')`; cria `bolao` em `rascunho` com `organizador_id = v_perfil`, `tipo = 'amigos'`, `canal_registro = 'loterica'`, `modo_pix = 'simples'`, `modo_numeros = 'sugestoes'`, `formato = 'so6'`, `cota_ct = cota_padrao_ct` (2500), `total_cotas = total_cotas_padrao` (40), `max_por_pessoa = max_por_pessoa_padrao` (4), `exige_aprovacao = false`, `fecha_em = fechamento_padrao` — todos de `interno.regras_concurso`; `bolao_papel(papel = 'organizador', ativo = true)`; `convite(finalidade = 'participacao')`. Código: prefixo = primeira palavra sem acento com 3+ letras que não seja `bolao/bolão/da/de/do/das/dos/e/mega/virada`, até 5 letras maiúsculas (padrão `BOLAO`), mais 4 caracteres de `23456789ABCDEFGHJKLMNPQRSTUVWXYZ` por `gen_random_bytes` (32^4 combinações por prefixo; a varredura é contida pelo limite por IP da F05, L-24); repete em colisão. Repetição com a mesma chave devolve o mesmo `bolao_id`. A checagem de Passe pendente (D-09) entra na F16, com o Passe ligado.

- [ ] **Step 1: Write the failing test**

```sql
begin;
\ir _apoio/F04_cenarios.psql
select plan(12);
select pg_temp.usuario('org') as org \gset
select testes.aceitar_documentos(:'org');
select is(interno.prefixo_codigo('Família Souza'), 'FAMIL', 'sem acento, 5 letras');
select testes.entrar_como(:'org');
select public.criar_bolao('Bolão da Firma 2026', :'concurso_teste', 'floresta', 'k1') as r \gset
select is((select estado from bolao where id = (:'r'::jsonb->>'bolao_id')::uuid), 'rascunho', 'nasce rascunho');
select results_eq(format('select cota_ct, total_cotas, max_por_pessoa from bolao where id = %L', :'r'::jsonb->>'bolao_id'),
  $$values (2500::bigint, 40, 4)$$, 'padrões D-14.7');
select is((select fecha_em from bolao where id = (:'r'::jsonb->>'bolao_id')::uuid), '2099-12-30 18:00-03'::timestamptz, 'fechamento padrão');
select matches(:'r'::jsonb->>'codigo', '^FIRMA[2-9A-HJ-NP-Z]{4}$', 'código FIRMA + 4');
select ok(exists(select 1 from bolao_papel where perfil_id = :'org' and papel = 'organizador' and ativo), 'papel organizador');
select is((select tipo from evento_auditoria where bolao_id = (:'r'::jsonb->>'bolao_id')::uuid order by seq limit 1), 'bolao_criado', 'evento');
select is(public.criar_bolao('Bolão da Firma 2026', :'concurso_teste', 'floresta', 'k1')->>'bolao_id', :'r'::jsonb->>'bolao_id', 'idempotente');
select throws_ok(format('select public.criar_bolao(%L, %L, %L, %L)', 'Ab', :'concurso_teste', 'ouro', 'k2'), 'P0001', 'nome_bolao_invalido');
select throws_ok(format('select public.criar_bolao(%L, %L, %L, %L)', repeat('a', 41), :'concurso_teste', 'ouro', 'k3'), 'P0001', 'nome_bolao_invalido');
select testes.entrar_como(pg_temp.usuario('sem_termos'));
select throws_ok(format('select public.criar_bolao(%L, %L, %L, %L)', 'Bolão X', :'concurso_teste', 'ouro', 'k4'), 'P0001', 'aceite_pendente', 'exigir_conta_apta (F03)');
-- o gancho da F02 é chamado: troca o corpo só nesta transação
select testes.sair();
create or replace function interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid) returns void
  language plpgsql set search_path = '' as $$ begin perform interno.falhar('organizador_suspenso'); end $$;
select testes.entrar_como(:'org');
select throws_ok(format('select public.criar_bolao(%L, %L, %L, %L)', 'Bolão Y', :'concurso_teste', 'ouro', 'k5'), 'P0001', 'organizador_suspenso', 'gancho de suspensão');
select * from finish();
rollback;
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase test db`
Expected: FAIL ("function public.criar_bolao does not exist").

- [ ] **Step 3: Implement `criar_bolao`, `listar_concursos_disponiveis`, `interno.prefixo_codigo`, `interno.gerar_codigo_convite` em `0402_criar_bolao.sql`**

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0402_criar_bolao.sql supabase/tests/database/F04_criar_bolao.test.sql
git commit -m "feat(F04): criar_bolao com padrões D-14.7 e código de convite"
```

---

### Tarefa F04.3: `editar_rascunho` com chave Pix versão 1 e validações de horário

**Files:**
- Create: `supabase/migrations/0403_editar_rascunho.sql`
- Test: `supabase/tests/database/F04_editar_rascunho.test.sql`

**Interfaces:**
- Consumes: `public.travar_bolao`, `public.exigir_papel`, `public.registrar_evento`, `interno.recurso_ligado`, `interno.regras_bolao`, `interno.cifrar_chave_pix`.
- Produces:
  - `public.editar_rascunho(p_bolao_id uuid, p_campos jsonb) returns jsonb` (`rpc:autenticado`) — devolve a projeção `interno.projetar_rascunho(p_bolao_id uuid) returns jsonb`: `{"id","nome","cor","cota_ct","total_cotas","max_por_pessoa","fecha_em","conciliacao_ate","selo_limite_em","modo_numeros","formato","exige_aprovacao","chave_pix": {"tipo","mascara","nome_recebedor"} | null, "passo_rascunho": "cotas" | "combinados", "regras": {...}}`. `passo_rascunho` (onde o assistente reabre): `combinados` se já há chave Pix versão 1, senão `cotas`.
  - Chaves aceitas em `p_campos`: `nome`, `cor`, `cota_ct`, `total_cotas`, `max_por_pessoa`, `fecha_em`, `modo_numeros` (`sugestoes|surpresinha|manual`), `formato` (`so6|equilibrado|concentrado`), `exige_aprovacao`, `modo_pix`, `chave_pix_tipo` (`cpf|cnpj|celular|email|aleatoria`; reconciliação, item 33), `chave_pix`, `nome_recebedor`.
  - `interno.validar_prazos(p_fecha_em timestamptz, p_regras jsonb) returns void`; `interno.normalizar_chave_pix(p_tipo text, p_chave text) returns text`; `public.mascarar_chave_pix(p_tipo text, p_chave text) returns text` (nome que a F06 consome; `immutable`, sem `rpc:`, sem `execute` para `anon` e `authenticated`: só as RPCs `security definer` a chamam).
  - Erros: `estado_invalido`, `campo_desconhecido`, `nome_bolao_invalido`, `cota_invalida`, `total_cotas_invalido`, `max_por_pessoa_invalido`, `arrecadacao_insuficiente`, `fechamento_no_passado`, `fechamento_apos_maximo`, `selo_apos_abertura_lotericas`, `modo_pix_indisponivel`, `chave_pix_invalida`, `nome_recebedor_invalido`, `sem_permissao`.
  - `bolao.atualizado_em = now()` a cada edição (marca a última edição para a expiração de 30 dias). Evento só `chave_pix_definida` (`{"versao": 1, "tipo", "mascara"}`).

Regras: só em `rascunho` e só o organizador. `cota_ct >= cota_min_ct` (100); `1 <= total_cotas <= total_cotas_max` (100); `1 <= max_por_pessoa <= total_cotas`; `cota_ct * total_cotas >= preco_base_ct` (D-13.3, L-12). Prazos: `fecha_em > now()`; `fecha_em <= fechamento_maximo`; `conciliacao_ate = fecha_em + conciliacao`; `selo_limite_em = fecha_em + selo`, exigindo `selo_limite_em > conciliacao_ate` e `selo_limite_em < abertura_lotericas`; grava as três colunas. `modo_pix = 'automatico'` só com `interno.recurso_ligado(p_bolao_id, 'abacatepay_beta')`; desligado (padrão de 2026) → `modo_pix_indisponivel` (a F16 completa o fluxo do automático). Chave: normaliza (CPF só dígitos com DV válido; CNPJ só dígitos, 14, com DV válido; celular `+55` + DDD + 9 dígitos; e-mail minúsculo até 77 caracteres; aleatória UUID minúsculo), grava/atualiza a linha `versao = 1` com `chave_cifrada = interno.cifrar_chave_pix(chave normalizada)`, `mascara`, `nome_recebedor` (2 a 60 caracteres) e `vigente_desde = null` (só vira vigente na publicação). Máscaras: CPF `***.982.247-**`, CNPJ `**.222.333/0001-**`, celular `(11) *****-4321`, e-mail `c***@exemplo.com`, aleatória `abcd…wxyz`.

- [ ] **Step 1: Write the failing test**

```sql
begin;
\ir _apoio/F04_cenarios.psql
select plan(20);
select pg_temp.usuario('org') as org \gset
select testes.aceitar_documentos(:'org');
select is(interno.normalizar_chave_pix('celular', '(11) 98765-4321'), '+5511987654321', 'celular normalizado');
select is(interno.normalizar_chave_pix('cnpj', '11.222.333/0001-81'), '11222333000181', 'CNPJ normalizado (item 33)');
select throws_ok($$ select interno.normalizar_chave_pix('cnpj', '11.222.333/0001-82') $$, 'P0001', 'chave_pix_invalida', 'CNPJ com DV errado');
select testes.entrar_como(:'org');
select (public.criar_bolao('Bolão da Firma', :'concurso_teste', 'ouro', 'k')->>'bolao_id') as b \gset
select is(public.editar_rascunho(:'b', '{}')->>'passo_rascunho', 'cotas', 'sem chave, reabre em B02');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"cota_ct":99}'), 'P0001', 'cota_invalida');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"total_cotas":101}'), 'P0001', 'total_cotas_invalido');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"max_por_pessoa":41}'), 'P0001', 'max_por_pessoa_invalido');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"cota_ct":100,"total_cotas":5}'), 'P0001', 'arrecadacao_insuficiente');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"x":1}'), 'P0001', 'campo_desconhecido');
select lives_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"fecha_em":"2099-12-30T20:00:00-03:00"}'), '20:00 aceito');
select is((select selo_limite_em from bolao where id = :'b'), '2099-12-31 00:00-03'::timestamptz, 'selo = +4 h');
select is((select conciliacao_ate from bolao where id = :'b'), '2099-12-30 22:00-03'::timestamptz, 'conciliação = +2 h');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"fecha_em":"2099-12-30T20:01:00-03:00"}'), 'P0001', 'fechamento_apos_maximo');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"fecha_em":"2000-01-01T00:00:00-03:00"}'), 'P0001', 'fechamento_no_passado');
-- configuração de teste com abertura das lotéricas às 00:00 de 31/12: selo às 00:00 não cabe
select pg_temp.publicar_config_teste(jsonb_build_object('abertura_lotericas', '2099-12-31T00:00:00-03:00'));
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"fecha_em":"2099-12-30T20:00:00-03:00"}'), 'P0001', 'selo_apos_abertura_lotericas');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"chave_pix_tipo":"cpf","chave_pix":"529.982.247-26","nome_recebedor":"Carlos A. Silva"}'), 'P0001', 'chave_pix_invalida');
select public.editar_rascunho(:'b', '{"chave_pix_tipo":"cpf","chave_pix":"529.982.247-25","nome_recebedor":"Carlos A. Silva"}') as proj \gset
select is(:'proj'::jsonb->'chave_pix'->>'mascara', '***.982.247-**', 'máscara CPF');
select is(:'proj'::jsonb->>'passo_rascunho', 'combinados', 'com chave, reabre em B05');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"modo_pix":"automatico"}'), 'P0001', 'modo_pix_indisponivel');
select testes.entrar_como(pg_temp.usuario('outro'));
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"nome":"Outro nome"}'), 'P0001', 'sem_permissao');
select * from finish();
rollback;
```

`pg_temp.publicar_config_teste(p_alteracoes jsonb)` fica em `_apoio/F04_cenarios.psql` (`security definer` de teste, roda como dono): cria nova versão de configuração de teste com as chaves alteradas (como a equipe faria por `publicar_configuracao`).

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase test db`
Expected: FAIL ("function public.editar_rascunho does not exist").

- [ ] **Step 3: Implement `editar_rascunho` e as funções `interno.*` desta tarefa em `0403_editar_rascunho.sql`**

Comparar horários sempre como `timestamptz`; a configuração traz os limites com fuso explícito, então não há conversão manual.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0403_editar_rascunho.sql supabase/tests/database/F04_editar_rascunho.test.sql supabase/tests/database/_apoio/F04_cenarios.psql
git commit -m "feat(F04): editar_rascunho com chave Pix versão 1 e prazos D-13.20"
```

---

### Tarefa F04.4: Simulação dos jogos (Edge `simular_jogos` e cálculo local no app)

**Files:**
- Create: `supabase/functions/simular_jogos/index.ts`
- Create: `supabase/functions/simular_jogos/simulacao.ts`
- Test: `supabase/functions/simular_jogos/simulacao_test.ts`
- Create: `supabase/migrations/0404_ler_rascunho.sql`
- Test: `supabase/tests/database/F04_ler_rascunho.test.sql`
- Create: `app/lib/funcionalidades/criar_bolao/estado/simulacao_local.dart`
- Test: `app/test/funcionalidades/criar_bolao/estado/simulacao_local_test.dart`

**Interfaces:**
- Consumes (F01): `montarJogos(entrada: EntradaMontagem): Promise<ListaMontada>` de `_shared/dominio/montagem.ts` (assíncrona, reconciliação item 16; campos de `EntradaMontagem` conforme F01.6: `formato`, `modoNumeros`, `orcamentoCt`, `precoBaseCt`, `maxDezenas`, `sementeHex`, `ranking`, `jogosManuais`). Regras de formato da reconciliação, item 18 (`equilibrado` = metade do orçamento em jogos de 8, ou 7 se não couber, resto em jogos de 6; `concentrado` = três quartos em um jogo de cada tamanho, do maior até 7, resto em jogos de 6).
- Produces:
  - `simularJogos(p: { cotaCt: number; totalCotas: number; ocupacaoPct: number; precoBaseCt: number; formato: "so6" | "equilibrado" | "concentrado"; maxDezenas: number }): Promise<ResumoSimulacao>` em `simulacao.ts`, com `ResumoSimulacao = { arrecadacaoCt: number; jogos: number; porTamanho: Record<string, number>; custoCt: number; sobraCt: number; suficiente: boolean }`. Faz `await montarJogos({ ..., modoNumeros: "surpresinha", sementeHex: "00".repeat(32), ranking: [], jogosManuais: [] })`: só contagens e custos interessam. `maxDezenas` vem de `regras.dezenas_max` (15).
  - Edge `simular_jogos` (POST `{ "bolao_id": uuid, "ocupacao_pct"?: number }`, JWT do organizador) → `ResumoSimulacao`. Lê o rascunho e as regras por `public.ler_rascunho(p_bolao_id uuid) returns jsonb` (`rpc:autenticado`; mesma projeção de `interno.projetar_rascunho`, com `passo_rascunho`; só organizador), chamada com o JWT do usuário.
  - Dart: `class SimulacaoLocal { final int arrecadacaoCt, jogos, custoCt, sobraCt; bool get suficiente; }`, `SimulacaoLocal simularSo6({required int cotaCt, required int totalCotas, required int precoBaseCt})`, `int cotaParaJogos({required int jogos, required int totalCotas, required int precoBaseCt})` (arredonda para cima).

`public.ler_rascunho` entra na migração `0404_ler_rascunho.sql` desta tarefa (erro `sem_permissao` para quem não é organizador).

- [ ] **Step 1: Write the failing tests**

```ts
// supabase/functions/simular_jogos/simulacao_test.ts
import { assertEquals } from "jsr:@std/assert";
import { simularJogos } from "./simulacao.ts";
const base = { precoBaseCt: 600, formato: "so6" as const, maxDezenas: 15 };
Deno.test("40 cotas de 2.500: 166 jogos, custo 99.600, sobra 400", async () => {
  const r = await simularJogos({ ...base, cotaCt: 2500, totalCotas: 40, ocupacaoPct: 100 });
  assertEquals([r.jogos, r.custoCt, r.sobraCt], [166, 99600, 400]);
});
Deno.test("ocupação de 90% (36 cotas): 150 jogos, 90.000, sobra 0", async () => {
  const r = await simularJogos({ ...base, cotaCt: 2500, totalCotas: 40, ocupacaoPct: 90 });
  assertEquals([r.jogos, r.custoCt, r.sobraCt], [150, 90000, 0]);
});
Deno.test("500 de orçamento não compra jogo", async () => {
  const r = await simularJogos({ ...base, cotaCt: 500, totalCotas: 1, ocupacaoPct: 100 });
  assertEquals([r.jogos, r.sobraCt, r.suficiente], [0, 500, false]);
});
Deno.test("equilibrado com 90.000: 2 jogos de 8 e 94 de 6 (canvas E02)", async () => {
  const r = await simularJogos({ ...base, formato: "equilibrado", cotaCt: 2500, totalCotas: 40, ocupacaoPct: 90 });
  assertEquals([r.porTamanho, r.jogos, r.custoCt, r.sobraCt], [{ "8": 2, "6": 94 }, 96, 90000, 0]);
});
Deno.test("concentrado com 90.000: um de 9, um de 8 e 38 de 6 (canvas E02)", async () => {
  const r = await simularJogos({ ...base, formato: "concentrado", cotaCt: 2500, totalCotas: 40, ocupacaoPct: 90 });
  assertEquals([r.porTamanho, r.jogos, r.custoCt, r.sobraCt], [{ "9": 1, "8": 1, "6": 38 }, 40, 90000, 0]);
});
```

```sql
-- supabase/tests/database/F04_ler_rascunho.test.sql
begin;
\ir _apoio/F04_cenarios.psql
select plan(3);
select pg_temp.usuario('org') as org \gset
select testes.aceitar_documentos(:'org');
select testes.entrar_como(:'org');
select (public.criar_bolao('Bolão da Firma', :'concurso_teste', 'ouro', 'k')->>'bolao_id') as b \gset
select is(public.ler_rascunho(:'b')->>'passo_rascunho', 'cotas', 'projeção com passo do assistente');
select is((public.ler_rascunho(:'b')->'regras'->>'dezenas_max')::int, 15, 'regras com dezenas_max');
select testes.entrar_como(pg_temp.usuario('outro'));
select throws_ok(format('select public.ler_rascunho(%L)', :'b'), 'P0001', 'sem_permissao');
select * from finish();
rollback;
```

```dart
// app/test/funcionalidades/criar_bolao/estado/simulacao_local_test.dart
test('R\$ 25 x 40 cotas compra 166 jogos e sobra R\$ 4', () {
  final s = simularSo6(cotaCt: 2500, totalCotas: 40, precoBaseCt: 600);
  expect([s.arrecadacaoCt, s.jogos, s.custoCt, s.sobraCt], [100000, 166, 99600, 400]);
});
test('R\$ 1,00 x 5 não compra nenhum jogo', () {
  expect(simularSo6(cotaCt: 100, totalCotas: 5, precoBaseCt: 600).suficiente, isFalse);
});
test('aba Pelos jogos: 166 jogos em 40 cotas pede R\$ 24,90 por cota', () {
  expect(cotaParaJogos(jogos: 166, totalCotas: 40, precoBaseCt: 600), 2490);
});
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `deno test supabase/functions/simular_jogos`, `cd app && flutter test test/funcionalidades/criar_bolao/estado/simulacao_local_test.dart` e `supabase test db`
Expected: FAIL (módulos inexistentes; "function public.ler_rascunho does not exist").

- [ ] **Step 3: Implement `simularJogos`, a Edge `simular_jogos`, `public.ler_rascunho` e `simularSo6`/`cotaParaJogos`**

Orçamento da simulação = `floor(totalCotas * ocupacaoPct / 100) * cotaCt`. A Edge responde 403 `sem_permissao` quando a RPC recusa. O Dart só cobre "Só de 6" (B02, instantâneo e offline); os formatos Equilibrado e Concentrado são simulados pela Edge em B05.

- [ ] **Step 4: Run tests to verify they pass**

Run: `deno test supabase/functions/simular_jogos` → `ok | 5 passed | 0 failed`; `flutter test ...simulacao_local_test.dart` → `All tests passed!`; `supabase test db` → `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/simular_jogos supabase/migrations/0404_ler_rascunho.sql supabase/tests/database/F04_ler_rascunho.test.sql app/lib/funcionalidades/criar_bolao/estado/simulacao_local.dart app/test/funcionalidades/criar_bolao/estado/simulacao_local_test.dart
git commit -m "feat(F04): simulação dos jogos na Edge e cálculo local de B02"
```

---

### Tarefa F04.5: `publicar_bolao` — configuração congelada, compromisso da semente, combinados e chave vigentes

**Files:**
- Create: `supabase/migrations/0405_publicar_bolao.sql`
- Test: `supabase/tests/database/F04_publicar_bolao.test.sql`

**Interfaces:**
- Consumes: `public.travar_bolao`, `public.exigir_papel`, `public.registrar_evento`, `public.executar_idempotente`, `public.config_vigente`, `interno.perfil_atual`, `interno.jcs(p_valor jsonb) returns text` (F02), `interno.exigir_conta_apta(p_perfil_id uuid)` (F03), gancho `interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid)` (F02), `interno.validar_prazos`, `interno.cifrar`, `interno.decifrar`, `interno.apos_publicar`; vetor `vetores/semente.json` da F01 (caso do compromisso).
- Produces:
  - `public.publicar_bolao(p_bolao_id uuid, p_chave_idempotencia text) returns jsonb` (`rpc:autenticado`) → `{"estado":"aberto","codigo","compromisso_hex","config_versao","combinados_versao":1,"combinados_hash_hex"}`.
  - `interno.compromisso_semente(p_bolao_id uuid, p_semente bytea) returns bytea` — mesma concatenação de `compromissoSemente` (F01): SHA-256 de `"semente-v1" | bolaoId | sementeHex`.
  - `interno.conteudo_combinados(p_bolao_id uuid) returns jsonb` — `{"v":"combinados-v1","itens":[...],"parametros":{"cota_ct","total_cotas","max_por_pessoa","fecha_em","conciliacao_ate","selo_limite_em","modo_numeros","formato","tipo","modo_pix"}}`. Só strings, inteiros e booleanos (exigência do `interno.jcs`); instantes como texto UTC `YYYY-MM-DDTHH:MI:SSZ`.
  - `interno.hash_combinados(p_conteudo jsonb) returns bytea` = `extensions.digest(convert_to(interno.jcs(p_conteudo), 'UTF8'), 'sha256')` — JCS (RFC 8785), não o texto do `jsonb` (reconciliação, item 5); verificável fora do banco com `canonicalizar` + `sha256Hex` da F01.
  - Erros: `estado_invalido`, `sem_permissao`, `chave_pix_ausente`, `fechamento_no_passado`, `fechamento_apos_maximo`, `selo_apos_abertura_lotericas`, `arrecadacao_insuficiente`; e os de `interno.exigir_conta_apta` (F03) e do gancho de suspensão, repassados.
  - Eventos, nesta ordem: `bolao_publicado` (`{"config_versao","combinados_versao":1,"combinados_hash","chave_versao":1,"formato","cota_ct","total_cotas"}`) e `semente_comprometida` (`{"compromisso","versao":"semente-v1"}`), hashes em hex.

Regras: trava; exige organizador e estado `rascunho`; `v_perfil := interno.perfil_atual()`, `perform interno.exigir_conta_apta(v_perfil)` e `perform interno.exigir_sem_suspensao(v_perfil, p_bolao_id)`; fixa `config_versao_id = (config_vigente(p_bolao_id)).id` e revalida, contra essa versão, cotas, arrecadação e prazos (D-13.10, D-13.20); semente = `extensions.gen_random_bytes(32)`, grava `semente_cifrada = interno.cifrar(encode(semente,'hex'))` e `compromisso_semente`; cria `combinado_versao` versão 1 com `publicado_em = now()`; marca a `chave_pix_historico` versão 1 como `vigente_desde = now()`, `motivo = 'publicacao'`; estado `aberto`; chama `interno.apos_publicar(p_bolao_id)` na mesma transação (a F05 cria as cotas livres ali). Repetição com a mesma chave devolve a mesma resposta (lida do bolão já publicado) sem nova semente nem novo evento.

Itens fixos dos combinados (`itens`, texto exato, com os parâmetros substituídos):
1. "O prêmio é dividido por cota paga."
2. "Prêmio pequeno também é dividido."
3. "Centavos pelo maior resto, desempate pelo número da cota."
4. "Desistência com devolução até o fechamento. Depois do fechamento não há devolução; o organizador pode transferir a cota até o sorteio."
5. "Só entra no jogo a cota com pagamento confirmado até {horas de conciliacao} h depois do fechamento."
6. "O app monta os jogos no fechamento. Se o organizador não selar até {hora do selo_limite_em}, o app sela sozinho."
7. "O prêmio vale só para os jogos registrados. Jogo não registrado gera devolução proporcional."
8. "As regras travam no primeiro pagamento confirmado."
9. "O organizador não cobra taxa."
10. "O Cota Certa não recebe dinheiro nem registra apostas. O pagamento é direto ao organizador."

- [ ] **Step 1: Write the failing test**

```sql
begin;
\ir _apoio/F04_cenarios.psql
select plan(16);
select pg_temp.usuario('org') as org \gset
select testes.aceitar_documentos(:'org');
select testes.entrar_como(:'org');
select pg_temp.rascunho_valido(:'org') as b \gset
select pg_temp.rascunho_valido(:'org') as b3 \gset
select public.publicar_bolao(:'b', 'p1') as r \gset
select is((select estado from bolao where id = :'b'), 'aberto', 'aberto');
select is((select config_versao_id from bolao where id = :'b'), :'config_teste'::uuid, 'config congelada');
select is(length((select compromisso_semente from bolao where id = :'b')), 32, 'compromisso 32 bytes');
select testes.entrar_servico();
select is((select compromisso_semente from bolao where id = :'b'),
          interno.compromisso_semente(:'b', decode(interno.decifrar((select semente_cifrada from bolao where id = :'b')), 'hex')),
          'compromisso confere com a semente guardada');
select is(encode(interno.compromisso_semente(:'vetor_bolao_id', decode(:'vetor_semente_hex', 'hex')), 'hex'),
          :'vetor_compromisso_hex', 'mesmo resultado do vetor da F01');
select is((select hash from combinado_versao where bolao_id = :'b' and versao = 1),
          interno.hash_combinados((select conteudo from combinado_versao where bolao_id = :'b' and versao = 1)), 'hash dos combinados');
select is((select hash from combinado_versao where bolao_id = :'b' and versao = 1),
          extensions.digest(convert_to(interno.jcs((select conteudo from combinado_versao where bolao_id = :'b' and versao = 1)), 'UTF8'), 'sha256'),
          'hash = SHA-256 do JCS, não do texto do jsonb');
select ok((select conteudo->'itens'->>2 from combinado_versao where bolao_id = :'b') = 'Centavos pelo maior resto, desempate pelo número da cota.', 'texto D-13.26');
select isnt((select vigente_desde from chave_pix_historico where bolao_id = :'b' and versao = 1), null, 'chave vigente');
select results_eq(format('select tipo from evento_auditoria where bolao_id = %L and tipo in (%L,%L) order by seq', :'b', 'bolao_publicado', 'semente_comprometida'),
  $$values ('bolao_publicado'::text), ('semente_comprometida')$$, 'eventos na ordem');
select testes.entrar_como(:'org');
select is(public.publicar_bolao(:'b', 'p1')->>'compromisso_hex', :'r'::jsonb->>'compromisso_hex', 'idempotente');
select is((select count(*)::int from evento_auditoria where bolao_id = :'b' and tipo = 'semente_comprometida'), 1, 'um só compromisso');
select throws_ok(format('select public.publicar_bolao(%L, %L)', :'b', 'p2'), 'P0001', 'estado_invalido');
-- configuração nova depois da publicação não afeta o bolão publicado
select pg_temp.publicar_config_teste('{"preco_base_ct": 700}');
select is((public.config_vigente(:'b')).id, :'config_teste'::uuid, 'publicado mantém versão');
select (public.criar_bolao('Outro bolão', :'concurso_teste', 'ouro', 'k9')->>'bolao_id') as b2 \gset
select throws_ok(format('select public.publicar_bolao(%L, %L)', :'b2', 'p3'), 'P0001', 'chave_pix_ausente');
-- o gancho de suspensão da F02 é chamado na publicação (corpo trocado só nesta transação)
select testes.sair();
create or replace function interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid) returns void
  language plpgsql set search_path = '' as $$ begin perform interno.falhar('bolao_suspenso'); end $$;
select testes.entrar_como(:'org');
select throws_ok(format('select public.publicar_bolao(%L, %L)', :'b3', 'p4'), 'P0001', 'bolao_suspenso', 'gancho de suspensão');
select * from finish();
rollback;
```

Os valores `vetor_*` vêm de `vetores/semente.json` (caso do compromisso), copiados para `_apoio/F04_cenarios.psql`.

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase test db`
Expected: FAIL ("function public.publicar_bolao does not exist").

- [ ] **Step 3: Implement `publicar_bolao` e as funções `interno.*` desta tarefa em `0405_publicar_bolao.sql`**

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0405_publicar_bolao.sql supabase/tests/database/F04_publicar_bolao.test.sql supabase/tests/database/_apoio/F04_cenarios.psql
git commit -m "feat(F04): publicar_bolao congela configuração e publica o compromisso da semente"
```

---

### Tarefa F04.6: `versionar_combinados`

**Files:**
- Create: `supabase/migrations/0406_versionar_combinados.sql`
- Test: `supabase/tests/database/F04_versionar_combinados.test.sql`

**Interfaces:**
- Consumes: `public.travar_bolao`, `public.exigir_papel`, `public.registrar_evento`, `interno.conteudo_combinados`, `interno.hash_combinados` (JCS).
- Produces: `public.versionar_combinados(p_bolao_id uuid, p_alteracoes jsonb) returns jsonb` (`rpc:autenticado`) → `{"versao": int, "hash_hex": text}`. Chaves aceitas: `modo_numeros`, `formato`. Erros: `estado_invalido` (fora de `aberto`), `regras_travadas` (alguma versão com `travado_em` preenchido — a F06 preenche no primeiro pagamento confirmado), `campo_desconhecido`, `sem_permissao`. Evento `combinados_versionados` (`{"versao","hash","campos"}`).

Regras (D-14.4): só antes do primeiro pagamento confirmado; atualiza o `bolao` e grava a versão seguinte com novo hash; aceites anteriores continuam gravados, e quem aceitou a versão antiga precisa aceitar a nova para reservar mais (F05, `aceitar_combinados`). Quem não aceitar desiste com devolução (F06). Sem tela nesta fase: o organizador muda as regras pelo menu do painel só quando uma fase posterior pedir; a RPC existe para manter o contrato do §4.

- [ ] **Step 1: Write the failing test**

```sql
begin;
\ir _apoio/F04_cenarios.psql
select plan(5);
select pg_temp.usuario('org') as org \gset
select testes.aceitar_documentos(:'org');
select testes.entrar_como(:'org');
select pg_temp.rascunho_valido(:'org') as b \gset
select public.publicar_bolao(:'b', 'p');
select is((public.versionar_combinados(:'b', '{"formato":"equilibrado"}')->>'versao')::int, 2, 'versão 2');
select isnt((select hash from combinado_versao where bolao_id = :'b' and versao = 2),
            (select hash from combinado_versao where bolao_id = :'b' and versao = 1), 'hash muda');
select throws_ok(format('select public.versionar_combinados(%L, %L)', :'b', '{"cota_ct":100}'), 'P0001', 'campo_desconhecido');
select testes.entrar_servico();
update combinado_versao set travado_em = now() where bolao_id = :'b' and versao = 2;
select testes.entrar_como(:'org');
select throws_ok(format('select public.versionar_combinados(%L, %L)', :'b', '{"formato":"so6"}'), 'P0001', 'regras_travadas');
select is((select count(*)::int from evento_auditoria where bolao_id = :'b' and tipo = 'combinados_versionados'), 1, 'evento');
select * from finish();
rollback;
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase test db` — Expected: FAIL ("function public.versionar_combinados does not exist").

- [ ] **Step 3: Implement `versionar_combinados` em `0406_versionar_combinados.sql`**

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase test db` — Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0406_versionar_combinados.sql supabase/tests/database/F04_versionar_combinados.test.sql
git commit -m "feat(F04): versionar_combinados antes do primeiro pagamento"
```

---

### Tarefa F04.7: `listar_meus_boloes`, `ler_painel` e expiração de rascunhos

**Files:**
- Create: `supabase/migrations/0407_painel.sql`
- Test: `supabase/tests/database/F04_painel.test.sql`

**Interfaces:**
- Consumes: `interno.contagens_cotas`, `interno.pendencias_painel` (F04.1), `public.bolao_papel`, `public.exigir_papel` (F02); `public.listar_meus_boloes(p_cursor text default null, p_limite int default 30) returns jsonb` da **F03.5** (dona da RPC; versão mínima com `contagens` e `passo_rascunho` nulos e `proximo_cursor` nulo); `interno.projetar_rascunho` (F04.3, regra de `passo_rascunho`).
- Produces:
  - **Estende** `public.listar_meus_boloes(p_cursor text default null, p_limite int default 30) returns jsonb` com `create or replace function`, mesma assinatura, mesmas chaves (`{"itens":[{"bolao_id","nome","cor","estado","papel","concurso_nome","fecha_em","sorteio_previsto_em","total_cotas","atualizado_em","contagens","passo_rascunho"}],"proximo_cursor"}`), mesmos filtros, mesma ordem (ativos por `fecha_em` crescente, depois `rascunho` por `atualizado_em` decrescente, depois `encerrado`/`cancelado` por `atualizado_em` decrescente) e o mesmo `rpc:autenticado` da F03.5. O que muda: `contagens` = `interno.contagens_cotas(bolao_id)` (`{"livres","reservadas","pagas","total_pago_ct"}`; a F05/F06 só substituem esse ponto de extensão); `passo_rascunho` = `cotas` ou `combinados` (mesma regra de `interno.projetar_rascunho`) nos rascunhos e `null` nos demais; `proximo_cursor` opaco (texto base64 de `[grupo, chave de ordem, bolao_id]`) quando há mais itens que `p_limite`, senão `null`. O teste `F03_meus_boloes.test.sql` continua passando, exceto a asserção "cursor fica para a F04.7", que passa a valer só com menos itens que `p_limite` (continua verdadeira no cenário dela).
  - `public.ler_painel(p_bolao_id uuid) returns jsonb` (`rpc:autenticado`) → `{"bolao":{"id","nome","cor","estado","codigo","cota_ct","total_cotas","max_por_pessoa","fecha_em","conciliacao_ate","selo_limite_em","exige_aprovacao","formato","modo_numeros","compromisso_hex"},"papel","contagens","etapas":[{"chave","rotulo","situacao":"feita|atual|futura","quando"}],"pendencias":[...],"coorganizador": {"nome_curto"} | null}`. Etapas fixas: `aberto` "Aberto", `fechamento` "Fechamento", `conciliacao` "Confirmar pagos (2h)", `selo` "Selo", `registro` "Registro", `fotos` "Fotos até o sorteio" (horário de `concurso.sorteio_previsto_em`, D-15), `sorteio` "Sorteio". Só organizador e co-organizador (`public.exigir_papel(p_bolao_id, array['organizador','coorganizador'])`); nunca devolve telefone (o co-organizador não vê telefone — D-14.3; a lista de pessoas com telefone é da F06).
  - `interno.expirar_rascunhos() returns int` + job `pg_cron` diário `expirar_rascunhos` (03:00 America/Sao_Paulo): rascunho com `atualizado_em` mais antigo que `rascunho_expira` (30 dias) vai a `cancelado` com `cancelado_motivo = 'rascunho_expirado'` e evento `bolao_cancelado` (`{"motivo":"rascunho_expirado"}`) (D-14.1, L-18).
  - Erros: `sem_permissao`.

- [ ] **Step 1: Write the failing test**

```sql
begin;
\ir _apoio/F04_cenarios.psql
select plan(13);
select pg_temp.usuario('org') as org \gset
select testes.aceitar_documentos(:'org');
select testes.entrar_como(:'org');
select pg_temp.rascunho_valido(:'org') as aberto \gset
select public.publicar_bolao(:'aberto', 'p');
select (public.criar_bolao('Rascunho da Família', :'concurso_teste', 'menta', 'k')->>'bolao_id') as rasc \gset
select is(public.listar_meus_boloes()->'itens'->0->>'bolao_id', :'aberto', 'ativo antes do rascunho');
select is(public.listar_meus_boloes()->'itens'->1->>'passo_rascunho', 'cotas', 'retoma em B02');
select is(public.listar_meus_boloes()->'itens'->0->'passo_rascunho', 'null'::jsonb, 'publicado sem passo');
select is(public.listar_meus_boloes()->'itens'->0->'contagens'->>'livres', '40', 'contagens na lista');
-- cursor: página de 1 item e a seguinte
select public.listar_meus_boloes(null, 1) as p1 \gset
select isnt(:'p1'::jsonb->>'proximo_cursor', null, 'há próxima página');
select is(public.listar_meus_boloes(:'p1'::jsonb->>'proximo_cursor', 1)->'itens'->0->>'bolao_id', :'rasc', 'segunda página traz o rascunho');
select is(public.ler_painel(:'aberto')->'contagens'->>'livres', '40', 'contagens');
select is(public.ler_painel(:'aberto')->'etapas'->0->>'situacao', 'atual', 'etapa Aberto atual');
select ok(public.ler_painel(:'aberto')::text !~ 'telefone|phone', 'sem telefone');
-- a lista acompanha o ponto de extensão interno.contagens_cotas (trocado só nesta transação)
select testes.sair();
create or replace function interno.contagens_cotas(p_bolao_id uuid) returns jsonb
  language sql set search_path = '' as $$ select '{"livres":37,"reservadas":2,"pagas":1,"total_pago_ct":2500}'::jsonb $$;
select testes.entrar_como(:'org');
select is(public.listar_meus_boloes()->'itens'->0->'contagens'->>'pagas', '1', 'contagens vêm de interno.contagens_cotas');
select testes.entrar_como(pg_temp.usuario('estranho'));
select is(jsonb_array_length(public.listar_meus_boloes()->'itens'), 0, 'estranho não vê');
select throws_ok(format('select public.ler_painel(%L)', :'aberto'), 'P0001', 'sem_permissao');
select testes.entrar_servico();
select pg_temp.envelhecer_rascunho(:'rasc', 31);
select is(interno.expirar_rascunhos(), 1, 'rascunho de 31 dias expira');
select * from finish();
rollback;
```

`pg_temp.envelhecer_rascunho(p_bolao_id uuid, p_dias int)` fica em `_apoio/F04_cenarios.psql`: roda como dono do esquema com `set local session_replication_role = replica` (para um eventual trigger de `atualizado_em` não regravar `now()`) e recua `bolao.atualizado_em`.

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase test db` — Expected: FAIL ("function public.ler_painel does not exist"; `contagens` e `passo_rascunho` ainda nulos na versão da F03.5).

- [ ] **Step 3: Implement em `0407_painel.sql` o `create or replace` de `public.listar_meus_boloes(text, int)` (assinatura da F03.5, comentário `-- estende a F03.5: contagens, passo_rascunho e cursor`), `ler_painel`, `interno.expirar_rascunhos` e o job**

O texto do job em `cron.job` só chama `select interno.expirar_rascunhos()`; nenhum token.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase test db` — Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/0407_painel.sql supabase/tests/database/F04_painel.test.sql supabase/tests/database/_apoio/F04_cenarios.psql
git commit -m "feat(F04): meus bolões, painel do organizador e expiração de rascunhos"
```

---

### Tarefa F04.8: BR Code do Pix e Pix de teste de R$ 0,01

Esta tarefa **implementa** o BR Code do Pix exatamente como a Tarefa F06.2 descreve (mesmos arquivos, mesmas assinaturas, mesmos vetores e testes), porque a F04 roda antes da F06 (reconciliação, ordem de execução). A F06.2 passa a só conferir. O Pix de teste usa esse BR Code.

**Files:**
- Create: `supabase/functions/_shared/dominio/pix_brcode.ts`
- Create: `vetores/pix_brcode.json`
- Test: `supabase/functions/_shared/dominio/pix_brcode_test.ts`
- Create: `supabase/migrations/0408_chave_pix_leitura.sql`
- Test: `supabase/tests/database/F04_chave_pix_leitura.test.sql`
- Create: `supabase/functions/gerar_pix_teste/index.ts`
- Create: `supabase/functions/gerar_pix_teste/handler.ts`
- Test: `supabase/functions/gerar_pix_teste/handler_test.ts`

**Interfaces:**
- Consumes: `interno.decifrar_chave_pix` (F04.1), `public.registrar_evento` (F02).
- Produces (BR Code, interface da F06.2):
  - `crc16Ccitt(texto: string): string` — CRC-16/CCITT-FALSE (polinômio 0x1021, inicial 0xFFFF), 4 hex maiúsculos.
  - `normalizarNomeRecebedor(nome: string): string` — maiúsculas, sem acentos, só `[A-Z0-9 ]`, espaços colapsados, no máximo 25 caracteres, sem espaço no fim.
  - `montarBrCode(e: { chave: string; nomeRecebedor: string; cidade: string; valorCt: number; txid: string }): string` — EMV estático do BCB: `00`=`01`; `26` com `00`=`br.gov.bcb.pix` e `01`=chave; `52`=`0000`; `53`=`986`; `54`=valor com ponto e 2 casas (omitido se `valorCt` = 0); `58`=`BR`; `59`=nome normalizado; `60`=cidade normalizada (máx. 15); `62` com `05`=txid; `63`=CRC sobre a string com `6304`.
  - Erros (lança `Error` com a mensagem): `txid_invalido` (fora de `[A-Za-z0-9]{1,25}`), `valor_invalido` (negativo ou não inteiro).
- Produces (Pix de teste):
  - `interno.ler_chave_pix_vigente(p_bolao_id uuid) returns table(versao int, tipo text, chave text, nome_recebedor text, mascara text, organizador_id uuid, codigo text)` — `set search_path = ''`, só `service_role`; decifra com `interno.decifrar_chave_pix`; em rascunho devolve a versão 1 ainda sem `vigente_desde`; `codigo` = convite de participação ativo.
  - `montarPixTeste(c: { chave: string; nomeRecebedor: string; codigo: string }): string` em `handler.ts` = `montarBrCode({ chave, nomeRecebedor, cidade: "BRASIL", valorCt: 1, txid: "TESTE" + codigo })`.
  - Edge `gerar_pix_teste` (POST `{ "bolao_id" }`, JWT do usuário) → `{ "copia_e_cola": string, "valor_ct": 1, "nome_recebedor": string, "mascara": string }`; 403 `sem_permissao` se `organizador_id` ≠ perfil do usuário do JWT; 409 `chave_pix_ausente`. Registra o evento `pix_teste_gerado` (`{"chave_versao"}`) por `public.registrar_evento` com o cliente de serviço. A chave em claro só sai no `copia_e_cola` devolvido ao próprio organizador.

Regra (D-14.7): o próprio organizador paga R$ 0,01 para a própria chave e confere no banco o nome do recebedor (D-13.28); o app não confirma nada e não bloqueia a publicação.

- [ ] **Step 1: Write the failing tests** (BR Code primeiro, com os vetores da F06.2; o primeiro é o exemplo do manual do BCB, os outros calculados com o mesmo CRC)

```ts
// supabase/functions/_shared/dominio/pix_brcode_test.ts
import { assertEquals, assertThrows } from "jsr:@std/assert";
import { crc16Ccitt, montarBrCode, normalizarNomeRecebedor } from "./pix_brcode.ts";
import vetores from "../../../../vetores/pix_brcode.json" with { type: "json" };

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
for (const v of vetores) {
  Deno.test(`vetor: ${v.nome}`, () => assertEquals(montarBrCode(v.entrada), v.esperado));
}
```

```json
// vetores/pix_brcode.json — os mesmos casos, [{nome, entrada, esperado}]
[
  {"nome":"reserva de 2 cotas, chave celular","entrada":{"chave":"+5511987654321","nomeRecebedor":"Carlos A. Silva","cidade":"São Paulo","valorCt":5000,"txid":"FIRMA26C07"},"esperado":"00020126360014br.gov.bcb.pix0114+5511987654321520400005303986540550.005802BR5914CARLOS A SILVA6009SAO PAULO62140510FIRMA26C07630495A1"},
  {"nome":"chave e-mail e txid com sufixo de tentativa","entrada":{"chave":"carlos@email.com","nomeRecebedor":"CARLOS A SILVA","cidade":"SAO PAULO","valorCt":2500,"txid":"FIRMA26C07R2"},"esperado":"00020126380014br.gov.bcb.pix0116carlos@email.com520400005303986540525.005802BR5914CARLOS A SILVA6009SAO PAULO62160512FIRMA26C07R2630432DD"},
  {"nome":"Pix de teste de R$ 0,01 (F04.8)","entrada":{"chave":"+5511987654321","nomeRecebedor":"Carlos A. Silva","cidade":"BRASIL","valorCt":1,"txid":"TESTEFIRMA7KQ2"},"esperado":"00020126360014br.gov.bcb.pix0114+551198765432152040000530398654040.015802BR5914CARLOS A SILVA6006BRASIL62180514TESTEFIRMA7KQ26304F14E"}
]
```

```ts
// supabase/functions/gerar_pix_teste/handler_test.ts
import { assertEquals } from "jsr:@std/assert";
import { crc16Ccitt } from "../_shared/dominio/pix_brcode.ts";
import { montarPixTeste } from "./handler.ts";
Deno.test("Pix de teste: 1 centavo, txid TESTE + código, CRC válido", () => {
  const c = montarPixTeste({ chave: "+5511987654321", nomeRecebedor: "Carlos A. Silva", codigo: "FIRMA7KQ2" });
  assertEquals(c, "00020126360014br.gov.bcb.pix0114+551198765432152040000530398654040.015802BR5914CARLOS A SILVA6006BRASIL62180514TESTEFIRMA7KQ26304F14E");
  assertEquals(c.slice(-4), crc16Ccitt(c.slice(0, -4)));
});
```

```sql
-- supabase/tests/database/F04_chave_pix_leitura.test.sql
begin;
\ir _apoio/F04_cenarios.psql
select plan(2);
select pg_temp.usuario('org') as org \gset
select testes.aceitar_documentos(:'org');
select testes.entrar_como(:'org');
select pg_temp.rascunho_valido(:'org') as b \gset
select throws_ok(format('select * from interno.ler_chave_pix_vigente(%L)', :'b'), '42501', null, 'cliente não lê');
select testes.entrar_servico();
select is((select chave from interno.ler_chave_pix_vigente(:'b')), '52998224725', 'serviço lê a chave normalizada');
select * from finish();
rollback;
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `deno test supabase/functions/_shared/dominio/pix_brcode_test.ts` — Expected: FAIL com `Module not found "pix_brcode.ts"`. Depois `deno test supabase/functions/gerar_pix_teste` e `supabase test db` — Expected: FAIL (módulo `handler.ts` e função `interno.ler_chave_pix_vigente` inexistentes).

- [ ] **Step 3: Implement**

1. As três funções em `pix_brcode.ts`, sem I/O (bytes UTF-8 no CRC; remoção de acento por `normalize("NFD")` e descarte de `\p{M}`), e `vetores/pix_brcode.json`.
2. `interno.ler_chave_pix_vigente` em `0408_chave_pix_leitura.sql`.
3. `montarPixTeste` e a Edge `gerar_pix_teste` (lê com o cliente de serviço; confere `organizador_id` contra o perfil do JWT antes de devolver qualquer coisa).

- [ ] **Step 4: Run tests to verify they pass**

Run: `deno test supabase/functions/_shared/dominio supabase/functions/gerar_pix_teste` → `ok | N passed | 0 failed` (inclui os cinco testes da F06.2, os três vetores e o teste do Pix de teste); `supabase test db` → `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/_shared/dominio/pix_brcode.ts supabase/functions/_shared/dominio/pix_brcode_test.ts vetores/pix_brcode.json supabase/functions/gerar_pix_teste supabase/migrations/0408_chave_pix_leitura.sql supabase/tests/database/F04_chave_pix_leitura.test.sql
git commit -m "feat(F04): BR Code do Pix (F06.2) e Pix de teste de R\$ 0,01"
```

---

### Tarefa F04.9: App — repositório, `criarBolaoProvider`, B01 e B02

**Files:**
- Create: `app/lib/funcionalidades/criar_bolao/dados/criar_bolao_repositorio.dart`
- Create: `app/lib/funcionalidades/criar_bolao/dados/modelos.dart`
- Create: `app/lib/funcionalidades/criar_bolao/estado/criar_bolao_provider.dart`
- Create: `app/lib/funcionalidades/criar_bolao/telas/b01_nome_tela.dart`
- Create: `app/lib/funcionalidades/criar_bolao/telas/b02_cotas_tela.dart`
- Modify: `app/lib/rotas.dart` (rotas `/bolao/novo/nome[?rascunho=<id>]`, `/bolao/novo/cotas?rascunho=<id>`; a A05 da F03 abre `/bolao/novo/<passo_rascunho ?? 'nome'>?rascunho=<id>`)
- Modify: `app/lib/nucleo/erros.dart` (códigos da F04)
- Test: `app/test/funcionalidades/criar_bolao/telas/b01_b02_test.dart`

**Interfaces:**
- Consumes: `chamarRpc`, `supabaseProvider`, `ErroApp`, `formatarCentavos`, `formatarDataHora`, `rotasProvider`; `simularSo6`, `cotaParaJogos` (F04.4).
- Produces:
  - `class CriarBolaoRepositorio { Future<List<ConcursoDisponivel>> concursos(); Future<({String bolaoId, String codigo})> criar({required String nome, required String concursoId, required String cor, required String chave}); Future<RascunhoBolao> ler(String bolaoId); Future<RascunhoBolao> editar(String bolaoId, Map<String, Object?> campos); Future<ResumoSimulacao> simular(String bolaoId, {int ocupacaoPct = 100}); Future<BolaoPublicado> publicar(String bolaoId, {required String chave}); Future<PixTeste> gerarPixTeste(String bolaoId); }` e `final criarBolaoRepositorioProvider = Provider<CriarBolaoRepositorio>`.
  - Modelos imutáveis: `ConcursoDisponivel`, `RascunhoBolao` (campos da projeção de F04.3, dinheiro em `int`), `ResumoSimulacao`, `BolaoPublicado({codigo, compromissoHex, urlConvite})`, `PixTeste({copiaECola, nomeRecebedor, mascara})`.
  - `final criarBolaoProvider = AsyncNotifierProvider.family<CriarBolaoNotifier, RascunhoBolao?, String?>` — `String?` é o id do rascunho (nulo antes de B01).
  - Mensagens em `mensagemDoCodigo`: `nome_bolao_invalido` "O nome precisa ter de 3 a 40 letras."; `concurso_indisponivel` "Este concurso não está aceitando bolões."; `cota_invalida` "Informe um valor de cota maior que zero."; `total_cotas_invalido` "Quantidade de cotas fora do limite."; `max_por_pessoa_invalido` "O máximo por pessoa precisa ficar entre 1 e o total de cotas."; `arrecadacao_insuficiente` "Com esses valores não dá para comprar nem um jogo."; `fechamento_no_passado` "Escolha um horário de fechamento no futuro."; `fechamento_apos_maximo` "O fechamento passou do horário máximo."; `selo_apos_abertura_lotericas` "Com esse fechamento, o selo automático cairia depois da abertura das lotéricas."; `chave_pix_invalida` "Chave Pix inválida para o tipo escolhido."; `chave_pix_ausente` "Informe a chave Pix antes de publicar."; `nome_recebedor_invalido` "Informe o nome de quem recebe, como aparece no banco."; `modo_pix_indisponivel` "O modo automático ainda não está disponível."; `estado_invalido` "Esta ação não vale no estado atual do bolão."; `regras_travadas` "As regras travaram no primeiro pagamento e não mudam mais."

Telas (seguir o canvas): B01 com progresso "Passo 1 de 4", campo nome, seletor de concurso (`listar_concursos_disponiveis`), cores Floresta/Esmeralda/Ouro/Menta; `Continuar` desabilitado com menos de 3 caracteres; primeiro avanço chama `criar` (chave de idempotência gerada uma vez por tela), depois `editar`. "Repetir um bolão anterior" não aparece (X18 depois). B02 com abas `Pelo valor da cota` | `Pelos jogos`, chips R$ 10/20/25/50/100, `−/+` de cotas e máximo por pessoa, card de simulação de `simularSo6`, nota fixa "Jogos com mais dezenas não aumentam a chance por real"; `Continuar` desabilitado com `!suficiente` e salva por `editar`.

- [ ] **Step 1: Write the failing widget tests**

```dart
testWidgets('B01: Continuar só habilita com 3 letras', (t) async {
  await t.pumpWidget(appDeTeste(rota: '/bolao/novo/nome', repo: RepoFalso()));
  await t.enterText(find.byKey(const Key('b01-nome')), 'Ab');
  await t.pump();
  expect(t.widget<FilledButton>(find.byKey(const Key('b01-continuar'))).onPressed, isNull);
  await t.enterText(find.byKey(const Key('b01-nome')), 'Bolão da Firma 2026');
  await t.pump();
  expect(t.widget<FilledButton>(find.byKey(const Key('b01-continuar'))).onPressed, isNotNull);
});
testWidgets('B01: primeiro Continuar chama criar e abre B02 com o rascunho', (t) async {
  final repo = RepoFalso(criarDevolve: (bolaoId: 'b1', codigo: 'FIRMA7KQ2'));
  await t.pumpWidget(appDeTeste(rota: '/bolao/novo/nome', repo: repo));
  await t.enterText(find.byKey(const Key('b01-nome')), 'Bolão da Firma 2026');
  await t.tap(find.byKey(const Key('b01-continuar')));
  await t.pumpAndSettle();
  expect(repo.chamadas, ['criar']);
  expect(find.text('Passo 2 de 4'), findsOneWidget);
});
testWidgets('B02: padrão mostra 166 jogos e sobra de R\$ 4,00', (t) async {
  await t.pumpWidget(appDeTeste(rota: '/bolao/novo/cotas?rascunho=b1', repo: RepoFalso()));
  await t.pumpAndSettle();
  expect(find.textContaining('166 jogos'), findsOneWidget);
  expect(find.textContaining('R\$ 4,00'), findsOneWidget);
  expect(find.text('Jogos com mais dezenas não aumentam a chance por real'), findsOneWidget);
});
testWidgets('B02: R\$ 1,00 x 5 cotas bloqueia Continuar', (t) async { /* valor livre 1,00 e 5 cotas → onPressed nulo e aviso de arrecadacao_insuficiente */ });
```

`appDeTeste` e `RepoFalso` ficam em `app/test/funcionalidades/criar_bolao/apoio.dart` (override de `criarBolaoRepositorioProvider`).

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd app && flutter test test/funcionalidades/criar_bolao` — Expected: FAIL (telas inexistentes).

- [ ] **Step 3: Implement repositório, provider, B01, B02, rotas e mensagens**

Sem conexão em B02 o cálculo segue local; salvar falha com `ErroApp` e o formulário mantém os valores (B01 "Sem conexão").

- [ ] **Step 4: Run tests to verify they pass**

Run: `cd app && flutter analyze && flutter test` — Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/criar_bolao app/lib/rotas.dart app/lib/nucleo/erros.dart app/test/funcionalidades/criar_bolao
git commit -m "feat(F04): assistente de criação B01 e B02"
```

---

### Tarefa F04.10: App — B03 (chave, prazo, Pix de teste), B05 (combinados e publicar) e B06

**Files:**
- Create: `app/lib/funcionalidades/criar_bolao/telas/b03_pagamento_tela.dart`
- Create: `app/lib/funcionalidades/criar_bolao/telas/b05_combinados_tela.dart`
- Create: `app/lib/funcionalidades/criar_bolao/telas/b06_publicado_tela.dart`
- Create: `app/lib/funcionalidades/criar_bolao/telas/pix_teste_folha.dart`
- Create: `app/lib/funcionalidades/convite/textos_convite.dart`
- Modify: `app/lib/rotas.dart` (`/bolao/novo/pagamento?rascunho=`, `/bolao/novo/combinados?rascunho=`, `/bolao/:id/publicado`)
- Test: `app/test/funcionalidades/criar_bolao/telas/b03_b05_b06_test.dart`
- Test: `app/test/funcionalidades/convite/textos_convite_test.dart`

**Interfaces:**
- Consumes: `CriarBolaoRepositorio` (F04.9), `formatarCentavos`, `formatarDataHora`.
- Produces:
  - `String textoConvite({required String nomeBolao, required int cotaCt, required int totalCotas, required int maxPorPessoa, required DateTime fechaEm, required String link, required String organizador})` — texto do 02 §4.2 (D-04), com o bloco fixo final.
  - `String linkConvite(String codigo)` = `'${const String.fromEnvironment('URL_PUBLICA', defaultValue: 'https://cotacerta.app')}/b/$codigo'`.
  - `Future<void> compartilharNoWhatsApp(String texto)` (abre `https://wa.me/?text=` com `url_launcher`; sem WhatsApp, Web Share API ou cópia).

B03: banner "O dinheiro vai direto para você por Pix. O Cota Certa não toca no dinheiro."; só o modo Simples ("Padrão para a Virada, sem taxa"); tipo da chave, chave, "Nome de quem recebe (como aparece no banco)"; aviso "A chave fica travada no bolão"; fechamento com padrão e teto lidos de `RascunhoBolao.regras`; notas: "Depois do fechamento você tem 2h para marcar quem pagou. O que não estiver confirmado fica de fora." e "Selo automático às {HH:mm}" calculado da regra; botão "Fazer Pix de teste de R$ 0,01" abre `pix_teste_folha` com QR (`qr_flutter`), copia e cola e o texto "Pague R$ 0,01 para você mesmo e confira no seu banco se o nome do recebedor é {nome}." (D-14.7, D-13.28). B05: os 10 itens de `combinados_v1` vindos do servidor (não reescritos no app), seletor de números (`Sugestões do grupo` | `Surpresinha` | `Eu escolho`), seletor de formato (`Só de 6` | `Equilibrado` | `Concentrado`) com o resumo da Edge `simular_jogos` e a frase "O formato escolhido aqui não muda depois."; `Publicar bolão` → estado "Publicando bolão..."; sem conexão: "Conecte-se à internet para publicar seu bolão" sem perder dados. B06: "Bolão publicado! Agora é só chamar a galera.", prévia "0 de {N} cotas", link, código com `Copiar`, `Enviar no WhatsApp`, `Mostrar QR para imprimir`, aviso "Só convide quem você conhece", `Ir para o painel` → `/bolao/:id`.

- [ ] **Step 1: Write the failing tests**

```dart
test('texto do convite com bloco fixo', () {
  final t = textoConvite(nomeBolao: 'Bolão da Firma 2026', cotaCt: 2500, totalCotas: 40, maxPorPessoa: 4,
      fechaEm: DateTime.parse('2026-12-30T21:00:00Z'), link: 'https://cotacerta.app/b/FIRMA7KQ2', organizador: 'Carlos');
  expect(t, startsWith('Bolão da Mega da Virada: Bolão da Firma 2026. Cada cota custa R\$ 25,00, são 40 cotas (até 4 por pessoa).'));
  expect(t, contains('Prazo: 30/12 18:00.'));
  expect(t, endsWith('O app só organiza. O pagamento é direto comigo. Só participe se conhecer quem organiza.'));
  expect(t.toLowerCase(), isNot(anyOf(contains('compre'), contains('checkout'))));
});
testWidgets('B03: fechamento 20:01 mostra erro do servidor e não avança', (t) async { /* RepoFalso.editar lança ErroApp('fechamento_apos_maximo') → texto de mensagemDoCodigo visível, rota continua B03 */ });
testWidgets('B03: Pix de teste mostra o nome e o aviso do banco', (t) async {
  /* RepoFalso.gerarPixTeste devolve PixTeste(copiaECola: '000201...', nomeRecebedor: 'Carlos A. Silva') → acha 'Carlos A. Silva' e o botão Copiar */
});
testWidgets('B05: publicar navega para B06 com o código', (t) async {
  /* RepoFalso.publicar devolve BolaoPublicado(codigo: 'FIRMA7KQ2') → find.text('FIRMA7KQ2') e 'Bolão publicado! Agora é só chamar a galera.' */
});
testWidgets('B05: erro de rede mantém a escolha de formato', (t) async { /* publicar lança ErroApp('rede') → formato 'Equilibrado' continua selecionado */ });
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd app && flutter test test/funcionalidades/criar_bolao test/funcionalidades/convite` — Expected: FAIL.

- [ ] **Step 3: Implement B03, B05, B06, folha do Pix de teste e `textoConvite`**

- [ ] **Step 4: Run tests to verify they pass**

Run: `cd app && flutter analyze && flutter test` — Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/criar_bolao app/lib/funcionalidades/convite app/lib/rotas.dart app/test/funcionalidades
git commit -m "feat(F04): B03 com Pix de teste, B05 publicar e B06 compartilhar"
```

---

### Tarefa F04.11: App — A06 painel do organizador e contagens na A05

A A05 (`InicioTela`, `InicioRepositorio`, `BolaoResumo`, `meusBoloesProvider`) é da F03.12 (reconciliação, item 12). Aqui ela só passa a mostrar o que a F04.7 preencheu em `listar_meus_boloes` (`contagens`, `passo_rascunho`); nenhuma tela de início nova.

**Files:**
- Create: `app/lib/funcionalidades/painel/dados/painel_repositorio.dart`
- Create: `app/lib/funcionalidades/painel/estado/painel_providers.dart`
- Create: `app/lib/funcionalidades/painel/telas/a06_painel_tela.dart`
- Create: `app/lib/funcionalidades/painel/telas/menu_bolao.dart`
- Modify: `app/lib/funcionalidades/inicio/telas/inicio_tela.dart` (F03.12: linha "N de M cotas pagas" no card quando `cotasPagas` não é nulo)
- Modify: `app/lib/rotas.dart` (`/bolao/:id`)
- Test: `app/test/funcionalidades/painel/a06_test.dart`
- Test: `app/test/funcionalidades/inicio/inicio_contagens_test.dart`

**Interfaces:**
- Consumes: `ler_painel` (F04.7); `listar_meus_boloes` estendida (F04.7) pelo `InicioRepositorio` da F03.12 (`BolaoResumo.cotasPagas`, `cotasReservadas`, `passoRascunho`); `textoConvite`, `linkConvite`, `compartilharNoWhatsApp` (F04.10).
- Produces:
  - `class PainelRepositorio { Future<PainelBolao> painel(String bolaoId); }`, `final painelRepositorioProvider`.
  - `final painelProvider = FutureProvider.family<PainelBolao, String>`.
  - `class MenuBolao extends StatelessWidget { const MenuBolao({required this.painel, required this.itens}); final List<ItemMenuBolao> itens; }` com `ItemMenuBolao({required String rotulo, required String rota, required bool visivel})` — as fases seguintes acrescentam itens aqui (F05: pedidos, cadastro manual, co-organizador, aprovação, novo código).

A06: nome, código, abas `Resumo` (as outras abas aparecem quando as fases D/E/F existirem), total pago "direto na sua conta", contagens pagas/reservadas/livres, linha de etapas de `etapas`, pendências de `pendencias`, `Enviar convite no WhatsApp` com `textoConvite`; co-organizador (papel `coorganizador`) vê o painel sem botões de ação (D-13.7); vazio: "Nenhuma cota reservada ainda". Atualização: recarrega ao voltar ao foco e a cada 30 s enquanto aberto (o Realtime por Broadcast entra com a F06). A05 (extensão): o card mostra "N de M cotas pagas" quando a lista traz `contagens`; o toque no rascunho já usa `passo_rascunho` (F03.12).

- [ ] **Step 1: Write the failing widget tests**

```dart
testWidgets('A05: card mostra 3 de 40 cotas pagas vindas de contagens', (t) async {
  /* InicioRepositorio falso devolve BolaoResumo(estado: 'aberto', totalCotas: 40, cotasPagas: 3, cotasReservadas: 2) → find.text('3 de 40 cotas pagas') */
});
testWidgets('A05: rascunho com passo combinados reabre B05', (t) async { /* passoRascunho 'combinados' → toque → rota '/bolao/novo/combinados?rascunho=b1' */ });
testWidgets('A06: mostra 0 pagas, 0 reservadas, 40 livres e etapa Aberto atual', (t) async { /* PainelFalso(painel: livres 40) */ });
testWidgets('A06: co-organizador não vê Enviar convite nem menu de gestão', (t) async { /* papel coorganizador */ });
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd app && flutter test test/funcionalidades/painel test/funcionalidades/inicio/inicio_contagens_test.dart` — Expected: FAIL.

- [ ] **Step 3: Implement repositório, provider, A06, `MenuBolao` e a linha de contagens da A05**

- [ ] **Step 4: Run tests to verify they pass**

Run: `cd app && flutter analyze && flutter test` — Expected: `No issues found!` e `All tests passed!` (os testes da A05 da F03.12 continuam passando).

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/painel app/lib/funcionalidades/inicio/telas/inicio_tela.dart app/lib/rotas.dart app/test/funcionalidades/painel app/test/funcionalidades/inicio/inicio_contagens_test.dart
git commit -m "feat(F04): painel do organizador (A06) e contagens na A05"
```

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful.` (inclui `F04_tabelas`, `F04_criar_bolao`, `F04_editar_rascunho`, `F04_ler_rascunho`, `F04_publicar_bolao`, `F04_versionar_combinados`, `F04_painel`, `F04_chave_pix_leitura`, e os da F03, como `F03_meus_boloes`, ainda verdes depois da extensão de `listar_meus_boloes`).
- `deno test supabase/functions/simular_jogos supabase/functions/gerar_pix_teste supabase/functions/_shared/dominio` → `ok | N passed | 0 failed`, sem falhas.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- Roteiro manual no Supabase local + `flutter run -d chrome`: entrar, criar "Bolão da Firma 2026", ver 166 jogos em B02, gravar CPF `529.982.247-25`, gerar o Pix de teste, publicar, ver o código em B06 e o painel com 40 livres; no banco, `evento_auditoria` do bolão tem `bolao_criado`, `chave_pix_definida`, `bolao_publicado`, `semente_comprometida`, com a cadeia de hash válida.

## Riscos e pontos de atenção

- **Formato da configuração (F02).** `interno.regras_bolao` lê as chaves que a F02 fixou (`politicas_prazo`, `limites_canal.amigos`, `flags`) por `interno.cfg_instante`/`cfg_intervalo`; se a F02 mudar uma chave, só essa função muda.
- **Aceite de conta (F03) e suspensão (F02/F15).** `criar_bolao` e `publicar_bolao` chamam `interno.exigir_conta_apta(v_perfil)` e o gancho `interno.exigir_sem_suspensao(v_perfil, p_bolao_id)`; a F15 só troca o corpo do gancho. Os testes trocam o corpo dentro da transação para provar que o gancho é chamado.
- **`listar_meus_boloes` é da F03.5.** A F04.7 a estende com `create or replace` e a mesma assinatura (`p_cursor`, `p_limite`, `jsonb`); quem a substituir depois (F05/F06) deve preferir trocar só `interno.contagens_cotas`.
- **Código de erro do nome.** O nome do bolão usa `nome_bolao_invalido`, porque `nome_invalido` já é o do perfil na F03 com outro texto ("3 a 60").
- **Hash dos combinados.** SHA-256 do JCS (`interno.jcs`, F02), versão `combinados-v1`; verificável fora do banco com `canonicalizar` + `sha256Hex` da F01. Por isso o conteúdo só tem strings, inteiros e booleanos, com instantes em texto UTC.
- **BR Code antecipado.** A F04.8 implementa a F06.2 inteira (arquivo, vetores, testes). Se a F06.2 mudar algo depois, muda nos dois lugares; a F06 deve só conferir.
- **Compromisso da semente.** A concatenação SQL tem de bater com `compromissoSemente` da F01 byte a byte; o teste com o vetor é obrigatório e não pode ser pulado.
- **Pontos de extensão substituídos por `create or replace`** (`apos_publicar`, `contagens_cotas`, `pendencias_painel`): cada fase que os substitui precisa manter o que as anteriores já faziam; o teste da F04 continua valendo e pega regressão.
- **`simular_jogos` virou Edge Function**, não RPC como no catálogo do 01, porque o cálculo está no domínio TS (plano mestre: "o cálculo roda numa Edge Function").
- **Pix de teste no modo simples.** A D-14.7 nasceu em B04 (AbacatePay); aqui vale para a chave do modo simples e é opcional. Campo 60 (cidade) do BR Code é fixo "BRASIL" porque B03 não pede cidade; conferir com 2 ou 3 bancos no ensaio.
- **Telas sem fase ainda.** A06 mostra só a aba Resumo; as abas Pessoas, Jogos e Transparência entram nas fases D, E e F. B04 fica escondida até a F16.
