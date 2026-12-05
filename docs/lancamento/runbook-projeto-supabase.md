# F17.1 — Projetos Supabase (PGX-213)

Responsável pelos passos externos: **Gava**. Este documento não atesta criação,
pagamento, configuração nem validação remota. Todos os itens abaixo estão pendentes.

## Criar e conferir os dois projetos

| Projeto | Plano da organização | Região | Computação inicial |
| --- | --- | --- | --- |
| `cota-certa` | Pro | `sa-east-1` (São Paulo) | Small |
| `cota-certa-ensaio` | Pro | `sa-east-1` (São Paulo) | Small |

- [ ] No [Dashboard](https://supabase.com/dashboard), selecionar a organização
  pessoal, contratar/conferir Pro e criar cada projeto em São Paulo. Em Compute,
  conferir Small (Medium só se a carga da F17.8 justificar).
- [ ] Gerar a senha do banco no gerenciador pessoal; nunca colar em comando,
  runbook, chat, issue ou arquivo do repositório. Guardar somente fora do repo.
- [ ] Registrar as referências e evidências sem credenciais em controle privado.
  Pro e Small são conferências manuais: as três linhas do script não os comprovam.

## Marcador do ensaio (somente `cota-certa-ensaio`)

Os scripts de carga e de ensaio (`carga/preparar_carga.sql`, `carga/preparar_ensaio.sql`)
só escrevem num banco que declara ser o ensaio. Crie o segredo uma vez, **só no ensaio**:

```sql
select vault.create_secret('ensaio', 'ambiente', 'marcador F17.8/F17.10: este banco e o ensaio');
```

Nunca crie esse segredo na produção. Para conferir:
`select name from vault.secrets where name = 'ambiente'` precisa voltar vazio na produção.

## Acesso local para a verificação

Requisitos: Bash, Supabase CLI 3.x autenticado (`supabase login`, interativo),
Python 3 e cliente PostgreSQL `psql`. O script não cria projeto, não faz link,
não altera banco nem busca senhas. `supabase/config.jsonc` é a configuração local;
não configura automaticamente Auth ou banco dos projetos hospedados.

Gava deve editar `~/.pg_service.conf` **fora do repositório**, criando uma seção
cujo nome seja exatamente o project-ref de cada ambiente. Em cada seção, preencher
`host`, `port`, `dbname` e `user` com os parâmetros de Connect no painel do projeto,
e `sslmode=verify-full` com a CA apropriada em `sslrootcert`. Preferir conexão
direta; se não houver IPv6, usar o pooler em modo Session. Conferir cuidadosamente
a correspondência entre seção e projeto: o script confia nesse mapeamento local.
Não definir `options=-c timezone=...`, pois mascararia o fuso configurado no banco.

Usar arquivo de senha libpq local (`~/.pgpass`, ou `passfile` no serviço), protegido
e preenchido pelo Gava a partir do gerenciador; não incluir valores neste documento.
No Windows, usar arquivos locais equivalentes e apontar `PGSERVICEFILE` e
`PGPASSFILE` para seus caminhos. Em Unix:

```bash
chmod 600 ~/.pg_service.conf ~/.pgpass
```

O script define `PGSERVICE` com o argumento recebido, ignorando o valor herdado.
O script remove `PGOPTIONS`/`PGTZ` herdados para não sobrepor fuso. Não usar variáveis `PGHOST`, `PGDATABASE`
ou `PGUSER` conflitantes. `psql -X -w` ignora psqlrc e falha sem pedir senha.
Falhas externas têm mensagens sanitizadas; não executar com `bash -x` em ambientes
com credenciais.

## Antes e depois da criação (pendente — Gava)

A referência real é atribuída na criação. Antes dela, o teste sem rede abaixo prova
o caso de lista sem projeto; se houver uma referência candidata conhecida, Gava
pode executar a verificação real. Ausência só é afirmada quando a listagem
autenticada funciona e não contém a referência; erro de autenticação/rede não é
tratado como projeto inexistente.

```bash
bash scripts/testes/verificar_projeto_test.sh
read -r -p 'Referencia do projeto a verificar: ' REF
bash scripts/lancamento/verificar_projeto.sh "$REF"
```

Sem projeto na lista: `FALHA projeto não encontrado`, código 1.
Depois de criar e configurar ambos, rodar:

```bash
read -r -p 'Referencia de producao: ' REF_PRODUCAO
read -r -p 'Referencia de ensaio: ' REF_ENSAIO
bash scripts/lancamento/verificar_projeto.sh "$REF_PRODUCAO" &&
  bash scripts/lancamento/verificar_projeto.sh "$REF_ENSAIO"
```

Resultado exigido para **cada** projeto, código 0:

```text
OK região
OK extensões
OK fuso
```

Qualquer divergência ou erro de consulta retorna 1. A região vem de
`supabase projects list -o json`; extensões e fuso vêm de consultas somente leitura
a `pg_catalog.pg_extension` e `pg_catalog.pg_settings`. O teste usa o parser JSON
real e substitui somente Supabase/psql por funções Bash; `SUPABASE_BIN`, `PSQL_BIN`
e `PYTHON_BIN` aceitam nomes/caminhos de executáveis, sem argumentos nem `eval`.

## Extensões e fuso (pendente — Gava)

Conferir `pg_cron`, `pg_net`, `pgcrypto` e `supabase_vault` instaladas. As migrações
e o bootstrap geral pertencem à F17.2; esta tarefa não os aplica. Se necessário,
habilitar as extensões em Database > Extensions e repetir a verificação. Para
conferir e corrigir o fuso do banco `postgres`, com o serviço correto:

```bash
read -r -p 'Referencia do projeto: ' REF
PGSERVICE="$REF" psql -X -w -v ON_ERROR_STOP=1 -c \
  "select name, setting from pg_catalog.pg_settings where name = 'TimeZone';"
# Alteracao externa, somente pelo Gava, apos conferir o destino:
PGSERVICE="$REF" psql -X -w -v ON_ERROR_STOP=1 -c \
  "alter database postgres set timezone to 'America/Sao_Paulo';"
# Abre nova conexao para conferir o valor efetivo:
bash scripts/lancamento/verificar_projeto.sh "$REF"
```

Se o fuso continuar divergente, conferir overrides de papel/serviço antes de
prosseguir; não mascarar o resultado com `SET TIME ZONE` na sessão do verificador.

## Auth (pendente — Gava, nos dois projetos)

- [ ] Authentication > Providers: telefone habilitado, provedor SMS configurado
  pela F17.4. Sem login por e-mail, Google ou Apple em 2026 (D-13.19/D-16).
  Limites por telefone/IP, captcha e alerta de gasto devem ser conferidos na F17.4.
- [ ] Authentication > Multi-factor: habilitar inscrição e verificação TOTP para
  o painel da equipe (F15); habilitar o provedor não substitui exigir AAL2 no painel.
- [ ] Authentication > Sessions: JWT de 3600 segundos, sem limite absoluto curto
  nem timeout por inatividade, sem restringir a sessão a um único aparelho.
  Manter rotação de refresh tokens; sessão longa não significa JWT longo.
- [ ] Authentication > URL Configuration, produção: Site URL
  `https://cotacerta.app`; redirect allowlist `https://cotacerta.app/**` e
  `https://equipe.cotacerta.app/**`.
- [ ] Ensaio: definir Site URL e allowlist somente dos hosts HTTPS de ensaio
  aprovados na F17.6, incluindo o painel de ensaio se existir. Não usar wildcard
  global nem reutilizar redirects de produção. Hosts ainda pendentes do Gava.
- [ ] Validar login por telefone, refresh e TOTP com aparelhos reais e registrar
  apenas o resultado, sem telefone, OTP, seed TOTP ou tokens.

Configurações do Auth e Vault são aplicadas manualmente pelo Gava conforme D-17;
segredos compartilhados nascem no Infisical Cloud pessoal, com sync para os
destinos previstos. Esta tarefa não altera secrets, DNS nem serviços externos.

## Ajustes em relação ao plano e validação do repositório

- `config.toml` no plano é referência antiga: CLI 3.x usa `supabase/config.jsonc`.
- A consulta usa `psql`/`PGSERVICE`, sem o antigo `supabase db remote`.
- O campo de `pg_settings` é `TimeZone` (capitalização real do PostgreSQL), e não
  `timezone`; o valor exigido continua `America/Sao_Paulo`.
- Python 3 faz parsing JSON sem pacotes adicionais, seguindo o precedente dos
  testes Bash do repositório. Não há dependência de tabelas da F16.
- TDD: 13 cenários vistos falhando pela ausência do script, depois passando:
  ausência, região, CLI, JSON inválido, cada uma das quatro extensões, fuso,
  banco indisponível, sucesso, uso e referência inválida. Um 14º teste reproduziu
  a interferência de `PGOPTIONS`/`PGTZ` e passou após removê-los do ambiente do psql.
  A saída de sucesso é comparada integralmente às três linhas. Integração de processos
  e fumaça do comando são cobertas sem rede; aceitação remota continua pendente.

Validação nesta sessão: `bash -n` nos dois scripts, os 14 testes acima e
`bash scripts/testes/f17_pre_requisitos_test.sh` passaram. `deno test
supabase/functions/_shared/dominio` e `bash scripts/portao-verde.sh --sem-banco`
foram bloqueados por acesso negado ao executável Deno. O acesso ao Docker também
foi negado; não foi possível confirmar o Supabase local nem executar pgTAP.
Nenhuma configuração remota foi acessada ou alterada.

O commit ficou pendente porque o sandbox negou a criação de `.git/index.lock`.
Após liberar a escrita no Git, Gava pode registrar somente estes três arquivos:

```bash
git add -- docs/lancamento/runbook-projeto-supabase.md \
  scripts/lancamento/verificar_projeto.sh scripts/testes/verificar_projeto_test.sh
git update-index --chmod=+x -- scripts/lancamento/verificar_projeto.sh \
  scripts/testes/verificar_projeto_test.sh
git commit -m 'chore(f17): verifica projetos Supabase e documenta operacao (PGX-213)' \
  -m 'Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>'
```

Fontes: [regiões](https://supabase.com/docs/guides/platform/regions),
[sessões do Auth](https://supabase.com/docs/guides/auth/sessions) e
[CLI](https://supabase.com/docs/reference/cli/introduction).
