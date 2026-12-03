# CI/CD com GitHub Actions para o Cota Certa (Supabase + Flutter Web + Cloudflare Pages + Deno)

Pesquisa feita em 2026-12-02. Fontes primárias citadas inline; a lista completa está na seção 6.
Onde algo não foi confirmado em fonte primária, está marcado com **[incerto]**.

---

## 1. Resumo

1. **Bloqueio que vem antes de tudo:** o repositório `V-G-Devs/cota-certa` é **privado** e a organização está no plano **GitHub Free**. Conferido pela API em 2026-12-02: `GET /orgs/V-G-Devs` devolve `plan: free`, e `GET .../branches/main/protection` devolve 403 ("Upgrade to GitHub Pro or make this repository public"). No plano Free, **Environments (revisores obrigatórios, segredos por ambiente), branch protection, rulesets e merge queue não estão disponíveis em repositório privado** ([GitHub, environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments); [GitHub, rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets)). Sem resolver isso, o portão de aprovação para produção fica só na convenção.
2. **CI em PR (`ci.yml`)** com três jobs paralelos e filtrados por caminho: `banco` (`supabase db start` → `db lint` → `test db`), `dominio` (`deno fmt/lint/test`) e `app` (`flutter analyze/test/build web`). Usar `concurrency` com `cancel-in-progress` e um job final `ci-ok` como único status check obrigatório.
3. **Segurança das migrações no PR:** `supabase db push --dry-run --remote` contra o **ensaio**, para listar o que seria aplicado, mais `supabase migration list --remote`.
4. **Push em `main` → ensaio (`deploy-ensaio.yml`):** `db push --yes --remote` → `functions deploy --yes` → `wrangler pages deploy` no projeto Pages do ensaio → smoke tests.
5. **Produção (`deploy-producao.yml`):** disparado por tag `v*` ou `workflow_dispatch` e protegido por `environment: producao` com revisor obrigatório (exige plano Team ou repositório público). Ordem: dump do banco antes → `db push` → functions → Pages → smoke → rollback automático **só do Pages**. O banco se corrige para frente.
6. **Sem migração "down" no Supabase:** o padrão é expand–contract, migração corretiva para frente, dump antes do push e, em último caso, backup diário ou PITR.
7. **Branching do Supabase** (preview por PR, cerca de US$ 0,01344/h em Micro) não substitui o ensaio separado que já existe. Pode entrar depois só para PRs com migração arriscada.
8. **Agendados:** smoke noturno de produção, dump diário (para storage privado, **nunca** commitado), detecção de drift com `db diff` e Dependabot para `github-actions`, `pub` e `deno` (o Deno é suportado desde jun/2026).
9. **Hardening:** actions fixadas por SHA, `permissions: contents: read` por padrão, nunca usar `pull_request_target`, segredos só nos jobs de deploy. Não há OIDC para Supabase nem para Cloudflare **[incerto: não encontrei suporte]**, então os tokens devem ser de escopo mínimo e rotacionados.
10. **Ajuste urgente no `ci.yml` atual:** usar `supabase/setup-cli@v3`, porque a v1 só recebe correções de compatibilidade ([setup-cli](https://github.com/supabase/setup-cli)). Lembrar também que a CLI 3.x **mira o stack local por padrão**, então todo comando contra o projeto hospedado precisa de `--remote` e `--yes` ([migrar para v3](https://supabase.com/docs/guides/local-development/cli/migrating-to-v3)).

---

## 2. Tópicos

### 2.1 CI em pull requests

**Recomendação de estrutura**

- **Gatilhos:** `pull_request` em `main` e `push` em `main`. O `ci.yml` atual roda em `push` de qualquer branch **e** em `pull_request`, o que duplica as execuções em todo PR; restringir o `push` a `main`. Incluir `merge_group` só se um dia a merge queue for habilitada; ela exige esse evento ([GitHub, merge queue](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue)).
- **Filtros de caminho por job:** `on.pull_request.paths` vale para o workflow inteiro. Se um job obrigatório for pulado pelo filtro, o check fica "pending" para sempre. Por isso o padrão comum é um job `mudancas` com `dorny/paths-filter` (ou `git diff` puro) que define saídas `banco`, `dominio`, `app` e `pages`, e os demais jobs usam `if: needs.mudancas.outputs.banco == 'true'`. Um job agregador `ci-ok` (`if: always()`) falha se algum `needs` falhar e passa se foi pulado. Esse `ci-ok` é o único check obrigatório. **[incerto: padrão da comunidade, não documentação oficial; `dorny/paths-filter` é action de terceiro e precisa ser fixada por SHA]**
- **Concorrência:** `group: ci-${{ github.workflow }}-${{ github.head_ref || github.run_id }}` com `cancel-in-progress: true`. Esse é exatamente o exemplo da documentação: em eventos sem `head_ref`, cai no `run_id`, que é único por execução ([GitHub, concurrency](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency)). Nos workflows de deploy, o contrário vale: `cancel-in-progress: false`, para nunca interromper uma migração no meio. Por padrão só cabe 1 execução "pending" por grupo, e a nova substitui a anterior. Existe a opção `queue: max` (até 100 pendentes, em ordem FIFO), que não pode ser combinada com `cancel-in-progress: true` ([mesma fonte](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency)).
- **Cache:**
  - Flutter: `subosito/flutter-action@v2` com `cache: true` (SDK) e `pub-cache` (dependências). Fixar a versão com `flutter-version-file: app/pubspec.yaml`, o que exige `environment.flutter: <versão exata>` no pubspec; faixa não funciona ([flutter-action](https://github.com/subosito/flutter-action)). O `ci.yml` atual usa `channel: stable` sem versão, então o build pode mudar sozinho a cada release do Flutter.
  - Deno: `denoland/setup-deno@v2` com `cache: true`. A chave padrão usa `hashFiles('**/deno.lock')`. Fixar a versão com `deno-version-file: .dvmrc` ou com versão exata em vez de `v2.x` ([setup-deno](https://github.com/denoland/setup-deno)).
  - Imagens Docker do Supabase: não há cache oficial. `supabase db start` sobe **só o Postgres**, mais leve que `supabase start`, e basta para `supabase test db`. Os exemplos oficiais e reais usam um ou outro: o `supabase-action-example` usa `db start` ([ci.yaml](https://github.com/supabase/supabase-action-example/blob/main/.github/workflows/ci.yaml)) e o `supabase/dbdev` usa `supabase start` ([pgTAP.yaml](https://github.com/supabase/dbdev/blob/master/.github/workflows/pgTAP.yaml)). Fazer cache de imagem com `docker save/load` normalmente não compensa frente ao pull **[opinião, não medida]**.
- **Banco no CI:** `supabase db start` aplica as migrações e o seed num banco vazio. Depois vêm `supabase db lint --fail-on error` (flags `--level`, `--fail-on none|warning|error`, `-s schema`) e `supabase test db` ([CLI reference](https://supabase.com/docs/reference/cli/supabase-db-push)). Os testes pgTAP ficam em `supabase/tests/database/*.sql` ([testing](https://supabase.com/docs/guides/database/testing)). O exemplo oficial também roda `supabase db diff --strict-coverage`, que só vale com o motor `pg-delta` ([managing environments](https://supabase.com/docs/guides/deployment/managing-environments)), e verifica se os tipos gerados estão commitados ([setup-cli](https://github.com/supabase/setup-cli)). No Cota Certa os tipos TS só importam se as Edge Functions os usarem.
- **Fixar a versão da CLI:** `supabase/setup-cli@v3` com `version: 3.5.0` (exata). Sem `version`, a action lê a versão do lockfile npm ou usa `latest` ([setup-cli](https://github.com/supabase/setup-cli)). Os exemplos oficiais usam `version: latest`; não seguir isso aqui, porque a v3 da CLI (lançada em 2026-11-02) quebrou CIs ao virar "local por padrão" ([changelog CLI v3](https://supabase.com/changelog/supabase-cli-v3)).
- **Checks obrigatórios, proteção de branch e merge queue:** com Free em repositório privado, **nenhum dos três está disponível** (ver Resumo, item 1). As opções estão na seção 5.

### 2.2 Segurança das migrações

- **No PR:**
  - `supabase db push --dry-run --remote=<ref-ensaio>` imprime as migrações que seriam aplicadas sem aplicá-las ([CLI](https://supabase.com/docs/reference/cli/supabase-db-push)). Esse é o job `dryrun` do exemplo oficial, que escolhe o projeto pela `base_ref` ([supabase-action-example ci.yaml](https://github.com/supabase/supabase-action-example/blob/main/.github/workflows/ci.yaml)).
  - `supabase migration list --remote=<ref>` lista lado a lado os arquivos locais e o histórico remoto. "Only the timestamps are compared" ([CLI](https://supabase.com/docs/reference/cli/supabase-db-push)).
  - Isso exige segredos do ensaio no job de PR. Para um time de duas pessoas sem forks é aceitável; PRs vindos de fork não recebem segredos (seção 2.6).
- **Drift (alguém mexeu pelo painel):** num job agendado, rodar `supabase db diff` contra o projeto remoto e falhar se a saída não vier vazia. **[incerto: confirmar as flags de `db diff` na v3, que não foram confirmadas na referência lida]** Complemento: `migration list --remote` mostra versões aplicadas no remoto que não existem no repositório.
- **Antes de aplicar em produção:** gerar um `supabase db dump` (roles, schema e data) como artefato privado com retenção curta, ou num bucket privado. O guia oficial de backup por Actions usa `--role-only`, schema e `--data-only --use-copy` ([backups com Actions](https://supabase.com/docs/guides/deployment/ci/backups)). Atenção: os runners do GitHub só têm IPv4, então é preciso usar a connection string do **Session pooler** ([mesma fonte](https://supabase.com/docs/guides/deployment/ci/backups)).
- **Rollback:** o Supabase não tem migração "down" (os comandos `migration` não têm `down` para remoto; `migration repair --status reverted` **só mexe no histórico**, não desfaz SQL, conforme a [CLI](https://supabase.com/docs/reference/cli/supabase-db-push)). Na prática:
  1. **Expand–contract.** Uma migração só adiciona (coluna, função ou tabela nova, nada é removido). O app e as functions novas passam a usar o novo. Numa release seguinte, outra migração remove o antigo. Assim o deploy do código pode ser revertido sem mexer no banco.
  2. **Correção para frente.** Escrever uma nova migração que corrige; é o caminho normal.
  3. **Restauração.** O Pro tem 7 dias de backups diários. O PITR custa à parte (7 dias ≈ US$ 100/mês) e, quando ativado, **substitui** os backups diários. A restauração deixa o projeto **fora do ar** e não inclui objetos do Storage ([backups](https://supabase.com/docs/guides/platform/backups)). Para um bolão perto do sorteio, restaurar é o último recurso.
- **pg_cron e Vault nas migrações:** os jobs do `pg_cron` criados por migração também rodam no ensaio. A URL e a chave que o cron usa para chamar as Edge Functions devem vir do Vault de cada projeto, nunca de literal na migração. O `db push` tem a flag `--skip-vault` ("skips updating vault secrets from the config file"), o que indica que segredos do Vault podem ser declarados no `config.toml` e enviados no push ([CLI](https://supabase.com/docs/reference/cli/supabase-db-push)). **[incerto: formato exato da seção de vault no config.toml; conferir antes de usar]**
- **Branching do Supabase × ensaio separado:**

| | Branching (preview por PR) | Projeto separado (`cota-certa-ensaio`) |
|---|---|---|
| Como nasce | Integração GitHub: schema a partir das migrações do repositório. Branches *preview* somem ao fechar o PR; *persistentes* ficam ([branching](https://supabase.com/docs/guides/deployment/branching)) | Criado uma vez, recebe `db push` do CI |
| Dados | Vazio por padrão, com seed opcional | Dados de ensaio que se acumulam (bom para teste manual) |
| Functions e segredos | Functions implantadas; segredos de Auth começam como placeholder ([branching](https://supabase.com/docs/guides/deployment/branching)) | Configuração completa e estável |
| Custo | Sem taxa fixa; Micro a partir de US$ 0,01344/h por branch, fora do Spend Cap, e os créditos de compute não abatem ([uso de branching](https://supabase.com/docs/guides/platform/manage-your-usage/branching)) | Um projeto Pro a mais com compute contínuo (já decidido) |
| Ponto fraco | Duas fontes de verdade de deploy (a integração GitHub do Supabase **e** o Actions). O merge dispara o próprio fluxo de deploy do Supabase | Uma migração de PR só é testada no remoto depois do merge (o dry-run cobre parte) |

  **Recomendação:** manter só o ensaio separado e **não** ligar a integração GitHub do Supabase no projeto de produção, para não ter dois caminhos de deploy concorrentes. Branching fica como opção futura.

### 2.3 Pipeline de deploy

**Fluxo recomendado**

```
PR ──► ci.yml (testes locais + dry-run no ensaio)
merge em main ──► deploy-ensaio.yml
   db push (ensaio) → functions deploy (ensaio) → build web (dart-define do ensaio)
   → wrangler pages deploy (projeto Pages do ensaio) → smoke (ensaio)
tag vX.Y.Z ou workflow_dispatch ──► deploy-producao.yml  [environment: producao, revisor obrigatório]
   dump prévio → db push (prod) → functions deploy (prod) → build web (prod)
   → wrangler pages deploy (produção) → smoke (prod) → falhou? rollback do Pages + alerta
```

- **Supabase em CI, CLI v3:** `supabase db push --yes --remote="$REF"`, `supabase functions deploy --yes --remote="$REF"` e `supabase secrets set --env-file … --yes` ([migrar para v3](https://supabase.com/docs/guides/local-development/cli/migrating-to-v3)). `--remote=<ref>` dispensa o `link`. Usar sempre `=`. Cuidado documentado: se o job subiu um stack local, um `db push` **sem** `--remote` "succeeds against that stack and never touches your project" ([mesma fonte](https://supabase.com/docs/guides/local-development/cli/migrating-to-v3)). Por isso o deploy **não** deve rodar no mesmo job que roda `db start`. O exemplo real `inabagumi/shinju-date` separa `test` e `db push` em dois jobs, usa `concurrency` sem cancelamento e `db push --remote --yes` ([supabase-db-push.yml](https://github.com/inabagumi/shinju-date/blob/main/.github/workflows/supabase-db-push.yml)).
- **Senha do banco:** com token de acesso, a CLI v3 consegue "create a temporary login role" e dispensa a senha. Num diretório ligado a um projeto, `SUPABASE_DB_PASSWORD` não é mais enviada a outro projeto ([migrar para v3](https://supabase.com/docs/guides/local-development/cli/migrating-to-v3)). **[incerto: confirmar num teste se `db push --remote=<ref>` com só `SUPABASE_ACCESS_TOKEN` funciona; se funcionar, dá para eliminar `SUPABASE_DB_PASSWORD` dos segredos]**
- **Configuração por função:** `verify_jwt = false` (necessário para os webhooks Pix e as rotas públicas) fica em `supabase/config.toml`, e não em flag de deploy, para valer igual em todos os ambientes ([deploy de functions](https://supabase.com/docs/guides/functions/deploy)).
- **Segredos das Edge Functions** (chave AbacatePay etc.): definir uma vez por ambiente com `supabase secrets set` (manual ou por um workflow `workflow_dispatch` específico), e não a cada deploy, para não espalhar segredos de terceiros pelo GitHub.
- **Cloudflare Pages:**
  - Ação: `cloudflare/wrangler-action@v4` com `command: pages deploy <dir> --project-name=<nome> --branch=<branch>`. O token é um Custom Token com **Account › Cloudflare Pages › Edit**. Para o GitHub registrar o Deployment, o job precisa de `permissions: contents: read, deployments: write` ([Pages + CI](https://developers.cloudflare.com/pages/how-to/use-direct-upload-with-continuous-integration/)). Sem `--branch`, o deploy vai para a branch git atual ([mesma fonte](https://developers.cloudflare.com/pages/how-to/use-direct-upload-with-continuous-integration/)).
  - `wrangler pages deploy` aceita `--branch`, `--commit-hash`, `--commit-message` e `--commit-dirty` ([wrangler pages](https://developers.cloudflare.com/workers/wrangler/commands/pages/)).
  - **Pages Functions (`/b/*`, `/v/*`):** `wrangler pages deploy` compila a pasta `functions/` do **diretório de trabalho**. Então o comando deve rodar da pasta que contém `functions/`, apontando para `app/build/web`. **[incerto: comportamento conhecido do wrangler, mas a página de referência lida não o afirma; validar no primeiro deploy]** Se houver `_worker.js`, a pasta `functions/` é ignorada ([advanced mode](https://developers.cloudflare.com/pages/functions/advanced-mode/)).
  - **Ensaio no Pages:** existem duas opções.
    - (a) Branch alias `ensaio.<projeto>.pages.dev` no mesmo projeto. Previews recebem `X-Robots-Tag: noindex` e podem ser fechadas com Cloudflare Access ([previews](https://developers.cloudflare.com/pages/configuration/preview-deployments/)). Porém o **rollback só funciona para deploys de produção** ([rollbacks](https://developers.cloudflare.com/pages/configuration/rollbacks/)).
    - (b) **Projeto Pages separado** `cota-certa-ensaio` (recomendado): espelha os dois projetos Supabase, permite ensaiar o rollback e tem variáveis próprias para as Pages Functions.
  - **Build uma vez × build por ambiente:** com `--dart-define`, URL e chave ficam **embutidas** no JS. Isso obriga a rebuildar para produção (o artefato do ensaio não é o mesmo da produção). Para promover o mesmo artefato, o app teria de ler a configuração em tempo de execução (por exemplo `/config.json` servido pelo Pages). É uma decisão em aberto (seção 5).
  - **Workers × Pages:** o guia de migração da Cloudflare diz que "Unlike Pages, Workers has a broader set of features available" e indica Workers para projetos novos, sem declarar o Pages descontinuado ([migrar de Pages](https://developers.cloudflare.com/workers/static-assets/migration-guides/migrate-from-pages/), atualizado em 2026-11-30). Não muda a recomendação agora.
- **Promoção e aprovação:** `environment: producao` com **Required reviewers** (até 6, basta 1 aprovar), **Prevent self-review**, **Deployment branches and tags** restrito a tags `v*` e desmarcar "Allow administrators to bypass" ([environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)). Segredos de ambiente só ficam disponíveis ao job **depois** que as regras passam ([mesma fonte](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)). **Indisponível no Free com repositório privado** ("Users with GitHub Free plans can only configure environments for public repositories", [mesma fonte](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)). Com "Prevent self-review", um dono solo não consegue aprovar o próprio deploy; com dois devs (V e G), funciona.
- **Escopo dos segredos e OIDC:** OIDC troca segredos longos por tokens curtos, mas só com provedores que confiam no emissor do GitHub ([GitHub, OIDC](https://docs.github.com/en/actions/concepts/security/openid-connect)). Não encontrei suporte a OIDC do GitHub nem no Supabase (Management API/CLI) nem nos API tokens da Cloudflare **[incerto]**. Por isso: tokens separados por ambiente quando possível; token Cloudflare restrito a "Pages Edit" na conta; o `SUPABASE_ACCESS_TOKEN` é pessoal e dá acesso a **todos** os projetos da conta. O exemplo oficial pede ao token as permissões Project Settings, API Keys e API Key Secrets em **Read** ([managing environments](https://supabase.com/docs/guides/deployment/managing-environments)). **[incerto: o painel pode já oferecer tokens com escopo granular por projeto; conferir ao gerar]**

### 2.4 Smoke tests pós-deploy

Fazer com **curl e um script bash**, que não precisa de dependências. Playwright só se depois quiser um fluxo de tela, e k6 não se justifica no volume de um bolão entre amigos.

| Verificação | Como |
|---|---|
| Site no ar | `curl -fsS -o /dev/null -w '%{http_code}' https://<site>/` devolve 200, e o HTML contém `main.dart.js` ou `flutter_bootstrap.js` |
| REST e Auth do Supabase | `curl -fsS "$SUPABASE_URL/auth/v1/health" -H "apikey: $ANON"` e `curl -fsS "$SUPABASE_URL/rest/v1/" -H "apikey: $ANON"` **[incerto: confirmar os paths de health]** |
| RPC anônima | `POST $SUPABASE_URL/rest/v1/rpc/<funcao_publica_de_saude>` com a anon key. Criar uma função `saude()` que devolve a versão da última migração (lida de `supabase_migrations.schema_migrations`), concedida a `anon` |
| Versão da migração | Comparar o retorno de `saude()` com o maior prefixo de `ls supabase/migrations`. Alternativa: `supabase migration list --remote` |
| Edge Function | `GET $SUPABASE_URL/functions/v1/saude` → 200 e o SHA do commit no corpo (via variável de ambiente da função, se houver) |
| Open Graph | `curl -fsS -A 'WhatsApp/2.23.20.0 A' https://<site>/b/<bolao-de-teste>`, depois `grep 'property="og:title"'` e `og:image` |
| Pages Function `/v/*` | Igual ao anterior, com um código de verificação de teste |

- **Bolão de teste fixo:** criar no seed do ensaio e em produção um bolão "smoke" estável, só de leitura. É uma decisão em aberto, porque esse bolão fica visível em produção.
- **Rollback automático:**
  - **Pages:** `POST /accounts/{account_id}/pages/projects/{project}/deployments/{deployment_id}/rollback` ([API](https://developers.cloudflare.com/api/resources/pages/subresources/projects/subresources/deployments/methods/rollback)). Só serve para alvos que são deploys de **produção** bem-sucedidos e ainda não apagados: deploys com mais de 30 dias são apagados, exceto os 100 mais recentes ([rollbacks](https://developers.cloudflare.com/pages/configuration/rollbacks/)). Pegar o ID anterior **antes** de publicar com `wrangler pages deployment list --project-name … --environment production --json` ([wrangler pages](https://developers.cloudflare.com/workers/wrangler/commands/pages/)). O token precisa de Pages Edit.
  - **Functions:** reimplantar a tag anterior (`git checkout <tag-anterior> -- supabase/functions && supabase functions deploy --yes --remote=<ref>`). Só é seguro se a migração nova for compatível com o código antigo, o que reforça o expand–contract.
  - **Banco:** nunca automático. Corrigir para frente; o dump prévio fica como rede.

### 2.5 Workflows agendados

- **Smoke noturno de produção:** `schedule: cron` (UTC; 06:00 UTC = 03:00 BRT) que reaproveita o script de smoke e abre uma issue ou falha visivelmente. Workflows agendados rodam só na branch padrão. No fim do ano, perto da Mega da Virada, aumentar a frequência.
- **Backup:** guia oficial com `supabase db dump` (roles, schema, data). **Não** commitar: o guia avisa que `data.sql` contém e-mails e hashes de `auth.users`, que apagar não limpa o histórico e recomenda bucket privado "for anything beyond a small private project" ([backups com Actions](https://supabase.com/docs/guides/deployment/ci/backups)). Opções: artefato do Actions com `retention-days: 7` (fica legível por quem tem acesso ao repositório) **ou** upload criptografado (`age`/`gpg`) para um bucket R2 ou S3. Complementa os 7 dias de backup diário do Pro ([backups](https://supabase.com/docs/guides/platform/backups)). O guia também sugere restaurar o dump num Postgres local descartável para provar que ele funciona.
- **Drift semanal:** `db diff` e `migration list` contra ensaio e produção (ver 2.2).
- **Dependabot:** ecossistemas `github-actions` (atualiza também referências por SHA, mas ignora actions locais), `pub` e **`deno`**. O Deno é suportado para *version updates* desde 2026-06-09, sem *security updates* ([changelog GitHub](https://github.blog/changelog/2026-06-09-dependabot-version-updates-now-support-the-deno-ecosystem); [ecossistemas](https://docs.github.com/en/code-security/reference/supply-chain-security/supported-ecosystems-and-repositories)). A versão da CLI Supabase (fixa no YAML) e a versão do Flutter (no pubspec) **não** são atualizadas pelo Dependabot. Revisar à mão a cada mês.
- **Custo de minutos:** Free de organização em repositório privado inclui US$ 12/mês de compute (cerca de 2.000 min Linux 2-core a US$ 0,006/min) ([billing Actions](https://docs.github.com/en/billing/concepts/product-billing/github-actions)). O CI com Docker do Supabase e o build Flutter consome uns 5–10 min por PR **[estimativa]**. Os filtros de caminho e o `cancel-in-progress` importam aqui.

### 2.6 Segurança dos workflows

- **Fixar actions por SHA completo,** com comentário da versão, e verificar se o SHA é do repositório original, não de um fork ([secure use](https://docs.github.com/en/actions/reference/security/secure-use)). Exemplo real: `supabase/dbdev` usa `actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1` e `supabase/setup-cli@46f7f98c7f948ad727d22c1e67fab04c223a0520 # v3.0.0` ([pgTAP.yaml](https://github.com/supabase/dbdev/blob/master/.github/workflows/pgTAP.yaml)). A mesma página cita um "workflow dependency lockfile" que "supersedes SHA pinning" para quem adota **[recurso recente; não investigado]**.
- **`permissions:`** no topo com `contents: read` e aumento só por job (`deployments: write` no job do Pages) ([secure use](https://docs.github.com/en/actions/reference/security/secure-use)).
- **`pull_request` e nunca `pull_request_target`:** este roda com permissões de escrita e acesso a segredos; nunca fazer checkout de código do PR nele ([secure use](https://docs.github.com/en/actions/reference/security/secure-use)). Em `pull_request` vindo de fork, o GitHub não repassa segredos ao workflow, e os PRs do Dependabot só veem "Dependabot secrets". Por isso o job `dry-run` do PR precisa de `if: github.event.pull_request.head.repo.full_name == github.repository`.
- **Injeção de script:** não interpolar `${{ github.event.pull_request.title }}` e similares dentro de `run:`; passar por `env:` ([secure use](https://docs.github.com/en/actions/reference/security/secure-use)).
- **Segredos de ambiente** (quando houver plano): os de produção só existem no environment `producao`, então nenhum job de PR consegue lê-los. **Sem environments** (Free + privado), todo segredo é de repositório e **qualquer workflow** em qualquer branch de quem tem escrita pode lê-lo. É mais um motivo para resolver o plano (seção 5).

---

## 3. Proposta de workflows para o Cota Certa

| Arquivo | Gatilho | Jobs | Ambiente | Segredos e vars |
|---|---|---|---|---|
| `ci.yml` | `pull_request` (main), `push` (main) | `mudancas`, `banco`, `dominio`, `app`, `dry-run-ensaio`, `ci-ok` | `ensaio` (só o dry-run) | ensaio: `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF`, (`SUPABASE_DB_PASSWORD`) |
| `deploy-ensaio.yml` | `push` (main), `workflow_dispatch` | `banco`, `functions`, `web`, `smoke` | `ensaio` | `SUPABASE_*`, `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`; vars `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `PAGES_PROJECT`, `SITE_URL` |
| `deploy-producao.yml` | `push` de tag `v*`, `workflow_dispatch` | `backup`, `banco`, `functions`, `web`, `smoke`, `rollback` | `producao` (revisor obrigatório) | os mesmos, com valores de produção, mais `SUPABASE_DB_URL` (pooler) para o dump |
| `noturno.yml` | `schedule` (diário), `workflow_dispatch` | `smoke-producao`, `drift`, `backup` | `producao` | os mesmos, mais `BACKUP_*` se for usar bucket |
| `.github/dependabot.yml` | semanal | — | — | — |

Os esqueletos abaixo usam tags com o comentário `# fixar SHA`; trocar pelos SHAs na implementação (o Dependabot mantém atualizados).

### 3.1 `ci.yml`

```yaml
name: ci
on:
  pull_request:
    branches: [main]
  push:
    branches: [main]

permissions:
  contents: read

concurrency:
  group: ci-${{ github.head_ref || github.run_id }}
  cancel-in-progress: true

jobs:
  mudancas:
    runs-on: ubuntu-latest
    outputs:
      banco: ${{ steps.f.outputs.banco }}
      dominio: ${{ steps.f.outputs.dominio }}
      app: ${{ steps.f.outputs.app }}
    steps:
      - uses: actions/checkout@v4            # fixar SHA
      - id: f
        uses: dorny/paths-filter@v3          # fixar SHA (terceiro)
        with:
          filters: |
            banco: ['supabase/migrations/**', 'supabase/tests/**', 'supabase/seed.sql', 'supabase/config.toml']
            dominio: ['supabase/functions/**', 'deno.json', 'deno.lock']
            app: ['app/**', 'functions/**']

  banco:
    needs: mudancas
    if: needs.mudancas.outputs.banco == 'true' || github.event_name == 'push'
    runs-on: ubuntu-latest
    timeout-minutes: 20
    steps:
      - uses: actions/checkout@v4            # fixar SHA
      - uses: supabase/setup-cli@v3          # fixar SHA
        with:
          version: 3.5.0
      - run: supabase db start               # local: aplica migrations + seed
      - run: supabase db lint --fail-on error
      - run: supabase test db

  dominio:
    needs: mudancas
    if: needs.mudancas.outputs.dominio == 'true' || github.event_name == 'push'
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4            # fixar SHA
      - uses: denoland/setup-deno@v2         # fixar SHA
        with:
          deno-version-file: .dvmrc
          cache: true
      - run: deno fmt --check
      - run: deno lint
      - run: deno test supabase/functions/_shared/dominio

  app:
    needs: mudancas
    if: needs.mudancas.outputs.app == 'true' || github.event_name == 'push'
    runs-on: ubuntu-latest
    defaults: { run: { working-directory: app } }
    steps:
      - uses: actions/checkout@v4            # fixar SHA
      - uses: subosito/flutter-action@v2     # fixar SHA
        with:
          flutter-version-file: app/pubspec.yaml
          cache: true
          pub-cache: true
      - run: flutter pub get
      - run: flutter analyze
      - run: flutter test
      - run: flutter build web --release --dart-define=SUPABASE_URL=http://127.0.0.1:54321 --dart-define=SUPABASE_ANON_KEY=chave-publica-local

  dry-run-ensaio:
    needs: [mudancas, banco]
    if: >-
      github.event_name == 'pull_request' &&
      github.event.pull_request.head.repo.full_name == github.repository &&
      needs.mudancas.outputs.banco == 'true'
    runs-on: ubuntu-latest
    environment: ensaio          # sem plano pago: remover e usar segredos de repositório ENSAIO_*
    env:
      SUPABASE_ACCESS_TOKEN: ${{ secrets.SUPABASE_ACCESS_TOKEN }}
      REF: ${{ vars.SUPABASE_PROJECT_REF }}
    steps:
      - uses: actions/checkout@v4            # fixar SHA
      - uses: supabase/setup-cli@v3          # fixar SHA
        with: { version: 3.5.0 }
      - run: supabase migration list --remote="$REF"
      - run: supabase db push --dry-run --remote="$REF"

  ci-ok:                          # ÚNICO status check obrigatório
    if: always()
    needs: [banco, dominio, app, dry-run-ensaio]
    runs-on: ubuntu-latest
    steps:
      - run: |
          if [[ "${{ contains(needs.*.result, 'failure') || contains(needs.*.result, 'cancelled') }}" == "true" ]]; then exit 1; fi
```

### 3.2 `deploy-ensaio.yml`

```yaml
name: deploy-ensaio
on:
  push:
    branches: [main]
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  group: deploy-ensaio
  cancel-in-progress: false      # nunca interromper migração

jobs:
  banco:
    runs-on: ubuntu-latest
    environment: ensaio
    env:
      SUPABASE_ACCESS_TOKEN: ${{ secrets.SUPABASE_ACCESS_TOKEN }}
      SUPABASE_DB_PASSWORD: ${{ secrets.SUPABASE_DB_PASSWORD }}   # talvez desnecessário na v3 (ver 2.3)
      REF: ${{ vars.SUPABASE_PROJECT_REF }}
    steps:
      - uses: actions/checkout@v4                # fixar SHA
      - uses: supabase/setup-cli@v3              # fixar SHA
        with: { version: 3.5.0 }
      - run: supabase db push --yes --remote="$REF"
      - run: supabase migration list --remote="$REF"

  functions:
    needs: banco
    runs-on: ubuntu-latest
    environment: ensaio
    env:
      SUPABASE_ACCESS_TOKEN: ${{ secrets.SUPABASE_ACCESS_TOKEN }}
      REF: ${{ vars.SUPABASE_PROJECT_REF }}
    steps:
      - uses: actions/checkout@v4                # fixar SHA
      - uses: supabase/setup-cli@v3              # fixar SHA
        with: { version: 3.5.0 }
      - run: supabase functions deploy --yes --remote="$REF"

  web:
    needs: functions
    runs-on: ubuntu-latest
    environment: ensaio
    permissions:
      contents: read
      deployments: write
    steps:
      - uses: actions/checkout@v4                # fixar SHA
      - uses: subosito/flutter-action@v2         # fixar SHA
        with: { flutter-version-file: app/pubspec.yaml, cache: true, pub-cache: true }
      - working-directory: app
        run: >-
          flutter build web --release
          --dart-define=SUPABASE_URL=${{ vars.SUPABASE_URL }}
          --dart-define=SUPABASE_ANON_KEY=${{ vars.SUPABASE_ANON_KEY }}
      - uses: cloudflare/wrangler-action@v4      # fixar SHA
        with:
          apiToken: ${{ secrets.CLOUDFLARE_API_TOKEN }}
          accountId: ${{ secrets.CLOUDFLARE_ACCOUNT_ID }}
          # roda na raiz para o wrangler achar ./functions (Pages Functions /b/* e /v/*)
          command: pages deploy app/build/web --project-name=${{ vars.PAGES_PROJECT }} --branch=main --commit-hash=${{ github.sha }}
          gitHubToken: ${{ secrets.GITHUB_TOKEN }}

  smoke:
    needs: web
    runs-on: ubuntu-latest
    environment: ensaio
    steps:
      - uses: actions/checkout@v4                # fixar SHA
      - run: ./scripts/smoke.sh
        env:
          SITE_URL: ${{ vars.SITE_URL }}
          SUPABASE_URL: ${{ vars.SUPABASE_URL }}
          SUPABASE_ANON_KEY: ${{ vars.SUPABASE_ANON_KEY }}
          BOLAO_SMOKE: ${{ vars.BOLAO_SMOKE }}
```

### 3.3 `deploy-producao.yml`

```yaml
name: deploy-producao
on:
  push:
    tags: ['v*']
  workflow_dispatch:
    inputs:
      ref:
        description: tag a implantar (ex. v1.2.0)
        required: true

permissions:
  contents: read

concurrency:
  group: deploy-producao
  cancel-in-progress: false

env:
  ALVO: ${{ inputs.ref || github.ref_name }}

jobs:
  backup:
    runs-on: ubuntu-latest
    environment: producao          # aprovação acontece aqui (revisor obrigatório)
    env:
      DB_URL: ${{ secrets.SUPABASE_DB_URL }}   # Session pooler (IPv4)
    steps:
      - uses: supabase/setup-cli@v3            # fixar SHA
        with: { version: 3.5.0 }
      - run: |
          supabase db dump --remote="$DB_URL" -f roles.sql --role-only
          supabase db dump --remote="$DB_URL" -f schema.sql
          supabase db dump --remote="$DB_URL" -f data.sql --data-only --use-copy
      # artefato curto; ideal: criptografar e mandar a bucket privado
      - uses: actions/upload-artifact@v4       # fixar SHA
        with: { name: dump-pre-${{ env.ALVO }}, path: '*.sql', retention-days: 7 }

  banco:
    needs: backup
    runs-on: ubuntu-latest
    environment: producao
    env:
      SUPABASE_ACCESS_TOKEN: ${{ secrets.SUPABASE_ACCESS_TOKEN }}
      SUPABASE_DB_PASSWORD: ${{ secrets.SUPABASE_DB_PASSWORD }}
      REF: ${{ vars.SUPABASE_PROJECT_REF }}
    steps:
      - uses: actions/checkout@v4              # fixar SHA
        with: { ref: ${{ env.ALVO }} }
      - uses: supabase/setup-cli@v3            # fixar SHA
        with: { version: 3.5.0 }
      - run: supabase db push --dry-run --remote="$REF"
      - run: supabase db push --yes --remote="$REF"

  functions:
    needs: banco
    # igual ao ensaio, com checkout de ${{ env.ALVO }} e environment: producao

  web:
    needs: functions
    runs-on: ubuntu-latest
    environment: producao
    permissions: { contents: read, deployments: write }
    outputs:
      anterior: ${{ steps.anterior.outputs.id }}
    steps:
      - uses: actions/checkout@v4              # fixar SHA
        with: { ref: ${{ env.ALVO }} }
      - id: anterior                            # guarda o deploy atual para o rollback
        env:
          CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
          CLOUDFLARE_ACCOUNT_ID: ${{ secrets.CLOUDFLARE_ACCOUNT_ID }}
        run: |
          id=$(npx --yes wrangler@4 pages deployment list --project-name=${{ vars.PAGES_PROJECT }} --environment=production --json | jq -r '.[0].Id // .[0].id')
          echo "id=$id" >> "$GITHUB_OUTPUT"
      # build flutter com vars de produção + wrangler-action pages deploy --branch=main (igual ao ensaio)

  smoke:
    needs: web
    # igual ao ensaio, com environment: producao

  rollback:
    needs: [web, smoke]
    if: failure() && needs.web.result == 'success'
    runs-on: ubuntu-latest
    environment: producao
    steps:
      - env:
          TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
          ACC: ${{ secrets.CLOUDFLARE_ACCOUNT_ID }}
        run: |
          curl -fsS -X POST \
            "https://api.cloudflare.com/client/v4/accounts/$ACC/pages/projects/${{ vars.PAGES_PROJECT }}/deployments/${{ needs.web.outputs.anterior }}/rollback" \
            -H "Authorization: Bearer $TOKEN"
      - run: echo "::error::Smoke falhou; Pages revertido. Banco NÃO revertido; corrigir para frente." && exit 1
```

> O nome do campo de ID na saída JSON de `wrangler pages deployment list` não foi confirmado **[incerto]**. Validar no primeiro uso.

### 3.4 `noturno.yml`

```yaml
name: noturno
on:
  schedule:
    - cron: '0 6 * * *'      # 03:00 BRT
  workflow_dispatch:

permissions:
  contents: read
  issues: write              # para abrir issue em caso de falha

jobs:
  smoke-producao:
    runs-on: ubuntu-latest
    environment: producao
    steps:
      - uses: actions/checkout@v4              # fixar SHA
      - run: ./scripts/smoke.sh
        env: { SITE_URL: '${{ vars.SITE_URL }}', SUPABASE_URL: '${{ vars.SUPABASE_URL }}', SUPABASE_ANON_KEY: '${{ vars.SUPABASE_ANON_KEY }}', BOLAO_SMOKE: '${{ vars.BOLAO_SMOKE }}' }

  drift:
    runs-on: ubuntu-latest
    environment: producao
    env:
      SUPABASE_ACCESS_TOKEN: ${{ secrets.SUPABASE_ACCESS_TOKEN }}
      REF: ${{ vars.SUPABASE_PROJECT_REF }}
    steps:
      - uses: actions/checkout@v4              # fixar SHA
      - uses: supabase/setup-cli@v3            # fixar SHA
        with: { version: 3.5.0 }
      - run: supabase migration list --remote="$REF"
      # [incerto] conferir flags de db diff na v3 antes de ativar:
      - run: |
          supabase db diff --remote="$REF" > drift.sql
          if [ -s drift.sql ]; then cat drift.sql; echo "::error::drift detectado"; exit 1; fi

  backup:
    runs-on: ubuntu-latest
    environment: producao
    # mesmo passo de dump do deploy-producao; destino: bucket privado (R2/S3) criptografado
```

### 3.5 `.github/dependabot.yml`

```yaml
version: 2
updates:
  - package-ecosystem: github-actions
    directory: /
    schedule: { interval: weekly }
    groups: { actions: { patterns: ['*'] } }
  - package-ecosystem: pub
    directory: /app
    schedule: { interval: weekly }
  - package-ecosystem: deno
    directory: /
    schedule: { interval: weekly }
```

---

## 4. Segredos e vars por ambiente

| Nome | Tipo | `ensaio` | `producao` | Usado em | Observação |
|---|---|---|---|---|---|
| `SUPABASE_ACCESS_TOKEN` | secret | sim | sim | db push, functions, migration list, drift | PAT da conta Supabase, que alcança **todos** os projetos. O ideal é um token por ambiente, se o painel permitir escopo |
| `SUPABASE_DB_PASSWORD` | secret | sim | sim | db push | Possivelmente dispensável na CLI v3 com token **[incerto]** |
| `SUPABASE_DB_URL` | secret | opcional | sim | db dump | Connection string do **Session pooler** (os runners são só IPv4) |
| `SUPABASE_PROJECT_REF` | var | ref do ensaio | ref da produção | todos os passos Supabase | Não é segredo |
| `SUPABASE_URL` | var | `https://<ref-ensaio>.supabase.co` | `https://<ref-prod>.supabase.co` | build web, smoke | Pública |
| `SUPABASE_ANON_KEY` | var | chave anon do ensaio | chave anon de prod | build web, smoke | Pública por natureza; hoje está como *secret* no `ci.yml` e pode virar *var* |
| `CLOUDFLARE_API_TOKEN` | secret | sim | sim | wrangler, rollback | Custom Token com só **Account › Cloudflare Pages › Edit** |
| `CLOUDFLARE_ACCOUNT_ID` | secret ou var | sim | sim | wrangler, rollback | Não é sensível, mas a doc da Cloudflare usa secret |
| `PAGES_PROJECT` | var | `cota-certa-ensaio` | `cota-certa` | wrangler | |
| `SITE_URL` | var | `https://cota-certa-ensaio.pages.dev` | domínio de produção | smoke | |
| `BOLAO_SMOKE` | var | id do bolão de teste | id do bolão de teste | smoke OG | |
| Segredos das Edge Functions (AbacatePay etc.) | **fora do GitHub** | `supabase secrets set` | `supabase secrets set` | runtime | Ficam nos secrets do Supabase, conforme o CLAUDE.md |
| Vault (URL e chave para o pg_cron chamar functions) | **fora do GitHub** | Vault do ensaio | Vault de prod | pg_cron | Nunca literal em migração |

**Sem plano pago** (Free com repositório privado): environments não existem. Usar segredos de repositório com prefixo (`ENSAIO_SUPABASE_ACCESS_TOKEN`, `PROD_SUPABASE_ACCESS_TOKEN` …) e trocar `environment:` por `if:` de guarda (ver seção 5).

---

## 5. Riscos e decisões em aberto para o dono do projeto

1. **Plano do GitHub (decisão principal).** Hoje é Free com repositório privado: sem environments, revisores, segredos por ambiente, branch protection, rulesets ou merge queue. Opções:
   - (a) Subir a org `V-G-Devs` para **Team** (pago por usuário; conferir o preço atual). Resolve tudo, menos a merge queue, que não confirmei estar disponível no Team **[incerto]**.
   - (b) Tornar o repositório **público**. Libera environments e proteções de graça, mas o código e o histórico ficam abertos (o `CLAUDE.md` diz que não há segredos versionados; conferir o histórico antes).
   - (c) Ficar no Free: produção só por `workflow_dispatch` com `if: github.actor == '<dono>' && startsWith(inputs.ref, 'v')`, segredos de repositório prefixados e disciplina de "não mergear com CI vermelho". O risco é que qualquer workflow de qualquer branch pode ler o token de produção.
2. **Build por ambiente × artefato único.** Com `--dart-define`, o build de produção é diferente do testado no ensaio. Aceitar isso (é o simples) ou mudar para configuração em tempo de execução (`/config.json`).
3. **Ensaio no Pages:** projeto Pages separado (recomendado) ou branch alias no mesmo projeto. A diferença está no rollback e nas variáveis das Pages Functions.
4. **Senha do banco no CI:** testar se `db push --remote=<ref>` funciona só com o token na CLI 3.5.0. Se funcionar, remover `SUPABASE_DB_PASSWORD`.
5. **Escopo do `SUPABASE_ACCESS_TOKEN`:** ele alcança os dois projetos (e qualquer outro da conta). Avaliar uma conta ou organização Supabase dedicada, ou tokens com escopo, se existirem.
6. **Bolão "smoke" em produção:** criar ou não um registro fixo visível. A alternativa é testar o OG só no ensaio e, em produção, testar só um 404 elegante.
7. **Onde guardar o dump:** artefato do Actions (simples, legível por quem tem acesso ao repositório, 7 dias) ou bucket R2/S3 criptografado (mais seguro, mais trabalho). Envolve dados pessoais (LGPD).
8. **PITR:** cerca de US$ 100/mês para 7 dias. Pode valer só em dezembro, perto do sorteio, ligando e desligando. Ligar o PITR desativa os backups diários ([backups](https://supabase.com/docs/guides/platform/backups)).
9. **Frequência de produção:** deploy por tag (recomendado: dá rastreabilidade e um alvo claro para rollback) ou a cada merge com aprovação.
10. **Riscos técnicos:**
    - A CLI v3 é recente (2026-11-02), e um `db push` sem `--remote` num job com stack local "passa" sem fazer nada.
    - Pages Functions só são incluídas se o `wrangler` rodar da pasta certa (validar).
    - O rollback automático cobre só o Pages; functions e banco exigem expand–contract.
    - O orçamento de minutos do Free é de cerca de 2.000 min/mês.
    - O `ci.yml` atual usa `supabase/setup-cli@v1`, que está em modo legado.

---

## 6. Fontes

**Supabase**
- Managing environments (workflows CI/staging/prod, permissões do token): https://supabase.com/docs/guides/deployment/managing-environments
- Exemplo oficial: https://github.com/supabase/supabase-action-example/blob/main/.github/workflows/ci.yaml
- `supabase/setup-cli` (v3, versões e exemplos): https://github.com/supabase/setup-cli
- CLI reference (db push, db lint, migration list/repair, db dump): https://supabase.com/docs/reference/cli/supabase-db-push
- Migrar para a CLI v3 (`--remote`, `--yes`, `SUPABASE_YES`): https://supabase.com/docs/guides/local-development/cli/migrating-to-v3
- Changelog CLI v3 (2026-11-02): https://supabase.com/changelog/supabase-cli-v3
- Deploy de Edge Functions em CI: https://supabase.com/docs/guides/functions/deploy
- Testing (pgTAP): https://supabase.com/docs/guides/database/testing
- Branching: https://supabase.com/docs/guides/deployment/branching
- Custo de branching: https://supabase.com/docs/guides/platform/manage-your-usage/branching
- Backups (Pro, PITR, restauração): https://supabase.com/docs/guides/platform/backups
- Backups com GitHub Actions: https://supabase.com/docs/guides/deployment/ci/backups

**Cloudflare**
- Pages direct upload com CI: https://developers.cloudflare.com/pages/how-to/use-direct-upload-with-continuous-integration/
- Wrangler, comandos Pages: https://developers.cloudflare.com/workers/wrangler/commands/pages/
- Rollbacks: https://developers.cloudflare.com/pages/configuration/rollbacks/
- API de rollback: https://developers.cloudflare.com/api/resources/pages/subresources/projects/subresources/deployments/methods/rollback
- Preview deployments: https://developers.cloudflare.com/pages/configuration/preview-deployments/
- Pages Functions, advanced mode: https://developers.cloudflare.com/pages/functions/advanced-mode/
- Migrar de Pages para Workers: https://developers.cloudflare.com/workers/static-assets/migration-guides/migrate-from-pages/

**GitHub**
- Environments: https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments
- Concurrency: https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency
- Secure use (SHA, permissions, pull_request_target, injeção, OIDC): https://docs.github.com/en/actions/reference/security/secure-use
- OIDC: https://docs.github.com/en/actions/concepts/security/openid-connect
- Merge queue: https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue
- Rulesets: https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets
- Billing do Actions: https://docs.github.com/en/billing/concepts/product-billing/github-actions
- Dependabot, ecossistemas: https://docs.github.com/en/code-security/reference/supply-chain-security/supported-ecosystems-and-repositories
- Dependabot e Deno (2026-06-09): https://github.blog/changelog/2026-06-09-dependabot-version-updates-now-support-the-deno-ecosystem

**Actions de setup**
- `subosito/flutter-action`: https://github.com/subosito/flutter-action
- `denoland/setup-deno`: https://github.com/denoland/setup-deno

**Repositórios reais**
- `supabase/dbdev`: `.github/workflows/pgTAP.yaml` (SHA pinning, `permissions`, CLI fixa, `supabase start` + `test db`): https://github.com/supabase/dbdev/blob/master/.github/workflows/pgTAP.yaml
- `inabagumi/shinju-date`: `.github/workflows/supabase-db-push.yml` (teste local antes, `concurrency` sem cancelamento, `db push --remote --yes` na CLI v3): https://github.com/inabagumi/shinju-date/blob/main/.github/workflows/supabase-db-push.yml
- `TypeCellOS/TypeCell`: `.github/workflows/staging.yaml` (deploy de staging com `link` + `db push`, padrão da CLI v1/v2): https://github.com/TypeCellOS/TypeCell/blob/main/.github/workflows/staging.yaml

**Verificação local (2026-12-02)**
- `gh api orgs/V-G-Devs` → `plan: free`; `gh repo view` → `PRIVATE`; `gh api repos/V-G-Devs/cota-certa/branches/main/protection` → HTTP 403 "Upgrade to GitHub Pro or make this repository public".
