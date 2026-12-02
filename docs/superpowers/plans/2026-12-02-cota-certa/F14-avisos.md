# F14 — Avisos: caixa de avisos, notificação do navegador, WhatsApp e lembretes — plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** todo fato que importa a uma pessoa vira um aviso gravado na mesma transação do fato, aparece na tela Avisos e, onde o navegador permitir, sai como notificação do navegador; o organizador tem a mensagem pronta de cada marco para postar no WhatsApp; os lembretes do 01 §6 saem por pg_cron; e quem acabou de reservar é convidado a adicionar o site à tela inicial.

**Architecture:** tabela `notificacao` (uma linha por destinatário, deduplicada por tipo e referência) e catálogo `modelo_aviso` com título, corpo e deep link; as RPCs das outras fases chamam `interno.enfileirar_aviso` dentro da própria transação. Um job de pg_cron chama via `pg_net` a Edge `enviar_push_pendente`, que lê o lote por RPC interna, envia Web Push com VAPID e devolve o resultado por RPC. O app lê por `listar_avisos`, marca por `marcar_notificacao_lida`, assina o navegador por `registrar_dispositivo` e monta os textos de WhatsApp localmente.

**Tech Stack:** Postgres 15 + pgTAP + pg_cron + pg_net + pgcrypto + Vault, Deno 2 (`deno test`, Web Push com VAPID), Flutter Web (`flutter_riverpod`, `package:web` + `dart:js_interop`, `url_launcher`, `shared_preferences`).

**Spec:** `docs/fluxo/DECISOES.md` (D-04, D-13.6, D-13.15, D-11); `01-backend.md` §2 (`notificacao`, `dispositivo_push`), §4 (`registrar_dispositivo`, `listar_avisos`, `marcar_notificacao_lida`, `enviar_push_pendente`), §5 "Push e compartilhamento", §6 (lembretes e "Ancorar cadeia e entregar avisos"), §7; `02-frontend.md` §4.1 (avisos individuais), §4.2 (mensagens de WhatsApp), C03 (convite após a reserva), X01, tela Avisos; `03-passo-a-passo.md` L-20.

## Cabeçalho da fase

- **Objetivo:** cumprir a D-04 em 2026 (só Web): WhatsApp como canal principal, notificação do navegador e caixa de avisos como complementos, sem SMS de aviso.
- **Depende de:** F02 (F14.1 só disso, e por isso é **antecipada**: executar logo depois da F02, antes da F05/F06), F06 (para F14.5–F14.6 e as telas), F03 (sair da conta remove o dispositivo), F05 (tela de sucesso da reserva C03).
- **Entrega:** tabelas `notificacao`, `modelo_aviso`, `dispositivo_push`; `interno.enfileirar_aviso` e `interno.enfileirar_aviso_membros`; RPCs `listar_avisos`, `marcar_notificacao_lida`, `registrar_dispositivo`, `remover_dispositivo`; RPCs internas de lote de push; Edge `enviar_push_pendente`; jobs `entregar-avisos` e `lembretes`; tela Avisos (`/avisos`); notificação do navegador; convite "adicionar à tela inicial"; textos de WhatsApp dos marcos.
- **Decisões aplicadas:** D-04 (canais), D-13.6 (adicionar à tela inicial), D-13.15 (`marcar_notificacao_lida` só do próprio usuário, idempotente), D-11 (VAPID e token das tarefas em secrets da Edge e Vault), D-12 (push nativo FCM depois da Virada), D-14.1 com L-43 (aviso de prêmio só com resultado oficial: responsabilidade de quem enfileira, F11).
- **Telas:** Avisos (`/avisos`, mínima — D-13.7), convite "adicionar à tela inicial" (pós-reserva em C03 e em X01), cartão de mensagem pronta no A06 (A06 é tela da F04).

**Convenções da reconciliação (plano mestre, valem sobre o texto abaixo):**
- Ordem: **F14.1 roda logo após a F02** (antes da F15.1–F15.2 e da F03); o restante da F14 roda depois da F10.
- Funções `security definer` com `set search_path = ''` e objetos qualificados (`public.`, `interno.`, `extensions.`); `listar_avisos`, `marcar_notificacao_lida`, `registrar_dispositivo` e `remover_dispositivo` levam o comentário `rpc:autenticado`; as `interno.*` não têm acesso do cliente.
- `interno.enfileirar_aviso` e `interno.enfileirar_aviso_membros` são o único caminho de escrita em `notificacao` para todas as fases. Papel do bolão: `coorganizador`.
- Donas: F14 cria `notificacao`, `modelo_aviso` e `dispositivo_push`.
- Testes de banco: apoio comum no esquema `testes` (F02, `testes.entrar_como`); cenários desta fase em `supabase/tests/database/_apoio/F14_cenarios.psql` (perfis `perfil_a`, `perfil_b`, `perfil_c`, bolão "Bolão da Firma" e avisos de exemplo), incluídos com `\ir`. Migrações `14NN_<assunto>.sql`.
- Sorteio da Virada em 31/12/2026 (`concurso.sorteio_previsto_em`); nenhum lembrete usa 01/01.

## Review Focus

1. A mesma ação repetida (retentativa de RPC, cron rodando duas vezes, webhook duplicado) nunca gera dois avisos iguais para a mesma pessoa (teste de deduplicação em F14.1 e nos lembretes F14.5–F14.6).
2. Usuário lendo ou marcando aviso de outra pessoa pela API: não vê e recebe `aviso_inexistente`, sem revelar se o id existe (teste em F14.2).
3. Assinatura expirada no navegador (resposta 404/410 do serviço de push): o dispositivo é desativado e o aviso continua na caixa (teste em F14.3 e F14.4).
4. iPhone fora da tela inicial: o app não pede permissão de notificação (o Safari não deixa) e mostra antes o passo de adicionar à tela inicial (teste em F14.8 e F14.9).
5. Comando do pg_cron com segredo em texto: `cron.job.command` nunca contém token nem chave (teste em F14.4).

## Como as outras fases gravam avisos

Toda RPC que gera um fato com aviso chama, **na mesma transação e depois de `registrar_evento`**:

```sql
interno.enfileirar_aviso(
  p_destinatario uuid,          -- perfil.id de quem recebe; null => não grava (cadastro manual sem conta)
  p_tipo text,                  -- chave de public.modelo_aviso (lista abaixo)
  p_bolao_id uuid,              -- bolão do fato (null só em aviso de conta)
  p_referencia text,            -- chave de deduplicação lógica, ex.: 'pagamento:<id>:confirmado'
  p_params jsonb default '{}',  -- valores dos marcadores do modelo
  p_data_alvo timestamptz default now()  -- aviso agendado aparece só a partir daqui
) returns uuid                  -- id da notificação; null se já existia (destinatario, tipo, referencia)

interno.enfileirar_aviso_membros(
  p_bolao_id uuid,
  p_tipo text,
  p_referencia text,
  p_params jsonb default '{}',
  p_papeis text[] default array['participante'],  -- 'participante' | 'organizador' | 'coorganizador'
  p_excluir uuid[] default '{}'                    -- perfis a pular (ex.: o próprio ator)
) returns int                   -- quantos avisos novos
```

Regras dos marcadores: `{bolao}`, `{bolao_id}`, `{codigo}` (convite ativo) e `{organizador}` (nome curto) são preenchidos sozinhos a partir do bolão; chaves terminadas em `_ct` saem como dinheiro (`R$ 50,00`); terminadas em `_em` saem como `dd/MM às HH:mm` no fuso do concurso; marcador sem valor lança `parametro_aviso_ausente` (falha no teste da fase que chamou). Título, corpo e link são renderizados e gravados na hora (o aviso não muda se o modelo mudar depois). Nenhum modelo leva telefone, CPF, chave Pix ou comprovante.

| Fase | Onde chama | `p_tipo` | Destinatário | `p_referencia` | Params |
|---|---|---|---|---|---|
| F05 | `interno.ofertar_vaga` | `vaga_lista_espera` | próximo da fila | `fila:<id>:oferta:<n>` | — |
| F05 | `entrar_fila` / pedido com aprovação | `pedido_aprovacao` | organizador | `fila:<id>:pedido` | `nome` |
| F06 | `informar_pagamento` | `pagamento_informado` | organizador | `pagamento:<id>:informado` | `nome`, `valor_ct`, `txid` |
| F06 | `conciliar_pagamentos_manuais` (confirmar) | `cota_confirmada` | titular | `pagamento:<id>:confirmado` | — |
| F06 | `conciliar_pagamentos_manuais` (não encontrei) | `pagamento_nao_localizado` | titular | `pagamento:<id>:nao_localizado:<n>` | `valor_ct`, `reserva_id` |
| F06 | `conciliar_pagamentos_manuais` (divergente) | `pagamento_divergente` | titular | `pagamento:<id>:divergente:<n>` | `valor_ct`, `reserva_id` |
| F06 | `interno.expirar_reservas` | `reserva_expirada` | titular | `reserva:<id>:expirada` | — |
| F06 | `alterar_recebedor_pix` | `chave_pix_alterada` | membros (`participante`) | `chave:<versao_id>` | — |
| F06 | `transferir_cota` | `cota_transferida` | titular antigo e novo | `transferencia:<ajuste_id>` | `numero`, `novo_titular` |
| F06 | `registrar_desistencia` | `desistencia_registrada` | organizador | `reserva:<id>:desistencia` | `nome` |
| F06 | `registrar_devolucao` | `devolucao_registrada` | titular | `ajuste:<id>:devolucao:<n>` | `valor_ct` |
| F07 | — | (nenhum; o lembrete de sugerir é da F14.5) | — | — | — |
| F08 | `fechar_bolao` | `bolao_fechado` / `conciliacao_aberta` | membros / organizador | `bolao:<id>:fechado` | `conciliacao_ate` |
| F08 | `finalizar_conciliacao` | `cota_fora_do_jogo`, `verificacao_pendente`, `jogos_prontos_selar` | titular / organizador / organizador | `reserva:<id>:fora`, `bolao:<id>:verificacao`, `bolao:<id>:selar` | `quantidade`, `selo_limite_em` |
| F08 | `selar_lista` | `jogos_selados` | membros e organizador | `lista:<id>:selada` | `jogos`, `codigo_publico` |
| F08 | `cancelar_bolao` | `bolao_cancelado` | membros | `bolao:<id>:cancelado` | `motivo` |
| F09 | `concluir_registro`, X17, correção, bolão parado em `montado` | `registro_concluido`, `jogos_nao_registrados`, `jogo_corrigido`, `registro_pendente` | membros / organizador e co-organizador | `bolao:<id>:registro:<versao>` etc. | `jogos`, `total`, `valor_ct`, `ordem`, `limite_registro` (D-15) |
| F10 | `cobrar_fotos_organizador`, publicação das fotos | `fotos_cobradas`, `fotos_publicadas` | organizador e co-organizador / membros | `bolao:<id>:fotos:<janela>` | `fotos`, `sorteio_previsto_em` (D-15) |
| F11 | `aplicar_resultado` (só oficial — L-43) | `resultado_conferido` | membros e organizador | `resultado:<id>:bolao:<id>` | `resumo` |
| F12 | `confirmar_rateio`, `declarar_repasse`, `confirmar_recebimento`, lembrete de 5 dias | `rateio_publicado`, `premio_enviado`, `premio_recebido`, `premio_pendente` | conforme 02 §4.1 | `rateio:<id>:...` | `nome`, `cotas_encerradas`, `total` |
| F14 | lembretes (F14.5–F14.6) | `reserva_vencendo`, `abertura_sem_reserva`, `sugerir_dezenas`, `conciliacao_acabando`, `lembrete_registro`, `dia_do_sorteio` | ver tarefas | ver tarefas | ver tarefas |

Fases que precisem de um tipo fora do catálogo acrescentam uma linha em `modelo_aviso` na própria migração (`insert ... on conflict do nothing`).

---

### Tarefa F14.1 (antecipada): `notificacao`, `modelo_aviso` e `interno.enfileirar_aviso`

> **Executar cedo, logo após a F02** (ordem da reconciliação: F00 → F01 → F02 → F14.1 → F15.1–F15.2 → F03 …). As fases F03 em diante já chamam `interno.enfileirar_aviso`.

**Files:**
- Create: `supabase/migrations/1401_notificacao.sql`
- Create: `supabase/migrations/1402_modelo_aviso_seed.sql`
- Create: `supabase/tests/database/_apoio/F14_cenarios.psql` (perfis, bolão "Bolão da Firma" com fechamento 30/12 18:00 e as variáveis `psql` usadas nos testes da F14)
- Test: `supabase/tests/database/F14_enfileirar_aviso.test.sql`

**Interfaces:**
- Consumes: `public.bolao`, `public.perfil`, `public.bolao_papel`, `public.concurso` (F02); apoio `testes` (F02); `participante`, `convite` (F04/F05) só em tempo de execução (plpgsql resolve na chamada; testes desta tarefa usam bolão sem participantes de F05 quando ela ainda não existir).
- Produces:
  - `public.notificacao (id uuid pk, destinatario_id uuid not null, bolao_id uuid null, tipo text not null, referencia text not null, titulo text not null, corpo text not null, link text not null, data_alvo timestamptz not null default now(), estado text not null default 'pendente', tentativas int not null default 0, proxima_tentativa_em timestamptz not null default now(), enviada_em timestamptz, lida_em timestamptz, criada_em timestamptz not null default now())`. `estado` ∈ `pendente | enviando | enviada | sem_dispositivo | falhou`. Único `(destinatario_id, tipo, referencia)`. Índices `(destinatario_id, data_alvo desc)` e `(estado, proxima_tentativa_em)`.
  - `public.modelo_aviso (tipo text pk, titulo text not null, corpo text not null, link text not null, envia_push boolean not null default true)` com o seed da tabela abaixo; leitura liberada a `authenticated` (texto não é segredo), escrita só por migração.
  - `interno.formatar_centavos(p_ct bigint) returns text` (`R$ 1.234,56`) e `interno.renderizar_aviso(p_texto text, p_params jsonb, p_fuso text) returns text`.
  - `interno.enfileirar_aviso(...)` e `interno.enfileirar_aviso_membros(...)` com as assinaturas da seção anterior; `tipo` inexistente → `tipo_aviso_inexistente`.
  - RLS ligada em `notificacao`; política de leitura `destinatario_id = auth.uid()`; sem escrita direta do cliente.

Seed de `modelo_aviso` (textos de 02 §4.1; links com marcadores):

| tipo | titulo | corpo | link |
|---|---|---|---|
| `reserva_vencendo` | Sua reserva vence em 6h | Pague o Pix direto ao organizador para garantir suas cotas no {bolao}. | `/bolao/{bolao_id}/pix/{reserva_id}` |
| `reserva_expirada` | Reserva expirada | Suas cotas no {bolao} voltaram para o grupo. | `/b/{codigo}` |
| `abertura_sem_reserva` | Ainda dá tempo no {bolao} | Você abriu o convite e não reservou. Reserve antes de {fecha_em}. | `/b/{codigo}/reservar` |
| `vaga_lista_espera` | Abriu vaga no {bolao} | Uma cota ficou livre. Reserve agora pelo link. | `/b/{codigo}/reservar` |
| `pedido_aprovacao` | Novo pedido no {bolao} | {nome} pediu para participar. | `/bolao/{bolao_id}/pedidos` |
| `pagamento_informado` | {nome} avisou que pagou | Confira {valor_ct} ({txid}) no seu extrato. | `/bolao/{bolao_id}/pessoas` |
| `cota_confirmada` | Cota confirmada no {bolao} | Seu bilhete já está atualizado como pago. | `/bilhetes` |
| `pagamento_nao_localizado` | Confira seu pagamento no {bolao} | {organizador} não localizou o Pix de {valor_ct}. Fale com ele. | `/bolao/{bolao_id}/pix/{reserva_id}` |
| `pagamento_divergente` | Confira seu pagamento no {bolao} | {organizador} marcou o Pix de {valor_ct} como divergente. Fale com ele. | `/bolao/{bolao_id}/pix/{reserva_id}` |
| `chave_pix_alterada` | Alerta: a chave Pix mudou | A chave do {bolao} mudou agora. Confira com {organizador} e, ao pagar, confira no seu banco o nome do recebedor. | `/bolao/{bolao_id}/alerta-chave` |
| `cota_transferida` | A cota nº {numero} do {bolao} mudou de titular | Agora é de {novo_titular}. O acerto entre vocês é fora do app; o prêmio vai para o titular no sorteio. | `/bilhetes` |
| `desistencia_registrada` | {nome} desistiu no {bolao} | Se houve pagamento, devolva pelo seu banco e registre no app. | `/bolao/{bolao_id}/pessoas` |
| `devolucao_registrada` | Devolução registrada no {bolao} | {organizador} registrou a devolução de {valor_ct}. | `/bilhetes` |
| `sugerir_dezenas` | Escolha suas dezenas | Sugira até 6 números no {bolao} antes de {fecha_em}. | `/bolao/{bolao_id}/sugerir` |
| `bolao_fechado` | {bolao} fechou | Os jogos já foram montados. O organizador confirma os pagamentos até {conciliacao_ate}; só entra cota confirmada. | `/bilhetes` |
| `conciliacao_aberta` | Confirme quem pagou até {conciliacao_ate} | Depois disso, quem não estiver confirmado fica de fora. | `/bolao/{bolao_id}/conciliacao` |
| `conciliacao_acabando` | Faltam {minutos} min para confirmar os pagos | {pendentes} pagamentos ainda não confirmados no {bolao}. | `/bolao/{bolao_id}/conciliacao` |
| `cota_fora_do_jogo` | Sua cota ficou fora dos jogos | O pagamento não foi confirmado a tempo. Se você pagou, o organizador confere o extrato e devolve pelo banco. | `/bilhetes` |
| `verificacao_pendente` | Confira {quantidade} pagamentos no extrato | Eles ficaram fora do jogo. Achou o Pix? Registre a devolução. Não achou? Marque "Não encontrei". | `/bolao/{bolao_id}/conciliacao` |
| `jogos_prontos_selar` | Revise e sele os jogos | Selo automático às {selo_limite_em}: se você não selar, o app sela sozinho. | `/bolao/{bolao_id}/fechamento` |
| `bolao_cancelado` | {bolao} foi cancelado | Motivo: {motivo}. Se você pagou, o organizador devolve pelo banco e registra no app. | `/bolao/{bolao_id}/transparencia` |
| `jogos_selados` | Jogos selados no {bolao} | {jogos} jogos montados. Código público: {codigo_publico}. | `/bolao/{bolao_id}/transparencia` |
| `lembrete_registro` | Registre hoje os jogos do {bolao} | Evite filas perto do sorteio. Sua folha está pronta. | `/bolao/{bolao_id}/registro/volante` |
| `registro_concluido` | Jogos registrados no {bolao} | {jogos} de {total} jogos registrados na lotérica. | `/bolao/{bolao_id}/transparencia` |
| `jogos_nao_registrados` | {jogos} jogos não foram registrados no {bolao} | Eles ficam fora do prêmio; sua devolução de {valor_ct} está registrada. | `/bolao/{bolao_id}/transparencia` |
| `jogo_corrigido` | Jogo {ordem} corrigido no {bolao} | O bilhete oficial teve dezenas diferentes. Veja em Transparência. | `/bolao/{bolao_id}/transparencia` |
| `registro_pendente` | Registre os jogos do {bolao} | Ou declare os não registrados até as {limite_registro}. Sem isso, o rateio fica bloqueado e todos verão "registro não declarado". | `/bolao/{bolao_id}/registro/volante` |
| `fotos_cobradas` | Faltam as fotos dos bilhetes | Envie as fotos do {bolao} antes do sorteio, às {sorteio_previsto_em}. | `/bolao/{bolao_id}/fotos/capturar` |
| `fotos_publicadas` | Fotos dos bilhetes publicadas | {fotos} fotos com hash e horário no {bolao}. | `/bolao/{bolao_id}/transparencia` |
| `dia_do_sorteio` | Hoje é o dia do sorteio | Seus {jogos} jogos do {bolao} estão registrados e conferimos sozinhos. | `/bolao/{bolao_id}/contagem` |
| `resultado_conferido` | Resultado do {bolao} saiu | {resumo} | `/bolao/{bolao_id}/resultado` |
| `rateio_publicado` | Divisão do prêmio pronta | Veja sua parte no {bolao} e informe sua chave Pix. | `/bolao/{bolao_id}/meu-premio` |
| `premio_enviado` | Sua parte foi enviada | Confira o comprovante do {bolao} e toque em Recebi. | `/bolao/{bolao_id}/meu-premio` |
| `premio_recebido` | {nome} confirmou recebimento | {cotas_encerradas} de {total} cotas encerradas no {bolao}. | `/bolao/{bolao_id}/pagar-premios` |
| `premio_pendente` | Prêmio pendente no {bolao} | Você já pode cobrar o organizador ou falar com o co-organizador. | `/bolao/{bolao_id}/meu-premio` |

- [ ] **Step 1: Write the failing test**

```sql
begin;
\ir _apoio/F14_cenarios.psql
select plan(8);
select has_table('public','notificacao','notificacao existe');
select is(interno.formatar_centavos(123456), 'R$ 1.234,56', 'dinheiro');
select is(interno.renderizar_aviso('Confira {valor_ct} ({txid})', '{"valor_ct":5000,"txid":"FIRMA26C07"}', 'America/Sao_Paulo'), 'Confira R$ 50,00 (FIRMA26C07)', 'marcadores');
select is(interno.renderizar_aviso('antes de {fecha_em}', '{"fecha_em":"2026-12-30T21:00:00Z"}', 'America/Sao_Paulo'), 'antes de 30/12 às 18:00', 'data no fuso do concurso');
select isnt(interno.enfileirar_aviso(:'perfil_a', 'cota_confirmada', :'bolao', 'pagamento:p1:confirmado'), null, 'grava');
select is(interno.enfileirar_aviso(:'perfil_a', 'cota_confirmada', :'bolao', 'pagamento:p1:confirmado'), null, 'mesma referência não duplica');
select is((select titulo from public.notificacao where referencia = 'pagamento:p1:confirmado'), 'Cota confirmada no Bolão da Firma', 'título renderizado com o nome do bolão');
select throws_ok(format('select interno.enfileirar_aviso(%L, %L, %L, %L)', :'perfil_a', 'pagamento_informado', :'bolao', 'x'), 'P0001', 'parametro_aviso_ausente');
select * from finish();
rollback;
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `relation "public.notificacao" does not exist`.

- [ ] **Step 3: Implement** as duas migrações e o arquivo de cenários, com `set search_path = ''` em todas as funções. `renderizar_aviso` substitui `{chave}` por regex; `enfileirar_aviso` faz `insert ... on conflict (destinatario_id, tipo, referencia) do nothing returning id`; `enfileirar_aviso_membros` resolve papéis por `bolao_papel` (organizador, coorganizador) e por participantes ativos com `perfil_id` não nulo (participante), sem repetir pessoa.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1401_notificacao.sql supabase/migrations/1402_modelo_aviso_seed.sql supabase/tests/database/_apoio/F14_cenarios.psql supabase/tests/database/F14_enfileirar_aviso.test.sql
git commit -m "feat(f14): notificacao, catalogo de modelos e enfileirar_aviso deduplicado"
```

---

### Tarefa F14.2: `listar_avisos` e `marcar_notificacao_lida`

**Files:**
- Create: `supabase/migrations/1403_listar_avisos.sql`
- Test: `supabase/tests/database/F14_listar_avisos.test.sql`

**Interfaces:**
- Produces:
  - `public.listar_avisos(p_antes timestamptz default null, p_limite int default 30) returns jsonb` → `{"itens":[{"id","tipo","titulo","corpo","link","bolao_id","criada_em","lida"}],"proximo_cursor": timestamptz|null,"nao_lidas": int}`. Só do `auth.uid()`, só `data_alvo <= now()`, ordem `data_alvo desc`, `p_limite` entre 1 e 100.
  - `public.marcar_notificacao_lida(p_notificacao_id uuid) returns timestamptz` — grava `lida_em = now()` se nulo e devolve o valor gravado (idempotente; D-13.15). De outra pessoa ou inexistente: `aviso_inexistente`.
  - `notificacao` entra na publicação `supabase_realtime` (a RLS de leitura limita cada assinante às próprias linhas; a tabela não tem dado de terceiros).

- [ ] **Step 1: Write the failing test**

```sql
select plan(6);
select testes.entrar_como(:'perfil_a');
select is((public.listar_avisos()->>'nao_lidas')::int, 2, 'duas não lidas de A');
select is(jsonb_array_length(public.listar_avisos()->'itens'), 2, 'aviso agendado para amanhã não aparece');
select isnt(public.marcar_notificacao_lida(:'aviso_a1'), null, 'marca');
select is(public.marcar_notificacao_lida(:'aviso_a1'), (select lida_em from public.notificacao where id = :'aviso_a1'), 'idempotente');
select throws_ok(format('select public.marcar_notificacao_lida(%L)', :'aviso_b1'), 'P0001', 'aviso_inexistente');
select is((select count(*) from public.notificacao)::int, 3, 'select direto só devolve as de A (2 visíveis + 1 agendada)');
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function public.listar_avisos(timestamp with time zone, integer) does not exist`.

- [ ] **Step 3: Implement** as duas RPCs e o `alter publication supabase_realtime add table public.notificacao`.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1403_listar_avisos.sql supabase/tests/database/F14_listar_avisos.test.sql
git commit -m "feat(f14): listar_avisos paginado e marcar_notificacao_lida idempotente"
```

---

### Tarefa F14.3: `dispositivo_push`, `registrar_dispositivo` e o lote de envio

**Files:**
- Create: `supabase/migrations/1404_dispositivo_push.sql`
- Test: `supabase/tests/database/F14_dispositivo_push.test.sql`

**Interfaces:**
- Consumes: segredo `cifra_dispositivo` no Vault (`vault.decrypted_secrets`), `extensions.pgp_sym_encrypt/decrypt` (pgcrypto).
- Produces:
  - `public.dispositivo_push (id uuid pk, perfil_id uuid not null, endpoint_hash bytea not null unique, assinatura_cifrada bytea not null, tipo text not null default 'web_push', user_agent text, ativo boolean not null default true, criado_em, atualizado_em, desativado_em)`. RLS ligada, sem nenhuma política para cliente.
  - `public.registrar_dispositivo(p_assinatura jsonb, p_user_agent text default null) returns uuid` — `p_assinatura` é o `PushSubscription.toJSON()` (`{endpoint, keys:{p256dh, auth}}`); endpoint `https://` e chaves presentes, senão `assinatura_invalida`. Upsert por `sha256(endpoint)`; se o endpoint era de outro perfil, passa para o atual (aparelho trocou de conta); reativa.
  - `public.remover_dispositivo(p_endpoint text) returns void` — desativa o do próprio usuário; idempotente. A F03 chama antes de encerrar a sessão (sair da conta desassocia a notificação — 01 §4).
  - `interno.lote_push_pendente(p_limite int default 100) returns jsonb` (só `service_role`) → `[{"notificacao_id","titulo","corpo","link","dispositivos":[{"dispositivo_id","endpoint","p256dh","auth"}]}]`. Seleciona `estado = 'pendente'`, `data_alvo <= now()`, `proxima_tentativa_em <= now()`, modelo com `envia_push`, com `for update skip locked`; marca `enviando`; devolve a `pendente` o que está `enviando` há mais de 5 min; quem não tem dispositivo ativo vai direto a `sem_dispositivo` e não entra no lote.
  - `interno.registrar_resultado_push(p_resultados jsonb) returns void` — itens `{"notificacao_id","dispositivo_id","status":"ok"|"expirado"|"erro"}`. Algum `ok` → `enviada`, `enviada_em`. `expirado` → dispositivo `ativo = false`. Só `erro` → `tentativas + 1`, `proxima_tentativa_em = now() + (1, 5, 15, 60 min)[tentativas]`; na 5ª, `falhou`. Todos `expirado` → `sem_dispositivo`.

- [ ] **Step 1: Write the failing test**

```sql
select plan(7);
select testes.entrar_como(:'perfil_a');
select throws_ok($$ select public.registrar_dispositivo('{"endpoint":"http://x"}') $$, 'P0001', 'assinatura_invalida');
select isnt(public.registrar_dispositivo('{"endpoint":"https://push.exemplo/abc","keys":{"p256dh":"BNc...","auth":"tBH..."}}', 'Chrome'), null, 'registra');
select is((select count(*) from public.dispositivo_push)::int, 0, 'cliente não lê dispositivos');
reset role;
select is(jsonb_array_length(interno.lote_push_pendente(100)), 1, 'um aviso de A com dispositivo');
select is((select estado from public.notificacao where id = :'aviso_c'), 'sem_dispositivo', 'C sem dispositivo');
select interno.registrar_resultado_push(jsonb_build_array(jsonb_build_object('notificacao_id', :'aviso_a', 'dispositivo_id', :'disp_a', 'status', 'expirado')));
select is((select ativo from public.dispositivo_push where id = :'disp_a'), false, 'assinatura expirada desativa');
select is((select estado from public.notificacao where id = :'aviso_a'), 'sem_dispositivo', 'aviso continua na caixa, sem envio');
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `relation "public.dispositivo_push" does not exist`.

- [ ] **Step 3: Implement** a migração (o segredo `cifra_dispositivo` é criado localmente no `seed.sql` com `vault.create_secret` e valor de teste; em produção é gravado direto no Vault — D-11).

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1404_dispositivo_push.sql supabase/seed.sql supabase/tests/database/F14_dispositivo_push.test.sql
git commit -m "feat(f14): dispositivos de notificacao do navegador e lote de envio com retentativa"
```

---

### Tarefa F14.4: Edge `enviar_push_pendente` e job de entrega

**Files:**
- Create: `supabase/functions/enviar_push_pendente/index.ts`
- Create: `supabase/functions/enviar_push_pendente/handler.ts`
- Create: `supabase/migrations/1405_job_entregar_avisos.sql`
- Modify: `supabase/config.toml` (`[functions.enviar_push_pendente] verify_jwt = false`)
- Test: `supabase/functions/enviar_push_pendente/handler_test.ts`
- Test: `supabase/tests/database/F14_job_entregar.test.sql`

**Interfaces:**
- Consumes: `interno.lote_push_pendente`, `interno.registrar_resultado_push` (F14.3); secrets da Edge `TAREFAS_TOKEN`, `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT` (D-11); Vault `url_funcoes` e `token_tarefas`.
- Produces:
  - `export type EnviadorPush = (dest: { endpoint: string; p256dh: string; auth: string }, payload: string) => Promise<"ok" | "expirado" | "erro">;`
  - `export function criarHandler(dep: { tokenEsperado: string; rpc(nome: string, params: Record<string, unknown>): Promise<unknown>; enviar: EnviadorPush }): (req: Request) => Promise<Response>` — `401` se `Authorization: Bearer <token>` não bate (comparação em tempo constante); senão chama `lote_push_pendente(p_limite: 100)`, envia a cada dispositivo o payload JSON `{"id","titulo","corpo","link"}` (sem dado pessoal além do texto do modelo), chama `registrar_resultado_push` e responde `200 {"enviados": n, "falhas": n}`.
  - `index.ts`: `enviar` real com biblioteca Web Push compatível com Deno (`npm:web-push`; resposta 404/410 → `expirado`; outras falhas → `erro`; TTL 12 h).
  - `interno.disparar_envio_push() returns bigint` — se houver `notificacao` pendente vencida, faz `net.http_post(url := <url_funcoes>/enviar_push_pendente, headers := {"Authorization": "Bearer <token_tarefas>"}, body := '{}')` lendo os dois valores de `vault.decrypted_secrets`; senão devolve null.
  - Job `cron.schedule('entregar-avisos', '* * * * *', $$select interno.disparar_envio_push()$$)`.

- [ ] **Step 1: Write the failing tests**

```ts
Deno.test("401 sem token", async () => {
  const h = criarHandler({ tokenEsperado: "t", rpc: falhar, enviar: falhar });
  assertEquals((await h(new Request("http://x", { method: "POST" }))).status, 401);
});
Deno.test("envia e devolve o resultado por dispositivo", async () => {
  const chamadas: unknown[] = [];
  const h = criarHandler({
    tokenEsperado: "t",
    rpc: async (nome, p) => { chamadas.push([nome, p]); return nome === "lote_push_pendente" ? [{ notificacao_id: "n1", titulo: "T", corpo: "C", link: "/avisos", dispositivos: [{ dispositivo_id: "d1", endpoint: "https://e", p256dh: "k", auth: "a" }, { dispositivo_id: "d2", endpoint: "https://f", p256dh: "k", auth: "a" }] }] : null; },
    enviar: async (d) => d.endpoint === "https://e" ? "ok" : "expirado",
  });
  const r = await h(new Request("http://x", { method: "POST", headers: { Authorization: "Bearer t" } }));
  assertEquals(await r.json(), { enviados: 1, falhas: 1 });
  assertEquals(chamadas[1], ["registrar_resultado_push", { p_resultados: [{ notificacao_id: "n1", dispositivo_id: "d1", status: "ok" }, { notificacao_id: "n1", dispositivo_id: "d2", status: "expirado" }] }]);
});
```

```sql
select plan(3);
select isnt((select jobid from cron.job where jobname = 'entregar-avisos'), null, 'job agendado');
select ok((select command from cron.job where jobname = 'entregar-avisos') !~* '(bearer|token|key|secret)', 'comando sem segredo (01 §6)');
select is(interno.disparar_envio_push(), null, 'sem pendências não chama a Edge');
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `deno test supabase/functions/enviar_push_pendente` e `supabase db reset && supabase test db`
Expected: FAIL com `Module not found "handler.ts"` e `function interno.disparar_envio_push() does not exist`.

- [ ] **Step 3: Implement** handler, `index.ts`, migração do job e a entrada no `config.toml`. Nunca registrar endpoint ou chaves em log.

- [ ] **Step 4: Run tests to verify they pass**

Run: `deno test supabase/functions/enviar_push_pendente && supabase db reset && supabase test db`
Expected: `ok | 2 passed | 0 failed` e `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/enviar_push_pendente supabase/migrations/1405_job_entregar_avisos.sql supabase/config.toml supabase/tests/database/F14_job_entregar.test.sql
git commit -m "feat(f14): Edge enviar_push_pendente com VAPID e job de entrega por pg_net"
```

---

### Tarefa F14.5: Lembretes de reserva, de convite aberto e de sugerir dezenas

**Files:**
- Create: `supabase/migrations/1406_lembretes_entrada.sql`
- Test: `supabase/tests/database/F14_lembretes_entrada.test.sql`

**Interfaces:**
- Produces (todas `interno`, só `service_role`, retornam quantos avisos novos; `p_agora` permite teste):
  - `interno.lembrar_reservas_vencendo(p_agora timestamptz default now()) returns int` — reserva ativa, bolão `aberto`, `expira_em` em `(p_agora, p_agora + 6 h]`, sem pagamento `informado | divergente | confirmado`. Tipo `reserva_vencendo`, referência `reserva:<id>:vencendo`, params `{reserva_id}` (01 §6: "aviso único").
  - `interno.lembrar_abertura_sem_reserva(p_agora timestamptz default now()) returns int` — participante ativo com conta, sem nenhuma reserva no bolão, criado há pelo menos 24 h, bolão `aberto`, convite ativo. Tipo `abertura_sem_reserva`, referência `participante:<id>:sem_reserva`, params `{fecha_em}`. Só quem tem conta (L-20).
  - `interno.lembrar_sugerir_dezenas(p_agora timestamptz default now()) returns int` — bolão `aberto`, `modo_numeros = 'sugestoes'`, `fecha_em` em `(p_agora, p_agora + 24 h]`, participante com cota paga e sem linha em `sugestao` (quem escolheu surpresinha não recebe). Tipo `sugerir_dezenas`, referência `bolao:<id>:sugerir`, params `{fecha_em}`.

- [ ] **Step 1: Write the failing test**

```sql
select plan(6);
select is(interno.lembrar_reservas_vencendo(now()), 1, 'só a reserva que vence em até 6 h e sem Já paguei');
select is(interno.lembrar_reservas_vencendo(now()), 0, 'aviso único');
select is(interno.lembrar_abertura_sem_reserva(now()), 1, 'participante sem reserva há 25 h');
select is(interno.lembrar_sugerir_dezenas(now()), 2, 'dois pagos sem sugestão; surpresinha não recebe');
select is((select corpo from public.notificacao where tipo = 'sugerir_dezenas' limit 1), 'Sugira até 6 números no Bolão da Firma antes de 30/12 às 18:00.', 'texto com fechamento no fuso');
select is(interno.lembrar_sugerir_dezenas(now()), 0, 'idempotente');
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function interno.lembrar_reservas_vencendo(timestamp with time zone) does not exist`.

- [ ] **Step 3: Implement** as três funções.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1406_lembretes_entrada.sql supabase/tests/database/F14_lembretes_entrada.test.sql
git commit -m "feat(f14): lembretes de reserva vencendo, convite sem reserva e sugerir dezenas"
```

---

### Tarefa F14.6: Lembretes de conciliação, registro e dia do sorteio, e o job `lembretes`

**Files:**
- Create: `supabase/migrations/1407_lembretes_fechamento.sql`
- Test: `supabase/tests/database/F14_lembretes_fechamento.test.sql`

**Interfaces:**
- Produces:
  - `interno.lembrar_conciliacao_acabando(p_agora timestamptz default now()) returns int` — bolão `fechado`, `conciliacao_ate` em `(p_agora, p_agora + 30 min]`, com pagamento `aguardando | informado | divergente` de reserva ainda ativa. Tipo `conciliacao_acabando` ao organizador e ao co-organizador (02 §4.1), referência `bolao:<id>:conciliacao_acabando`, params `{minutos, pendentes}`.
  - `interno.lembrar_registro(p_agora timestamptz default now()) returns int` — bolão `montado`, hora local (fuso do concurso) = 9 e data local entre `data(sorteio_previsto_em) - 3` e `data(sorteio_previsto_em)`. Tipo `lembrete_registro` ao organizador e ao co-organizador, referência `bolao:<id>:registro:<AAAA-MM-DD>` (um por dia). O aviso de bolão parado em `montado` (31/12 a partir das 12:00) é da F09.
  - `interno.avisar_dia_do_sorteio(p_agora timestamptz default now()) returns int` — bolão `registrado`, data local = data do sorteio previsto, hora local ≥ 9 e `p_agora < sorteio_previsto_em`. Tipo `dia_do_sorteio` a membros e organizador, referência `bolao:<id>:dia_sorteio`, params `{jogos}` (jogos registrados).
  - `interno.executar_lembretes(p_agora timestamptz default now()) returns jsonb` — chama as seis funções de F14.5 e F14.6 e devolve `{"reserva_vencendo": n, ...}`.
  - Job `cron.schedule('lembretes', '*/5 * * * *', $$select interno.executar_lembretes()$$)`.

- [ ] **Step 1: Write the failing test**

```sql
select plan(6);
select is(interno.lembrar_conciliacao_acabando(now()), 2, 'organizador e co-organizador');
select is((select titulo from public.notificacao where tipo = 'conciliacao_acabando' limit 1), 'Faltam 20 min para confirmar os pagos', 'minutos arredondados para baixo');
select is(interno.lembrar_registro('2026-12-31 09:10-03'::timestamptz), 2, 'às 9h do dia do sorteio');
select is(interno.lembrar_registro('2026-12-31 10:10-03'::timestamptz), 0, 'fora da hora');
select is(interno.avisar_dia_do_sorteio('2026-12-31 09:00-03'::timestamptz), 4, 'membros e organizador do bolão registrado');
select isnt((select jobid from cron.job where jobname = 'lembretes'), null, 'job agendado');
```

- [ ] **Step 2: Run test to verify it fails**

Run: `supabase db reset && supabase test db`
Expected: FAIL com `function interno.lembrar_conciliacao_acabando(timestamp with time zone) does not exist`.

- [ ] **Step 3: Implement** as funções, `executar_lembretes` e o job.

- [ ] **Step 4: Run test to verify it passes**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/1407_lembretes_fechamento.sql supabase/tests/database/F14_lembretes_fechamento.test.sql
git commit -m "feat(f14): lembretes de conciliacao, registro e dia do sorteio por pg_cron"
```

---

### Tarefa F14.7: App — tela Avisos e contador de não lidas

**Files:**
- Create: `app/lib/funcionalidades/avisos/dados/avisos_repositorio.dart`
- Create: `app/lib/funcionalidades/avisos/estado/avisos_providers.dart`
- Create: `app/lib/funcionalidades/avisos/telas/tela_avisos.dart`
- Modify: `app/lib/rotas.dart` (rota `/avisos`)
- Modify: a barra inferior criada na F00 (aba `Avisos` com contador)
- Test: `app/test/funcionalidades/avisos/tela_avisos_test.dart`

**Interfaces:**
- Consumes: `chamarRpc`, `supabaseProvider`, `formatarDataHora` (F00); RPCs da F14.2 e F14.3.
- Produces:
  - `class Aviso { final String id, tipo, titulo, corpo, link; final String? bolaoId; final DateTime criadaEm; final bool lida; }`
  - `class AvisosRepositorio { Future<({List<Aviso> itens, DateTime? proximoCursor, int naoLidas})> listar({DateTime? antes, int limite = 30}); Future<DateTime> marcarLida(String id); Future<String> registrarDispositivo(Map<String, dynamic> assinatura, {String? userAgent}); Future<void> removerDispositivo(String endpoint); Stream<void> mudancas(String perfilId); }` (`mudancas` assina Postgres Changes de `notificacao` com filtro `destinatario_id=eq.<perfilId>` e refaz a leitura ao reconectar).
  - `final avisosProvider = AsyncNotifierProvider<AvisosNotifier, List<Aviso>>` (carrega mais ao rolar) e `final naoLidasProvider = Provider<int>`.
  - `class TelaAvisos extends ConsumerWidget` — lista cronológica (título, corpo, data e hora, marca de não lida); tocar marca como lida e abre `link` com `context.go`; vazio: "Nenhum aviso por aqui"; sem conexão: lista em cache com faixa "Sem conexão"; topo com o atalho para ativar notificações (F14.8) quando ainda não ativadas.

- [ ] **Step 1: Write the failing test**

```dart
testWidgets('tocar no aviso marca como lido e abre o link', (t) async {
  final repo = RepoAvisosFalso(itens: [avisoDeTeste(id: 'a1', titulo: 'Cota confirmada no Bolão da Firma', link: '/bilhetes', lida: false)]);
  await t.pumpWidget(appDeTeste(rota: '/avisos', avisos: repo));
  await t.pumpAndSettle();
  await t.tap(find.text('Cota confirmada no Bolão da Firma'));
  await t.pumpAndSettle();
  expect(repo.marcadas, ['a1']);
  expect(localizacaoAtual(t), '/bilhetes');
});
testWidgets('contador de não lidas na aba', (t) async { /* naoLidas 3 → find.text('3') no Badge */ });
testWidgets('lista vazia', (t) async { /* 'Nenhum aviso por aqui' */ });
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd app && flutter test test/funcionalidades/avisos/tela_avisos_test.dart`
Expected: FAIL com `TelaAvisos isn't defined`.

- [ ] **Step 3: Implement** repositório, providers, tela, rota e contador.

- [ ] **Step 4: Run tests to verify they pass**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/avisos app/lib/rotas.dart app/lib app/test/funcionalidades/avisos
git commit -m "feat(f14): tela Avisos com leitura, marcacao e contador de nao lidas"
```

---

### Tarefa F14.8: App — notificação do navegador (Web Push)

**Files:**
- Create: `app/web/push_sw.js`
- Modify: `app/web/index.html` (registro do `push_sw.js` no escopo `/`)
- Create: `app/lib/funcionalidades/avisos/navegador/notificacao_navegador.dart`
- Create: `app/lib/funcionalidades/avisos/navegador/notificacao_navegador_web.dart`
- Create: `app/lib/funcionalidades/avisos/navegador/notificacao_navegador_indisponivel.dart`
- Create: `app/lib/funcionalidades/avisos/telas/ativar_notificacoes.dart`
- Modify: o repositório de conta da F03 (sair da conta chama `AvisosRepositorio.removerDispositivo(endpoint)` antes de encerrar a sessão)
- Modify: `.github/workflows/ci.yml` (`--dart-define=VAPID_PUBLIC_KEY=${{ secrets.VAPID_PUBLIC_KEY }}` no build web)
- Test: `app/test/funcionalidades/avisos/ativar_notificacoes_test.dart`

**Interfaces:**
- Produces:
  - `abstract interface class NotificacaoNavegador { bool get suportado; bool get ehIos; bool get naTelaInicial; Future<String> permissao(); Future<Map<String, dynamic>?> pedirEAssinar(String vapidChavePublica); Future<String?> endpointAtual(); }` — implementação Web com `package:web`/`dart:js_interop` (`Notification.requestPermission`, `navigator.serviceWorker.getRegistration('/')`, `pushManager.subscribe({userVisibleOnly: true, applicationServerKey})`); importação condicional para a indisponível.
  - `final notificacaoNavegadorProvider = Provider<NotificacaoNavegador>`.
  - `class AtivarNotificacoes extends ConsumerWidget` — estados: não suportado (não aparece); iPhone fora da tela inicial ("No iPhone, as notificações só funcionam com o site na tela inicial." + abre o convite da F14.9; não pede permissão); permissão `default` ("Ativar notificações" → `pedirEAssinar(const String.fromEnvironment('VAPID_PUBLIC_KEY'))` → `registrarDispositivo`); `granted` ("Notificações ativadas"); `denied` ("Notificações bloqueadas neste navegador. Você continua vendo tudo em Avisos.").
  - `push_sw.js`: no evento `push`, `showNotification(titulo, {body: corpo, data: {link}, tag: id})`; no `notificationclick`, foca uma aba do site ou abre `link`.

- [ ] **Step 1: Write the failing test**

```dart
testWidgets('iPhone fora da tela inicial não pede permissão', (t) async {
  final nav = NavegadorFalso(suportado: true, ehIos: true, naTelaInicial: false, permissao: 'default');
  await t.pumpWidget(comProviders(const AtivarNotificacoes(), navegador: nav));
  expect(find.text('No iPhone, as notificações só funcionam com o site na tela inicial.'), findsOneWidget);
  expect(find.text('Ativar notificações'), findsNothing);
});
testWidgets('permissão concedida registra o dispositivo', (t) async {
  final nav = NavegadorFalso(suportado: true, permissao: 'default', assinatura: {'endpoint': 'https://e', 'keys': {'p256dh': 'k', 'auth': 'a'}});
  final repo = RepoAvisosFalso();
  await t.pumpWidget(comProviders(const AtivarNotificacoes(), navegador: nav, avisos: repo));
  await t.tap(find.text('Ativar notificações'));
  await t.pumpAndSettle();
  expect(repo.dispositivos.single['endpoint'], 'https://e');
});
testWidgets('bloqueado mostra o texto de Avisos', (t) async { /* permissao 'denied' */ });
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd app && flutter test test/funcionalidades/avisos/ativar_notificacoes_test.dart`
Expected: FAIL com `AtivarNotificacoes isn't defined`.

- [ ] **Step 3: Implement** a interface, as duas implementações, o widget, o service worker e o registro no `index.html`; desligar o service worker padrão do Flutter no build web para não disputar o escopo `/`.

- [ ] **Step 4: Run tests and manual check**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`
Manual (Chrome, Supabase local, `supabase functions serve`): ativar notificações, confirmar um pagamento como organizador em outra janela e ver a notificação em até 1 min; clicar abre `/bilhetes`.

- [ ] **Step 5: Commit**

```bash
git add app/web/push_sw.js app/web/index.html app/lib/funcionalidades/avisos app/test/funcionalidades/avisos .github/workflows/ci.yml app/lib
git commit -m "feat(f14): notificacao do navegador com service worker e registro do dispositivo"
```

---

### Tarefa F14.9: App — convite "adicionar à tela inicial" (D-13.6)

**Files:**
- Create: `app/lib/funcionalidades/avisos/telas/convite_tela_inicial.dart`
- Create: `app/lib/funcionalidades/avisos/navegador/instalacao_web.dart`
- Modify: `app/web/index.html` (captura `beforeinstallprompt` em `window.__ccPedidoInstalacao`)
- Modify: a tela de sucesso da reserva da F05 (C03) e a tela X01 da F03 (inserir `ConviteTelaInicial`)
- Test: `app/test/funcionalidades/avisos/convite_tela_inicial_test.dart`

**Interfaces:**
- Produces:
  - `abstract interface class InstalacaoWeb { bool get podePedir; bool get ehIos; bool get naTelaInicial; Future<bool> pedir(); }` (implementação Web lê `window.__ccPedidoInstalacao` e `matchMedia('(display-mode: standalone)')`).
  - `class ConviteTelaInicial extends ConsumerWidget` — já na tela inicial: mostra só `AtivarNotificacoes`; Android/Chrome com pedido disponível: "Adicione o Cota Certa à tela inicial para receber os avisos do bolão." + botão `Adicionar à tela inicial` (`pedir()`); iPhone: "No Safari, toque em Compartilhar e depois em Adicionar à Tela de Início."; demais: não aparece. Botão `Agora não` guarda a data em `shared_preferences` (`convite_tela_inicial_dispensado_em`) e esconde por 7 dias. Nenhum texto fala em "baixar app" ou lojas (D-12).

- [ ] **Step 1: Write the failing test**

```dart
testWidgets('Android com pedido disponível mostra o botão', (t) async {
  await t.pumpWidget(comProviders(const ConviteTelaInicial(), instalacao: InstalacaoFalsa(podePedir: true)));
  expect(find.text('Adicionar à tela inicial'), findsOneWidget);
});
testWidgets('iPhone mostra o passo a passo do Safari', (t) async {
  await t.pumpWidget(comProviders(const ConviteTelaInicial(), instalacao: InstalacaoFalsa(ehIos: true)));
  expect(find.text('No Safari, toque em Compartilhar e depois em Adicionar à Tela de Início.'), findsOneWidget);
});
testWidgets('Agora não esconde por 7 dias', (t) async { /* SharedPreferences.setMockInitialValues; relógio +6 dias esconde, +8 mostra */ });
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd app && flutter test test/funcionalidades/avisos/convite_tela_inicial_test.dart`
Expected: FAIL com `ConviteTelaInicial isn't defined`.

- [ ] **Step 3: Implement** o widget, a interface, a captura no `index.html` e a inserção em C03 (logo após a reserva) e em X01.

- [ ] **Step 4: Run tests to verify they pass**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/avisos app/web/index.html app/lib app/test/funcionalidades/avisos/convite_tela_inicial_test.dart
git commit -m "feat(f14): convite para adicionar o site a tela inicial apos a reserva"
```

---

### Tarefa F14.10: App — mensagens prontas de WhatsApp dos marcos

**Files:**
- Create: `app/lib/funcionalidades/avisos/textos_whatsapp.dart`
- Create: `app/lib/funcionalidades/avisos/telas/card_mensagem_pronta.dart`
- Modify: a tela A06 da F04 (inserir `CardMensagemPronta` com `textoDoMarco`)
- Test: `app/test/funcionalidades/avisos/textos_whatsapp_test.dart`

**Interfaces:**
- Consumes: `linkWhatsApp` (`app/lib/nucleo/whatsapp.dart`, F06.13), `formatarCentavos`, `formatarDataHora` (F00).
- Produces (funções puras; textos de 02 §4.2):
  - `String textoAvisoFechamento({required String nomeBolao, required DateTime conciliacaoAte, required String link})` → "O <Nome> fechou! Os jogos já foram montados. Vou confirmar os pagamentos até <HH:mm>; só entra quem estiver confirmado. Acompanhe: <LINK>."
  - `String textoListaSelada({required String nomeBolao, required int jogos, required int cotas, required int totalCt, required String codigoPublico, required String link})` → "Lista selada no <Nome>! Montamos <N> jogos com as <X> cotas pagas (<R$ total>). Código público: <CÓDIGO>. Confira os jogos e a semente: <LINK>."
  - `String textoResultado({required String nomeBolao, required List<int> dezenas, required int jogos, required String resumoFaixas, required String link})` → "Saiu o resultado do <Nome>! Dezenas: <04 10 17 29 44 55>. Conferimos os <N> jogos: <resumo>. Veja todos os detalhes no app: <LINK>."
  - `String textoPedirChavePremio({required String nomeParticipante, required String nomeBolao, required String link})` → "Oi <Nome>, o <Bolão> foi premiado e sua parte está pronta para repasse. Cadastre sua chave Pix no Cota Certa para eu fazer o Pix: <LINK>."
  - `class DadosMarco { final String estado, nomeBolao, link; final DateTime? conciliacaoAte; final int? jogos, cotasPagas, totalPagoCt; final String? codigoPublico, resumoFaixas; final List<int>? dezenasSorteadas; }` e `String? textoDoMarco(DadosMarco d)` — `fechado` → fechamento; `montado | registrado` com `codigoPublico` → lista selada; `sorteado | rateado | encerrado` com dezenas → resultado; outros → null.
  - `class CardMensagemPronta extends StatelessWidget` (`texto`) — mostra o texto e os botões `Enviar no WhatsApp` (`launchUrl(linkWhatsApp(texto))`) e `Copiar texto`. Só o organizador vê o cartão.

- [ ] **Step 1: Write the failing test**

```dart
test('texto da lista selada', () {
  expect(
    textoListaSelada(nomeBolao: 'Bolão da Firma', jogos: 12, cotas: 36, totalCt: 90000, codigoPublico: 'C028-3EBE', link: 'https://cotacerta.app/b/FIRMA26'),
    'Lista selada no Bolão da Firma! Montamos 12 jogos com as 36 cotas pagas (R\$ 900,00). Código público: C028-3EBE. Confira os jogos e a semente: https://cotacerta.app/b/FIRMA26.',
  );
});
test('dezenas do resultado com dois dígitos', () {
  expect(textoResultado(nomeBolao: 'Bolão da Firma', dezenas: [4, 10, 17, 29, 44, 55], jogos: 150, resumoFaixas: '1 quina e 3 quadras', link: 'L'),
    'Saiu o resultado do Bolão da Firma! Dezenas: 04 10 17 29 44 55. Conferimos os 150 jogos: 1 quina e 3 quadras. Veja todos os detalhes no app: L.');
});
test('marco por estado', () {
  expect(textoDoMarco(DadosMarco(estado: 'aberto', nomeBolao: 'X', link: 'L')), isNull);
  expect(textoDoMarco(DadosMarco(estado: 'fechado', nomeBolao: 'X', link: 'L', conciliacaoAte: DateTime.utc(2026, 12, 30, 23))), startsWith('O X fechou!'));
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd app && flutter test test/funcionalidades/avisos/textos_whatsapp_test.dart`
Expected: FAIL com `textoListaSelada isn't defined`.

- [ ] **Step 3: Implement** as funções, o cartão e a inserção no A06.

- [ ] **Step 4: Run tests to verify they pass**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/funcionalidades/avisos app/lib app/test/funcionalidades/avisos/textos_whatsapp_test.dart
git commit -m "feat(f14): mensagens prontas de WhatsApp para fechamento, selo, resultado e premio"
```

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful.` (inclui `F14_*.test.sql`).
- `deno test supabase/functions/enviar_push_pendente` → `ok | 2 passed | 0 failed`.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`.
- `select jobname from cron.job` mostra `entregar-avisos` e `lembretes`; nenhum `command` contém token ou chave.
- Roteiro manual no Chrome com Supabase local: reservar, ver o convite da tela inicial, ativar notificações, receber "Cota confirmada" quando o organizador confirma, ver o aviso na tela Avisos e o contador zerar ao tocar; no A06 de um bolão fechado, "Enviar no WhatsApp" abre `wa.me` com o texto do fechamento.

## Riscos e pontos de atenção

- **Ordem de execução.** F14.1 precisa existir antes de qualquer fase que chame `interno.enfileirar_aviso`; pela reconciliação, F14.1 roda logo após a F02 e o restante da F14 depois da F10.
- **Dossiê em PDF.** O texto do `premio_pendente` não fala em dossiê: a F12 não entrega dossiê na 1ª versão (D-10, L-51).
- **Service worker do Flutter Web.** O `push_sw.js` precisa do escopo `/`; o service worker padrão do Flutter disputa esse escopo. Desligar o padrão no build (a opção muda entre versões do Flutter; conferir na versão estável usada na F00).
- **Biblioteca de Web Push no Deno.** `npm:web-push` depende de `node:crypto` (ECDH P-256); se falhar no runtime das Edge Functions, usar uma biblioteca Web Push nativa do Deno atrás da mesma `EnviadorPush`.
- **iPhone.** Notificação só com o site na tela inicial (iOS 16.4+). A caixa Avisos e o WhatsApp continuam sendo o canal garantido (D-04).
- **Textos que divergem do 02.** "Registre até 30/12" virou "Registre hoje os jogos do {bolao}" porque o selo acontece em 30/12 à noite e o lembrete das 9h só pode sair em 31/12; "Manhã do sorteio" (o 02 previa o sorteio em outra data) virou "dia do sorteio às 9h", pela data de `concurso.sorteio_previsto_em`.
- **Lembrete de convite aberto sem reserva** só dispara se a F05 criar o participante antes da reserva (aceite sem reservar); senão a função fica sem alvo, sem erro.
- **Caminhos de arquivos de outras fases** (barra inferior da F00, sucesso da reserva da F05, X01 e sair da conta da F03, A06 da F04) foram citados pelo papel; conferir o caminho real ao implementar.
