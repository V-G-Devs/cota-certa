# Manual do desenvolvedor — Cota Certa

Regras de como o Cota Certa é construído. Valem para pessoas e agentes, em todas as fases (F00…F17).
O plano de cada fase (`docs/superpowers/plans/2026-12-02-cota-certa/Fnn-*.md`) diz **o que** fazer; este manual diz **como**.
Em conflito, a ordem de autoridade é: `docs/fluxo/DECISOES.md` → plano mestre → plano da fase → este manual.

## 1. Ambiente

| Ferramenta | Versão fixada | Onde |
|---|---|---|
| Docker Desktop | atual | precisa estar ligado para o Supabase local |
| Supabase CLI | 3.5.0 | `~/.local/bin/supabase-dl` (release oficial do GitHub) e `supabase/setup-cli` no CI |
| Deno | 2.x | winget `DenoLand.Deno` |
| Flutter | 3.50.x stable | `D:\flutter` |

Particularidades das versões atuais (decididas na F00):
- O Supabase CLI 3.x usa `supabase/config.jsonc` (não `config.toml`).
- O Flutter 3.50 deprecou `package:flutter/material.dart`: use `package:material_ui/material_ui.dart`; delegates de idioma em `GlobalMaterialLocalizations.delegates`.
- `supabase_flutter`: `Supabase.initialize(publishableKey: …)` (o `anonKey` está deprecated). O define continua `SUPABASE_ANON_KEY`.
- `deno lint` com `no-import-prefix` desligado: testes importam `jsr:@std/assert@1` direto.
- Auth local (F03): copie `supabase/.env.example` para `supabase/.env` (fora do git) com Twilio fictício e o segredo de teste do Turnstile `1x0000000000000000000000000000000AA`; reinicie com `supabase stop && supabase start`. Números de teste `+55 69 90000-0001..3`, código `123456`. O CI define as mesmas variáveis (não são segredos).
- Despachos locais do Postgres para as Edge Functions (PGX-409): depois de `supabase start`, rode `bash scripts/preparar-local.sh`. Ele gera tokens de teste em `supabase/functions/.env.local` (fora do git; reaproveita os que já existirem) e grava no Vault local `url_funcoes` (`http://supabase_kong_cota-certa:8000/functions/v1`), `token_servico` e `token_tarefas` com os mesmos valores. Suba as funções com `supabase functions serve --env-file supabase/functions/.env.local`. Sem isso, fechar um bolão local não monta a lista, e os jobs de carimbo, resultado, rateio e avisos não chegam às Edge. Rode de novo após `supabase db reset`, que apaga o Vault. Teste: `COTA_F17_LOCAL=1 bash scripts/testes/preparar_local_test.sh`.
- Segredos do time (D-17): ficam no Infisical Cloud do projeto (`cota-certa-dev` para desenvolvimento). Instale com `winget install infisical`, entre com `infisical login` e rode `infisical init` uma vez, escolhendo `cota-certa-dev` (o `.infisical.yaml` só tem o ID do projeto e pode ser commitado). Use `infisical sm run --env=dev --path=<pasta> -- <comando>` para injetar os valores sem gravar arquivo. Se precisar do `supabase/functions/.env` para as Edge Functions locais, gere com `infisical sm export --env=dev --path=/edge --format=dotenv --output-file=supabase/functions/.env` e apague ao terminar. O portão verde e o CI não precisam do Infisical: os testes só usam valores de teste públicos.

## 2. Fluxo de trabalho

1. **Uma branch por fase** (`f01-dominio-puro`, `f02-banco-base`, …), PR para `main` no fim da fase. Nunca push direto na `main`.
2. **Linear** (projeto "Cota Certa"): ao começar a tarefa, issue atribuída ao Gava e em **In Progress**; ao terminar, comentário com commit e resultado dos testes e **Done**; o link do PR vai em todas as issues da fase.
3. **Um commit por tarefa do plano** (pode ser mais de um), mensagem `tipo(fNN): assunto` em português sem acento.
4. Desvio do plano só com justificativa escrita (comentário na issue e no PR).

## 3. TDD — sempre vermelho antes do verde

Para toda função nova ou mudança de comportamento:

1. **Escreva os testes primeiro**: o caso feliz, os limites e os erros que a especificação cita.
2. **Rode e veja falhar** pelo motivo certo (função inexistente ou resultado errado — não erro de digitação no teste). Um teste que passa antes da implementação está errado.
3. **Implemente o mínimo** para passar.
4. **Rode a suíte inteira** da área (não só o teste novo).
5. **Refatore** com a suíte verde.

Bug achado depois: primeiro um teste que reproduz o bug (vermelho), depois a correção (verde). Nunca "consertar" ajustando o teste para aceitar o comportamento errado.

## 4. Os três tipos de teste

| Tipo | Pergunta que responde | Onde fica | Nome do arquivo |
|---|---|---|---|
| **Unitário** | Esta função, isolada, faz o certo em cada caso? | ao lado do código | Deno `x_test.ts`; Dart `test/…/x_test.dart`; SQL `supabase/tests/database/Fnn_<assunto>.test.sql` |
| **Integração** | As peças funcionam juntas de verdade? (banco + RLS + papéis; TS ↔ Dart sobre os mesmos vetores; RPC chamada como `authenticated`/`anon`) | junto da área | Deno `x_integracao_test.ts`; Dart `test/integracao/…_test.dart`; SQL `Fnn_integracao_<assunto>.test.sql` |
| **Fumaça (smoke)** | O sistema sobe e o básico responde? Roda rápido e pega quebra grosseira | `tests/fumaca/` por área | Deno `supabase/functions/_shared/dominio/fumaca_test.ts`; SQL `supabase/tests/database/Fnn_fumaca.test.sql`; Dart `test/fumaca_test.dart` |

Exigências por área:
- **Domínio TS (F01+)**: unitários por função com os **vetores de ouro** de `vetores/*.json` como especificação; integração = o port Dart roda **os mesmos vetores** e chega aos mesmos bytes/hashes; fumaça = importar todos os módulos do domínio e rodar um caso de ponta a ponta (montagem → selo → conferência → rateio).
  - Os vetores ficam em `vetores/` na raiz (fora do pacote do app). Deno importa com `with { type: "json" }`; o Dart lê nos testes com `lerVetor(nome)` (`app/test/dominio/verificacao/vetores.dart`, `dart:io`, caminho `../vetores/<nome>.json`, porque `flutter test` roda em `app/`). O app não empacota os vetores. Paridade TS ↔ Dart em `app/test/integracao/`.
  - Vetor é contrato: mudar valor esperado exige nova versão do algoritmo (`lista-v2`, `sorteio-v2`, `montagem-v2`…).
- **Banco (F02+)**: unitários pgTAP por função/tabela; integração = cenários que exercitam RLS e grants **como os papéis reais** (`set local role authenticated` + `request.jwt.claims`, `anon`, `cota_equipe`, `service_role`), transições com trava e a cadeia de auditoria; fumaça = `supabase db reset` aplica todas as migrações e o seed, e um teste confere que as tabelas/funções centrais existem e o seed da Virada 2026 está lá.
- **App (Flutter)**: unitários de funções puras; widget tests das telas; fumaça = o app monta a raiz sem configuração e com configuração sem lançar exceção.
- Casos do **Review Focus** de cada plano viram testes explícitos (nomeie o teste com o item).

## 5. Portão verde

Nada vai para o PR sem o portão verde:

```bash
scripts/portao-verde.sh            # banco + domínio + app
scripts/portao-verde.sh --sem-banco  # quando outro trabalho está usando o Supabase local
```

O script roda, em ordem, e para no primeiro vermelho:
1. Banco: `supabase db reset && supabase test db` → `All tests successful.`
2. Domínio: `deno fmt --check && deno lint && deno test supabase/functions/_shared/dominio`
3. App: `flutter analyze && flutter test` → `No issues found!` e `All tests passed!`

O CI (`.github/workflows/ci.yml`) roda o mesmo e tem de estar verde nos três jobs (`banco`, `dominio`, `app`) antes do merge.

## 6. Pipelines (GitHub Actions)

Pesquisa e fontes: `docs/pesquisa/ci-cd-github-actions.md`.

| Workflow | Quando roda | O que faz |
|---|---|---|
| `ci.yml` | PR para `main`, push na `main` | `workflows` (actionlint), `banco` (db lint + pgTAP), `dominio` (Deno), `app` (analyze, test, build web), `android` (APK de debug), `ios` (build sem assinatura, runner macOS), `fumaca` (sobe o Supabase local, serve o build e roda `scripts/testes/smoke_test.sh`), `dry-run-ensaio` (só com deploy ligado). **`ci-ok`** resume tudo e é o check obrigatório da `main`. |
| `deploy-ensaio.yml` | depois do `ci` verde num push da `main` | migrações → Edge Functions → Web no Pages → `scripts/smoke.sh` no ensaio |
| `deploy-producao.yml` | tag `vX.Y.Z` | verifica (tag de commit da `main` com `ci-ok` verde) → **aprovação do Gava** (Environment `producao`) → backup criptografado → migrações → Functions → Web → fumaça → rollback da Web se a fumaça falhar |
| `noturno.yml` | todo dia 03:00 BRT | fumaça em produção e drift do banco; abre a issue "Noturno falhou" |
| `dependabot.yml` | semanal | atualiza actions, pacotes do app e do Deno |

Regras:
- Actions fixadas por SHA com o comentário da versão; `permissions` mínimas; nunca `pull_request_target`.
- O Supabase CLI 3.x mira o banco **local** por padrão: todo comando contra projeto hospedado leva `--remote="$REF"` (e `--yes` quando altera).
- O repositório é público: artefatos podem ser baixados por qualquer conta do GitHub. Backup só criptografado (`age`), nunca dump aberto.
- Banco não tem rollback automático: migrações **expand–contract** (primeiro acrescenta, depois de o código novo estar no ar remove), correção para frente, backup antes de produção.
- Versão nova em produção: `git tag v0.1.0 <commit da main> && git push origin v0.1.0`, depois aprovar no Actions.

### Apps Android e iOS (PGX-408)

- Identificador nas duas lojas: **`app.cotacerta`**. Não muda depois da primeira publicação; o teste `app/test/plataformas_test.dart` trava o valor.
- **Android, Play App Signing.** O Google guarda a chave final; nós guardamos só a **chave de envio** (upload key). Para criar (uma vez, fora do repositório):
  `keytool -genkeypair -v -keystore cota-certa-envio.jks -keyalg RSA -keysize 4096 -validity 10000 -alias envio`
  O arquivo `.jks` (em base64) e as senhas vão para o Infisical Cloud (D-17) como `CC_UPLOAD_KEYSTORE_B64`, `CC_UPLOAD_STORE_PASSWORD`, `CC_UPLOAD_KEY_ALIAS` e `CC_UPLOAD_KEY_PASSWORD`. Localmente, `app/android/key.properties` (no `.gitignore`) com `storeFile`, `storePassword`, `keyAlias` e `keyPassword`; no CI, as variáveis `CC_UPLOAD_*` (com `CC_UPLOAD_STORE_FILE` apontando para o `.jks` decodificado). Sem a chave, o release cai na de debug e o Gradle avisa.
- **iOS.** O CI compila com `--no-codesign`. A assinatura usa a conta Apple Developer (assinatura automática no Xcode, com o Team ID). O `Runner.entitlements` declara `applinks:cotacerta.app`; o App ID precisa da capacidade Associated Domains ligada.
- **Links que abrem o app** (`/b`, `/v`, `/verificar`, `/co-organizador`): dependem de o domínio servir `/.well-known/assetlinks.json` (pacote `app.cotacerta` + SHA-256 da chave de assinatura da Play) e `/.well-known/apple-app-site-association` (`<TeamID>.app.cotacerta`).

Ligar o deploy (F17, quando os projetos existirem): em cada Environment (`ensaio`, `producao`) ter os secrets (escritos pelo Secret Sync do Infisical, D-17; nunca editados à mão no GitHub) `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_PASSWORD`, `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `CAPTCHA_SITE_KEY`, `VAPID_PUBLIC_KEY` e as vars `SUPABASE_PROJECT_REF`, `PAGES_PROJECT`, `PAGES_PAINEL_PROJECT`, `SITE_URL`, `BOLAO_SMOKE` (opcional), `BACKUP_AGE_RECIPIENT` (só `producao`); por fim a var de repositório `DEPLOY_ATIVO=true`.

No Environment `producao-leitura`, sincronizar os secrets `SUPABASE_URL` e `SUPABASE_ANON_KEY` para a fumaca noturna, e `SUPABASE_ACCESS_TOKEN` e `SUPABASE_DB_PASSWORD` para o drift. Vars: `SITE_URL`, `SUPABASE_PROJECT_REF` e `BOLAO_SMOKE` (opcional).

Build e fumaca dos deploys usam os mesmos secrets `SUPABASE_URL` e `SUPABASE_ANON_KEY`. Detalhes e pendencias: [deploy Web](lancamento/deploy-web.md).

## 7. Regras de código (resumo das Global Constraints)

- Dinheiro sempre em centavos inteiros (`bigint`/`int`, sufixo `_ct`); nunca `float`/`double`. Multiplicações que passam de 2^53 usam `BigInt`.
- Horário `timestamptz`; fuso `America/Sao_Paulo`.
- Toda transição de estado do bolão é RPC `security definer`, `set search_path = ''`, com `select … for update` na linha do bolão.
- Erros de RPC: `P0001` com o código `snake_case` na mensagem; o app traduz em `app/lib/nucleo/erros.dart`.
- Segredos nascem no Infisical (D-17) e chegam ao Supabase e ao GitHub por sync; o Vault e as configurações do Auth são aplicados à mão. Nunca chave em código, `.env` versionado ou saída de log commitada. A chave privada `age` dos backups nunca vai para o Infisical.
- Textos de interface em pt-BR, frases curtas, sem emojis; nunca "checkout" nem "compre".

## 8. Antes de dizer "pronto"

- [ ] Todos os testes da tarefa foram vistos falhando e depois passando.
- [ ] Unitários, integração e fumaça da área existem e rodam.
- [ ] `scripts/portao-verde.sh` verde (ou `--sem-banco` com o motivo anotado).
- [ ] Issue do Linear atualizada.
- [ ] Mudou workflow? `actionlint` limpo. Mudou o smoke? `scripts/testes/smoke_test.sh` verde.
- [ ] CI verde no PR.
