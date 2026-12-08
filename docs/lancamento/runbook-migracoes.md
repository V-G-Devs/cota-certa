# F17.2 — Migrações, bootstrap e fumaça (PGX-222)

## Situação e decisões

Entrega de repositório; **ensaio e produção não foram acessados**. Responsável pelos
passos externos: Gava. Nenhuma evidência de execução remota é presumida.

- `PENDENTE_CAIXA_F17_11`: confirmar número do concurso, horário do sorteio em
  **01/01/2027** (D-18) e encerramento das apostas na fonte oficial da CAIXA. Registrar
  URL pública e data da consulta no checklist F17.11. Os parâmetros do seed são
  obrigatórios; sem confirmação ele falha. **9999 é apenas fixture local**.
- A migração `0206_seed_virada_2026.sql` já cria a configuração publicada v1.
  O seed reaproveita e verifica essa configuração, sem UPDATE direto, sem desligar
  triggers e sem substituir versões congeladas (D-13.10 e D-13.17).
  Atualiza somente o concurso provisório 0, em transação, antes de existir bolão.
  Repetição com os mesmos parâmetros é segura; calendário diferente ou concurso
  já utilizado é recusado. Alterações posteriores exigem migração revisada para
  o calendário e RPCs de configuração da F15.
- A migração `1700_rls_sem_execute_interno.sql` move `tem_papel` para `public`,
  preservando o OID usado pelas policies existentes. Mantém um wrapper interno
  para as RPCs, revogando o EXECUTE dos clientes. Isso elimina a exceção de
  privilégios da F02 sem quebrar RLS. **Novas policies devem usar
  `public.tem_papel`**, nunca o wrapper interno. Os testes F02 foram atualizados
  para o contrato mais restritivo da F17; há integração pgTAP própria na F17.
- `public.plano` e `public.compra` existem desde a F16.1 (`1801_beta_e_passe.sql`), mas o
  Passe fica desligado por `interno.recurso_ligado(null, 'passe_ligado')` e pela flag
  explícita. A fumaça falha (`fumaca_plano`) se `compra` não existir ou tiver qualquer
  linha. As migrações da F16 usam a numeração 18xx porque entram depois das 17xx já
  aplicadas.
- Jobs exigidos são os 19 agendamentos presentes nas migrações F03–F14 mais o
  `alerta_saude` (F17.7, a cada 5 min) e o `reconciliar_cobrancas` (F16.9, a cada
  2 min), incluindo estado ativo, frequência e banco atual. O `reconciliar_cobrancas`
  roda sempre, mas só chama a Edge com `abacatepay_beta` ligado e trabalho pendente.
  Isso não prova execução
  bem-sucedida dos jobs, secrets do Vault ou saúde das Edge Functions.
- Painel de saúde (F17.7, `1701_saude_operacao.sql`): `scripts/lancamento/saude.sh
  [service]` imprime `interno.saude_operacao()` e sai com 1 se `ok = false`.
  `webhooks_erro` e `webhooks_quarentena` leem `entrada_webhook` (F16.6,
  `1806_entrada_webhook.sql`); numa base sem a F16 contam 0 (detecção por `to_regclass`).
  Jobs de minuto (5 min de tolerância) e `*/N` (max(5, 2N) min, inclusive o próprio
  `alerta_saude`) acusam atraso mesmo desativados ou sem histórico, quando há
  evidência de agendador vivo; `cron_inativos` lista todo job desativado. Job
  recém-agendado tem carência a partir de quando foi visto (`interno.cron_job_visto`,
  gravada na migração e a cada rodada do `alerta_saude`), então o deploy não gera
  falso alarme; execução em andamento recente não acusa o próprio job.
  `avisos_atrasados` também acusa, por desenho, aviso com push em retentativa longa
  (backoff 1/5/15/60 min) cuja data-alvo passou de 1 h.
- Corrigida a contradição do passo 1 do plano: seed de desenvolvimento **deve
  falhar**, pois concurso 0 não serve para lançamento.
- Os limites iniciais são 100 cotas, 50 participantes, cota mínima 100 centavos e
  15 dezenas. Redução para 50 cotas depende da F17.8/L-53 e de nova configuração
  auditada; não existe bypass silencioso na fumaça.
- A fumaça vale para a v1 do seed e para versões novas publicadas pela F15. Ela
  confere a configuração **vigente** e recusa:
  - uma versão publicada depois da vigente (agendada): `fumaca_config: versao agendada`;
  - um histórico fora do contrato, isto é, v1 que não é o bootstrap, lacuna de
    versão ou v2+ sem proposta publicada: `fumaca_historico`;
  - um concurso que aponta para uma versão inexistente ou posterior à vigente.
- O teto de participantes (L-53) entra por `-v teto_participantes=50|100`. O padrão
  é 50, e qualquer outro valor falha em `fumaca_limites`.

## Preparação externa — pendências do Gava

1. Concluir F17.1: projetos Supabase de ensaio e produção, acesso e cobrança.
2. Disponibilizar PostgreSQL (`psql`, `pg_dump`), Supabase CLI **3.5.0**, `age` e
   uma conexão de operador com leitura de `cron.job` e privilégios de migração.
   CLI 3.x usa **`supabase/config.jsonc`**; nunca criar `config.toml`.
3. Configurar serviços libpq `cota-certa-ensaio` e `cota-certa` e senhas em
   `PGPASSFILE` fora do repositório, com permissões restritas. Não colocar senha
   em URL, argumento, histórico, arquivo versionado ou log. Injetar credenciais
   do CLI pelo Infisical pessoal conforme D-17/manual.
4. Confirmar calendário na F17.11. Se os horários oficiais diferirem dos padrões
   (sorteio 20h provisório; apostas/registro 17h), revisar configuração e testes
   antes de rodar. O seed não altera a configuração publicada para contornar isso.
5. Validar backup e restauração conforme F17.9. Não liberar produção apenas
   porque `FUMACA OK` apareceu.
6. Vigia externo do painel de saúde (F17.7): o job `alerta_saude` roda dentro do
   próprio pg_cron, então não acusa se o agendador ou o banco inteiro pararem.
   Na noite de 30/12 (e no dia 31/12) rodar `scripts/lancamento/saude.sh cota-certa`
   de fora do Supabase a cada 5 min (cron da máquina pessoal ou CI com service
   libpq e pgpass fora do repositório) e tratar código 1 ou 2 como alerta. Pendente.

## Aplicar — primeiro ensaio, depois produção

Comandos Bash, a partir da raiz. Rodar somente a revisão aprovada das migrações.
Definir os valores públicos confirmados (não usar literalmente os marcadores):

```bash
export REF='REF_DO_PROJETO'
export SERVICE='cota-certa-ensaio' # segunda execução: cota-certa
export NUMERO_CONCURSO='NUMERO_CONFIRMADO_CAIXA'
export SORTEIO_PREVISTO_EM='INSTANTE_ISO_CONFIRMADO_COM_FUSO'
export ORIGEM_CALENDARIO='URL_PUBLICA_CAIXA e data da consulta'
export BACKUP_DIR="$HOME/cota-certa-backups" # fora do repositório
export BACKUP_AGE_RECIPIENT='DESTINATARIO_PUBLICO_AGE'
export AGE_IDENTITY_FILE='CAMINHO_FORA_DO_REPO'
(
set -euo pipefail
umask 077
mkdir -p "$BACKUP_DIR"
ARQUIVO="$BACKUP_DIR/$SERVICE-$(date -u +%Y%m%dT%H%M%SZ).dump.age"
pg_dump "service=$SERVICE" -Fc --schema=public --schema=interno \
  | age -r "$BACKUP_AGE_RECIPIENT" -o "$ARQUIVO"
# Inspeção sem dump aberto no disco; chave privada fica fora do repositório.
age -d -i "$AGE_IDENTITY_FILE" "$ARQUIVO" | pg_restore --list >/dev/null
supabase link --project-ref "$REF"
supabase db push --remote="$REF" --yes
# SOMENTE no bootstrap; não incluir seed.sql de desenvolvimento no deploy.
psql -X "service=$SERVICE" -v ON_ERROR_STOP=1 \
  -v numero_concurso="$NUMERO_CONCURSO" \
  -v sorteio_previsto_em="$SORTEIO_PREVISTO_EM" \
  -v origem_calendario="$ORIGEM_CALENDARIO" -f supabase/seed_producao.sql
psql -X "service=$SERVICE" -v ON_ERROR_STOP=1 -f scripts/lancamento/fumaca.sql
)
```

O subshell limita `set -euo pipefail` e `umask` ao bloco, inclusive ao colar em
terminal interativo. Não prosseguir se qualquer comando falhar. O seed aborta sua transação se a
fumaça falhar; migrações previamente aplicadas não são desfeitas. Corrigir para
frente; restauração requer o procedimento da F17.9. O dump acima cobre os esquemas
da aplicação, não substitui backup completo de Auth, Storage e Vault.

Evidência exigida em cada ambiente (ainda **pendente**, Gava): data, revisão git,
versões das ferramentas, identificação do ambiente e saída sem segredos:

```bash
psql service=cota-certa-ensaio -v ON_ERROR_STOP=1 -f scripts/lancamento/fumaca.sql
psql service=cota-certa -v ON_ERROR_STOP=1 -f scripts/lancamento/fumaca.sql
```

Esperado: código 0 e `FUMACA OK` em ambos. A fumaça é somente leitura. Verifica
privilégios efetivos de todas as funções `interno.*` (inclusive grants via PUBLIC
ou herança) e RLS em tabelas comuns e particionadas de `public`.

## Prova local reproduzível

**Destrutivo somente para o banco local descartável**: o teste faz reset antes
e depois. Não aceita destino remoto. Configurar pgpass local fora do repositório.

```bash
supabase start
bash -n scripts/testes/lancamento_fumaca_test.sh
bash scripts/testes/f17_pre_requisitos_test.sh
COTA_F17_LOCAL=1 bash scripts/testes/lancamento_fumaca_test.sh
supabase test db supabase/tests/database/F02_papeis.test.sql supabase/tests/database/F02_zz_varredura_seguranca.test.sql supabase/tests/database/F02_fumaca.test.sql supabase/tests/database/F10_storage_politicas.test.sql supabase/tests/database/F17_privilegios_rls.test.sql
supabase db lint --level error
bash scripts/portao-verde.sh
```

O teste primeiro exige erro `fumaca_concurso` com o concurso 0; exige rejeição do
seed sem parâmetros; aplica seed com fixture 9999; repete o seed; exige
`FUMACA OK`; injeta regressões de calendário, flags, prazos, limites, RLS e grants
(incluindo PUBLIC), jobs ausentes/inativos. Cada mutação é revertida ao encerrar
a conexão. Também exige rollback do seed quando a fumaça detecta job inativo e
recusa de calendário divergente. O reset final remove o calendário fictício e
precisa passar antes de `TESTES F17 OK`.

O teste de bootstrap roda **à parte** do portão verde: ele reseta o banco e
instala temporariamente o calendário fictício. Executar ambos, na ordem acima.

### Decisão F02/F17: RPC de papéis exposta intencionalmente

`public.tem_papel(uuid, text[])` fica intencionalmente acessível por
`/rest/v1/rpc/tem_papel` a `authenticated` (não a `anon` nem via grant a PUBLIC).
A migração 1700 preserva OID e dependências das policies, incluindo Storage,
para retirar todo EXECUTE de clientes no esquema `interno` sem quebrar RLS.
O contrato público retorna somente um booleano sobre os papéis do próprio
chamador, identificado por `auth.uid()`; não recebe identidade de outro usuário
nem devolve membros do bolão. A regra de equipe continua usando `interno.eh_equipe()`.
Mantém `SECURITY DEFINER` e `search_path = ''`; o wrapper interno serve apenas
à compatibilidade das RPCs privilegiadas. Novas policies usam `public.tem_papel`.
Os cenários de organizador, participante, terceiro, anônimo e Storage estão em
`F17_privilegios_rls.test.sql`; sua execução ainda depende do ambiente local.

### Evidência desta implementação

Rodada 2, 04/12/2026, branch `f17-lancamento`, revisão base
`c6d3ef42ff722b5776be12e3b9e3f4db4eba11f8` e alterações locais da PGX-222.

- A revisão Opus 5.5 relatou que o fluxo completo passou em uma cópia após
  substituir DML direto em `cron.job` por `cron.alter_job`/`cron.unschedule`.
  As quatro substituições foram aplicadas aqui. O relato não informa hash nem
  saída de lint/pgTAP; não é evidência de execução desta árvore local.
- TDD da guarda estática em `f17_pre_requisitos_test.sh`: vermelho (código 1,
  quatro acessos diretos detectados), depois verde (código 0,
  `PRE-REQUISITOS F17 OK`). Complementa, mas não substitui, a integração SQL.
- `bash -n` nos três scripts e `git diff --check`: código 0.
- Integração local tentou executar, mas parou em `FALHA: psql indisponivel`.
  `supabase db lint`, `supabase test db` e o portão verde foram tentados e
  bloqueados por permissão de escrita da telemetria do CLI. O acesso ao daemon
  Docker também foi negado. Não houve `TESTES F17 OK` nem PASS SQL nesta sessão.

Pendência do Gava: em sessão com Docker acessível, CLI autorizado e `psql` no
PATH (pgpass fora do repositório), executar os comandos abaixo e registrar
revisão/data e resultados reais antes de considerar a validação concluída:

```bash
git rev-parse HEAD
supabase start
bash scripts/testes/f17_pre_requisitos_test.sh
COTA_F17_LOCAL=1 bash scripts/testes/lancamento_fumaca_test.sh
supabase db lint
supabase test db
bash scripts/portao-verde.sh
```

Esperados, ainda não comprovados nesta sessão: `TESTES F17 OK`, lint limpo,
pgTAP PASS e `PORTAO VERDE`.

A fumaça já aceita novas configurações. O teste publica uma v2 real pelo fluxo
de dois operadores da F15 com o teto de 100 e cobre os casos de recusa.

O staging foi tentado, mas `.git/index.lock` recebeu `Permission denied`;
nenhum commit novo foi criado. Após a validação, Gava deve executar na mesma
branch (sem push nem PR):

```bash
git add docs/lancamento/ docs/superpowers/plans/2026-12-02-cota-certa/F17-lancamento.md scripts/portao-verde.sh scripts/lancamento/ scripts/testes/f17_pre_requisitos_test.sh scripts/testes/lancamento_fumaca_test.sh supabase/migrations/1700_rls_sem_execute_interno.sql supabase/seed_producao.sql supabase/tests/database/F02_papeis.test.sql supabase/tests/database/F02_zz_varredura_seguranca.test.sql supabase/tests/database/F17_privilegios_rls.test.sql
git commit -m 'fix(f17): corrige revisao de migracoes e fumaca (PGX-222)' -m 'Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>'
```

Ensaio e produção seguem pendentes nos comandos de aplicação acima. DNS,
secrets reais, carga k6 e celulares permanecem nas tarefas externas da F17;
não foram executados aqui.
