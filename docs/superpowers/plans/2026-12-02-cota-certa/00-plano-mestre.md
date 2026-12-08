# Cota Certa — Plano de implementação (plano mestre)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** construir o Cota Certa (Flutter Web + Supabase) do código mais baixo ao app completo, em fases que sempre deixam algo funcionando e testado.

**Architecture:** monorepo com `supabase/` (migrações SQL, RPCs transacionais, RLS, pg_cron, Edge Functions Deno/TypeScript) e `app/` (Flutter Web). O Postgres é a autoridade de estado: toda transição do bolão é uma RPC `security definer` que trava a linha. Os algoritmos críticos (montagem dos jogos, semente, selo, conferência, rateio) ficam num módulo TypeScript puro em `supabase/functions/_shared/dominio/`, testado por vetores de ouro; a verificação pública ("refaça o sorteio") é portada para Dart no app e testada pelos mesmos vetores.

**Tech Stack:** Supabase CLI (Postgres 15+, pgTAP, pg_cron, pgcrypto, Vault, Storage, Realtime, Auth por telefone), Deno 2 (Edge Functions, `deno test`), Flutter estável (Web), `supabase_flutter`, `flutter_riverpod`, `go_router`, GitHub Actions.

**Spec:** `docs/fluxo/` — `DECISOES.md` (D-01 a D-14, valem sobre tudo), `01-backend.md`, `02-frontend.md`, `03-passo-a-passo.md`, `04-fluxos-de-apoio.md`; telas em `docs/fluxo/00-fonte/telas-do-canvas.md` e no canvas de `design/`.

## Global Constraints

- O app nunca recebe, guarda ou movimenta o dinheiro do bolão; não registra aposta; não paga prêmio. Nunca usar as palavras "checkout" ou "compre".
- Dinheiro sempre em centavos, inteiros (`bigint`, sufixo `_ct`). Nenhum `float` para dinheiro.
- Horários em `timestamptz`; fuso do concurso `America/Sao_Paulo`, lido da configuração.
- Valores, prazos, faixas, alíquota e limites vêm de `config_loteria` (versão congelada em `publicar_bolao`, D-13.10). Padrões: fechamento 30/12 18:00, máximo 30/12 20:00; `conciliacao_ate` = fechamento + 2 h; `selo_limite_em` = fechamento + 4 h; abertura das lotéricas 31/12 08:00 (D-13.2, D-13.20).
- Toda transição de estado do bolão é uma RPC no banco com `select … for update` da linha do bolão. Estados: `rascunho → aberto → fechado → montado → registrado → sorteado → rateado → encerrado`, mais `cancelado`.
- `evento_auditoria` é append-only e encadeado por hash (`hash = sha256(hash_anterior || evento canônico)`); sem `update`/`delete` (revogado por grant e trigger).
- Selo: JSON canônico RFC 8785 (JCS) + SHA-256, versão gravada no selo (D-14.6). Código público = 8 primeiros hex em `XXXX-XXXX`.
- Arredondamento de rateio e devoluções: centavos pelo maior resto, desempate pelo número da cota, soma fecha exata (D-13.5, D-13.21).
- LGPD: participantes veem só nome curto e contagem de pagos; nunca telefone, comprovante ou CPF de outros; visitante sem conta vê só a contagem (D-14.7); organizador vê o telefone dos seus participantes, o co-organizador não (D-14.3).
- Segredos só nos secrets das Edge Functions e no Vault (D-11). Build recebe só URL e chave pública do Supabase por `--dart-define`. Nenhuma credencial em código ou `.env` versionado.
- Em 2026 só Web (D-12). Passe desligado por configuração (D-08); código do Passe fora do caminho crítico.
- Textos de interface em português do Brasil, frases curtas, sem emojis; seguir o canvas.
- TDD: teste primeiro em rateio, montagem, semente, selo, conferência e em toda RPC de transição.

## Estrutura do repositório

```
supabase/
  config.toml
  migrations/                 # NNNN_<assunto>.sql (NNNN = fase×100 + k)
  tests/database/             # pgTAP: <fase>_<assunto>.test.sql
  seed.sql                    # dados de desenvolvimento (concurso da Virada 2026, config padrão)
  functions/
    _shared/dominio/          # TS puro, sem I/O: montagem.ts, semente.ts, selo.ts, jcs.ts, conferencia.ts, rateio.ts, maior_resto.ts
    _shared/infra/            # cliente supabase de serviço, verificação de webhook, resposta http
    <nome-da-function>/index.ts
vetores/                      # vetores de ouro JSON compartilhados por Deno e Dart
app/                          # Flutter Web
  lib/
    main.dart, app.dart, rotas.dart
    nucleo/                   # tema (paleta 2026), supabase, erros, formatação de dinheiro e data
    dominio/verificacao/      # port Dart de jcs, selo e replay da surpresinha
    funcionalidades/<area>/   # dados/ (repositório que chama RPC), estado/ (providers), telas/ (widgets)
  test/                       # espelha lib/
.github/workflows/ci.yml      # supabase test db, deno test, flutter analyze/test, build web
```

Comandos padrão:
- Banco: `supabase db reset && supabase test db` (espera `All tests successful`).
- Domínio: `deno test supabase/functions/_shared/dominio` (espera `ok | N passed | 0 failed`).
- App: `cd app && flutter analyze && flutter test` (espera `No issues found!` e `All tests passed!`).

## Fases (ordem procedural)

Cada fase termina com algo que roda e tem testes verdes. Uma fase só começa quando as anteriores de que depende estão prontas. O arquivo de cada fase fica nesta pasta como `Fnn-<nome>.md`.

| Fase | Nome | Entrega | Depende de |
|---|---|---|---|
| F00 | Fundação | Monorepo, Supabase local, app Flutter Web vazio com tema e rotas, CI verde | — |
| F01 | Domínio puro | Módulo TS com maior resto, JCS, selo, semente/surpresinha, montagem, conferência, rateio + vetores de ouro | F00 |
| F02 | Banco base | Tabelas centrais, `config_loteria` + seed da Virada 2026, auditoria encadeada, helpers de RLS, `comando_idempotente` | F00 |
| F03 | Login e conta | OTP por telefone com captcha e limites, sessão longa, perfil, termos 18+ (X03), minha conta (X01), excluir conta (X04) | F02 |
| F04 | Criar e publicar bolão | `criar_bolao`, `editar_rascunho`, `simular_jogos`, `publicar_bolao` (congela config, compromisso da semente), combinados; telas A01–A06 e B01–B05 | F01, F03 |
| F05 | Convite e reserva | Link `/b/CODIGO`, prévia Open Graph (Edge), reserva, aceite, lista de espera, aprovação, cadastro manual, co-organizador mínimo; telas C01–C05 | F04 |
| F06 | Pagamentos (modo simples) | Pix copia e cola/QR com a chave do organizador, `informar_pagamento`, `conciliar_pagamentos_manuais`, expiração de reservas, troca de chave (até o fechamento, D06), desistência, transferência; telas D01–D06 | F05 |
| F07 | Números | Sugestões, ranking, surpresinha; telas de sugestão | F06 |
| F08 | Fechamento, montagem e selo | `fechar_bolao`, `montar_jogos`, `finalizar_conciliacao` (2 h), `selar_lista` manual e automático (pg_cron), zero jogos, cancelamento, devoluções X15, confirmar pagos X14; telas E01–E03 | F01, F07 |
| F09 | Registro na lotérica | Folha E04–E06, PDF da folha, `marcar_registro_jogo`, `concluir_registro`, X17 jogos não registrados, registro não declarado (alertas 31/12) | F08 |
| F10 | Fotos e evidência | Storage privado, `autorizar_upload`, hash + carimbo de tempo, F03, origem da captura, co-organizador fotografa, `cobrar_fotos_organizador` | F09 |
| F11 | Resultado e conferência | `buscar_resultado` (API), X09 manual com duas pessoas, `aplicar_resultado`, conferência de todos os jogos | F01, F10 |
| F12 | Rateio e prêmio | `calcular_rateio` (estimativa e líquido informado), `confirmar_rateio`, repasses, "Recebi", 5 dias, `encerrar_bolao`; telas G01–G06 | F11 |
| F13 | Transparência e verificação | F04 (caixa e histórico como seções), `/v/CODIGO`, `verificar_lista`, "Refaça o sorteio" em Dart | F01, F12 |
| F14 | Avisos | `notificacao`, lista de avisos, notificação do navegador, textos de WhatsApp, lembretes pg_cron, "adicionar à tela inicial" | F06 |
| F15 | Apoio e equipe | Denúncia X20, X06 mínima, RPCs de configuração e suspensão pelo SQL, X15 completa mínima, exportação por suporte | F02, F12 |
| F16 | AbacatePay (beta) | Conexão do organizador, cobrança, webhook idempotente, reconciliação | F06 |
| F17 | Lançamento | Projeto Supabase Pro (sa-east-1), deploy Web, domínio, teste de carga, ensaio do dia 30/12, checklist de confirmações externas | todas |

O caminho crítico para a Virada é F00→F13 + F14. F15 é necessário para a LGPD e as lojas no que a D-10 exige. F16 é beta e pode ficar fora do lançamento.

## Convenções para os arquivos de fase

- Cabeçalho curto da fase: objetivo, depende de, entrega, decisões que aplica (D-xx), telas.
- Tarefas `### Tarefa Fnn.k: <nome>` seguindo o formato da skill writing-plans: **Files**, **Interfaces** (Consumes/Produces com assinaturas exatas), passos com checkbox: teste que falha (código do teste com valores do spec), rodar e ver falhar, implementar (assinatura + regra), rodar e ver passar, commit.
- Nomes de RPC, tabela, campo, estado e evento: exatamente os do `01-backend.md` (catálogo §4, modelo §2). Não inventar nome se o 01 já tem um.
- Migrações: `supabase/migrations/NNNN_<assunto>.sql`, NNNN = fase×100 + k (ex.: `0204_auditoria.sql`).
- Uma tarefa = uma entrega testável que vira uma issue no Linear.
- Termine cada arquivo com "Critério de pronto da fase" (comandos e o que deve aparecer).

## Interfaces compartilhadas (nomes fixos para todas as fases)

**Banco (F02 cria; todas usam):**
- `public.travar_bolao(p_bolao_id uuid) returns public.bolao` — `select … for update`; erro `bolao_inexistente`.
- `public.exigir_papel(p_bolao_id uuid, p_papeis text[]) returns void` — papéis: `organizador`, `coorganizador`, `participante`, `equipe`; erro `sem_permissao`.
- `public.registrar_evento(p_bolao_id uuid, p_tipo text, p_ator uuid, p_dados jsonb) returns bigint` (seq) — único jeito de escrever em `evento_auditoria`.
- `public.config_vigente(p_bolao_id uuid) returns public.config_loteria` — versão congelada do bolão (ou a vigente, se rascunho).
- `public.executar_idempotente(p_chave text, p_escopo text) returns boolean` — `comando_idempotente`; true na primeira vez.
- Erros de RPC: `raise exception using errcode = 'P0001', message = '<codigo_snake>'`; o app traduz o código para texto.
- Funções `security definer` com `set search_path = ''` (reconciliação, item 2); tabelas com RLS ligado e sem acesso direto de escrita pelo cliente.

**Dono de cada tabela (quem cria a migração), seguindo o §2 do 01:**
F02 `perfil`, `config_loteria`, `concurso`, `bolao`, `bolao_papel`, `evento_auditoria`, `comando_idempotente` · F03 `documento_legal`, `aceite_conta`, `pedido_privacidade` · F04 `grupo`, `grupo_membro`, `combinado_versao`, `convite`, `chave_pix_historico` · F05 `participante`, `participante_privado`, `fila_entrada`, `reserva`, `cota`, `aceite_combinado`, `verificacao_cota` · F06 `pagamento`, `pagamento_cota`, `ajuste_cota` · F07 `sugestao` · F08 `fechamento`, `cota_elegivel`, `lista_jogos`, `jogo` · F09 `registro_jogo` · F10 `arquivo`, `carimbo_tempo`, `bilhete`, `bilhete_jogo` · F11 `resultado`, `resultado_confirmacao`, `conferencia_jogo` · F12 `rateio`, `premio_cota`, `premio_participante` · F14 `notificacao` · F15 `ocorrencia` · F16 `conexao_abacatepay`, `entrada_webhook`, `plano`, `compra`.

**Domínio TS (F01 cria em `supabase/functions/_shared/dominio/`; vetores em `vetores/`):**
- `maior_resto.ts`: `distribuirMaiorResto(totalCt: number, pesos: number[], desempate: number[]): number[]`
- `jcs.ts`: `canonicalizar(valor: unknown): string` (RFC 8785)
- `hash.ts`: `sha256Hex(texto: string | Uint8Array): Promise<string>`
- `semente.ts`: `compromissoSemente(bolaoId: string, sementeHex: string): Promise<string>` (= SHA-256 de `"semente-v1" | bolaoId | semente`); `gerarSurpresinha(sementeHex: string, contexto: string, quantidade: number, universo = 60, dezenas = 6): Promise<number[][]>`
- `montagem.ts`: `montarJogos(entrada: EntradaMontagem): ListaMontada` (tipos exportados no mesmo arquivo)
- `selo.ts`: `calcularSelo(lista: ListaParaSelo): Promise<{ versao: "v1"; canonico: string; hashHex: string; codigoPublico: string }>`
- `conferencia.ts`: `conferirJogo(dezenas: number[], sorteadas: number[]): { acertos: number; faixa: "sena" | "quina" | "quadra" | null }`; `conferirLista(jogos: JogoSelado[], sorteadas: number[]): ConferenciaLista`
- `rateio.ts`: `estimarRateio(brutoCt: number, aliquotaBp: number, cotas: CotaRateio[]): RateioCalculado`; `ratearLiquido(liquidoCt: number, cotas: CotaRateio[]): RateioCalculado`

**Onde roda cada cálculo:** as RPCs do banco fazem estado, trava e validação; o cálculo roda numa Edge Function de serviço que lê a entrada congelada por RPC, calcula com o domínio e grava por RPC. O banco confere o selo recomputando `digest(lista_canonica, 'sha256')` antes de aceitar. Funções de serviço: `processar_lista` (F08), `processar_resultado` (F11), `processar_rateio` (F12).

**App (F00 cria; todas usam):**
- `app/lib/nucleo/supabase.dart`: `final supabaseProvider = Provider<SupabaseClient>`; `Future<T> chamarRpc<T>(Ref ref, String nome, Map<String, dynamic> params, T Function(dynamic) converter)` que lança `ErroApp(codigo, mensagem)`.
- `app/lib/nucleo/erros.dart`: `class ErroApp implements Exception { final String codigo; final String mensagem; }` e `String mensagemDoCodigo(String codigo)`.
- `app/lib/nucleo/formatacao.dart`: `String formatarCentavos(int centavos)` → `R$ 1.234,56`; `String formatarDataHora(DateTime)` no fuso de São Paulo.
- `app/lib/nucleo/tema.dart`: `ThemeData temaCotaCerta()` com a paleta 2026 do canvas.
- `app/lib/rotas.dart`: `final rotasProvider = Provider<GoRouter>`; cada fase acrescenta suas rotas (lista em `02-frontend.md`).
- `app/lib/dominio/verificacao/`: `canonicalizar`, `sha256Hex`, `calcularSelo`, `gerarSurpresinha` em Dart, mesmos vetores.

## Reconciliação entre fases (2026-12-02, vale sobre os arquivos de fase)

Decidida pelo coordenador depois de ler os relatórios das sete fases. Onde um arquivo de fase divergir, vale esta lista.

**Ordem de execução (diferente da numeração):**
F00 → F01 → F02 → **F14.1** (`enfileirar_aviso`) → **F15.1–F15.2** (tabela `ocorrencia` e `abrir_ocorrencia_sistema`) → F03 → F04 (com a F06.2 do BR Code executada dentro da F04.8) → F05 → F06 → F07 → F08 → F09 → F10 → F14 (restante) → F11 → F12 → F13 → F15 (restante) → F16 → F17. Para lançar em 10/12 bastam F00–F10, F13 (sem resultado), F14 e o mínimo de F15/F17; F11 e F12 ficam prontos antes de 31/12.

**Nomes e esquemas:**
1. Papel do bolão: `coorganizador` (sem sublinhado), em todo lugar.
2. Funções `security definer` com `set search_path = ''` e todos os objetos qualificados (`public.`, `interno.`). Esquema `interno` para funções sem acesso do cliente.
3. Funções chamáveis pelo app levam o comentário `rpc:anon` ou `rpc:autenticado` (varredura de segurança da F02).
4. Cadeia de auditoria: `hash = sha256(hash_anterior || interno.evento_canonico(evento))`, como na F02; F13 verifica com a mesma fórmula.
5. Hash dos combinados: JCS (`interno.jcs`, da F02), não o texto do `jsonb`.
6. Interruptores de recurso ficam em `config_loteria.flags` (F02): `passe_ligado`, `abacatepay_beta`, `otp_whatsapp`. A F08 e a F16 usam `flags`, não `politicas_prazo.passe_ligado` nem `config_loteria.recursos`; `interno.recurso_ligado(p_bolao_id uuid, p_flag text) returns boolean` é criada na F02.
7. Equipe: a tabela `equipe_papel` (colunas `perfil_id`, `papel`, `ativo`, `db_role`, `concedido_por`, `revogado_em`, `motivo`) e o papel de banco `cota_equipe` são criados na **F02**; `interno.eh_equipe()` e `interno.exigir_papel_equipe(p_papel text)` também. F11 e F15 só usam. Operações da equipe pelo app passam por Edge que tira o operador do JWT e chama RPC `interno.*` com `p_operador_id`.
8. Conta apta: a F03 entrega `interno.conta_apta(p_perfil_id uuid) returns boolean` e `interno.exigir_conta_apta(p_perfil_id uuid) returns void`; F04 e F05 usam essas.
9. Suspensão: a F02 cria o gancho `interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid) returns void` vazio; F04, F05 e F06 já o chamam nas RPCs de criar, publicar, reservar e entrar na fila; a F15 só substitui o corpo do gancho (não reescreve as RPCs).
10. Avisos: toda fase usa `interno.enfileirar_aviso(...)` e `interno.enfileirar_aviso_membros(...)` da F14.1; ninguém insere direto em `notificacao`.
11. Dono de tabelas acrescentado: F14 `dispositivo_push`, `modelo_aviso`; F06 `ciencia_chave_pix`; F05 `interno.limite_tentativa`; F15 `auditoria_equipe`, `ocorrencia_privado`, `ocorrencia_decisao`, `suspensao`, `config_proposta`, `pedido_privacidade_fase`.
12. Telas: A01–A05 na F03; A06 na F04; B04 na F16; B06 na F04.
13. Testes de banco: apoio comum no esquema `testes` (F02, arquivo `supabase/tests/database/F02_00_apoio.test.sql`); cenários de cada fase em `supabase/tests/database/_apoio/<fase>_cenarios.psql`, incluídos com `\ir`.
14. Migrações: `supabase/migrations/NNNN_<assunto>.sql`, com NNNN = fase×100 + k (ex.: `0204_auditoria.sql`, `1401_avisos.sql`).

**Arquitetura (ajusta o texto acima):**
15. O selo é calculado **dentro do banco** em `selar_lista` (serializador `interno.canonico_lista_v1` + `digest`), na mesma transação do estado e do evento; um pgTAP obriga o vetor `C028-3EBE`. TS e Dart verificam pelo mesmo vetor. A montagem continua na Edge `processar_lista`, assíncrona via pg_net, com o job `repedir_montagens`.
16. `montarJogos` retorna `Promise<ListaMontada>`.
17. ~~O sorteio da Mega da Virada 2026 é em **31/12/2026** (o horário e o número do concurso são confirmados na F17; até lá, 31/12 20:00 e número 0 no seed de desenvolvimento). Nunca 01/01.~~ Substituído pela D-18: o concurso 3100 é sorteado em **01/01/2027**.

**Regras de produto escolhidas pelos planos (valem; o Gava pode revisar):**
18. Formatos: `equilibrado` = metade do orçamento em jogos de 8 (ou 7, se não couber) e o resto em jogos de 6; `concentrado` = três quartos em um jogo de cada tamanho, do maior até 7, e o resto em jogos de 6. Sobra menor que um jogo não entra.
19. No modo manual, a sobra do orçamento é completada com surpresinha.
20. Ranking: um voto por participante por dezena, sem peso por cota; desempate pela chave `ranking-desempate-v1` com a semente.
21. IR estimado: trunca os centavos.
22. Reserva com "Já paguei" não vence antes do fechamento. Desistência depois do fechamento é recusada (`desistencia_apos_fechamento`). Transferência de cota ignora o limite máximo por pessoa.
23. Encerrar sem "Recebi": `politicas_prazo.encerrar_sem_recebi_dias` = 15. Atraso do rateio nunca confirmado: avisos a partir de 5 dias.
24. Limites iniciais: `total_cotas_max` 100, `cota_min_ct` 100, `dezenas_max` 15, `participantes_max` 50.
25. Hospedagem da Web: Cloudflare Pages com Pages Functions para `/b` e `/v`; painel da equipe em `equipe.cotacerta.app` atrás do Cloudflare Access (proposta; confirmar com o Gava).
26. Repositório: https://github.com/V-G-Devs/cota-certa (privado, já existe); a CI da F00 usa ele.

**Ajustes da segunda rodada (depois do alinhamento):**
27. Horários de 31/12 vêm da configuração do concurso, com estes padrões até a confirmação na F17: apostas encerram 31/12 17:00 (`encerra_apostas_em`); aviso de registro pendente desde 31/12 12:00 (`aviso_registro_desde`); alerta à equipe 31/12 15:00 (`alerta_equipe_registro`); limite do registro = `encerra_apostas_em` (`limite_registro`); fotos aceitas como "antes do sorteio" até `sorteio_previsto_em` (31/12 20:00). Os documentos que dizem "22h de 31/12" passam a ler "no limite configurado" (D-15).
28. Chave de equipe: `interno.exigir_papel_equipe` existe nas formas `(p_papel text)` (pela sessão) e `(p_operador_id uuid, p_papel text)` (pelo painel). `equipe_papel.papel` aceita `resultado`, `moderacao`, `configuracao`, `privacidade`, `suporte`.
29. `interno.recurso_ligado(p_bolao_id uuid, p_flag text)` aceita `p_bolao_id` nulo (lê a configuração vigente).
30. `ocorrencia.tipo` inclui pelo menos `denuncia`, `registro_nao_declarado`, `alerta_montado`, `resultado_equipe`, `pagamento_divergente`.
31. A F02 semeia em `politicas_prazo` também `prazo_repasse_dias` (5), `encerrar_sem_recebi_dias` (15), `limite_registro`, `aviso_registro_desde`, `alerta_equipe_registro`.
32. Entrada canônica do fechamento: `interno.canonico_entrada_v1` usa o ranking como `[[dezena, votos]]` sem a semente; a F01 (`calcularEntradaHash`) e seu vetor seguem esse formato.
33. Chave Pix aceita CPF, CNPJ, e-mail, telefone e aleatória; a F04 normaliza todas.
34. O original da foto do bilhete é visível ao organizador e ao co-organizador (D-13.7); participantes veem a versão com o código borrado.
35. Arquivos de teste e cenários sempre com a fase em maiúsculas (`F12_…`, `_apoio/F12_cenarios.psql`).

## Issues no Linear

Projeto P-PGX-3 (organização PGX, time Jurodoc): 185 issues, uma por tarefa (as seis últimas da F16 viraram uma issue com checklist). Dentro de cada fase, cada issue é bloqueada pela anterior; entre fases, a primeira issue de cada fase é bloqueada pela última da fase anterior na ordem de execução da reconciliação. Mapas: `linear-F00-F05.md`, `linear-F06-F11.md`, `linear-F12-F17.md`.
