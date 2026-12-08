# F17.8 — Teste de carga do pico de 30/12 (PGX-374)

## Situação

Esta é uma entrega de repositório. O projeto de ensaio (`cota-certa-ensaio`) **não foi
acessado** e a rodada alvo (500 bolões) **ainda não rodou**. Por isso a decisão do teto
(L-53) continua pendente e o limite vigente segue `total_cotas_max` 100, da seed da Virada.

O que já foi provado no Supabase local:

- `COTA_F17_LOCAL=1 bash scripts/testes/carga_integracao_test.sh`: faz o reset local e o
  seed de produção com o concurso **fictício 9999**. Testa as guardas (sem
  `confirmo_ensaio`, sem `ref_ensaio`, ref de outro projeto, concurso de número real,
  Vault apontando para fora). Depois cria 5 bolões x 10 cotas pelas RPCs reais, todos com
  o mesmo `fecha_em`. Espera o horário e roda o corpo do job `fechar_boloes`. O modo
  verificar precisa dar `5 de 5 fechados` e `venda dupla: nenhuma`, e
  `exigir_candidata=sim` precisa recusar (veja a limitação abaixo). Termina com um reset
  final.
- `node scripts/testes/carga_test.mjs` (portão verde, sem rede): toda RPC chamada pelo
  `pico_30_12.js` existe nas migrações com os mesmos nomes de parâmetro.
- Fumaça do k6 local com 3 bolões e `ESCALA=0.05`: resultado na seção
  [Rodadas](#rodadas).

Responsável pelas pendências externas: Gava.

## Peças

| Arquivo | Papel |
|---|---|
| `carga/preparar_carga.sql` | Exige psql 16+ (`\bind` para a senha não aparecer no texto da consulta). Gera a massa (`modo=preparar`) e confere o fechamento e a venda dupla (`modo=verificar`). Grava o manifesto para o k6. |
| `carga/pico_30_12.js` | Script do k6 com os 4 cenários e os limites (`thresholds`). |
| `scripts/testes/carga_test.mjs` | Contrato sem rede entre o script k6 e as RPCs. |
| `scripts/testes/carga_integracao_test.sh` | Integração da massa no Supabase local. Fica fora do portão verde porque reseta o banco, como `backup_integracao_test.sh`. |

Cenários do k6, com F = `fecha_em` (minutos x `ESCALA`):

| Cenário | Janela | O que faz |
|---|---|---|
| `convite_e_reserva` | F-60 a F-5 | Abre o convite pela Edge `obter_convite` (e `/b/:codigo` se `BASE` estiver definida), reserva 1 ou 2 cotas e informa o pagamento. Até 2.000 VUs. |
| `conciliacao` | F-30 a F+120 | Cada organizador, a cada 30 s, lista os informados (`listar_pessoas`) e confirma até 20 (`conciliar_pagamentos_manuais`). |
| `fechamento` | F+5 | Confere por `ler_painel` que todo bolão de carga está `fechado` ou `montado`. Qualquer outro estado reprova. |
| `leitura` | F a F+30 | `ler_painel`, `ler_transparencia` e `/v/:codigo` (com `BASE`). Até 3.000 VUs. |

Limites: RPC p95 < 800 ms e p99 < 2 s; `http_req_failed` < 0,5%; zero 5xx em
`reservar_cotas`; erros inesperados < 0,5% (inclui 404 em `obter_convite` e `/b`); todos os
bolões conferidos e fechados ou montados depois de F+5; checks > 99%. O "fechado com candidata até F+5" e a venda dupla são
medidos pelo `preparar_carga.sql` em modo verificar, com `exigir_fechados=sim` e
`exigir_candidata=sim`. Essa verificação é a que vale.

**Limitação do Supabase local:** o Vault local não tem `url_funcoes` nem `token_servico`,
e a Edge local não tem `TOKEN_SERVICO`. Então o fechamento não pede a montagem e nenhum
bolão local ganha candidata. A montagem em si é coberta pelos testes da F08. No ensaio,
`exigir_candidata=sim` precisa passar. Para ver a montagem local, rode antes
`bash scripts/preparar-local.sh` e suba as funções com o `.env.local` que ele gera (Manual §1).

## Como rodar no ensaio

Pré-requisitos, só no projeto de ensaio e só durante a janela da carga:

1. **Captcha:** trocar a chave secreta do Turnstile do Auth pela chave de **teste** da
   Cloudflare, a que sempre passa. O k6 manda `CAPTCHA_TOKEN=XXXX.DUMMY.TOKEN.XXXX`.
   Devolver a chave real ao terminar. Nunca na produção.
2. **Limites do Auth:** subir "sign-ups and sign-ins" por IP para caber o login de
   todos os usuários fictícios no `setup()` (500 organizadores + participantes). Use
   `PARTICIPANTES_K6` para logar menos participantes. Voltar ao valor de antes no fim.
3. **Limite por IP das Edges públicas:** `obter_convite` e as verificações limitam por
   IP. Um k6 numa máquina só esbarra nisso. O 429 conta como resposta esperada e aparece
   na métrica `limitados_429`; ele não reprova o teste, mas o número vai para a rodada.
4. Computação do ensaio igual à da produção (Small; Medium se a rodada pedir).
5. **Validade do JWT:** os tokens saem todos do `setup()` e não são renovados. Com
   `ESCALA=1` o teste dura cerca de 3 h, além da validade padrão de 1 h. Durante a
   janela, suba o "JWT expiry" do Auth do ensaio para 4 h (14400 s) e devolva ao valor
   anterior no fim. Sem isso, o `setup()` aborta com `tokens expiram em ...`.
6. **Marcador do ensaio:** o Vault do ensaio precisa ter o segredo `ambiente` com o valor
   `ensaio` (ver `runbook-projeto-supabase.md`). A guarda recusa qualquer banco sem ele,
   mesmo que o ref digitado bata com o `url_funcoes`.

```bash
read -r -p 'Referencia de ensaio: ' REF_ENSAIO
read -r -s -p 'Senha dos usuarios de carga: ' CARGA_SENHA; printf '\n'; export CARGA_SENHA
F=2026-12-15T18:00:00-03:00
MAN=$HOME/carga-ensaio/manifesto.json   # fora do repositório

psql service=cota-certa-ensaio -v confirmo_ensaio=sim -v ref_ensaio="$REF_ENSAIO" \
  -v boloes=500 -v cotas=40 -v fecha_em="$F" -v manifesto="$MAN" -f carga/preparar_carga.sql

# Iniciar antes de F-60 min. ANON_KEY é a chave pública do ensaio.
k6 run -e SUPABASE_URL="https://$REF_ENSAIO.supabase.co" -e ANON_KEY="$ANON_KEY_ENSAIO" \
  -e MANIFESTO="$MAN" -e CAPTCHA_TOKEN=XXXX.DUMMY.TOKEN.XXXX \
  -e BASE=https://<ensaio>.pages.dev carga/pico_30_12.js

psql service=cota-certa-ensaio -v confirmo_ensaio=sim -v ref_ensaio="$REF_ENSAIO" \
  -v modo=verificar -v fecha_em="$F" -v exigir_fechados=sim -v exigir_candidata=sim   -f carga/preparar_carga.sql
```

Sem k6 instalado, a imagem `grafana/k6` serve. Monte `carga/` e a pasta do manifesto
como volumes somente leitura.

Repita com `cotas=100` e um novo `fecha_em` para a decisão do teto.

## Decisão do teto (L-53)

- A rodada com 100 cotas passa em todos os limites e no `verificar`: manter
  `total_cotas_max` 100.
- Algum limite falha: corrigir na ordem do plano (índices por `pg_stat_statements`,
  lotes menores no fechamento, computação Medium) e rodar de novo. Se ainda falhar,
  propor `total_cotas_max` 50 por `propor_configuracao` e `publicar_configuracao`.

Decisão: **pendente da rodada no ensaio.**

## Rodadas

| Data | Onde | Bolões x cotas | ESCALA | Resultado |
|---|---|---|---|---|
| 05/12/2026 | Supabase local (Docker), k6 em `grafana/k6` | 3 x 10 | 0,03 | Todos os limites ✓ |
| 06/12/2026 | Supabase local (Docker), k6 em `grafana/k6` | 3 x 10 | 0,03 | Todos os limites ✓ (regras mais estritas: 404 é erro, fechamento exige `fechado`/`montado`) |

Fumaça local de 05/12/2026 (prova que o script funciona, não mede capacidade):

- RPCs: p95 5,6 ms; p99 15,6 ms. `http_req_failed` 0% (0 de 1.056). Erros inesperados 0%
  (0 de 961). Zero 5xx em `reservar_cotas`. Checks 100% (1.041).
- 68 recusas de negócio esperadas (`cotas_esgotadas` e `limite_por_pessoa`): 3 bolões de
  10 cotas esgotam rápido.
- 12 pagamentos confirmados pela conciliação. 3 de 3 bolões conferidos, nenhum aberto
  depois de F+5.
- `verificar`: `3 de 3 fechados`, `0 de 3 com candidata` (limitação local acima),
  `venda dupla: nenhuma`.
- A primeira tentativa achou um erro do próprio script: `conciliar_pagamentos_manuais`
  recebia `p_chave_idempotencia` em vez de `p_chave` (404 PGRST202 em todas as chamadas).
  Corrigido, e o `carga_test.mjs` passou a pegar esse tipo de erro sem rede.

## Pendências externas

- [ ] Rodada de 500 x 40 no ensaio, com os números de p95/p99, erros e `limitados_429`.
- [ ] Rodada de 500 x 100 no ensaio e a decisão do teto registrada acima.
- [ ] Captcha, limites do Auth e validade do JWT do ensaio devolvidos aos valores de antes.
- [ ] Remover a massa de carga do ensaio antes do ensaio geral (F17.10), ou resetar o projeto.
