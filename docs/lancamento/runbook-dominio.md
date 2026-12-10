# Dominio e previas na borda — PGX-367 / F17.6

Escopo entregue no repositorio: Pages Functions `/b/:codigo` e `/v/:codigo`,
metatags OG/Twitter escapadas, empacotamento, cache, CSP, testes e gates.
Nenhum dominio, secret, projeto, politica Access ou deploy externo foi alterado.

## Contratos e decisoes

- `/b` pede `GET ${SUPABASE_URL}/functions/v1/gerar_previa_convite?codigo=...`.
  `/v` pede `GET ${SUPABASE_URL}/functions/v1/verificar_cota?codigo=...&formato=previa`.
  Ambos retornam `{titulo, descricao, imagem_url}`. O adaptador real de `/v`
  transforma cota inexistente em **200** com titulo de codigo nao encontrado;
  esse resultado publico e preservado, sem inventar uma cota verificada.
- A espera da Edge, incluindo o corpo, tem limite de 3500 ms e aborta a consulta.
  O limite antigo, de 1500 ms, perdia a Edge em partida a frio no ensaio.
  Erro HTTP/rede/JSON, contrato invalido e imagem nao HTTPS usam
  `Cota Certa · bolão entre amigos`, com `Cache-Control: no-store`; a previa
  real sai com `public, max-age=60`. O bootstrap continua no HTML. Indisponibilidade
  do proprio asset/index e falha de publicacao, nao falha de previa.
- Somente os tres campos publicos entram no HTML. As Edges sao responsaveis
  por produzir titulo/descricao sem dados de participantes; nao ha tentativa
  de reconhecer nomes livres por heuristica. Os testes integram seus geradores
  reais e verificam exclusao de campos privados. Nao se encaminham cookies,
  Authorization, query do visitante ou cabecalhos arbitrarios.
- `CHAVE_BORDA_PREVIA` autentica o repasse de `cf-connecting-ip` como
  `x-cota-ip-visitante` para o limite por visitante. A chave nunca entra no HTML,
  bundle ou log. Sem ela a Edge continua segura, mas pode limitar visitantes
  em conjunto pelo IP da borda. Configura-la antes de aceitar o ensaio.
- `ASSETS.fetch` busca `/`, que serve o index. Desvio intencional: Pages
  redireciona `/index.html` para `/`; buscar a raiz evita injetar num corpo 301.
- Respostas das Functions recebem CSP e `Cache-Control: public, max-age=60`
  explicitamente: `_headers` nao se aplica a Functions. ETag/content-length
  do index nao sao reutilizados depois de alterar o corpo.
- HTML, service workers e assets sem hash nao recebem cache longo. Desvio do
  plano: Flutter produz `main.dart.js`, bootstrap e assets com nomes estaveis;
  `immutable` nesses arquivos serviria versoes antigas apos deploy. Assets
  revalidam com ETag. Quando houver nomes realmente baseados no conteudo,
  adicionar regras especificas para eles com testes.
- A CSP permite Supabase HTTPS/WSS, Turnstile, CanvasKit/fontes gstatic e WASM.
  `unsafe-inline` e necessario para o script atual de instalacao/push do index
  e estilos Flutter; nao foi adicionado `unsafe-eval`. O wildcard Supabase
  permite o mesmo artefato em ensaio/producao sem gravar configuracao real.
- **Desvio corrigido em revisao:** nao usar `/* /index.html 200`. Pages aplica
  essa regra mesmo a JS/imagens existentes. `_redirects` restringe o proxy a
  `/bolao/*`; outras rotas usam o fallback SPA nativo. O empacotamento rejeita
  `404.html`, que desativaria esse fallback. O teste verifica que assets nao
  sao interceptados e que `/bolao/abc/pessoas` resolve para o index.
- A Edge de verificacao referencia `/og/verificacao.png`, ausente no app.
  O empacotamento copia a capa generica existente para esse caminho, apenas
  quando nao ha uma capa especifica. Nao se altera o contrato F13.9.

Fontes: [redirects e sua precedencia](https://developers.cloudflare.com/pages/configuration/redirects/),
[fallback SPA e URLs HTML](https://developers.cloudflare.com/pages/configuration/serving-pages/),
[headers de Functions](https://developers.cloudflare.com/pages/configuration/headers/),
[compilacao de Functions](https://developers.cloudflare.com/workers/wrangler/commands/pages/).

## Build e deploy

Os dois workflows existentes (PGX-263) executam, apos o build Flutter:

```bash
bash scripts/lancamento/preparar_hospedagem.sh
npx wrangler pages functions build app/build/borda/functions --outdir=app/build/web/_worker.js
```

O primeiro comando copia `_headers` e `_redirects` para app e painel, copia
`_routes.json` para o app e prepara **apenas cinco fontes de producao** em
`app/build/borda/functions`. Testes nao sao compilados nem publicados.
O segundo gera o worker executavel no artefato. Apenas copiar uma pasta de
fontes para os assets nao garante que o Wrangler a descubra.
Este e o desvio de empacotamento em relacao ao plano; a saida entregue ao Pages
contem o codigo compilado, em vez de TypeScript exposto como asset publico.

O deploy do app roda com `workingDirectory: app/build/web`, `pages deploy .`;
o painel com `workingDirectory: app/build/painel`. Assim o Wrangler nao descobre
por acidente a antiga `functions/b/[codigo].ts` da raiz, e o painel nao recebe
as rotas publicas. `_routes.json` limita invocacoes a `/b/*` e `/v/*`.
O workflow mantem os gates, ambientes, aprovacoes e rollback da PGX-263.

## Pendencias externas do Gava — nao executadas

Usar variaveis de sessao vindas do Infisical pessoal (D-17), nunca arquivo
versionado com credenciais, IDs de contas reais, codigos de cota reais ou
enderecos pessoais. Os comandos abaixo pressupõem as variaveis do ambiente
correto; executar primeiro no projeto de ensaio, depois no de producao.

### Bindings runtime (nao sao os defines do Flutter)

No Infisical, fornecer `SUPABASE_URL`, `CHAVE_BORDA_PREVIA`, `CHAVE_PROXY_CAIXA`,
`CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID` e `PAGES_PROJECT` ao processo.
Sincronizar a mesma `CHAVE_BORDA_PREVIA` nas duas Edges via processo D-17, e a
mesma `CHAVE_PROXY_CAIXA` na Edge `buscar_resultado` (proxy da CAIXA, PGX-477).
Aplicar no Pages a partir desse ambiente, sem escrever o valor em arquivo:

```bash
printf '%s' "$SUPABASE_URL" | npx wrangler pages secret put SUPABASE_URL --project-name="$PAGES_PROJECT"
printf '%s' "$CHAVE_BORDA_PREVIA" | npx wrangler pages secret put CHAVE_BORDA_PREVIA --project-name="$PAGES_PROJECT"
printf '%s' "$CHAVE_PROXY_CAIXA" | npx wrangler pages secret put CHAVE_PROXY_CAIXA --project-name="$PAGES_PROJECT"
npx wrangler pages secret list --project-name="$PAGES_PROJECT"
```

#### `CHAVE_PROXY_CAIXA` num comando só (PowerShell, validado no ensaio em 10/12)

Gerar a chave e gravar no Infisical e no Pages no **mesmo** comando, para o
valor não se perder entre janelas nem ficar diferente entre os dois. O comando
para no `Read-Host`: colar no Infisical (pasta `edge`), salvar, clicar em
Trigger Sync no Secret Sync e só então apertar Enter. Trocar o projeto Pages
na produção.

```powershell
$b = New-Object byte[] 32; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b); $k = ($b | ForEach-Object { $_.ToString('x2') }) -join ''; Set-Clipboard -Value $k; Read-Host 'Chave copiada. Cole no Infisical (edge > CHAVE_PROXY_CAIXA), salve, Trigger Sync e Enter'; $k | npx wrangler pages secret put CHAVE_PROXY_CAIXA --project-name=cota-certa-ensaio; 'hash: ' + ([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($k))).Replace('-','').ToLower()).Substring(0,8); Set-Clipboard -Value ' '
```

Conferir sem ver valor: o `hash:` impresso deve ser o começo do `value` de
`CHAVE_PROXY_CAIXA` em `supabase secrets list --remote=<ref> -o json`. Em
seguida, rodar o deploy (o Pages só usa binding novo em deploy novo) e testar
na mesma janela; o esperado é 401 sem a chave e 200 com ela:

```powershell
curl.exe -s -o NUL -w "%{http_code}`n" -H "x-cota-chave-proxy: $k" https://<dominio>/api/caixa/2900; Remove-Variable k, b
```

Cuidados vistos no ensaio: `$k` vazio grava segredo vazio no Pages (o proxy
passa a responder 401 a tudo); o `infisical` CLI desta máquina aponta para a
instância da Prefeitura, então não usá-lo para o Cota Certa.

Configurar os bindings de Production de **cada** projeto: ambos os workflows
publicam em `--branch=main`, inclusive o projeto de ensaio. Se usar previews,
configurar tambem Preview no painel Pages > Settings > Variables and Secrets.
O secret GitHub usado pelo build nao configura automaticamente o runtime Pages.
Reimplantar apos configurar bindings. Nao usar service role no Pages.
Conferir `URL_PUBLICA` nas Edges e `URL_FUNCAO_PREVIA` no gerador de convite,
apontando ao ambiente correspondente. A URL da imagem precisa ser publica.

### DNS e certificados

Registrar `cotacerta.app` e configurar os nameservers Cloudflare no registrador
(passo manual: painel do registrador > dominio > nameservers). Confirmar zona
ativa e projeto Pages antes de criar registros. Associar cada dominio ao
projeto primeiro, para o Pages emitir o certificado:

```bash
for dominio in cotacerta.app www.cotacerta.app; do
  jq -n --arg name "$dominio" '{name:$name}' |
    curl --fail-with-body -sS -X POST \
      "https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/pages/projects/$PAGES_PROJECT/domains" \
      -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" -H 'Content-Type: application/json' --data-binary @-
done
jq -n '{name:"equipe.cotacerta.app"}' |
  curl --fail-with-body -sS -X POST \
    "https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/pages/projects/$PAGES_PAINEL_PROJECT/domains" \
    -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" -H 'Content-Type: application/json' --data-binary @-
```

Em DNS > Records, conferir CNAME proxied do apex e `www` para
`cota-certa.pages.dev`, e `equipe` para `cota-certa-equipe.pages.dev` (usar os
nomes efetivos se os projetos diferirem). Apex requer zona/nameservers Cloudflare.
O Pages pode criar os registros durante a associacao; nao duplicar registros.
Conferir por comandos, sem alterar DNS neste trabalho:

```bash
nslookup -type=NS cotacerta.app
nslookup cotacerta.app
nslookup www.cotacerta.app
nslookup equipe.cotacerta.app
curl -fsSI https://cotacerta.app/
curl -fsSI https://www.cotacerta.app/
```

### Access do painel

No Zero Trust > Access > Applications > Add application > Self-hosted:
proteger `equipe.cotacerta.app`; politica Allow apenas para os emails da equipe,
sem regra Everyone/Bypass. Configurar tambem o hostname principal e aliases
de preview do projeto `cota-certa-equipe.pages.dev`, para nao contornar a
protecao pelo dominio tecnico. Repetir no painel de ensaio. Habilitar a
protecao de preview deployments no projeto Pages; nao confundir essa opcao
com protecao do hostname principal de producao.

Nao gravar emails pessoais aqui. MFA TOTP do Supabase continua obrigatorio
depois do Access. App publico e imagens OG devem continuar acessiveis ao
WhatsApp sem login. Verificacoes exatas, em sessao sem cookies:

```bash
curl -sSI https://equipe.cotacerta.app/
curl -sSI "https://$PAGES_PAINEL_PROJECT.pages.dev/"
curl -sSI "https://$ALIAS_PREVIEW_PAINEL.pages.dev/"
```

Esperado: redirecionamento para Access ou bloqueio, nunca index do painel com
200. Conferir manualmente: email fora da lista rejeitado, email autorizado
chega ao login/MFA do painel. Nao publicar o painel antes dessas verificacoes.

### Ensaio funcional e celulares

Com um convite ativo e token de verificacao do ambiente, definidos somente
na sessao (`CODIGO_CONVITE`, `TOKEN_COTA`, `SITE_URL`):

```bash
curl -fsS -A 'WhatsApp/2.23' "$SITE_URL/b/$CODIGO_CONVITE" | grep -c 'property="og:title"'
curl -fsS -A 'WhatsApp/2.23' "$SITE_URL/v/$TOKEN_COTA" | grep -c 'property="og:title"'
curl -fsS "$SITE_URL/b/$CODIGO_CONVITE" | grep 'property="og:description"'
curl -fsS "$SITE_URL/v/$TOKEN_COTA" | grep 'property="og:description"'
curl -fsS -o /dev/null -w '%{http_code}\n' "$SITE_URL/bolao/abc/pessoas"
curl -fsSI "$SITE_URL/flutter_bootstrap.js"
curl -fsSI "$SITE_URL/og/verificacao.png"
curl -fsSI "$SITE_URL/index.html"
curl -fsSI "$SITE_URL/flutter_service_worker.js"
```

Esperado: uma og:title por pagina; descricao especifica com contagens/situacao,
nao apenas fallback; rota profunda 200; JS e imagem com Content-Type correto;
index/service worker sem cache. `/index.html` pode responder 308 para `/`;
conferir tambem o destino com `curl -fsSLI "$SITE_URL/index.html"`.
Usar DevTools para verificar ausencia de bloqueios CSP e carregamento Flutter.
Colar ambos os links em conversa de teste do WhatsApp em Android e iPhone,
conferir capa/titulo e abertura da tela correta; recarregar a rota profunda.
Validar Turnstile, instalacao e push. Nao anexar dados pessoais ao repositorio.
Falha da Edge pode manter previa generica por ate 60 s no cache da borda;
o WhatsApp tem cache proprio independente. Registrar evidencia fora do git.

## Validacao local e limites desta execucao

```bash
deno fmt --check
deno lint
deno test hospedagem/functions
node --test scripts/testes/hospedagem_node_test.mjs
bash scripts/testes/hospedagem_test.sh
bash -n scripts/lancamento/preparar_hospedagem.sh scripts/testes/hospedagem_test.sh scripts/portao-verde.sh
actionlint -shellcheck= -pyflakes=
bash scripts/portao-verde.sh --sem-banco
```

Validacao de 2026-12-05 (revisao Opus 5.5): `deno test hospedagem/functions`
15 passaram (com e sem permissoes), `deno fmt --check` e `deno lint` limpos,
`HOSPEDAGEM OK`, `node --test` 15 passaram. Integracao contra as Edges locais
(`supabase functions serve`): `/b` com 404 da Edge vira metatags genericas com
status 200 e `Cache-Control: public, max-age=60`; `/v` injeta a previa real de
`verificar_cota?formato=previa`; codigo malicioso sai codificado num unico
parametro, sem desvio de caminho.

**Pendente (externo):** compilacao real do `_worker.js` pelo Wrangler e fumaca
no Pages do ensaio, validacao da CSP no navegador, celulares e WhatsApp.
Incluir `/b/TESTE/reservar` e `/entrar` na lista de curl do ensaio funcional:
dependem do fallback de SPA nativo do Pages (nao existe `404.html`).
