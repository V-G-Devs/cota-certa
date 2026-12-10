# F17.3 — inventário e publicação das Edge Functions (PGX-234)

## Fonte e alcance

A D-17 de `docs/fluxo/DECISOES.md` prevalece: Infisical Cloud pessoal do
Gava é a fonte; Secret Sync escreve as cópias nas Edge Functions. Não executar
`supabase secrets set` manualmente no destino. Vault é aplicado pelo Gava no
painel, a partir da referência no Infisical. Nenhum valor, senha, token ou dado
pessoal deve ir para arquivos, argumentos de comandos, histórico ou logs.

Inventário levantado em `supabase/functions/**` (`Deno.env.get`) e nas migrações
(`vault.decrypted_secrets` e chamadas de `interno.cifrar_com`/`decifrar_com`).
A F16 (AbacatePay em beta) está na `main` desde o PR #26; as linhas abaixo trazem
os consumidores dela. `CHAVE_CIFRA_CAMPOS` segue reservado e exigido pelo verificador,
sem consumidor.

## Edge Functions

“Sync” abaixo significa: alterar no painel do Infisical do ambiente, sincronizar,
validar no ensaio e só então repetir em produção. URLs e chaves públicas também
fazem parte do inventário de configuração, embora não sejam confidenciais.

| Nome | Onde fica | Quem lê | Como rotacionar |
| --- | --- | --- | --- |
| `SUPABASE_URL` | Injetado pela plataforma | Clientes Supabase das Edge | Mudança de projeto; republicar e validar |
| `SUPABASE_ANON_KEY` | Injetado pela plataforma | `simular_jogos`, `gerar_folha_pdf` | Rotação de chaves pela plataforma e validação dos clientes |
| `SUPABASE_SERVICE_ROLE_KEY` | Injetado pela plataforma | Edge com cliente de serviço | Rotação na plataforma; validar todas as Edge |
| `SUPABASE_DB_URL` | Injetado pela plataforma | `_shared/infra/banco.ts` | Rotação da credencial do banco pela plataforma; validar conexão direta |
| `TOKEN_SERVICO` | Infisical → Edge | `processar_lista`, `carimbar_historico`, `limpar_orfaos`, `reconciliar_cobrancas`; fallback F11/F12 | Sync coordenado com Vault `token_servico` |
| `TOKEN_TAREFAS` | Infisical → Edge | `buscar_resultado`, `processar_resultado`, `processar_rateio`, `painel_resultado`; fallback push | Sync coordenado com Vault `token_tarefas` |
| `TAREFAS_TOKEN` | Infisical → Edge | `enviar_push_pendente` (prioridade sobre `TOKEN_TAREFAS`) | Mesmo valor de `TOKEN_TAREFAS` e Vault `token_tarefas`; atualizar juntos |
| `CARIMBO_TEMPO_URL` | Infisical → Edge | `carimbar_historico` | Sync; validar carimbo real do provedor |
| `CARIMBO_TEMPO_NOME` | Infisical → Edge | `carimbar_historico` (default existente) | Sync com a identidade do provedor |
| `CARIMBO_TEMPO_CREDENCIAL` (opcional: só se o emissor exigir; a DigiCert não exige, e o `verificar_segredos.sh` não cobra) | Infisical → Edge | `carimbar_historico` | Revogar no provedor após validar nova credencial via Sync |
| `CARIMBO_TEMPO_RAIZ_PEM` | Infisical → Edge | `carimbar_historico`, raízes de confiança | Sync coordenado com cadeia do provedor |
| `RESULTADO_URL_CAIXA` | Infisical → Edge | `buscar_resultado` | Sync e validar resposta da fonte oficial |
| `RESULTADO_URL_COMUNITARIA` | Infisical → Edge | `buscar_resultado` | Sync e validar segunda fonte |
| `CHAVE_PROXY_CAIXA` | Infisical → Edge e binding do Pages | `buscar_resultado` envia; rota `/api/caixa/<concurso>` da borda confere | Sync coordenado com `wrangler pages secret put`; testar o proxy |
| `VAPID_PUBLIC_KEY` | Infisical → Edge; configuração pública do app | `enviar_push_pendente`, cliente push | Trocar junto da privada e renovar inscrições dos dispositivos |
| `VAPID_PRIVATE_KEY` | Infisical → Edge | `enviar_push_pendente` | Trocar par por Sync; renovar inscrições |
| `VAPID_SUBJECT` | Infisical → Edge | `enviar_push_pendente` | Atualizar contato no painel; nunca registrar contato pessoal neste documento |
| `CHAVE_BORDA_PREVIA` | Infisical → Edge e consumidor da prévia | `gerar_previa_convite`, `verificar_cota` | Sync coordenado com consumidor; testar prévia |
| `URL_PUBLICA` | Infisical → Edge | `gerar_previa_convite`, `verificar_cota`, `gerar_folha_pdf` | Sync; testar links e PDF |
| `URL_FUNCAO_PREVIA` | Infisical → Edge | `gerar_previa_convite` (fallback existente) | Sync; testar imagem da prévia |
| `URL_WEBHOOK_COTA` | Infisical → Edge | `conectar_abacatepay` (endereço cadastrado no webhook do provedor) | Sync após confirmar endpoint e cadastro no provedor |
| `ABACATEPAY_CHAVE_PUBLICA_HMAC` | Infisical → Edge | `webhook_cota` (via `_shared/infra/webhook_abacatepay.ts`; sem o secret usa a chave publicada no código) | Coordenar com provedor, Sync e validar assinatura |
| `ABACATEPAY_PERMITE_DEV` | Edge, **só local e ensaio** (valor `1`) | `conectar_abacatepay` aceita chave `abc_dev_` | Nunca na produção: `verificar_segredos.sh` falha se existir num banco sem o marcador `ambiente` |
| `CHAVE_CIFRA_CAMPOS` | Infisical → Edge, reservado | F16 pendente | Exige estratégia de recifragem antes de substituir chave em uso |

O verificador exige todos os nomes da tabela exceto os quatro `SUPABASE_*`
injetados pela plataforma, que não são secrets personalizados listáveis de modo
confiável. Verificação de presença não comprova valor, validade, igualdade de
tokens, conectividade nem funcionamento das funções. Defaults de URL/nome são
exigidos explicitamente no lançamento para evitar configuração implícita.

## Vault

| Nome | Onde fica | Quem lê | Como rotacionar |
| --- | --- | --- | --- |
| `url_funcoes` | Vault; referência Infisical | Despachos F08, F10, F11, F12, F14 | Atualizar no painel para a base `/functions/v1`, validar despachos |
| `token_servico` | Vault; referência Infisical | F08/F10, job `reconciliar_cobrancas` da F16 (1809) e fallback F11/F12 | Coordenar com `TOKEN_SERVICO` nas Edge |
| `token_tarefas` | Vault; referência Infisical | F11/F12/F14 | Coordenar com `TOKEN_TAREFAS` e `TAREFAS_TOKEN` nas Edge |
| `cifra_chave_pix` | Vault; referência Infisical | `interno.cifrar_chave_pix`/`decifrar_chave_pix` (0401) | Recifrar dados antes de substituir; preservar recuperação validada |
| `chave_dados_v1` | Vault; referência Infisical | Cifra de dados privados e sementes (0401) | Criar versão nova e migrar dados; não sobrescrever sem recifragem |
| `chave_token_cota_v1` | Vault; referência Infisical | HMAC do token de verificação da cota (0503). Sem ela, `reservar_cotas` falha com `cifra_indisponivel` e ninguém reserva | Trocar invalida todos os QR já mostrados; rotacionar só com novo nome (`_v2`) |
| `cifra_dispositivo` | Vault; referência Infisical | Inscrições push (1404) | Recifrar inscrições ou renová-las antes de remover chave antiga |

Para tokens, coordenar uma janela de manutenção: os consumidores atuais não
aceitam simultaneamente duas versões. Validar retomada dos jobs após atualizar
as duas pontas. Não substituir chaves de cifra às cegas: isso torna dados antigos
ilegíveis. O verificador lê apenas `vault.secrets.name`, nunca valores decifrados.

### Parâmetro `app.url_publica` do banco

Não é segredo, mas fica no banco: `interno.url_publica()` (0610) monta com ele o
link da mensagem "Cobrar no grupo". Sem o parâmetro, o link cai em
`https://cotacerta.app`, errado no ensaio. Aplicar uma vez por projeto, com o
mesmo valor de `URL_PUBLICA` das Edges e do `SITE_URL` do GitHub Environment:

```sql
alter database postgres set app.url_publica = 'https://cota-certa-ensaio.pages.dev'; -- ensaio
alter database postgres set app.url_publica = 'https://cotacerta.app';               -- produção
```

Vale para conexões novas. O verificador exige um `https://` sem barra no fim.

## Verificação e testes locais

Requisitos: Bash, Supabase CLI 3.5.0, Python 3 e psql. O serviço libpq deve ter
exatamente o nome do project-ref, apontando para o banco daquele projeto, com
TLS. Sua configuração contém apenas host, porta, database, user e sslmode, sem
senha. Injetar autenticação em memória pela sessão autorizada; não criar pgpass
ou arquivo com segredo. `PGSERVICE` herdado é substituído pelo argumento.

```bash
bash scripts/testes/verificar_segredos_test.sh
bash scripts/lancamento/verificar_segredos.sh "$REF_ENSAIO"
bash scripts/lancamento/verificar_segredos.sh "$REF_PRODUCAO"
```

Com nomes ausentes, a primeira linha é `FALTA URL_WEBHOOK_COTA`; sem `app.url_publica`
válida, `FALTA app.url_publica`. Com todos os
nomes e zero jobs suspeitos, imprime somente `SEGREDOS OK`. Falta, erro de
consulta, JSON inválido ou contagem inválida retorna 1. Não imprime stderr bruto
dos clientes. A consulta de `cron.job` rejeita padrões de JWT, Bearer literal,
`service_role` e `sb_secret_`; não imprime comandos dos jobs. É uma heurística,
não um detector universal de credenciais: revisar também os comandos no painel.

Testes offline injetam `SUPABASE_BIN`, `PSQL_BIN` e, opcionalmente, `PYTHON_BIN`
(nome/caminho de executável, sem argumentos). Cobrem cada falta individual,
resposta vazia/inválida, erros dos clientes sem vazamento, cron suspeito,
isolamento de PGSERVICE e caminho feliz. Nunca contatam projetos hospedados.

## Pendências externas — Gava, por ambiente

1. Criar/confirmar projetos e serviços libpq conforme F17.1. Entrar via
   `supabase login` e `infisical login`, sem gravar tokens no repositório.
2. No painel do Infisical pessoal, preencher os nomes deste inventário e
   configurar Secret Sync para o projeto Supabase correspondente. Não editar
   secrets de Edge diretamente. No painel Supabase, criar/atualizar os sete
   nomes do Vault a partir da referência. Valores somente nos painéis.
3. Executar os dois comandos de verificação acima; registrar só resultado,
   ambiente e data. Conferir no painel que `token_tarefas` corresponde aos dois
   nomes Edge e `token_servico` corresponde a `TOKEN_SERVICO`.
4. Publicar as funções existentes, primeiro no ensaio:

   ```bash
   supabase functions deploy --remote="$REF_ENSAIO" --yes
   supabase functions list --remote="$REF_ENSAIO" -o json
   # Somente após validar o ensaio:
   supabase functions deploy --remote="$REF_PRODUCAO" --yes
   supabase functions list --remote="$REF_PRODUCAO" -o json
   ```

   Respeitar `supabase/config.jsonc`, que já desliga JWT de gateway para os jobs
   com autenticação própria. Não aplicar `--no-verify-jwt` globalmente.
5. **Bloqueado por F16:** `supabase/functions/webhook_cota/index.ts` ainda não
   existe. Quando houver handler com validação de assinatura, adicionar em
   `functions` do `supabase/config.jsonc` a entrada
   `"webhook_cota": { "verify_jwt": false }`, testar e publicar explicitamente:

   ```bash
   supabase functions deploy webhook_cota --remote="$REF_ENSAIO" --no-verify-jwt --yes
   supabase functions deploy webhook_cota --remote="$REF_PRODUCAO" --no-verify-jwt --yes
   ```

   Validar no ensaio a rejeição de assinatura inválida e aceite de evento válido
   antes da produção. Não criar handler vazio nem entrada para função inexistente.
6. Reexecutar verificadores após deploy; testar carimbo, resultados, push e jobs
   no ensaio, com valores reais apenas no ambiente autorizado. Nenhuma dessas
   operações externas foi executada nesta tarefa.

## Desvios registrados do plano

- D-17 substitui cadastro manual de secrets Edge por Secret Sync; aplicar
  `secrets set` como no plano criaria divergência da fonte de configuração.
- CLI 3.5.0 usa `--remote=<ref>` (confirmado por `--help` local), não
  `--project-ref`; configuração é JSONC, não TOML.
- `RESULTADOS_API_URL` do plano não tem consumidor; os dois nomes reais são
  `RESULTADO_URL_CAIXA` e `RESULTADO_URL_COMUNITARIA`. Exigir o nome antigo
  daria uma falsa indicação de configuração pronta.
- PGX-477 (10/12): a CAIXA (WAF Azion) responde 403 ao IP do Supabase e 200 à
  Cloudflare. Por isso `RESULTADO_URL_CAIXA` aponta para o proxy da borda,
  `https://<dominio do app>/api/caixa/{concurso}`, e não para o `servicebus2`.
  A rota só busca a Mega-Sena, só aceita número de concurso e exige
  `x-cota-chave-proxy` igual à `CHAVE_PROXY_CAIXA`. A Edge só manda essa chave
  para a CAIXA, nunca para a fonte comunitária.
- F16 está ausente: nomes reservados continuam no contrato, mas deploy de
  `webhook_cota` permanece pendente. Não há consulta a `entrada_webhook` aqui,
  portanto não é necessário criar tabela nem fallback artificial.
- Nenhuma migração necessária: jobs existentes já chamam funções internas que
  leem o Vault. Não há autorização para modificar jobs hospedados nesta tarefa.
