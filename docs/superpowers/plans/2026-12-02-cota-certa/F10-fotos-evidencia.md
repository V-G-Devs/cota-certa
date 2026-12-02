# F10 — Fotos e evidência: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** receber as fotos dos bilhetes (câmera ou galeria do navegador) com hash no servidor, horário de recebimento do servidor e versão com o código de controle borrado para o grupo; ancorar o histórico com carimbo de tempo externo; deixar participantes cobrarem o organizador quando faltar foto.

**Depende de:** F09 (`registro_jogo`, `interno.registro_vigente`, chaves de prazo, cenários de teste), F08 (lista selada, evento `lista_selada`, `interno.agora()`, cenários de teste, `_shared/infra/banco.ts`), F02 (auditoria, `interno.tem_papel`, `interno.exigir_sem_suspensao`, esquema `testes`), F05 (papel `coorganizador`), F14.1 (`interno.enfileirar_aviso`, `interno.enfileirar_aviso_membros`, modelos `fotos_cobradas` e `fotos_publicadas`).

**Entrega:** tabelas `arquivo`, `carimbo_tempo`, `bilhete`, `bilhete_jogo`; buckets privados `bilhetes-originais` e `bilhetes-publicos` com políticas por prefixo `bolao_id`; Edges `autorizar_upload`, `publicar_evidencia`, `carimbar_historico`; RPCs `cobrar_fotos_organizador` e `ler_cobertura_fotos`; jobs de carimbo e de fotos faltantes; tela F03 com fila de envio no navegador.

**Decisões aplicadas:** D-13.7 (co-organizador fotografa), D-13.8 (seletor do navegador, câmera ou galeria; origem quando informada; vale o horário do servidor, com hash e carimbo), D-13.9 (fila só envia com a aba aberta), D-13.15 (`cobrar_fotos_organizador`, evento `fotos_cobradas`), D-14.1 com D-15 (L-39: até o limite configurado do registro no prazo; entre o limite e o sorteio, selo amarelo, ainda "antes do sorteio"; depois do sorteio, vermelho; atraso do carimbo não muda o horário do servidor), D-11 (endereço e credencial do carimbo de tempo e token de serviço só nos secrets da Edge e no Vault).

**Telas:** F03 (`/bolao/:id/fotos/capturar`); o botão "Cobrar o organizador" em F02/F04 usa a RPC desta fase (as telas F02 e F04 são de outras fases).

**Architecture:** o upload vai direto do navegador ao Storage por URL assinada emitida pela Edge `autorizar_upload`, sem `insert` do cliente. A Edge `publicar_evidencia` baixa o original com a chave de serviço, valida bytes e formato, recalcula o SHA-256, gera a versão borrada e chama `interno.registrar_bilhete`, que grava o bilhete com `recebido_em` do servidor, classifica e encadeia o evento `foto_publicada`. Um trigger em `evento_auditoria` enfileira o carimbo da ponta; a Edge `carimbar_historico`, chamada pelo pg_cron, pede o carimbo RFC 3161 e grava o token.

**Tech Stack:** Supabase Storage, Postgres (pgTAP, pg_cron, pg_net, Vault), Deno 2 (`imagescript`, `npm:pkijs`, `npm:asn1js`), Flutter Web (`image_picker`, `crypto`, `idb_shim`).

**Spec:** `01-backend.md` §2 (`bilhete`, `bilhete_jogo`, `arquivo`, `carimbo_tempo`), §4 (linhas de evidência e `cobrar_fotos_organizador`), §5 "Evidência e carimbo de tempo", §6 ("Cobrar fotos faltantes", "Ancorar cadeia"), §7 (Storage); `02-frontend.md` F03; `03-passo-a-passo.md` Etapa 9.

## Global Constraints

Valem as do plano mestre. Nesta fase, em especial:

- O horário que vale é `bilhete.recebido_em`, gravado pelo banco quando o arquivo terminou de ser recebido e validado. Classificação: `no_prazo` se `recebido_em <= limite_registro`, lido sempre de `politicas_prazo->>'limite_registro'` da configuração congelada do bolão (nunca fixo no código; D-15: padrão 31/12 17:00, o encerramento das apostas, a confirmar na F17); `apos_limite` (selo amarelo) até o sorteio; `apos_sorteio` (selo vermelho permanente) a partir de `coalesce(concurso.sorteio_real_em, concurso.sorteio_previsto_em)`; `apos_sorteio` é testado primeiro, então vale mesmo se a configuração puser o limite depois do sorteio. Sorteio da Virada 2026 em 31/12/2026 (nunca 01/01).
- Nunca prometer "só câmera". Origem gravada só quando conhecida: `camera`, `galeria` ou nula ("não informada").
- Quem envia foto: organizador e `coorganizador`. Participante vê só a versão borrada; original só para organizador e co-organizador.
- Formatos aceitos: `image/jpeg`, `image/png`, `image/webp`; até 15 MiB por foto. Outros: `formato_nao_suportado`, `arquivo_grande_demais`.
- Bucket, caminho: `<bolao_id>/<arquivo_id>.<ext>`. Nenhuma política de `insert`/`update`/`delete` para `authenticated` em `storage.objects`.
- Nenhum log com conteúdo de imagem, token do TSA ou URL assinada.
- Testes pgTAP: apoio comum do esquema `testes` (F02, `supabase/tests/database/F02_00_apoio.test.sql`: `testes.entrar_como`, `testes.entrar_servico`, `testes.sair`); cenários desta fase em `supabase/tests/database/_apoio/F10_cenarios.psql`, que inclui com `\ir` os cenários da F09 (`_apoio/F09_cenarios.psql`, que por sua vez inclui `_apoio/F08_cenarios.psql`: bolão selado, `pg_temp.selar_para_teste`, `pg_temp.concurso_sorteio`) e acrescenta os ids de evidência (`:'orig'`, `:'red'`, `:'h1'`…, `:'bolao2'` com todos os jogos cobertos). Cada teste roda em `begin … rollback`, define `set local cota.ambiente = 'teste'` e faz `\ir _apoio/F10_cenarios.psql`. RPC pública depois de `testes.entrar_como(...)`; leitura de tabelas e `interno.*` depois de `testes.sair()`. Relógio `cota.agora` (lido por `interno.agora()`). Prazos dos cenários (os da F09): `aviso_registro_desde` 31/12/2026 12:00, `limite_registro` 31/12/2026 17:00 e sorteio previsto 31/12/2026 20:00 -03 (mesmo horário do seed de desenvolvimento, concurso número 0, confirmados na F17; nunca 01/01). Os trechos omitem as linhas de preparo.
- Funções `security definer` com `set search_path = ''` e todos os objetos qualificados (`public.`, `interno.`, `storage.`, `extensions.`). As chamáveis pelo app levam o comentário `rpc:autenticado` (`comment on function … is 'rpc:autenticado'`); as `interno.*` só têm `EXECUTE` para `service_role`.
- Avisos só por `interno.enfileirar_aviso` / `interno.enfileirar_aviso_membros` (F14.1), na mesma transação e depois de `registrar_evento`; nunca `insert` direto em `notificacao`. Tipos usados: `fotos_cobradas` (organização) e `fotos_publicadas` (membros), referência `bolao:<id>:fotos:<janela>` com a janela = hora cheia no fuso do concurso (`AAAAMMDDHH`).
- Endereço, nome e credencial do carimbo de tempo só nos secrets da Edge (`CARIMBO_TEMPO_URL`, `CARIMBO_TEMPO_NOME`, `CARIMBO_TEMPO_CREDENCIAL`, nomes da F17); URL das funções e token de serviço no Vault. Nada disso em código, `config.toml`, `.env` versionado ou texto de job do pg_cron.

## Review Focus

1. Foto enviada à noite com a rede caindo e voltando: o horário que vale é o da chegada no servidor, e reenviar a mesma foto não cria bilhete duplicado. Pinado em F10.2 (`test_mesmo_hash_mesmo_bolao_devolve_existente`) e F10.7.
2. Hash calculado no navegador diferente do recalculado no servidor (arquivo corrompido no caminho): rejeita e apaga o objeto. Pinado em F10.4.
3. TSA fora do ar: o bilhete fica com hash registrado e carimbo pendente, com nova tentativa e backoff; nada se perde. Pinado em F10.5 (`test_falha_reagenda`).
4. Foto marcada para jogos de outro bolão ou jogo declarado não registrado: recusa. Pinado em F10.2.
5. Participante cobrando o organizador repetidas vezes: uma cobrança por pessoa por hora, sem revelar ao grupo quem cobrou. Pinado em F10.6.

---

### Tarefa F10.1: Tabelas de evidência, buckets e políticas do Storage

**Files:**
- Create: `supabase/migrations/1001_evidencia_tabelas.sql`
- Create: `supabase/migrations/1002_storage_bilhetes.sql`
- Create: `supabase/tests/database/_apoio/F10_cenarios.psql`
- Test: `supabase/tests/database/F10_tabelas.test.sql`, `supabase/tests/database/F10_storage_politicas.test.sql`

**Interfaces:**
- Consumes: `interno.tem_papel(p_bolao_id uuid, p_papeis text[]) returns boolean` (F02.7); `testes.entrar_como`, `testes.entrar_servico`, `testes.sair` (F02); cenários `_apoio/F09_cenarios.psql` (F09/F08).
- Produces:
  - `public.arquivo(id uuid pk, bolao_id uuid fk, categoria text check (categoria in ('bilhete_original','bilhete_publico','prova_registro','comprovante')), bucket text not null, storage_key text unique not null, mime text not null, bytes bigint not null check (bytes > 0), hash bytea not null check (octet_length(hash) = 32), criado_em timestamptz not null, enviado_por uuid not null)`.
  - `public.bilhete(id uuid pk, bolao_id uuid fk, arquivo_original_id uuid fk, arquivo_redigido_id uuid fk, hash_original bytea not null, recebido_em timestamptz not null, classificacao text check (classificacao in ('no_prazo','apos_limite','apos_sorteio')), origem_captura text null check (origem_captura in ('camera','galeria')), enviado_por uuid not null, substitui_id uuid null fk bilhete, evento_seq bigint not null, carimbo_id uuid null fk carimbo_tempo, unique (bolao_id, hash_original))`.
  - `public.bilhete_jogo(bilhete_id uuid, jogo_id uuid, registro_versao int null, primary key (bilhete_id, jogo_id))`.
  - `public.carimbo_tempo(id uuid pk, bolao_id uuid, seq bigint, hash_ancorado bytea not null, estado text check (estado in ('pendente','carimbado','erro')), emissor text null, token bytea null, carimbado_em timestamptz null, tentativas int not null default 0, proxima_tentativa_em timestamptz not null, ultimo_erro text null, unique (bolao_id, seq))`, FK `(bolao_id, seq)` para `evento_auditoria`.
  - FK `registro_jogo.prova_arquivo_id → arquivo.id` (F09).
  - Triggers de imutabilidade em `arquivo`, `bilhete` e `bilhete_jogo` (erro `item_selado_imutavel`); em `bilhete`, só `carimbo_id` de nulo para preenchido é permitido.
  - Buckets `bilhetes-originais` e `bilhetes-publicos` (`public = false`, `file_size_limit = 15728640`, `allowed_mime_types = {image/jpeg,image/png,image/webp}`).
  - Políticas `select` em `storage.objects`: `bilhetes-originais` → `interno.tem_papel((storage.foldername(name))[1]::uuid, array['organizador','coorganizador'])`; `bilhetes-publicos` → membro do bolão (`array['organizador','coorganizador','participante']`). Sem `insert`, `update`, `delete` para `authenticated`/`anon`.
  - RLS ligada em `arquivo`, `bilhete`, `bilhete_jogo` e `carimbo_tempo`, só `select` para membros do bolão por `interno.tem_papel`; nenhuma escrita direta do cliente (escrita só pelas funções `interno.*` desta fase).
  - Cenários `_apoio/F10_cenarios.psql`: inclui `\ir F09_cenarios.psql`; cria `:'bolao'` selado com 10 jogos e `:'bolao2'` selado com 2 jogos já cobertos por foto, `:'bolao_fechado'` (ainda sem selo), objetos de Storage de exemplo como serviço, `:'orig'`/`:'red'` (jsonb de arquivo) e hashes `:'h1'`…`:'h4'` de 32 bytes.

- [ ] **Step 1: Escrever os testes que falham**

```sql
-- F10_storage_politicas.test.sql
begin;
set local cota.ambiente = 'teste';
\ir _apoio/F10_cenarios.psql
select plan(5);
-- objetos criados como service_role pelo cenário: originais/<bolao>/a.jpg e publicos/<bolao>/a.jpg
select testes.entrar_como(:'participante');
select is((select count(*) from storage.objects where bucket_id = 'bilhetes-originais'), 0::bigint, 'participante não vê original');
select is((select count(*) from storage.objects where bucket_id = 'bilhetes-publicos'), 1::bigint, 'participante vê a versão borrada');
select testes.entrar_como(:'coorganizador');
select is((select count(*) from storage.objects where bucket_id = 'bilhetes-originais'), 1::bigint, 'co-organizador vê original');
select testes.entrar_como(:'estranho');
select is((select count(*) from storage.objects where bucket_id = 'bilhetes-publicos'), 0::bigint, 'quem não é do bolão não vê');
select testes.entrar_como(:'organizador');
select throws_ok(format($$ insert into storage.objects(bucket_id, name) values ('bilhetes-originais', %L || '/x.jpg') $$, :'bolao'), '42501', null, 'sem insert direto');
select * from finish();
rollback;
```

`F10_tabelas.test.sql`: `has_table` das quatro (`public.arquivo`, `public.bilhete`, `public.bilhete_jogo`, `public.carimbo_tempo`); `update public.bilhete set recebido_em = now()` → `item_selado_imutavel`; segundo bilhete com o mesmo `hash_original` no mesmo bolão → `23505`; como `testes.entrar_como(:'organizador')`, `insert into public.bilhete` → `42501`.

- [ ] **Step 2: Rodar e ver falhar** — `supabase db reset && supabase test db`; Expected: FAIL ("relation public.bilhete does not exist").

- [ ] **Step 3: Implementar** as duas migrações.

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1001_evidencia_tabelas.sql supabase/migrations/1002_storage_bilhetes.sql supabase/tests/database/_apoio/F10_cenarios.psql supabase/tests/database/F10_*.test.sql
git commit -m "feat(f10): tabelas de evidência e buckets privados com política por bolão"
```

---

### Tarefa F10.2: Autorização e registro do bilhete no banco

**Files:**
- Create: `supabase/migrations/1003_registrar_bilhete.sql`
- Test: `supabase/tests/database/F10_registrar_bilhete.test.sql`

**Interfaces:**
- Consumes: `interno.registro_vigente` (F09), `interno.agora()` (F08), `public.travar_bolao`, `public.registrar_evento` (F02), `interno.enfileirar_aviso_membros` (F14.1).
- Produces (todas `security definer`, `set search_path = ''`, objetos qualificados; `EXECUTE` só `service_role`):
  - `interno.autorizar_evidencia(p_bolao_id uuid, p_ator uuid) returns void` — ator tem papel ativo `organizador` ou `coorganizador` em `public.bolao_papel`; bolão em `montado`, `registrado`, `sorteado`, `rateado` ou `encerrado`. Erros: `sem_permissao`, `lista_nao_selada` (antes do selo), `estado_invalido` (cancelado).
  - `interno.classificar_recebimento(p_bolao_id uuid, p_recebido_em timestamptz) returns text` — `no_prazo` / `apos_limite` / `apos_sorteio` pelas regras das Global Constraints.
  - `interno.registrar_bilhete(p_bolao_id uuid, p_ator uuid, p_original jsonb, p_redigido jsonb, p_hash bytea, p_jogo_ids uuid[], p_origem text, p_substitui_id uuid) returns jsonb` → `{bilhete_id, recebido_em, classificacao, evento_seq, duplicado}`. `p_original`/`p_redigido` = `{arquivo_id, bucket, storage_key, mime, bytes, hash_hex}`. Sob o lock: `autorizar_evidencia`; `p_jogo_ids` não vazio, todos da lista selada do bolão e sem versão vigente `nao_registrado` (`jogo_fora_da_lista`); `p_origem` em (`camera`,`galeria`) ou nulo; mesmo `p_hash` já registrado no bolão: devolve o existente com `duplicado = true`, sem evento. Grava dois `arquivo`, o `bilhete` com `recebido_em = interno.agora()`, `bilhete_jogo` com a `registro_versao` vigente de cada jogo e o evento `foto_publicada` `{bilhete_id, hash_hex, recebido_em, classificacao, origem, jogos: [ordens]}` (ou `foto_substituida` `{bilhete_id, substitui_id, …}` quando `p_substitui_id` é dado; o antigo continua, marcado substituído pela referência). Depois do evento (só quando não é duplicado), `interno.enfileirar_aviso_membros(p_bolao_id, 'fotos_publicadas', 'bolao:<id>:fotos:<janela>', jsonb_build_object('fotos', <total de bilhetes do bolão>))` — no máximo um aviso por membro por hora.

- [ ] **Step 1: Escrever o teste que falha**

```sql
-- F10_registrar_bilhete.test.sql (begin; set local cota.ambiente = 'teste'; \ir _apoio/F10_cenarios.psql)
select plan(10);
set local cota.agora = '2026-12-31 16:59:59-03'; -- limite_registro dos cenários: 17:00
select is(interno.registrar_bilhete(:'bolao', :'coorganizador', :'orig', :'red', :'h1', array[:'jogo1',:'jogo2']::uuid[], 'galeria', null)->>'classificacao',
  'no_prazo', 'co-organizador envia no prazo (D-13.7)');
select is((select origem_captura from public.bilhete where hash_original = :'h1'), 'galeria', 'origem marcada (D-13.8)');
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'foto_publicada'), 1::bigint, 'evento encadeado');
select is((select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'fotos_publicadas'),
  (select count(*) from public.bolao_papel where bolao_id = :'bolao' and papel = 'participante' and ativo), 'aviso aos membros pela F14.1');
select is(interno.registrar_bilhete(:'bolao', :'organizador', :'orig', :'red', :'h1', array[:'jogo1']::uuid[], null, null)->>'duplicado',
  'true', 'test_mesmo_hash_mesmo_bolao_devolve_existente');
set local cota.agora = '2026-12-31 17:00:01-03';
select is(interno.classificar_recebimento(:'bolao', interno.agora()), 'apos_limite', 'amarelo depois do limite_registro (L-39)');
set local cota.agora = '2026-12-31 20:00:00-03'; -- sorteio previsto dos cenários
select is(interno.classificar_recebimento(:'bolao', interno.agora()), 'apos_sorteio', 'vermelho a partir do sorteio');
select throws_ok(format($$ select interno.registrar_bilhete(%L, %L, %L, %L, %L, array[%L]::uuid[], null, null) $$, :'bolao', :'participante', :'orig', :'red', :'h2', :'jogo1'),
  'P0001', 'sem_permissao', 'participante não envia');
select throws_ok(format($$ select interno.registrar_bilhete(%L, %L, %L, %L, %L, array[%L]::uuid[], null, null) $$, :'bolao', :'organizador', :'orig', :'red', :'h3', :'jogo_de_outro_bolao'),
  'P0001', 'jogo_fora_da_lista', 'jogo de outro bolão');
select throws_ok(format($$ select interno.registrar_bilhete(%L, %L, %L, %L, %L, array[%L]::uuid[], null, null) $$, :'bolao_fechado', :'organizador', :'orig', :'red', :'h4', :'jogo1'),
  'P0001', 'lista_nao_selada', 'antes do selo');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL ("function interno.registrar_bilhete does not exist").

- [ ] **Step 3: Implementar** `1003_registrar_bilhete.sql` (`security definer`, `set search_path = ''`; `revoke execute … from public, anon, authenticated`; `grant execute … to service_role`). Trava com `public.travar_bolao`; o aviso sai por `interno.enfileirar_aviso_membros`, nunca por `insert` em `notificacao`.

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1003_registrar_bilhete.sql supabase/tests/database/F10_registrar_bilhete.test.sql
git commit -m "feat(f10): registro do bilhete com horário do servidor, classificação e evento"
```

---

### Tarefa F10.3: Edge `autorizar_upload`

**Files:**
- Create: `supabase/functions/autorizar_upload/index.ts`
- Create: `supabase/functions/autorizar_upload/autorizar.ts`
- Test: `supabase/functions/autorizar_upload/autorizar.test.ts`

**Interfaces:**
- Consumes: `interno.autorizar_evidencia` (F10.2) por `comBanco`; `storage.from('bilhetes-originais').createSignedUploadUrl(path)` com a chave de serviço.
- Produces:
  - `autorizar(pedido: { bolao_id: string; mime: string; bytes: number }, ator: string, deps: { autorizarNoBanco(bolaoId: string, ator: string): Promise<void>; criarUrl(path: string): Promise<{ signedUrl: string; token: string }>; novoId(): string }): Promise<{ arquivo_id: string; path: string; signed_url: string; token: string }>`.
  - Regras: `mime` em `image/jpeg|png|webp` (`formato_nao_suportado`); `bytes` entre 1 e 15.728.640 (`arquivo_grande_demais`); `path = <bolao_id>/<arquivo_id>.<jpg|png|webp>`.
  - HTTP: `POST /autorizar_upload` com JWT (`verify_jwt = true`); ator = `perfil.id` do usuário de `auth.getUser(jwt)` (nunca um id vindo do corpo); chave de serviço só pelo secret `SUPABASE_SERVICE_ROLE_KEY` injetado pela plataforma; a URL assinada não vai para log; 200 com o objeto acima; 403 `{codigo}` para `sem_permissao`; 409 para `lista_nao_selada`/`estado_invalido`; 400 para validação.

- [ ] **Step 1: Escrever o teste que falha** — `image/heic` → `formato_nao_suportado`; 16 MiB → `arquivo_grande_demais`; JPEG de 2 MiB → `path` igual a `"<bolao>/<id>.jpg"` e `criarUrl` chamado uma vez com esse caminho; banco que lança `sem_permissao` → a função rejeita com esse código e não cria URL.

- [ ] **Step 2: Rodar e ver falhar** — `deno test supabase/functions/autorizar_upload`; Expected: FAIL.

- [ ] **Step 3: Implementar** `autorizar.ts` e `index.ts`.

- [ ] **Step 4: Rodar e ver passar** — `deno test supabase/functions/autorizar_upload`; Expected: `ok | 4 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/autorizar_upload
git commit -m "feat(f10): edge autorizar_upload emite URL assinada de envio por bolão"
```

---

### Tarefa F10.4: Edge `publicar_evidencia` (hash no servidor e versão borrada)

**Files:**
- Create: `supabase/functions/publicar_evidencia/index.ts`
- Create: `supabase/functions/publicar_evidencia/publicar.ts`
- Create: `supabase/functions/publicar_evidencia/imagem.ts`
- Test: `supabase/functions/publicar_evidencia/publicar.test.ts`, `imagem.test.ts`
- Create: `supabase/functions/publicar_evidencia/fixtures/bilhete.jpg` (imagem de teste sem dado real)

**Interfaces:**
- Consumes: `sha256Hex` (F01 `hash.ts`); `interno.registrar_bilhete` (F10.2).
- Produces:
  - `detectarMime(bytes: Uint8Array): "image/jpeg" | "image/png" | "image/webp" | null` — pelos bytes iniciais (`FF D8 FF`, `89 50 4E 47`, `RIFF....WEBP`), nunca pela extensão.
  - `borrarArea(bytes: Uint8Array, area: { x: number; y: number; largura: number; altura: number }): Promise<Uint8Array>` — área em frações de 0 a 1; aumenta 10% em cada lado; preenche com blocos de pixelização de no mínimo 24 px e re-encoda em JPEG qualidade 80 (o re-encode descarta EXIF, inclusive localização).
  - `publicar(pedido: { bolao_id: string; arquivo_id: string; path: string; sha256_cliente: string; jogo_ids: string[]; origem_captura: "camera" | "galeria" | null; area_codigo: Area; substitui_id?: string }, ator: string, deps: { baixar(path: string): Promise<Uint8Array>; apagar(path: string): Promise<void>; enviarPublico(path: string, bytes: Uint8Array): Promise<void>; registrar(args: RegistroBilhete): Promise<ResultadoBilhete> }): Promise<ResultadoBilhete>`.
  - Regras: mime pelos bytes (`formato_nao_suportado`, apaga o objeto); hash do servidor ≠ `sha256_cliente` → `hash_divergente` e apaga; `area_codigo` obrigatória (`area_codigo_obrigatoria`); versão borrada em `bilhetes-publicos/<bolao_id>/<arquivo_id>.jpg`; chama `registrar` com o hash do servidor.
  - HTTP: `POST /publicar_evidencia` com JWT (`verify_jwt = true`); ator = `perfil.id` do usuário do JWT; 200 `{bilhete_id, recebido_em, classificacao, duplicado}`. Nenhum log com bytes da imagem ou URL assinada.

- [ ] **Step 1: Escrever os testes que falham** — `detectarMime` do fixture JPEG é `image/jpeg` e de bytes `GIF89a` é `null`; `borrarArea` mantém as dimensões e muda os pixels dentro da área e não fora dela (comparar um pixel no canto oposto); `publicar` com `sha256_cliente` errado rejeita `hash_divergente` e chama `apagar(path)` uma vez sem chamar `registrar`; caminho feliz chama `registrar` com `hash` igual a `sha256Hex(fixture)` e `enviarPublico` com `"<bolao>/<arquivo_id>.jpg"`.

- [ ] **Step 2: Rodar e ver falhar** — `deno test supabase/functions/publicar_evidencia`; Expected: FAIL.

- [ ] **Step 3: Implementar** com `https://deno.land/x/imagescript` para decodificar, pixelizar e re-encodar. `recebido_em` não é calculado aqui: vem do banco.

- [ ] **Step 4: Rodar e ver passar** — `deno test supabase/functions/publicar_evidencia`; Expected: `ok | 5 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/publicar_evidencia
git commit -m "feat(f10): edge publicar_evidencia confere o hash e gera a versão borrada"
```

---

### Tarefa F10.5: Ancoragem do histórico com carimbo de tempo externo

**Files:**
- Create: `supabase/migrations/1004_carimbo_tempo.sql`
- Create: `supabase/functions/carimbar_historico/index.ts`
- Create: `supabase/functions/carimbar_historico/tsa.ts`
- Test: `supabase/tests/database/F10_carimbo.test.sql`
- Test: `supabase/functions/carimbar_historico/tsa.test.ts`
- Create: `supabase/functions/carimbar_historico/fixtures/resposta.tsr` (resposta RFC 3161 real de um TSA de teste para um hash conhecido, obtida uma vez com `openssl ts -query` e guardada com o hash no nome do teste)
- Modify: `supabase/config.toml` (`[functions.carimbar_historico] verify_jwt = false`)

**Interfaces:**
- Consumes: `public.evento_auditoria` (F02); secrets da Edge `TOKEN_SERVICO`, `CARIMBO_TEMPO_URL`, `CARIMBO_TEMPO_NOME`, `CARIMBO_TEMPO_CREDENCIAL` (opcional, só se o emissor exigir; nomes da F17); Vault `url_funcoes`, `token_servico` (mesmos da F08).
- Produces (funções `security definer`, `set search_path = ''`, `EXECUTE` só `service_role`):
  - Trigger `enfileirar_carimbo` (`after insert on evento_auditoria`) para tipos `lista_selada`, `foto_publicada`, `foto_substituida`, `registro_concluido`: insere `public.carimbo_tempo(bolao_id, seq, hash_ancorado = new.hash, estado 'pendente', proxima_tentativa_em = now())`. Migração também enfileira os eventos desses tipos já existentes sem carimbo (bolões selados antes desta fase).
  - `interno.carimbos_pendentes(p_limite int) returns setof public.carimbo_tempo` — `pendente`/`erro` com `proxima_tentativa_em <= interno.agora()`, `for update skip locked`.
  - `interno.gravar_carimbo(p_id uuid, p_emissor text, p_token bytea, p_carimbado_em timestamptz) returns void` — estado `carimbado`; preenche `bilhete.carimbo_id` dos bilhetes cujo `evento_seq` é `<=` a `seq` carimbado e ainda sem carimbo (o carimbo da ponta cobre a cadeia anterior).
  - `interno.falhar_carimbo(p_id uuid, p_erro text) returns void` — `tentativas + 1`, estado `erro`, `proxima_tentativa_em = agora + least(2^tentativas, 60) min`.
  - Job pg_cron `carimbar_historico` a cada minuto: chama `interno.disparar_carimbo()`, que lê `url_funcoes` e `token_servico` de `vault.decrypted_secrets` e faz `net.http_post` para `<url_funcoes>/carimbar_historico`; o texto do job (`cron.job.command`) não contém token nem URL com segredo.
  - `tsa.ts`: `montarPedidoTsa(hashHex: string): Uint8Array` (TimeStampReq DER, SHA-256, `certReq = true`, nonce aleatório); `lerRespostaTsa(der: Uint8Array): { concedido: boolean; genTime: Date; imprintHex: string }`; `carimbar(pendentes, deps: { postTsa(req: Uint8Array): Promise<Uint8Array>; gravar(...); falhar(...) })` — só grava se `concedido` e `imprintHex === hash_ancorado`.

- [ ] **Step 1: Escrever os testes que falham**

```sql
-- F10_carimbo.test.sql (begin; set local cota.ambiente = 'teste'; \ir _apoio/F10_cenarios.psql)
select plan(6);
select public.registrar_evento(:'bolao', 'foto_publicada', :'organizador', '{"bilhete_id":"teste"}') as seq_foto \gset
select id as carimbo from public.carimbo_tempo where bolao_id = :'bolao' and seq = :seq_foto \gset
select is((select count(*) from public.carimbo_tempo where bolao_id = :'bolao' and seq = :seq_foto and estado = 'pendente'), 1::bigint, 'evento de foto enfileira carimbo');
select is((select hash_ancorado from public.carimbo_tempo where id = :'carimbo'), (select hash from public.evento_auditoria where bolao_id = :'bolao' and seq = :seq_foto), 'ancora o hash da ponta');
select lives_ok(format($$ select interno.falhar_carimbo(%L, 'tempo esgotado') $$, :'carimbo'), 'falha registrada');
select is((select (estado, tentativas)::text from public.carimbo_tempo where id = :'carimbo'), '(erro,1)', 'test_falha_reagenda');
select lives_ok(format($$ select interno.gravar_carimbo(%L, 'tsa-teste', '\x3082'::bytea, '2026-12-31 21:10:00-03') $$, :'carimbo'), 'grava token');
select is((select count(*) from cron.job where jobname = 'carimbar_historico' and command ~* '(bearer|token_servico|eyJ)'), 0::bigint, 'job sem segredo no texto');
select * from finish();
rollback;
```

```ts
// tsa.test.ts
Deno.test("lê resposta concedida e confere o imprint", () => {
  const r = lerRespostaTsa(Deno.readFileSync(new URL("./fixtures/resposta.tsr", import.meta.url)));
  assertEquals(r.concedido, true);
  assertEquals(r.imprintHex, HASH_DO_FIXTURE);
});
Deno.test("pedido DER usa SHA-256 e o hash dado", () => { /* decodificar com asn1js e conferir OID 2.16.840.1.101.3.4.2.1 e imprint */ });
Deno.test("imprint diferente não grava e marca falha", async () => { /* deps falsos: gravar não chamado, falhar chamado */ });
```

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` e `deno test supabase/functions/carimbar_historico`; Expected: FAIL.

- [ ] **Step 3: Implementar** migração, `tsa.ts` (`npm:pkijs`, `npm:asn1js`) e `index.ts` (valida `TOKEN_SERVICO` em tempo constante; lote de 20; lê `CARIMBO_TEMPO_URL`/`CARIMBO_TEMPO_NOME`/`CARIMBO_TEMPO_CREDENCIAL` só de `Deno.env`; nenhum log com token do TSA ou credencial). O emissor definitivo, protocolo e SLA são validados antes do lançamento (D-14.1); o código só depende de `CARIMBO_TEMPO_URL`. Em desenvolvimento os valores vão por `supabase secrets set` ou `supabase/functions/.env` local fora do Git (o padrão `.env` do `.gitignore` já cobre; nunca versionar).

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`; `deno test supabase/functions/carimbar_historico` → `ok | 3 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1004_carimbo_tempo.sql supabase/functions/carimbar_historico supabase/tests/database/F10_carimbo.test.sql supabase/config.toml
git commit -m "feat(f10): carimbo de tempo externo da ponta do histórico com novas tentativas"
```

---

### Tarefa F10.6: Cobertura de fotos, `cobrar_fotos_organizador` e aviso de fotos faltantes

**Files:**
- Create: `supabase/migrations/1005_cobertura_cobranca_fotos.sql`
- Test: `supabase/tests/database/F10_cobranca_fotos.test.sql`

**Interfaces:**
- Consumes: `public.bilhete`, `public.bilhete_jogo`, `interno.registro_vigente`, `public.executar_idempotente`, `politicas_prazo->>'aviso_registro_desde'` (F09); `interno.exigir_sem_suspensao` (F02); `interno.enfileirar_aviso_membros` e o modelo `fotos_cobradas` (F14.1).
- Produces (todas `security definer`, `set search_path = ''`, objetos qualificados):
  - `interno.jogos_sem_foto(p_bolao_id uuid) returns int[]` — ordens dos jogos da lista selada (exceto `nao_registrado`) sem `bilhete_jogo`.
  - `public.ler_cobertura_fotos(p_bolao_id uuid) returns jsonb` — `rpc:autenticado`; `public.exigir_papel(p_bolao_id, array['organizador','coorganizador','participante'])`; membros: `{jogos_total, jogos_cobertos, jogos_sem_foto, limite_registro, pode_enviar, pode_cobrar, fotos: [{bilhete_id, recebido_em, classificacao, origem, jogos, caminho_publico, hash_hex, carimbo: 'pendente'|'carimbado'|'erro'}]}`; organizador e co-organizador recebem também `caminho_original`. `pode_cobrar` = participante com cota elegível ou co-organizador, depois do selo, com `jogos_sem_foto` não vazio e sem cobrança sua na hora corrente.
  - `public.cobrar_fotos_organizador(p_bolao_id uuid) returns jsonb` → `{cobrado: boolean, proxima_em}` — `rpc:autenticado`; participante com cota em `cota_elegivel` ou `coorganizador`; chama `interno.exigir_sem_suspensao(<perfil da sessão>, p_bolao_id)`; bolão `montado` ou `registrado`; erros `sem_permissao`, `estado_invalido`, `fotos_completas`. Uma por pessoa por hora (`public.executar_idempotente('fotos:'||bolao||':'||perfil||':'||hora, 'cobrar_fotos')`); na repetição devolve `cobrado = false`. Evento `fotos_cobradas` com `p_ator = null` e `{jogos_sem_foto}` (não expõe quem cobrou — D-13.15). Depois do evento, `interno.enfileirar_aviso_membros(p_bolao_id, 'fotos_cobradas', 'bolao:<id>:fotos:<janela>', jsonb_build_object('sorteio_previsto_em', <sorteio do concurso>), array['organizador','coorganizador'], array[<perfil da sessão>])` (D-15: o texto do modelo cita o horário do sorteio da configuração, nunca um horário fixo) — o aviso não diz quem cobrou e se repete no máximo uma vez por hora por destinatário.
  - `interno.avisar_fotos_faltantes() returns int` — a partir de `aviso_registro_desde` (31/12/2026 12:00), bolões selados com `jogos_sem_foto` não vazio: na primeira hora evento `fotos_faltantes_avisado` `{destino: 'organizador'}` e aviso `fotos_cobradas` por `interno.enfileirar_aviso_membros(…, array['organizador'])`; a partir da hora seguinte `{destino: 'coorganizador'}` (escalada) e aviso a `array['organizador','coorganizador']`; um por hora (referência `bolao:<id>:fotos:<janela>`, a mesma da cobrança, então cobrança e aviso automático na mesma hora não duplicam). Devolve quantos bolões avisou. Sem ocorrência de sistema nesta fase: o registro não declarado já abre a sua na F09 (`interno.abrir_ocorrencia_sistema`, tipo `registro_nao_declarado`). Job pg_cron `avisar_fotos_faltantes` a cada minuto, comando sem segredo.

- [ ] **Step 1: Escrever o teste que falha**

```sql
-- F10_cobranca_fotos.test.sql (begin; set local cota.ambiente = 'teste'; \ir _apoio/F10_cenarios.psql)
select plan(11);
set local cota.agora = '2026-12-31 12:10:00-03';
select testes.entrar_como(:'participante_pago');
select is(public.cobrar_fotos_organizador(:'bolao')->>'cobrado', 'true', 'participante pago cobra');
select is(public.cobrar_fotos_organizador(:'bolao')->>'cobrado', 'false', 'uma vez por hora');
select testes.sair();
select is((select ator_ref from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'fotos_cobradas'), null, 'não expõe quem cobrou');
select is((select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'fotos_cobradas'
  and destinatario_id in (:'organizador', :'coorganizador')), 2::bigint, 'aviso à organização pela F14.1');
select testes.entrar_como(:'participante_fora_do_jogo');
select throws_ok(format($$ select public.cobrar_fotos_organizador(%L) $$, :'bolao'), 'P0001', 'sem_permissao', 'só cota elegível');
select testes.entrar_como(:'coorganizador');
select is(public.cobrar_fotos_organizador(:'bolao')->>'cobrado', 'true', 'co-organizador cobra');
-- bolão 2 com todos os jogos cobertos
select throws_ok(format($$ select public.cobrar_fotos_organizador(%L) $$, :'bolao2'), 'P0001', 'fotos_completas', 'sem falta');
select testes.sair();
select is(interno.avisar_fotos_faltantes(), 1, 'aviso a partir das 12:00 ao organizador');
set local cota.agora = '2026-12-31 13:05:00-03';
select is(interno.avisar_fotos_faltantes(), 1, 'aviso da hora seguinte');
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'fotos_faltantes_avisado'
  and dados_publicaveis->>'destino' = 'coorganizador'), 1::bigint, 'escala ao co-organizador uma hora depois');
select is((select count(*) from public.notificacao where destinatario_id = :'coorganizador' and tipo = 'fotos_cobradas'
  and referencia like 'bolao:' || :'bolao' || ':fotos:2026123113'), 1::bigint, 'co-organizador recebe o aviso da escalada');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar** — `supabase test db`; Expected: FAIL.

- [ ] **Step 3: Implementar** `1005_cobertura_cobranca_fotos.sql` (`security definer`, `set search_path = ''`; `comment on function public.ler_cobertura_fotos(uuid) is 'rpc:autenticado'` e o mesmo para `public.cobrar_fotos_organizador(uuid)`; `interno.*` só `service_role`; avisos só por `interno.enfileirar_aviso_membros`; job pg_cron chama `select interno.avisar_fotos_faltantes()`, sem segredo no texto). `caminho_*` são só os `storage_key`; o app cria a URL assinada de leitura, autorizada pelas políticas da F10.1.

- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db`; Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1005_cobertura_cobranca_fotos.sql supabase/tests/database/F10_cobranca_fotos.test.sql
git commit -m "feat(f10): cobertura de fotos, cobrança pelo participante e aviso de fotos faltantes"
```

---

### Tarefa F10.7: App — repositório de evidências, hash local e fila de envio no navegador

**Files:**
- Create: `app/lib/funcionalidades/fotos/dados/evidencias_repositorio.dart`
- Create: `app/lib/funcionalidades/fotos/dados/modelos.dart`
- Create: `app/lib/funcionalidades/fotos/dados/fila_fotos_local.dart`
- Create: `app/lib/funcionalidades/fotos/dados/origem_captura.dart`
- Create: `app/lib/funcionalidades/fotos/estado/fotos_providers.dart`
- Test: `app/test/funcionalidades/fotos/fila_fotos_local_test.dart`, `origem_captura_test.dart`, `fotos_providers_test.dart`

**Interfaces:**
- Consumes: `supabaseProvider`, `chamarRpc`, `ErroApp`; Edges `autorizar_upload` e `publicar_evidencia`; `ler_cobertura_fotos`, `cobrar_fotos_organizador`.
- Produces:
  - `class FotoPendente { String id; String bolaoId; Uint8List bytes; String mime; String sha256; List<String> jogoIds; String? origem; AreaCodigo area; DateTime criadaEm; String estado /* 'na_fila'|'enviando'|'erro' */; String? erro; }`, `class AreaCodigo { double x, y, largura, altura; }` (frações 0–1).
  - `abstract class ArmazenamentoBinarioLocal { Future<void> gravar(FotoPendente f); Future<List<FotoPendente>> listar(String bolaoId); Future<void> apagar(String id); }` com implementação `ArmazenamentoIndexedDb` (`idb_shim`, banco `cota_certa`, store `fotos_pendentes`).
  - `class FilaFotosLocal { FilaFotosLocal(ArmazenamentoBinarioLocal a); Future<void> enfileirar(FotoPendente f); Future<List<FotoPendente>> pendentes(String bolaoId); Future<void> concluir(String id); }`.
  - `String? origemCaptura({required bool viaCamera, required DateTime abertoEm, required DateTime? ultimaModificacao})` → `'camera'` se `viaCamera` e `ultimaModificacao` não é anterior a `abertoEm - 5 s`; `'galeria'` se não `viaCamera`; `null` nos demais casos (D-13.8).
  - `String sha256Hex(Uint8List bytes)` (pacote `crypto`).
  - `class EvidenciasRepositorio { Future<Cobertura> lerCobertura(String bolaoId); Future<ResultadoEnvio> enviar(FotoPendente f); Future<bool> cobrarOrganizador(String bolaoId); Future<String> urlAssinada(String bucket, String caminho); }` — `enviar` = `autorizar_upload` → `uploadBinaryToSignedUrl` → `publicar_evidencia`.
  - `final coberturaProvider = FutureProvider.autoDispose.family<Cobertura, String>`; `final envioFotosProvider = NotifierProvider.autoDispose.family<EnvioFotosNotifier, List<FotoPendente>, String>` com `adicionar(FotoPendente)` (grava na fila antes de tentar), `enviarPendentes()` (um por vez, em ordem; sucesso remove da fila e invalida `coberturaProvider`; falha de rede deixa `na_fila`; erro de domínio deixa `erro` com a mensagem), reenvio automático ao detectar rede de novo enquanto a aba está aberta.

- [ ] **Step 1: Escrever os testes que falham** — fila em memória: enfileirar 2 e listar devolve 2; `concluir` remove 1. `origemCaptura(viaCamera: true, abertoEm: 21:00:00, ultimaModificacao: 21:00:03)` → `'camera'`; com `ultimaModificacao: 20:10` → `null`; `viaCamera: false` → `'galeria'`. `sha256Hex(utf8 'abc')` → `ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad`. Provider: repositório falso que falha por rede na 1ª tentativa e funciona na 2ª — depois de `enviarPendentes()` duas vezes a fila fica vazia e `enviar` foi chamado 2 vezes com o mesmo `sha256`; erro `hash_divergente` deixa a foto em `erro`.

- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/funcionalidades/fotos`; Expected: FAIL.

- [ ] **Step 3: Implementar** os arquivos. A fila só roda com a aba aberta; nenhum service worker em segundo plano (D-13.9).

- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test`; Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/fotos app/test/funcionalidades/fotos
git commit -m "feat(f10): fila de envio de fotos no navegador com hash local e origem da captura"
```

---

### Tarefa F10.8: App — tela F03 (foto do bilhete)

**Files:**
- Create: `app/lib/funcionalidades/fotos/telas/tela_captura_foto.dart`
- Create: `app/lib/funcionalidades/fotos/telas/marcador_area_codigo.dart`
- Create: `app/lib/funcionalidades/fotos/telas/seletor_jogos_cobertos.dart`
- Modify: `app/lib/rotas.dart` (`/bolao/:id/fotos/capturar`)
- Modify: `app/lib/nucleo/erros.dart` (códigos desta fase)
- Test: `app/test/funcionalidades/fotos/tela_captura_foto_test.dart`

**Interfaces:**
- Consumes: `coberturaProvider`, `envioFotosProvider`, `origemCaptura`, `sha256Hex`, `ImagePicker` (injetado por provider `seletorImagemProvider` para testes).
- Produces:
  - `class TelaCapturaFoto extends ConsumerWidget { const TelaCapturaFoto({required this.bolaoId}); }` — contador "Jogos com foto: 120 de 150", contagem até o limite "31/12 17:00 · faltam 7h18" (horário de `limite_registro`, nunca fixo na tela), instrução "Enquadre o bilhete inteiro, com o código visível", botões `Tirar foto` e `Escolher da galeria`, passo de marcar a área do código ("Marque o código de controle para borrar"), seletor de jogos cobertos (por faixa de ordens), miniaturas com a origem ("câmera", "galeria" ou "não informada") e a classificação (selo amarelo "depois do encerramento", vermelho "depois do sorteio"), `Concluir` vai para F04 (`/bolao/:id/transparencia`).
  - `class MarcadorAreaCodigo extends StatefulWidget` — arrasta um retângulo sobre a imagem e devolve `AreaCodigo`.
  - Avisos fixos: com itens na fila, "Mantenha esta aba aberta até enviar. Vale o horário em que a foto chega ao servidor."; depois de `limite_registro` (vindo de `ler_cobertura_fotos`, nunca fixo na tela), antes de enviar, "Fotos enviadas agora recebem selo amarelo: depois do encerramento."; depois do sorteio, "Fotos enviadas agora recebem selo vermelho permanente."; permissão de câmera negada: "Libere a câmera nas configurações do navegador ou escolha a foto da galeria."
  - Só organizador e co-organizador abrem a tela; participante é redirecionado para F04.

- [ ] **Step 1: Escrever os testes que falham** — com cobertura falsa 120/150 e relógio 31/12 09:42 e `limite_registro` 31/12 17:00: "Jogos com foto: 120 de 150" e "faltam 7h18"; escolher da galeria, marcar área e jogos 1–5 e enviar chama `adicionar` com `origem: 'galeria'` e 5 `jogoIds`; enviar sem marcar área deixa o botão desabilitado; fila com 1 item mostra "Mantenha esta aba aberta até enviar…"; relógio 31/12 18:30 (depois do limite, antes do sorteio das 20:00) mostra o aviso do selo amarelo; participante é redirecionado.

- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/funcionalidades/fotos`; Expected: FAIL.

- [ ] **Step 3: Implementar** a tela, o marcador, o seletor e a rota. O relógio da tela só exibe; a classificação que vale vem do servidor na resposta do envio.

- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test`; Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/fotos app/lib/rotas.dart app/lib/nucleo/erros.dart app/test/funcionalidades/fotos
git commit -m "feat(f10): tela F03 de foto do bilhete com área borrada e fila na aba aberta"
```

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful.` com os arquivos `F10_*.test.sql`.
- `deno test supabase/functions/autorizar_upload supabase/functions/publicar_evidencia supabase/functions/carimbar_historico` → `ok | N passed | 0 failed`.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- Ensaio local (`supabase start`, `supabase functions serve`, TSA de teste em `CARIMBO_TEMPO_URL`, definido só como secret local fora do Git): no bolão selado da F08, o co-organizador envia uma foto da galeria cobrindo os jogos 1–5; o objeto original aparece em `bilhetes-originais/<bolao>/…`, a versão borrada em `bilhetes-publicos/<bolao>/…` com o código ilegível; `select classificacao, origem_captura from bilhete` mostra `no_prazo` e `galeria`; em até 2 min `carimbo_tempo` do evento fica `carimbado`; logado como participante, `createSignedUrl` do original falha e o da versão borrada funciona; desligar a rede, tirar uma foto, religar com a aba aberta e ver o envio concluir.
- `select jobname from cron.job` inclui `carimbar_historico` e `avisar_fotos_faltantes`, sem token no texto do comando.
- `select count(*) from public.notificacao where tipo in ('fotos_cobradas','fotos_publicadas')` cresce no ensaio só por `interno.enfileirar_aviso_membros` (nenhum `insert into public.notificacao` nas migrações `10xx`: `grep -L "insert into public.notificacao" supabase/migrations/10*.sql` lista todas).
- `grep -n "search_path" supabase/migrations/10*.sql` mostra só `set search_path = ''`; `public.ler_cobertura_fotos` e `public.cobrar_fotos_organizador` têm o comentário `rpc:autenticado` (varredura da F02 passa).

## Riscos e pontos de atenção

- **Fornecedor do carimbo de tempo.** Emissor, protocolo, SLA e custo ainda serão validados (D-14.1). O código depende só de `CARIMBO_TEMPO_URL` (e da credencial opcional, sempre em secret); trocar de TSA não muda o banco. Guardar o certificado do emissor junto do token para verificação futura.
- **Borrão.** A pixelização precisa deixar o código de controle ilegível; revisar com fotos reais de bilhete no ensaio (F17). Se a área marcada errar o código, o original continua privado, mas a versão do grupo expõe o código: a tela deve mostrar a prévia borrada antes de enviar.
- **URL assinada de envio.** O Supabase fixa a validade das URLs de envio; o caminho é único por arquivo e a publicação confere o hash, então reaproveitar a URL não cria bilhete sem passar por `publicar_evidencia`. Objetos órfãos (enviados e nunca publicados) precisam de limpeza periódica (tarefa da F15 ou F17).
- **Tamanho e memória.** Fotos de até 15 MiB decodificadas na Edge podem passar do limite de memória da função; se o ensaio mostrar falha, reduzir o tamanho no navegador antes do envio (o hash passa a ser do arquivo reduzido, que é o que o servidor recebe).
- **IndexedDB na Web.** Em navegação privada ou com pouco espaço, a fila pode falhar; a tela avisa e mantém o envio direto.
- **Origem da captura.** A heurística de `origemCaptura` não prova nada; a prova é o hash, o horário do servidor e o carimbo (D-13.8). O texto nunca diz "foto tirada pelo app".
- **Limite do registro versus horário do sorteio (D-15).** Onde a L-39 citava um horário fixo na noite de 31/12, vale o limite configurado: `limite_registro` = encerramento das apostas (padrão 31/12 17:00), antes do sorteio (padrão 31/12 20:00). A F10 nunca fixa o horário: o banco lê `politicas_prazo->>'limite_registro'` e a tela usa o `limite_registro` de `ler_cobertura_fotos`. Se a configuração puser o limite depois do sorteio, não haverá selo amarelo (a classificação testa `apos_sorteio` primeiro). A F17 confirma o horário do sorteio e o limite. Os testes usam os prazos dos cenários da F09 (17:00 e 20:00).
- **Original para o co-organizador.** Esta fase deixa o co-organizador ver o original (ele fotografa, D-13.7); a F13 descreve a galeria entregando o original só ao organizador. Vale a política do Storage desta fase; a F13 deve seguir.
- **Leitura pelos outros.** F02 (`Cobrar o organizador`) e F04 (galeria e linha do tempo) são telas de outras fases; elas consomem `ler_cobertura_fotos`, `cobrar_fotos_organizador` e as políticas de Storage desta fase.
