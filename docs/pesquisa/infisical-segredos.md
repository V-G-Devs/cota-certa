# Infisical para compartilhar os segredos do Cota Certa

Pesquisa feita em 2026-12-02. As fontes primárias estão citadas inline, e a lista completa fica na seção 7.
O que não foi confirmado em fonte primária está marcado como **[não verificado]**. O que é opinião ou inferência minha está marcado como **[opinião]** ou **[inferência]**.
Nenhum valor real de segredo aparece neste documento, só nomes.

> Contexto que mudou desde `ci-cd-github-actions.md`: hoje o repositório `V-G-Devs/cota-certa` é **público**. A conferência foi feita em 2026-12-02 com `gh api repos/V-G-Devs/cota-certa`, que devolveu `visibility: public`, criado em 2026-12-02. A organização continua no plano `free`. Por ser público, os Environments do GitHub (revisor obrigatório, segredos por ambiente) já funcionam ([GitHub, environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)).

---

## 1. Resumo

1. **O que é:** o Infisical é um gerenciador de segredos de código aberto, sob licença MIT. A exceção são os diretórios `ee`, que exigem licença paga ([README](https://github.com/Infisical/infisical)). Existe como serviço (Infisical Cloud, com regiões US e EU) ou instalado na sua própria infraestrutura ([arquitetura Cloud](https://infisical.com/docs/internals/architecture/cloud)). Para o Cota Certa seria uma **conta própria no Infisical Cloud**, nunca a instância da Prefeitura.
2. **O plano Free cabe, mas no limite.** São **5 identidades no total, contando pessoas e identidades de máquina juntas**, 3 ambientes por projeto, projetos ilimitados e 10 *secret syncs*. O Free **não** tem versionamento nem PITR, rotação, RBAC/ABAC, aprovações ou retenção de audit log ([preços](https://infisical.com/pricing)). Com o dono, 3 colaboradores e 1 identidade para os agentes, as 5 vagas se esgotam.
3. **Recomendação para o CI:** usar o **Secret Sync Infisical → GitHub Environments** (`ensaio`, `producao`, `producao-leitura`) em vez da action. O sync **não gasta identidade** **[inferência: a página de preços conta "humans and machine identities"; não achei menção de que App Connections contem]**. Os workflows não mudam e o revisor obrigatório do Environment `producao` continua valendo. Fica uma cópia no GitHub, que é o preço pago. A action `Infisical/secrets-action` com OIDC fica como evolução se um dia o plano for Pro.
4. **Edge Functions:** existe **sync oficial Infisical → Supabase**. Ele grava em `/v1/projects/{ref}/secrets`, que são os secrets das Edge Functions ([código do sync](https://github.com/Infisical/infisical/tree/main/backend/src/services/secret-sync/supabase); [API Supabase](https://supabase.com/docs/reference/api/v1-bulk-create-secrets)). O sync é só de ida. **Não cobre o Vault do Supabase** nem as configurações do Auth (Twilio, Turnstile).
5. **Cloudflare Pages:** existe sync oficial para variáveis de preview ou produção de um projeto Pages ([sync Pages](https://infisical.com/docs/integrations/secret-syncs/cloudflare-pages)). É opcional aqui.
6. **Layout no Free:** **três projetos com um ambiente cada** (`cota-certa-dev`, `cota-certa-ensaio`, `cota-certa-producao`) em vez de um projeto com 3 ambientes. Os papéis prontos (Admin, Member, Viewer, No Access) valem em todos os planos, mas permissão por ambiente dentro de um projeto não está confirmada no Free. Com projetos separados, o projeto vira a fronteira de acesso: só o dono entra em `producao`.
7. **Agentes de IA:** uma identidade `agentes-dev` com papel **Viewer só no projeto `cota-certa-dev`**, com valores de sandbox.
8. **Fica fora do Infisical:** a chave **privada** `age` dos backups, os códigos de recuperação e o MFA das contas (Infisical, GitHub, Supabase, Cloudflare) e a `service_role`/secret key, que o Supabase já injeta sozinho nas Functions ([secrets das Functions](https://supabase.com/docs/guides/functions/secrets)).
9. **Pontos de atrito:** o Infisical Cloud **não é zero-knowledge**. O servidor decifra os segredos para responder ([segurança](https://infisical.com/docs/internals/security)). O Free não tem audit log nem histórico de versões, então não dá para saber o que um colaborador que saiu leu, e um valor sobrescrito por engano não volta.
10. **Decisão:** o modelo conflita com a redação de D-11 e do CLAUDE.md ("segredos ficam nos secrets do Supabase"). A proposta de **D-17** está na seção 5.

---

## 2. O que é o Infisical e o que o plano Free inclui

### 2.1 Cloud × self-host

- O código é MIT, exceto os diretórios `ee` ("premium enterprise features requiring an Infisical license") ([README](https://github.com/Infisical/infisical)).
- O **Infisical Cloud** tem duas regiões: US (`app.infisical.com` / `us.infisical.com`) e EU (`eu.infisical.com`). "Each region operates in a separate AWS account" ([arquitetura Cloud](https://infisical.com/docs/internals/architecture/cloud)). A página **não diz em qual região AWS** cada uma roda. **Não há região no Brasil** **[não verificado: nenhuma página lida cita uma]**.
- No self-host, "organizations retain full control over their data". No Cloud, "customer data can only be accessed currently by executive management of Infisical" ([segurança](https://infisical.com/docs/internals/security)).
- Self-host do Cota Certa: **não recomendo**. Seria mais um servidor para manter no prazo da Virada, o que vai contra a lógica de D-12 **[opinião]**.

### 2.2 Plano Free × pagos (Secrets Management)

Fonte de toda a tabela: [infisical.com/pricing](https://infisical.com/pricing), lida em 2026-12-02.

| Item | Free | Pro | Advanced | Enterprise |
|---|---|---|---|---|
| Preço | US$ 0 | US$ 20/identidade/mês (anual) ou 23 (mensal) | US$ 40 ou 46 | sob consulta |
| Identidades (pessoas + máquinas) | **5** | ilimitadas | ilimitadas | ilimitadas |
| Projetos | ilimitados | — | — | — |
| Ambientes | **3** (por projeto) | 6/projeto | 12/projeto | ilimitados |
| Secret syncs | **10** | 25 | 50 | ilimitados |
| Versionamento e point-in-time recovery | **não** | sim | sim | sim |
| Rotação de segredos | **não** | só bancos públicos | sim | sim |
| RBAC/ABAC | **não** (ver nota) | sim | sim | sim |
| Papéis customizados, acesso temporário | não | não | sim | sim |
| Retenção de audit log | **não listada** | 30 dias | 90 dias | custom |
| Aprovações (change requests) | não | não | não | sim |

Notas:
- **Papéis prontos no Free:** a documentação diz "Built-in roles (Admin, Member, Viewer, No Access) are available on all plans" e "Custom roles are available on the Enterprise plan" ([RBAC](https://infisical.com/docs/documentation/platform/access-controls/role-based-access-controls)). A página de preços diz "RBAC/ABAC: No" no Free e "Custom roles: Advanced" ([preços](https://infisical.com/pricing)). As duas fontes divergem sobre o tier dos papéis customizados. Entendo que "RBAC" na página de preços quer dizer o controle fino, e que os papéis prontos existem no Free **[inferência]**.
- **Audit log:** "Audit logs are available under Infisical's Pro, Advanced, and Enterprise plans" ([audit logs](https://infisical.com/docs/documentation/platform/audit-logs)). Então **no Free não há audit log** **[inferência pela omissão do Free]**.
- **Aprovações:** "This feature is available under the Enterprise Tier" ([change policies](https://infisical.com/docs/documentation/platform/pr-workflows)). A página de preços também marca só o Enterprise.
- **PITR:** "Point-in-Time Recovery is a paid feature… included in the Pro Tier" ([PITR](https://infisical.com/docs/documentation/platform/pit-recovery)).
- **Referências entre projetos:** "Cross-project secret sharing is a paid feature" (Pro) ([referências](https://infisical.com/docs/documentation/platform/secret-reference)). Isso pesa no layout de três projetos: um projeto não consegue referenciar segredo de outro no Free.

### 2.3 Criptografia e LGPD

- **Modelo:** AES-256-GCM no servidor, com hierarquia de chaves (root key → KMS interno → chaves por organização e projeto). "Before responding to a client request, the server securely retrieves and decrypts requested data" ([segurança](https://infisical.com/docs/internals/security)). Na página de segurança e na de produto ([secrets management](https://infisical.com/platform/secrets-management)) **não há promessa de end-to-end nem de zero-knowledge**. Na prática, o Infisical (empresa) consegue tecnicamente ler os segredos.
- **Certificações:** a busca indicou "SOC 2 Type II" em páginas de marketing, mas as páginas que li não afirmam isso **[não verificado]**.
- **LGPD [opinião]:** os segredos do Cota Certa são credenciais (AbacatePay, Twilio, tokens), não dados pessoais dos participantes, então o peso de LGPD é baixo. Mesmo assim, a escolha de região é uma transferência internacional, igual à do GitHub. Entre US e EU tanto faz para o Cota Certa. Escolher **uma** e nunca guardar no Infisical dados de participantes, dumps ou a chave `age`.

---

## 3. Conceitos e como se aplicam

| Conceito | O que é (fonte) | No Cota Certa |
|---|---|---|
| **Organização** | Topo da conta, com papéis Admin, Member ou No Access ([RBAC](https://infisical.com/docs/documentation/platform/access-controls/role-based-access-controls)) | Uma organização pessoal do dono, "Cota Certa" |
| **Projeto** | Conjunto de ambientes, pastas e segredos, com papéis Admin, Member, Viewer ou No Access. Member lê e escreve em **todos** os ambientes do projeto ([RBAC](https://infisical.com/docs/documentation/platform/access-controls/role-based-access-controls)) | Três projetos, porque o projeto é a fronteira de acesso garantida no Free |
| **Ambiente** | "split secrets into environments", customizáveis ([projeto](https://infisical.com/docs/documentation/platform/secrets-mgmt/project)); 3 por projeto no Free ([preços](https://infisical.com/pricing)) | Um ambiente por projeto: `dev` (= local), `ensaio`, `producao` |
| **Pasta** | Dentro do ambiente; nomes com letras, números, `-` e `_` ([projeto](https://infisical.com/docs/documentation/platform/secrets-mgmt/project)) | `/edge`, `/ci`, `/ci-leitura`, `/auth`, `/vault`, `/app` |
| **Referência** | `${CHAVE}` na mesma pasta; `${env.pasta.CHAVE}` em outra pasta ou ambiente ([referências](https://infisical.com/docs/documentation/platform/secret-reference)) | Ex.: `/ci-leitura` referencia valores de `/ci` no mesmo projeto |
| **Import** | Traz os segredos de outra pasta ou ambiente; em conflito vale o import de baixo ([referências](https://infisical.com/docs/documentation/platform/secret-reference)). A action e o CLI incluem imports por padrão ([secrets-action](https://github.com/Infisical/secrets-action)) | Montar `/ci-leitura` como subconjunto de `/ci` |
| **Override pessoal** | O membro tem o próprio valor para um segredo compartilhado; os outros continuam com o compartilhado ([projeto](https://infisical.com/docs/documentation/platform/secrets-mgmt/project)). O `run` aplica o override por padrão (`--secret-overriding=true`) ([CLI reference](https://infisical.com/docs/cli/reference-agents)) | Cada dev pode usar a própria conta sandbox do AbacatePay sem mexer no valor do time |
| **Versionamento e PITR** | Histórico e volta no tempo por pasta ou ambiente; **pago** ([PITR](https://infisical.com/docs/documentation/platform/pit-recovery)) | Fora do Free. Mitigação: só o dono edita `ensaio` e `producao` |
| **Audit log** | Eventos de gestão, acesso e autenticação; **Pro+** ([audit logs](https://infisical.com/docs/documentation/platform/audit-logs)) | Fora do Free |
| **Aprovações** | Change requests por ambiente; **Enterprise** ([change policies](https://infisical.com/docs/documentation/platform/pr-workflows)) | Fora. O portão de produção continua sendo o revisor do Environment `producao` do GitHub |
| **Rotação** | Bancos (PostgreSQL etc.) e "API key providers such as AWS and Cloudflare" ([rotação](https://infisical.com/docs/documentation/platform/secret-rotation/overview)); Free: não ([preços](https://infisical.com/pricing)) | Fora. Supabase não aparece na lista; rotação manual |
| **Identidade de máquina** | Para "an application, script, or other workload", com Universal Auth (client secret), OIDC e outros. Access token de 30 dias por padrão; client secret com TTL `0` = nunca expira ([machine identities](https://infisical.com/docs/documentation/platform/identities/machine-identities)) | Só `agentes-dev`. O CI usa sync, não identidade |
| **Additional privileges** | Permissões finas por pasta ou ambiente sobre um papel, inclusive temporárias ([additional privileges](https://infisical.com/docs/documentation/platform/access-controls/additional-privileges)) | Tier no Free **[não verificado]**. A página de preços põe "temporary access" no Advanced. Por isso não confio nisso no Free |

---

## 4. Uso no dia a dia

### 4.1 Instalar o CLI no Windows

Comandos do [guia de instalação](https://infisical.com/docs/cli/install):

```bash
winget install infisical
# ou
scoop bucket add org https://github.com/Infisical/scoop-infisical.git
scoop install infisical
# ou
npm install -g @infisical/cli

infisical --version
```

- Atualizar: `winget upgrade infisical` ou `scoop update infisical` ([upgrade](https://infisical.com/docs/cli/upgrade)). Se `infisical` não for reconhecido, abrir um terminal novo para recarregar o PATH ([mesma fonte](https://infisical.com/docs/cli/upgrade)).
- Versão mais recente: **v0.45.17**, de 2026-12-02 ([releases do CLI](https://github.com/Infisical/cli/releases)). Para máquinas de CI ou imagens, a doc manda fixar a versão ([install](https://infisical.com/docs/cli/install)).
- Chocolatey: não aparece na doc oficial.

### 4.2 Login e `init`

```bash
infisical login        # pergunta: Infisical Cloud (US Region) / (EU Region) / Self-Hosting
infisical login -i     # sem navegador
infisical init         # escolhe o projeto e grava .infisical.yaml
```

- O prompt de região e o `-i` estão no [quickstart](https://infisical.com/docs/cli/usage). Fora da região US, todo comando precisa de `--domain=https://eu.infisical.com`, da variável `INFISICAL_DOMAIN` ou de `general.domain` no arquivo de projeto ([CLI reference](https://infisical.com/docs/cli/reference-agents); [config](https://infisical.com/docs/cli/project-config)).
- **Onde fica a sessão:** "Credentials are kept in your system keyring". No Windows, entendo que isso é o Credential Manager **[inferência]**. O vault `file` guarda tudo cifrado em `~/infisical-keyring` ([CLI reference](https://infisical.com/docs/cli/reference-agents)).
- **`.infisical.json` virou `.infisical.yaml`.** O `init` atual grava `.infisical.yaml`. O `.infisical.json` é o formato antigo, ainda lido, e se os dois existirem vale o YAML ([config](https://infisical.com/docs/cli/project-config)). Conteúdo padrão:

  ```yaml
  version: 1
  general: {}
  secrets-management:
      project-id: <project-id>
  ```

  Campos opcionais: `general.domain`, `secrets-management.environment`, `secrets-management.secret-path` e `secrets-management.overrides.git-branch` (branch → ambiente).
- **Pode ser commitado no repositório público?** Sim. A doc diz: "Neither file includes any sensitive values, so both are safe to commit to version control" ([config](https://infisical.com/docs/cli/project-config)). O que vaza é o ID do projeto e, se houver `general.domain`, a região. Sem login, isso não dá acesso a nada. **Não** usar `overrides.git-branch` mapeando `main` para produção: o projeto `dev` só tem `dev`.

### 4.3 Rodar com os segredos injetados

O comando canônico hoje é `infisical secrets-manager run` (alias `sm`). O `infisical run` antigo ficou escondido, mas continua funcionando ([guia local](https://infisical.com/docs/documentation/getting-started/cli); [PR de docs #9177](https://github.com/Infisical/infisical/pull/9177)). Flags: `--env` (padrão `dev`), `--path` (padrão `/`, repetível), `--recursive`, `--include-imports` (padrão true), `--command`/`-c` e `--watch`. Por padrão só a raiz da pasta é injetada ([CLI reference](https://infisical.com/docs/cli/reference-agents)).

Exemplos para o Cota Certa, no Git Bash:

```bash
# Testes do domínio e das Functions (o Deno lê o ambiente do processo com --allow-env)
infisical sm run --env=dev --path=/edge -- deno test --allow-env supabase/functions

# Supabase local: o config.jsonc usa env(...) (Twilio, captcha).
# A doc do Supabase diz que a CLI lê o .env na raiz do projeto; não diz se lê o ambiente do processo [não verificado].
infisical sm run --env=dev --path=/auth -- supabase start

# Flutter Web: só valores PÚBLICOS. Tudo o que entra em --dart-define fica embutido no JS.
infisical sm run --env=dev --path=/app -- bash -c 'cd app && flutter run -d chrome \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY" \
  --dart-define=CAPTCHA_SITE_KEY="$CAPTCHA_SITE_KEY"'
```

- **Edge Functions locais:** o stack local lê `supabase/functions/.env` no `supabase start`, e `functions serve` aceita `--env-file` ([secrets das Functions](https://supabase.com/docs/guides/functions/secrets)). Ou seja, as Functions **não** recebem o ambiente do processo do `infisical run` **[inferência]**. Para elas é preciso um arquivo:

  ```bash
  infisical sm export --env=dev --path=/edge --format=dotenv --output-file=supabase/functions/.env
  ```

  `export` aceita `dotenv`, `dotenv-export`, `dotenv-eval`, `csv`, `json` e `yaml`. O comando antigo `infisical export` ainda funciona ([CLI reference](https://infisical.com/docs/cli/reference-agents)).
- **Riscos de escrever `.env`:**
  - O arquivo fica em texto puro no disco. Agentes e qualquer processo da máquina o leem.
  - Cada git worktree precisa do próprio arquivo: arquivos não rastreados não são copiados.
  - Ele envelhece: o valor fica velho quando alguém troca o segredo no Infisical.
  - O `.gitignore` atual já cobre `.env` e `.env.*` em qualquer pasta, mas um `git add -f` ou outra ferramenta pode vazar o arquivo.

  Mitigação: só valores **sandbox** no projeto `dev`, `export` logo antes de subir o stack, e apagar o arquivo depois (`rm supabase/functions/.env`) **[opinião]**.
- `--dart-define-from-file` com arquivo `.env` existe como proposta no Flutter ([flutter#128667](https://github.com/flutter/flutter/issues/128667)), mas não confirmei que foi aceita na 3.50 **[não verificado]**. Use `--dart-define` explícito.
- No PowerShell funciona o mesmo `infisical sm run --env=dev -- <cmd>`. Com `--command`, o shell que o Windows usa **[não verificado]**. Prefira o Git Bash, que é o que os scripts do repositório usam.

---

## 5. CI, Supabase e Cloudflare

### 5.1 Opção A (recomendada no Free): Secret Sync Infisical → GitHub Environments

- **Escopos:** Organization, Repository ou **Repository Environment**. Este último só existe para secrets de Actions ([sync GitHub](https://infisical.com/docs/integrations/secret-syncs/github)).
- **Conexão:** GitHub App (recomendado), OAuth (`repo` + `admin:org`) ou PAT ([mesma fonte](https://infisical.com/docs/integrations/secret-syncs/github)). Usar o GitHub App instalado só no repositório `cota-certa`.
- **Opções do sync:**
  - "Overwrite Destination Secrets" na carga inicial: apaga no destino o que não existe no Infisical.
  - Key Schema (`{{secretKey}}`, `{{environment}}`).
  - Auto-Sync.
  - "Disable Secret Deletion".

  O sync é **só de ida**: "GitHub doesn't support importing secrets" ([mesma fonte](https://infisical.com/docs/integrations/secret-syncs/github)). "Secret Syncs are the source of truth for connected third-party services": uma edição manual no GitHub será sobrescrita ([visão geral dos syncs](https://infisical.com/docs/integrations/secret-syncs/overview)).
- **Variáveis (`vars`):** a doc fala só de *secrets*. Que o sync grave GitHub *variables* **[não verificado]**. Então `SUPABASE_PROJECT_REF`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `PAGES_PROJECT`, `SITE_URL`, `BOLAO_SMOKE` e `BACKUP_AGE_RECIPIENT` **continuam como vars do GitHub, cadastradas à mão**. Nenhuma é segredo.
- **Vantagens no Free:**
  - Não gasta identidade.
  - Os workflows não mudam.
  - O revisor obrigatório do Environment `producao` continua escondendo os segredos até a aprovação ([environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)).
  - O GitHub mascara como sempre.
  - Se o Infisical cair, o deploy não para.
- **Desvantagens:**
  - O segredo existe em dois lugares.
  - Revogar no Infisical não apaga do GitHub se "Disable Secret Deletion" estiver ligado.

### 5.2 Opção B (com plano pago ou com vaga sobrando): `Infisical/secrets-action` + OIDC

- **Versão:** última release **v1.0.18**, de 2026-09-14 ([API de releases](https://api.github.com/repos/Infisical/secrets-action/releases/latest)). A tag aponta para o commit `d2e351f16c6ca20d17c85e6c992e04bdeb64e87d` ([ref da tag](https://api.github.com/repos/Infisical/secrets-action/git/ref/tags/v1.0.18)). Fixar como `Infisical/secrets-action@d2e351f16c6ca20d17c85e6c992e04bdeb64e87d # v1.0.18`.
- **Autenticação:** `method: universal | oidc | aws-iam`, com padrão `universal`. Para OIDC basta `identity-id`, sem nenhum segredo no GitHub ([README da action](https://github.com/Infisical/secrets-action)). Preferir OIDC: com Universal Auth, o `client-secret` vira mais um segredo de longa duração no GitHub.
- **Mascaramento:** no modo `export-type: env`, o código chama `core.setSecret(value)` antes de `core.exportVariable` ([código da action](https://github.com/Infisical/secrets-action/blob/main/src/index.ts)). No modo `file`, ele grava o `.env` **sem** mascarar. **Nunca usar `file`**.
- **Configurar a identidade com OIDC do GitHub** ([OIDC GitHub](https://infisical.com/docs/documentation/platform/identities/oidc-auth/github)):
  1. Organização › Access Control › Machine Identities › Create (papel de organização: No Access).
  2. Em Authentication, remover Universal Auth e adicionar OIDC Auth.
  3. Preencher os campos:
     - Discovery URL e Issuer: `https://token.actions.githubusercontent.com`.
     - **Subject:** este repositório foi criado depois de 15/07/2026, então usa o **formato imutável com IDs**. Sem os IDs, o login dá 403 ([OIDC GitHub](https://infisical.com/docs/documentation/platform/identities/oidc-auth/github); [GitHub OIDC reference](https://docs.github.com/en/actions/reference/security/oidc)). O prefixo conferido com `gh api repos/V-G-Devs/cota-certa/actions/oidc/customization/sub` em 2026-12-02 é `repo:V-G-Devs@289020585/cota-certa@1481131985`. Valores dos subjects:
       - identidade do ensaio: `repo:V-G-Devs@289020585/cota-certa@1481131985:environment:ensaio`;
       - identidade da produção: `...:environment:producao`.

       O formato `:environment:<nome>` vale quando o job referencia um environment ([GitHub OIDC reference](https://docs.github.com/en/actions/reference/security/oidc)).
     - Audiences: `https://github.com/V-G-Devs`.
     - Access Token TTL curto (ex.: 600 s) em vez do padrão de 30 dias, e Max Uses baixo.
  4. No projeto: Access Control › Machine Identities › Add › papel **Viewer**.
  5. No workflow:
     - `permissions: id-token: write` só no job que precisa;
     - o passo:

       ```yaml
       uses: Infisical/secrets-action@d2e351f… # v1.0.18
       with: { method: oidc, identity-id: ${{ vars.INFISICAL_IDENTITY_ID }}, project-slug: cota-certa-producao, env-slug: producao, secret-path: /ci }
       ```
- **Custo de vagas:** uma identidade por ambiente (ensaio, producao e talvez producao-leitura) gasta 2–3 das 5 vagas do Free. Com dono, colaboradores e agentes, não cabe. No Pro, cada identidade custa US$ 20/mês ([preços](https://infisical.com/pricing)).
- **PRs de fork no repositório público:**
  - O GitHub não passa segredos a workflows de PR vindos de fork, e o `GITHUB_TOKEN` fica só leitura ([eventos](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows)).
  - As permissões de escrita viram leitura em forks ([workflow syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax)). Então `id-token: write` não deve valer e o OIDC falha **[inferência; a doc de OIDC não fala de forks]**.
  - Nas duas opções, o job `dry-run-ensaio` já tem a guarda `head.repo.full_name == github.repository`. Mantê-la.
  - Com OIDC, o subject restrito a `environment:ensaio` ou `environment:producao` já barra um job de PR, que teria subject `:pull_request`.

### 5.3 Supabase (secrets das Edge Functions)

- **Existe sync oficial** ([sync Supabase](https://infisical.com/docs/integrations/secret-syncs/supabase)).
  - A conexão usa um **Personal Access Token** do Supabase ([conexão Supabase](https://infisical.com/docs/integrations/app-connections/supabase)).
  - O código chama `GET/POST/DELETE /v1/projects/{ref}/secrets` em lotes de 100 ([cliente](https://github.com/Infisical/infisical/blob/main/backend/src/services/app-connection/supabase/supabase-connection-public-client.ts); [funções do sync](https://github.com/Infisical/infisical/blob/main/backend/src/services/secret-sync/supabase/supabase-sync-fns.ts)).
  - Esse endpoint exige a permissão `edge_functions_secrets_write` ([API Supabase](https://supabase.com/docs/reference/api/v1-bulk-create-secrets)), ou seja, são os secrets das Edge Functions.
- **Limites e cuidados:**
  - Só de ida: "Supabase does not support importing secrets" ([sync Supabase](https://infisical.com/docs/integrations/secret-syncs/supabase)).
  - **Nomes com `SUPABASE_` são rejeitados** pelo Supabase ([secrets das Functions](https://supabase.com/docs/guides/functions/secrets)). O sync só protege da *remoção* os quatro internos (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_DB_URL`) ([funções do sync](https://github.com/Infisical/infisical/blob/main/backend/src/services/secret-sync/supabase/supabase-sync-fns.ts)). **Não pôr nenhum `SUPABASE_*` na pasta `/edge`.**
  - **O PAT alcança todos os projetos da conta Supabase** e fica guardado no Infisical. Se o painel aceitar token com escopo (`edge_functions_secrets_write` só), usar esse **[não verificado se a conexão do Infisical aceita token fino]**.
  - Ligar **"Disable Secret Deletion"** na primeira carga para não apagar nada criado à mão.
- **Não cobre:** o **Vault** (`vault.secrets`, lido pelo `pg_cron`) e as configurações do **Auth** hospedado (Twilio, segredo do Turnstile). Não achei sync oficial para eles **[não verificado]**. Eles ficam no Infisical só como cópia de referência (pastas `/vault` e `/auth`), aplicados à mão como o F17 já prevê.

### 5.4 Cloudflare Pages

- Existe sync oficial para o ambiente **preview ou production** de um projeto Pages, com tipo "Secret" (oculto no painel) ou "Text" ([sync Pages](https://infisical.com/docs/integrations/secret-syncs/cloudflare-pages)). O token precisa de **Account › Cloudflare Pages › Edit** e **Account › Account Settings › Read** ([conexão Cloudflare](https://infisical.com/docs/integrations/app-connections/cloudflare)).
- Para o Cota Certa só interessa se as Pages Functions (`/b/*`, `/v/*`) precisarem de variáveis de runtime. O build Flutter recebe tudo por `--dart-define` no CI. É opcional: cada um gasta 1 dos 10 syncs.

---

## 6. Proposta concreta para o Cota Certa

### 6.1 Organização, projetos e pastas (só nomes)

**Organização** "Cota Certa", na conta pessoal do dono, região US ou EU (escolher uma vez). MFA obrigatório para todos.

**Projeto `cota-certa-dev`** (ambiente `dev` = local; valores de sandbox ou de teste)

| Pasta | Segredos | Destino |
|---|---|---|
| `/edge` | `ABACATEPAY_CHAVE_PUBLICA_HMAC` (sandbox), `URL_WEBHOOK_COTA`, `CHAVE_CIFRA_CAMPOS` (de teste), `TAREFAS_TOKEN`, `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT`, `CARIMBO_TEMPO_URL`, `RESULTADOS_API_URL` | `infisical sm export` → `supabase/functions/.env` e `sm run` do `deno test` |
| `/auth` | `SUPABASE_AUTH_SMS_TWILIO_ACCOUNT_SID`, `SUPABASE_AUTH_SMS_TWILIO_MESSAGE_SERVICE_SID`, `SUPABASE_AUTH_SMS_TWILIO_AUTH_TOKEN`, `SUPABASE_AUTH_CAPTCHA_SECRET` | `sm run -- supabase start` (preenche os `env(...)` do `config.jsonc`) |
| `/app` | `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `CAPTCHA_SITE_KEY`, `URL_PUBLICA` (todos públicos) | `--dart-define` |

Os nomes vêm dos planos F03, F14, F16 e F17. Conferir com `grep` quando cada fase existir. As chaves do Supabase local são as padrão do `supabase status` e não são segredo real.

**Projeto `cota-certa-ensaio`** (ambiente `ensaio`)

| Pasta | Segredos | Destino |
|---|---|---|
| `/ci` | `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_PASSWORD`, `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID` | Sync → GitHub Environment `ensaio` |
| `/edge` | os mesmos nomes de `dev/edge`, com valores do ensaio | Sync → Supabase (projeto ensaio) |
| `/vault` | `token_servico`, `token_tarefas`, `url_funcoes`, `cifra_dispositivo`, `cifra_chave_pix`, `chave_dados_v1`, `chave_token_cota_v1`, `url_publica` (lista conferida por `scripts/lancamento/verificar_segredos.sh`) | só referência; aplicado à mão |
| `/auth` | Twilio e Turnstile do ensaio. Provedor Twilio Verify desde 10/12/2026: `SUPABASE_AUTH_SMS_TWILIO_ACCOUNT_SID`, `SUPABASE_AUTH_SMS_TWILIO_AUTH_TOKEN`, `SUPABASE_AUTH_SMS_TWILIO_VERIFY_MESSAGE_SERVICE_SID` (ver `docs/lancamento/sms-e-login.md`) | só referência; painel do Auth |

**Projeto `cota-certa-producao`** (ambiente `producao`; **só o dono é membro**)

| Pasta | Segredos | Destino |
|---|---|---|
| `/ci` | igual ao do ensaio, com valores de produção | Sync → GitHub Environment `producao` |
| `/ci-leitura` | import de `/ci` só com `SUPABASE_ACCESS_TOKEN` e `SUPABASE_DB_PASSWORD` (para o noturno) | Sync → GitHub Environment `producao-leitura` |
| `/edge`, `/vault`, `/auth` | como no ensaio | Sync → Supabase (prod), mais o manual |

Total de syncs: GitHub ×3 + Supabase ×2 = **5 de 10**. Sobram 2 para o Pages, se precisar.

> **Alternativa com um projeto só** (`dev`/`ensaio`/`producao` como 3 ambientes, que é exatamente o limite do Free): só faz sentido se for confirmado que o Free permite restringir um Member a um ambiente (No Access + Additional Privileges). Senão, todo colaborador Member lê produção ([RBAC](https://infisical.com/docs/documentation/platform/access-controls/role-based-access-controls)).

### 6.2 Papéis (5 identidades no Free)

| Quem | Org | `cota-certa-dev` | `cota-certa-ensaio` | `cota-certa-producao` |
|---|---|---|---|---|
| Dono | Admin | Admin | Admin | Admin |
| Colaborador 1–2 | Member | Member | Viewer (se precisar depurar o ensaio) | — (não é membro) |
| `agentes-dev` (identidade de máquina) | No Access | **Viewer** | — | — |
| CI | — | — | sync (não é identidade) | sync |

Com 3 colaboradores e a identidade dos agentes, as 5 vagas se esgotam. Um quarto colaborador, ou uma identidade de CI, obriga a ir para o Pro.

**Agentes de IA:**
- `agentes-dev` com Universal Auth: client secret com TTL (ex.: 30 dias) e Access Token TTL curto.
- O client secret vai numa variável de usuário do Windows de quem roda os agentes, nunca num arquivo do repositório.
- Os agentes rodam `infisical sm run --token "$INFISICAL_TOKEN" --projectId <id-dev> --env=dev ...` ([quickstart](https://infisical.com/docs/cli/usage); [CLI reference](https://infisical.com/docs/cli/reference-agents)).
- **Não** deixar os agentes usarem a sessão do humano no keyring, porque herdariam o acesso do humano ao ensaio.
- O Infisical recomenda o produto separado "Agent Vault" para agentes ([secrets management](https://infisical.com/platform/secrets-management)). Não avaliei **[não verificado]**.

### 6.3 O que fica fora do Infisical

| Item | Por quê | Onde fica |
|---|---|---|
| Chave **privada** `age` dos backups | O Infisical Cloud decifra no servidor ([segurança](https://infisical.com/docs/internals/security)); quem tem essa chave lê o dump com dados pessoais | Offline, com o dono (gerenciador de senhas pessoal ou mídia offline). No GitHub só a pública, `BACKUP_AGE_RECIPIENT` |
| `service_role` / secret keys do Supabase | Já injetadas nas Functions (`SUPABASE_SECRET_KEYS`, legado `SUPABASE_SERVICE_ROLE_KEY`) ([secrets das Functions](https://supabase.com/docs/guides/functions/secrets)); o sync nem consegue gravar `SUPABASE_*` | Plataforma Supabase |
| Senhas, MFA e códigos de recuperação das contas (Infisical, GitHub, Supabase, Cloudflare, AbacatePay) | São a raiz de confiança. Guardá-las no Infisical é circular | Gerenciador de senhas pessoal |
| Dumps, dados de participantes | Não são segredos de configuração | Bucket privado cifrado (já decidido) |

**Problema do bootstrap:** a raiz passa a ser o login do dono no Infisical, mais a App Connection do GitHub e o PAT do Supabase guardados lá. Quem tomar a conta do dono no Infisical empurra segredos para produção pelo sync. Mitigações: MFA, organização com 1 Admin, PAT do Supabase com o menor escopo possível e revisão periódica das App Connections **[opinião]**.

**Saída de um colaborador:**
1. Remover da organização (libera a vaga).
2. **Rotacionar tudo** o que ele podia ler (`dev` e, se tinha acesso, `ensaio`), porque o Free não tem audit log para mostrar o que ele leu.
3. Rodar o sync de novo.
4. Apagar os `.env` exportados nas máquinas dele, se forem do time.

Para identidade de máquina: apagar o client secret ou a identidade. Há uma janela de até 12 minutos em que um token revogado ainda pode passar ([machine identities](https://infisical.com/docs/documentation/platform/identities/machine-identities)).

### 6.4 Mudanças no CI (alto nível)

- **Opção A (recomendada):** **nenhuma mudança** em `ci.yml`, `deploy-ensaio.yml`, `deploy-producao.yml` ou `noturno.yml`. Os nomes `secrets.SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_PASSWORD`, `CLOUDFLARE_API_TOKEN` e `CLOUDFLARE_ACCOUNT_ID` passam a ser escritos pelo sync. As `vars` continuam manuais. No Manual §6, "Ligar o deploy" passa a dizer "cadastrar no Infisical e rodar o sync", em vez de cadastrar no GitHub.
- **Opção B (futuro):** em cada job com `environment:`:

  ```diff
   jobs:
     banco:
       environment: producao
  +    permissions: { contents: read, id-token: write }
  -    env:
  -      SUPABASE_ACCESS_TOKEN: ${{ secrets.SUPABASE_ACCESS_TOKEN }}
  -      SUPABASE_DB_PASSWORD: ${{ secrets.SUPABASE_DB_PASSWORD }}
       steps:
  +      - uses: Infisical/secrets-action@d2e351f16c6ca20d17c85e6c992e04bdeb64e87d # v1.0.18
  +        with:
  +          method: oidc
  +          identity-id: ${{ vars.INFISICAL_IDENTITY_ID }}
  +          domain: https://app.infisical.com   # ou https://eu.infisical.com
  +          project-slug: cota-certa-producao
  +          env-slug: producao
  +          secret-path: /ci
  ```

  Em seguida: apagar os secrets do GitHub Environment e manter `actionlint` e Dependabot cobrindo a action nova.

### 6.5 Comandos de dev (para o Manual)

```bash
winget install infisical && infisical --version
infisical login                      # mesma região para o time todo
infisical init                       # escolhe cota-certa-dev; commitar .infisical.yaml
infisical sm export --env=dev --path=/edge --format=dotenv --output-file=supabase/functions/.env
infisical sm run --env=dev --path=/auth -- supabase start
infisical sm run --env=dev --path=/edge -- deno test --allow-env supabase/functions
infisical sm run --env=dev --path=/app -- bash -c 'cd app && flutter run -d chrome --dart-define=SUPABASE_URL="$SUPABASE_URL" --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY"'
rm supabase/functions/.env           # ao terminar
```

O `scripts/portao-verde.sh` pode continuar sem Infisical, porque os testes não devem depender de credencial real **[opinião]**.

### 6.6 Checklist de migração

1. [ ] Dono aprova D-17 (abaixo) e escolhe a região (US ou EU).
2. [ ] Criar a conta e a organização no Infisical Cloud, com MFA. Guardar os códigos de recuperação fora do Infisical.
3. [ ] Criar os projetos `cota-certa-dev`, `cota-certa-ensaio` e `cota-certa-producao`, renomear o ambiente de cada um (`dev`, `ensaio`, `producao`) e apagar os ambientes que sobrarem.
4. [ ] Criar as pastas e cadastrar os segredos de `dev` (valores sandbox).
5. [ ] Convidar os colaboradores (Member em `dev`) e criar `agentes-dev` (Viewer em `dev`, Universal Auth com TTL).
6. [ ] `infisical init` na raiz; commitar `.infisical.yaml` numa branch com PR.
7. [ ] Atualizar o Manual §1 e §6 com a instalação e os comandos da 6.5.
8. [ ] (F17) Criar a App Connection do GitHub (GitHub App só no repositório) e os 3 syncs para os Environments, com "Disable Secret Deletion" ligado na primeira carga. Conferir no GitHub que os nomes chegaram.
9. [ ] (F17) Criar a App Connection do Supabase (PAT de menor escopo) e os 2 syncs para `/edge`. Rodar `scripts/lancamento/verificar_segredos.sh <ref>`.
10. [ ] Aplicar Vault e Auth à mão a partir das pastas de referência.
11. [ ] Apagar os valores antigos de onde não pertencem mais (`.env` locais soltos, notas).
12. [ ] Registrar em `docs/lancamento/segredos.md` (F17) a coluna "fonte: Infisical / projeto / pasta".

### 6.7 Conflitos com D-11 e proposta de D-17

**Onde conflita:**
- D-11 diz que os segredos do servidor "ficam nos secrets das Edge Functions do Supabase e Supabase Vault". Eles continuam lá em runtime, mas a **fonte de verdade** passa a ser o Infisical, e o Supabase recebe uma cópia por sync.
- D-11 diz que o build usa valores "vindos dos secrets do GitHub Actions". Continua assim, mas escritos pelo sync.
- D-11 diz que o `.env` local "nunca versionado". Continua, mas agora ele é **gerado** por `infisical sm export` e descartável.
- O CLAUDE.md diz "segredos ficam nos secrets do Supabase", e a skill `infisical-env` está marcada "não se aplica". Ela continua não se aplicando, porque é da instância da Prefeitura. A frase do CLAUDE.md precisa citar D-17.

**Texto proposto:**

> ## D-17 · Infisical Cloud próprio como fonte dos segredos do time
> Os valores de configuração e credenciais que o time compartilha passam a ter **uma fonte**: uma organização **pessoal do Gava no Infisical Cloud** (nunca a instância da Prefeitura), região escolhida uma vez, com MFA para todos.
> - Projetos `cota-certa-dev` (ambiente `dev`), `cota-certa-ensaio` (`ensaio`) e `cota-certa-producao` (`producao`). Só o Gava é membro de `producao`. Agentes de IA usam a identidade `agentes-dev`, que só lê `dev`.
> - O GitHub Environments (`ensaio`, `producao`, `producao-leitura`) e os secrets das Edge Functions de cada projeto Supabase são **cópias** escritas pelo Secret Sync do Infisical. Ninguém edita o destino à mão. Vault e configurações do Auth são aplicados à mão a partir das pastas de referência.
> - Desenvolvimento local: `infisical sm run`. O `supabase/functions/.env` só existe gerado por `infisical sm export` e é apagado depois. Continua fora do git.
> - Ficam **fora** do Infisical: a chave privada `age` dos backups, senhas, MFA e códigos de recuperação das contas, e dados de participantes ou dumps.
> - Saída de alguém do time: remover do Infisical e **rotacionar** tudo o que a pessoa podia ler.
> A regra de D-11 continua: nenhuma credencial real no código, em `.env` versionado ou em docker-compose. D-17 substitui só o "onde nasce" de D-11.
> Por quê: compartilhar chaves sem mandar por chat, ter um lugar para trocar e revogar e caber no plano Free (5 identidades, 3 ambientes por projeto, 10 syncs).
> Limite aceito: o Free não tem audit log, histórico de versões nem aprovações. O portão de produção continua sendo o revisor do Environment `producao` no GitHub.

---

## 7. Fontes

**Infisical (site e docs)**
- Preços: https://infisical.com/pricing
- Produto Secrets Management: https://infisical.com/platform/secrets-management
- Segurança (criptografia): https://infisical.com/docs/internals/security
- Arquitetura Cloud (regiões): https://infisical.com/docs/internals/architecture/cloud
- RBAC: https://infisical.com/docs/documentation/platform/access-controls/role-based-access-controls
- Additional privileges: https://infisical.com/docs/documentation/platform/access-controls/additional-privileges
- Projeto (ambientes, pastas, overrides): https://infisical.com/docs/documentation/platform/secrets-mgmt/project
- Referências e imports: https://infisical.com/docs/documentation/platform/secret-reference
- PITR: https://infisical.com/docs/documentation/platform/pit-recovery
- Audit logs: https://infisical.com/docs/documentation/platform/audit-logs
- Change policies (aprovações): https://infisical.com/docs/documentation/platform/pr-workflows
- Rotação: https://infisical.com/docs/documentation/platform/secret-rotation/overview
- Machine identities: https://infisical.com/docs/documentation/platform/identities/machine-identities
- OIDC com GitHub: https://infisical.com/docs/documentation/platform/identities/oidc-auth/github
- CLI, instalação: https://infisical.com/docs/cli/install
- CLI, upgrade: https://infisical.com/docs/cli/upgrade
- CLI, quickstart (login, região): https://infisical.com/docs/cli/usage
- CLI, configuração de projeto (`.infisical.yaml`): https://infisical.com/docs/cli/project-config
- CLI, referência completa: https://infisical.com/docs/cli/reference-agents
- Guia de dev local: https://infisical.com/docs/documentation/getting-started/cli
- Secret syncs, visão geral: https://infisical.com/docs/integrations/secret-syncs/overview
- Sync GitHub: https://infisical.com/docs/integrations/secret-syncs/github
- Sync Supabase: https://infisical.com/docs/integrations/secret-syncs/supabase
- Conexão Supabase: https://infisical.com/docs/integrations/app-connections/supabase
- Sync Cloudflare Pages: https://infisical.com/docs/integrations/secret-syncs/cloudflare-pages
- Conexão Cloudflare: https://infisical.com/docs/integrations/app-connections/cloudflare

**Infisical (GitHub)**
- README e licença: https://github.com/Infisical/infisical
- PR de docs `secrets-manager` (#9177): https://github.com/Infisical/infisical/pull/9177
- Sync Supabase (código): https://github.com/Infisical/infisical/tree/main/backend/src/services/secret-sync/supabase
- Cliente da API Supabase (código): https://github.com/Infisical/infisical/blob/main/backend/src/services/app-connection/supabase/supabase-connection-public-client.ts
- `secrets-action` (README, código): https://github.com/Infisical/secrets-action, https://github.com/Infisical/secrets-action/blob/main/src/index.ts
- `secrets-action` última release e SHA da tag: https://api.github.com/repos/Infisical/secrets-action/releases/latest, https://api.github.com/repos/Infisical/secrets-action/git/ref/tags/v1.0.18
- Releases do CLI: https://github.com/Infisical/cli/releases

**Supabase**
- Secrets das Edge Functions (padrões, prefixo `SUPABASE_`, `.env` local): https://supabase.com/docs/guides/functions/secrets
- API `v1-bulk-create-secrets`: https://supabase.com/docs/reference/api/v1-bulk-create-secrets
- `env()` no config: https://supabase.com/docs/guides/local-development/managing-config

**GitHub**
- Environments: https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments
- OIDC (conceito): https://docs.github.com/en/actions/concepts/security/openid-connect
- OIDC (referência, formatos de subject): https://docs.github.com/en/actions/reference/security/oidc
- Eventos (PR de fork sem segredos): https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows
- Workflow syntax (permissões em forks): https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax

**Flutter**
- Proposta de `.env` no `--dart-define-from-file`: https://github.com/flutter/flutter/issues/128667

**Verificação local (2026-12-02)**
- `gh api repos/V-G-Devs/cota-certa` → `visibility: public`, `created_at: 2026-12-02`.
- `gh api repos/V-G-Devs/cota-certa/actions/oidc/customization/sub` → `use_immutable_subject: true`, `sub_claim_prefix: repo:V-G-Devs@289020585/cota-certa@1481131985`.
- `gh api orgs/V-G-Devs` → plano `free`.
