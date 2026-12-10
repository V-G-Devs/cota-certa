# Deploy Web — PGX-263 / F17.5

## Escolha de integracao

Estendemos `deploy-ensaio.yml` e `deploy-producao.yml`; nao criamos um terceiro
`deploy.yml`, para evitar duas publicacoes por evento. Ensaio continua depois do
`ci` verde em push da main; dispatch de ensaio aceita somente main. Producao
continua por tag `v*` ancestral da main com `ci-ok` verde, ou dispatch dessa tag,
com Environment `producao`. A selecao de ambiente e feita pelo nome do workflow,
em vez de um input adicional. `DEPLOY_ATIVO` continua sendo o interruptor geral.

Ambos compilam app e `lib/painel/main_painel.dart` antes de qualquer upload.
`verificar_build.sh` examina ambos os diretorios, incluindo binarios e payloads
JWT decodificados; erros de leitura, diretorios vazios e links tambem bloqueiam.
Nao imprime conteudo encontrado. Requer Bash e Python 3 (biblioteca padrao).
O CI roda a regressao Bash e os dois builds com fixtures publicos, sem secrets.

D-11/D-17 prevalecem sobre o Manual §6: os quatro defines publicos chegam pelos
**secrets dos Environments**, sincronizados pelo Infisical. Nao sao credenciais
privilegiadas, mas nao devem ser misturados com as credenciais de deploy.
Os entrypoints ja leem os defines; validamos presenca no script de build sem
alterar o comportamento de inicializacao do app usado pelos testes de fumaca.

Desvio do scanner: o literal `service_role` presente no SDK e permitido para
evitar falso positivo. O scanner rejeita claim JSON `role: service_role`, JWT
privilegiado decodificado e `sb_secret_` com corpo de 20+ caracteres; nao e uma
busca indiscriminada pelo nome do papel. O mesmo desvio consta no plano F17.5.

Build e fumaca usam os mesmos secrets `SUPABASE_URL`/`SUPABASE_ANON_KEY`.

Rollback de producao so tenta voltar uploads concluidos, registrados nos outputs
`publicado_app` e `publicado_painel`. Falha antes de publicar nao reverte nada;
falha no segundo upload reverte somente o app. As publicacoes nao sao atomicas. Sem deployment anterior (primeiro deploy),
ou se a API de rollback falhar, a intervencao do Gava e obrigatoria. Banco nunca
e revertido. Rotas, Pages Functions, DNS e Cloudflare Access sao a entrega F17.6.

## Pendencias externas do Gava

1. Criar projetos Pages separados para app/painel em ensaio e producao; configurar
   `PAGES_PROJECT` e `PAGES_PAINEL_PROJECT` nas vars de cada Environment. Confirmar
   DNS e Access do painel antes de habilitar o deploy (F17.6).
2. Configurar Secret Sync do Infisical pessoal para cada Environment, conforme
   D-17: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `CAPTCHA_SITE_KEY`, `VAPID_PUBLIC_KEY`,
   `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `SUPABASE_ACCESS_TOKEN` e
   `SUPABASE_DB_PASSWORD`. Nunca usar service role como chave publica. Manter as
   vars existentes do Manual §6 para migracoes, fumaca e backup. Nao executar
   `gh secret set`: o destino e escrito exclusivamente pelo sync.
   Para `producao-leitura`, sincronizar `SUPABASE_URL` e `SUPABASE_ANON_KEY`
   (fumaca noturna), alem de `SUPABASE_ACCESS_TOKEN` e `SUPABASE_DB_PASSWORD`
   (drift); vars `SITE_URL`, `SUPABASE_PROJECT_REF` e `BOLAO_SMOKE` opcional.
   O `SITE_URL` do Environment tambem vira o `URL_PUBLICA` do build: e a base dos
   links de convite, QR e transparencia. Sem ele o `build_web.sh` falha.
3. No GitHub Settings > Environments > producao: exigir revisao do Gava,
   impedir autoaprovacao e permitir somente tags `v*`. Em ensaio permitir main.
   Esta protecao e externa e nao e criada pelo YAML. Conferir sem mostrar valores:

   ```bash
   gh api repos/V-G-Devs/cota-certa/environments/producao
   gh secret list --repo V-G-Devs/cota-certa --env ensaio
   gh secret list --repo V-G-Devs/cota-certa --env producao
   gh secret list --repo V-G-Devs/cota-certa --env producao-leitura
   ```

4. Depois dos projetos, sync e protecoes estarem prontos, habilitar e executar:

   ```bash
   gh variable set DEPLOY_ATIVO --repo V-G-Devs/cota-certa --body true
   gh workflow run deploy-ensaio.yml --repo V-G-Devs/cota-certa --ref main
   # TAG_RELEASE deve ser uma tag vX.Y.Z aprovada da main, criada pelo Gava.
   gh workflow run deploy-producao.yml --repo V-G-Devs/cota-certa --ref "$TAG_RELEASE"
   ```

5. Aprovar producao no Actions, conferir ambos os projetos Pages e registrar a
   execucao de fumaca. Nenhum destes passos externos foi executado nesta tarefa.

## Prova local sem credenciais

```bash
bash scripts/testes/verificar_build_test.sh
bash scripts/testes/verificar_build_python_test.sh
python -m pip install PyYAML==6.0.3
python scripts/testes/deploy_web_test.py
SUPABASE_URL=http://127.0.0.1:54321 \
SUPABASE_ANON_KEY=chave-publica-local \
CAPTCHA_SITE_KEY=1x00000000000000000000AA \
VAPID_PUBLIC_KEY=chave-publica-vapid-fixture \
URL_PUBLICA=https://cota-certa-ci.invalid \
bash scripts/lancamento/build_web.sh
bash scripts/lancamento/verificar_build.sh app/build/web app/build/painel
actionlint
```

Esperado: `TESTES BUILD OK`, dois builds release, `BUILD LIMPO`, actionlint sem
diagnosticos. Fixtures verificam compilacao, nao autenticacao ou envio de push.

Validacao da rodada 1 (2026-12-04): regressao do scanner vista vermelha e
verde; selecao Python e contratos de secrets/rollback tambem reproduzidos antes
da correcao. Rollback executado localmente com HTTP simulado para nenhum upload,
so app, so painel e ambos. Nenhuma chamada externa realizada.

Atualizacao da rodada 3 (2026-12-04): conforme evidencia informada pelo
revisor, o build real com os fixtures publicos acima foi executado para app e
painel, seguido de `BUILD LIMPO`. A limitacao anterior de `flutter pub get`
nao representa mais o estado dessa validacao. Isso comprova compilacao e
scanner; autenticacao, push e fumaca hospedada continuam pendentes.

Testes finais: `verificar_build_test.sh`, `verificar_build_python_test.sh` e
`deploy_web_test.py` verdes; actionlint 1.7.12 sem diagnosticos
(`-shellcheck= -pyflakes=`: validacao YAML/Actions, sem linters opcionais).
O portao `--sem-banco` passou nos scripts F17, mas parou em `deno fmt --check`
por `Permission denied` no executavel Deno; testes de dominio/app nao executados
por esse portao. A fumaca hospedada permanece pendencia externa do Gava.

## Revisao rodada 2 (2026-12-04)

Selecao de Python agora executa cada candidato e exige versao 3: ignora o
atalho WindowsApps quebrado, tenta `python` e retorna 2 se nenhum funcionar.
Teste vermelho reproduziu codigo 49 antes da correcao. O scanner usa lookahead
para detectar JWT sintetico apos `a.b=x.`; o teste retornava `BUILD LIMPO`
antes da correcao. Ambos ficaram verdes sem alterar o PATH da maquina.

Os quatro `scripts/testes/verificar_*_test.sh`, os dois testes de
`deploy_web_test.py`, o scanner no build existente e actionlint passaram.
O portao `bash scripts/portao-verde.sh --sem-banco` (sem resetar o banco
compartilhado) passou pelos scripts F17 e parou no Deno com `Permission denied`.
Pendente do Gava: repetir esse comando em ambiente com Deno/Flutter executaveis.
Para conferir a execucao hospedada: `gh run list --workflow deploy-producao.yml`.

Achado opcional do PyYAML: permanece fixado em 6.0.3, ainda sem hash.
A rede local bloqueou a consulta ao PyPI; nao foi inventado hash nem presumido
parser instalado no runner. Pendente do Gava, em ambiente com rede: obter os
artefatos com `python -m pip download --only-binary=:all: --no-deps PyYAML==6.0.3
--dest /tmp/pgx263-pyyaml`, conferir com
`python -m pip hash /tmp/pgx263-pyyaml/*.whl` e fixar os hashes dos artefatos
para o Python/plataforma do runner em requirements antes de usar
`python -m pip install --require-hashes -r scripts/testes/requirements.txt`.

## Revisao rodada 3 (2026-12-04)

`noturno.yml` usa agora `secrets.SUPABASE_URL` e
`secrets.SUPABASE_ANON_KEY` no Environment `producao-leitura`. A regressao
varre todos os workflows `.yml`/`.yaml`: falhou no noturno antes da troca e
passou depois. Suite Python: 3 testes OK; `verificar_build_test.sh` e
`verificar_build_python_test.sh`: OK antes e depois; scanner em
`app/build/web app/build/painel`: `BUILD LIMPO`. Actionlint 1.7.12 passou com
`-shellcheck= -pyflakes=` (linters opcionais nao executados).

`bash scripts/portao-verde.sh --sem-banco` passou pelos scripts F17 e parou
na linha 38: executavel Deno do WinGet com `Permission denied` (codigo 1).
Banco compartilhado foi preservado; dominio/app nao foram executados pelo
portao. Gava: repetir `bash scripts/portao-verde.sh --sem-banco` com Deno
executavel e executar `bash scripts/portao-verde.sh` em stack local descartavel
antes do PR. Nenhum arquivo de outra issue foi corrigido nesta rodada.

Commit solicitado bloqueado pelo ambiente: `.git` somente leitura;
`git add` falhou ao criar `.git/index.lock` com `Permission denied`.
Nao havia lock stale. Pendente executar o staging seletivo da PGX-263 e
`git commit -m "fix(f17): corrige deploy web e secrets noturnos (PGX-263)"
-m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"`
em ambiente com escrita no indice, sem incluir trechos de outras issues.
