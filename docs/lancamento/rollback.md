# F17.9 — Backup, restauração testada e plano de rollback (PGX-376)

## Situação

Esta é uma entrega de repositório. O ensaio e a produção **não foram acessados**,
e nenhum dump real foi gerado. O que já foi provado no Supabase local:

- `scripts/testes/backup_test.sh`: contrato sem rede e com comandos simulados.
  Ele roda no portão verde, no bloco "scripts F17 (sem rede)".
- `COTA_F17_LOCAL=1 bash scripts/testes/backup_integracao_test.sh`: faz o reset
  local e o seed de produção com o concurso **fictício 9999**. Cria um bolão com
  pagamento confirmado e cadeia de auditoria, depois roda `dump.sh local`. Em
  seguida apaga os pagamentos de propósito, roda `restaurar_local.sh`, espera
  `RESTAURACAO OK` e confere todas as tabelas de `public` e `interno` antes e
  depois. Termina com um reset final.

As pendências externas estão no fim do documento. Responsável: Gava.

## Backup antes de toda migração em produção

```bash
export BACKUP_AGE_RECIPIENT='age1...'        # chave PÚBLICA do Gava
# opcional: export BACKUP_DIR=~/cota-certa-backups   (padrão; precisa ficar fora do repositório)
scripts/lancamento/dump.sh cota-certa        # service do ~/.pg_service.conf
# DUMP OK /c/Users/<voce>/cota-certa-backups/AAAA-MM-DD-HHMM.dump.age
```

- **Conteúdo.** `pg_dump -Fc` traz a estrutura e os dados dos esquemas `public` e
  `interno`. Traz também o esquema `auth`, porque `public.perfil` referencia
  `auth.users` e um dump sem os usuários não restaura.
  - Do `auth`, os dados seguem uma **lista branca**: só `users`, `identities` e
    `mfa_factors`. São as tabelas que o restore usa.
  - `-t` não serve para isso. A documentação do pg_dump 17 diz que "the -n and -N
    switches have no effect when -t is used", e confirmei localmente:
    `-n public -n interno -t auth.users` gerou só as três tabelas do `auth`.
  - Por isso o `dump.sh` lê do banco de origem todas as outras tabelas do `auth` e
    passa um `--exclude-table-data` para cada uma. Tabelas novas do GoTrue também
    ficam de fora.
  - Essas três tabelas carregam material sensível: `encrypted_password` e hashes de
    token em `users`, o segredo TOTP em `mfa_factors.secret` e o telefone em
    `identities.identity_data`. Por isso o arquivo só existe cifrado e o banco local
    é resetado depois de qualquer teste com dump real.
  - Depois de uma restauração, todos entram de novo com código por SMS.
- **Fora do dump, de propósito.**
  - `storage`: os arquivos dos buckets, como as fotos de bilhetes e as evidências,
    não estão no banco. Para eles vale o backup do Supabase Pro.
  - `cron`: os jobs vêm das migrações.
  - `vault`: os segredos são reaplicados à mão (D-17, `segredos.md`).
  - `supabase_migrations`: restaure com o código no checkout da tag do dump.
- **Cifra.** O dump é cifrado com `age -r "$BACKUP_AGE_RECIPIENT"`.
  - A chave privada fica só com o Gava, no gerenciador de senhas pessoal e num
    arquivo local fora do repositório.
  - Ela **nunca** vai para o repositório nem para o Infisical. Se perdê-la, os
    dumps não abrem mais.
  - `dump.sh` recusa uma variável que comece por `AGE-SECRET-KEY-`.
- **Conferência.** O dump em claro é gravado como `.AAAA-MM-DD-HHMM.dump.parcial`
  no próprio destino.
  - Antes de cifrar, ele precisa abrir com `pg_restore --list` e conter
    `evento_auditoria` e `pagamento`.
  - Depois de cifrar, o arquivo em claro é apagado. O `trap` também o apaga
    quando o script falha.
  - Um `SIGKILL` ou uma queda de energia não deixa o `trap` rodar. Por isso o
    `dump.sh` começa apagando qualquer `.*.dump.parcial` órfão no destino e
    escreve `AVISO removido dump parcial órfão` no stderr. Se aparecer esse aviso,
    a execução anterior não terminou.
- **Permissões.** Usa `umask 077`, diretório `700` e arquivo `600`. No Windows,
  `chmod` quase não tem efeito. O que protege o arquivo é a ACL da pasta do usuário
  e a cifra.
- **Recusas** (código 2):
  - destino dentro do repositório, com o caminho normalizado e sem diferenciar
    maiúsculas;
  - sem `BACKUP_AGE_RECIPIENT`;
  - `age` indisponível;
  - service com caracteres fora de `[A-Za-z0-9_.-]`.
- **Senha.** Só por `~/.pgpass`/`PGPASSFILE`. `pg_dump` roda com `-w` e nunca
  pergunta a senha. Para o local, use `PGPASSWORD=postgres`.
- **Modo de teste.** `COTA_DUMP_SEM_CIFRA_TESTE=1` grava `.dump` sem cifra e só é
  aceito com o service reservado `local` (127.0.0.1:54322). Ele existe porque o
  `age` não está instalado nesta máquina e não baixamos binários. O teste de
  integração usa esse modo. A cifra real é coberta só pelo contrato simulado e
  precisa de um ensaio manual (ver pendências).

## Restauração (somente local)

```bash
export AGE_IDENTITY=~/chaves/cota-certa-backup.age.txt   # chave privada, fora do repo
git checkout lancamento-AAAAMMDD-HHMM                     # mesmas migrações do dump
PGPASSWORD=postgres scripts/lancamento/restaurar_local.sh ~/cota-certa-backups/AAAA-MM-DD-HHMM.dump.age
# RESTAURACAO OK
# ... conferências manuais ...
supabase db reset          # obrigatório ao terminar: apaga os dados reais do banco local
git checkout -             # volta para a branch de trabalho
```

Com um dump real, rode `supabase db reset` assim que terminar de conferir. Os
jobs do pg_cron continuam ativos no banco local e rodam sobre os dados
restaurados. Eles podem fechar bolões, enviar avisos e chamar o `pg_net`. O
Vault local não tem os segredos de produção, mas os dados pessoais restaurados
não devem ficar no banco local.

Ordem e motivos:

1. **Arquivo e alvo.**
   - Um arquivo inexistente dá `FALHA arquivo inexistente` com código 1.
   - Qualquer `PGSERVICE`, ou `PGHOST`, `PGHOSTADDR`, `PGPORT` ou `PGDATABASE` que
     não seja o local, dá `FALHA alvo não local`. O script não ignora essas
     variáveis, recusa. Ele só conecta em 127.0.0.1:54322. O reset é sempre o
     local da CLI, que não recebe `--remote`.
2. **Decifrar.** Um arquivo `.age` é decifrado com `age -d -i "$AGE_IDENTITY"` para
   um diretório temporário com `umask 077`, removido na saída. Em seguida o arquivo
   precisa abrir com `pg_restore --list`.
   - O SQL dos dados (`pg_restore --data-only -f`) é gerado inteiro no diretório
     temporário **antes** do reset. Um dump corrompido falha aqui, sem apagar o
     banco local e sem nunca mandar um SQL pela metade para o `psql`. Antes, o
     SQL ia por pipe.
3. **Reset.** Roda `supabase db reset --no-seed --yes` (conferido em
   `supabase db reset --help`, CLI 3.5.0). As migrações recriam estrutura, funções,
   policies, grants e jobs do pg_cron. Por isso a restauração traz **só dados**
   (`--data-only`).
4. **Limpeza e dados numa única transação** (`--single-transaction`), com
   `session_replication_role = replica`.
   - Faz o `TRUNCATE` de todas as tabelas de `public` e `interno` e de
     `auth.users ... cascade`. As migrações já gravam linhas, como
     `config_loteria` v1 da 0206, `documento_legal` e `modelo_aviso`, que
     colidiriam com o dump.
   - Depois aplica `pg_restore --data-only` só dos itens `TABLE DATA`/`SEQUENCE SET`
     de `public` e `interno` e de `auth.users`, `identities` e `mfa_factors`.
   - Com `replica`, os gatilhos e as FKs não disparam. Isso tem quatro efeitos:
     - os gatilhos `*_sem_truncate` e `*_imutavel` da auditoria e da configuração
       não bloqueiam;
     - a cadeia de hashes de `evento_auditoria` volta byte a byte;
     - `enfileirar_carimbo` não reenfileira carimbos;
     - `cota_certa_sincronizar_perfil` não cria perfis duplicados.
   - O papel `postgres` do Supabase local aceita esse `SET`; foi testado. Sem ele,
     a restauração para em `config_imutavel`. O teste de integração viu esse
     vermelho com uma mutação.
5. **Conferência.**
   - `interno.primeira_quebra_cadeia(b.id)` precisa ser nula para todo bolão.
   - Em seguida roda `scripts/lancamento/fumaca.sql`, que precisa dar `FUMACA OK`.
   - Atenção: a fumaça ainda é a **de bootstrap** e exige uma única configuração
     v1. Um dump de produção com versões novas de configuração vai reprovar a
     fumaça até o contrato dela evoluir (ver `runbook-migracoes.md`).
   - **Pendência:** separar a parte estrutural da fumaça (RLS, EXECUTE de
     `interno`, jobs) da parte de bootstrap (config v1, calendário). Depois disso,
     `restaurar_local.sh` passa a usar só a estrutural. A fumaça não foi alterada
     nesta entrega, e a issue fica com o coordenador no Linear.
   - No fim, o script imprime `RESTAURACAO OK`.

Restaurar **em produção** não é feito por script. Para isso, use a seção Banco
abaixo.

## Rollback por camada

### Tags

A cada deploy de produção, crie uma tag. Ela é o ponto de volta do código das Edge
Functions e da Web.

```bash
git tag lancamento-$(date +%Y%m%d-%H%M) && git push origin --tags
```

Ela convive com a tag `vX.Y.Z` que dispara o `deploy-producao.yml`.

### Web (Cloudflare Pages), meta abaixo de 2 min

O `deploy-producao.yml` já tenta o rollback automático quando a fumaça falha (ver
`deploy-web.md`). Para fazer à mão, siga os passos abaixo.

1. Liste os deploys de produção:

   ```bash
   wrangler pages deployment list --project-name="$PAGES_PROJECT" --environment production
   ```

   O mesmo vale para `$PAGES_PAINEL_PROJECT`.
2. Promova o anterior. O Wrangler não tem rollback de Pages, só de Workers. Use
   uma das duas formas:
   - no painel, em Workers & Pages → projeto → Deployments → ⋯ → **Rollback to
     this deployment**;
   - pela API, com o mesmo `POST` do workflow:

     ```bash
     curl -fsS -X POST -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
       "https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/pages/projects/$PAGES_PROJECT/deployments/<id-anterior>/rollback"
     ```

     O token vem do Infisical e é digitado no terminal, nunca gravado em arquivo.
3. Só deploys de produção que terminaram com sucesso servem de alvo. Deploys de
   preview não servem.

### Edge Functions

```bash
git worktree add ../cota-certa-rb lancamento-AAAAMMDD-HHMM
(cd ../cota-certa-rb && supabase functions deploy <nome> --remote="$REF_PRODUCAO" --yes)   # webhook_cota: acrescentar --no-verify-jwt
git worktree remove ../cota-certa-rb
```

O worktree temporário publica a função inteira da tag, com o `_shared` daquela
versão. Ele não toca na sua árvore de trabalho nem no índice. Um
`git checkout <tag> -- ...` apagaria alterações locais e deixaria arquivos da tag
no índice. A correção definitiva segue para frente, em PR. A CLI 3.x usa
`--remote=<ref>` no lugar de `--project-ref` (ver `segredos.md`).

### Banco: só correção para frente

- Uma migração ruim se corrige com **nova migração** revisada (`supabase db push`
  após o dump). Nunca use `db reset --remote` nem edite uma migração já aplicada.
- Restaurar, seja pelo backup diário do Pro (PITR, se contratado) ou pelo
  `dump.sh`, **só com perda de dados**. A restauração descarta tudo o que aconteceu
  depois do ponto, inclusive pagamentos confirmados.
- Antes de restaurar, exporte o que aconteceu depois do ponto `T`, para reaplicar
  à mão depois. Os nomes das tabelas foram conferidos no banco.

  Os CSVs têm dados pessoais e de pagamento. O `\copy` grava no diretório
  corrente, então o bloco **entra antes** em `~/cota-certa-backups` (fora do
  repositório), cifra cada CSV e apaga o arquivo em claro. O `.gitignore` também
  cobre `pos_*.csv`, `*.dump`, `*.dump.age` e `*.dump.parcial` como segunda
  barreira (D-11).

<!-- Bloco sem recuo de propósito: o terminador do heredoc (SQL) precisa ficar na coluna 0. -->

```bash
D=~/cota-certa-backups/export-$(date +%Y%m%d-%H%M)              # nunca na raiz do repositório
mkdir -p "$D" && cd "$D"
T="'2026-12-29 12:00-03'"                                   # ponto da restauração
# Mesmo predicado em pagamento e pagamento_cota. atualizado_em é mantido pelo gatilho
# interno.tocar_atualizado_em (BEFORE UPDATE); as outras datas entram como garantia.
P="greatest(p.criado_em, p.atualizado_em, p.informado_em, p.pago_em, p.confirmado_em) >= $T"
psql -X -w service=cota-certa -v ON_ERROR_STOP=1 <<SQL
\copy (select * from public.evento_auditoria where ocorrido_em >= $T) to 'pos_evento_auditoria.csv' csv header
\copy (select p.* from public.pagamento p where $P) to 'pos_pagamento.csv' csv header
\copy (select pc.* from public.pagamento_cota pc join public.pagamento p on p.id = pc.pagamento_id where $P) to 'pos_pagamento_cota.csv' csv header
\copy (select * from public.ajuste_cota where greatest(criado_em, atualizado_em) >= $T) to 'pos_ajuste_cota.csv' csv header
\copy (select * from public.auditoria_equipe where ocorrido_em >= $T) to 'pos_auditoria_equipe.csv' csv header
SQL
for f in pos_*.csv; do age -r "$BACKUP_AGE_RECIPIENT" -o "$f.age" "$f" && rm -f "$f"; done
ls pos_*        # só podem sobrar .csv.age; se aparecer .csv, o age falhou: cifre à mão e apague o .csv
cd -
```
- A reaplicação não pode usar `INSERT` em `evento_auditoria`. A cadeia de hashes
  muda, então os fatos são refeitos pelas RPCs, como a conciliação, e a ocorrência
  é registrada (X06).

### Configuração

Uma configuração ruim nunca se resolve com `UPDATE`. Crie uma nova versão com os
valores anteriores:

1. `propor_configuracao(modalidade, versao_base, alteracoes, vigente_desde, motivo)`;
2. `publicar_configuracao(proposta_id, motivo)`. Para uma proposta sensível, a
   publicação precisa de outra pessoa da equipe.

As versões congeladas por bolões em andamento não mudam (D-13.10 e D-13.17).

## Congelamento

- **Depois de 22/12:** só correções. Nada de funcionalidade nova, refatoração ou
  troca de dependência.
- **Depois de 29/12 12:00:** nenhuma migração em produção sem as duas pessoas da
  equipe presentes. Uma roda e a outra revisa. A migração sempre vem precedida de
  `dump.sh`, com `DUMP OK` anotado.
- Regra geral (F17): toda migração em produção é precedida de dump verificado.

## Tempos medidos (preencher no ensaio)

Meta: uma migração ruim volta em **menos de 30 min**, sem perder pagamentos
confirmados.

| Operação | Ambiente | Data | Quem | Tempo | Resultado |
|---|---|---|---|---|---|
| `dump.sh` (ensaio) | cota-certa-ensaio | | | | |
| `restaurar_local.sh` do dump do ensaio | local | | | | |
| `restaurar_local.sh` (fixture local, sem cifra) | local | 2026-12-05 | agente | ~1 min por reset; teste completo ~2 min | `RESTAURACAO OK` |
| Rollback da Web (promover deploy anterior) | ensaio | | | | |
| Rollback de uma Edge Function | ensaio | | | | |
| Migração ruim → migração corretiva aplicada | ensaio | | | | |

## Pendências externas (Gava)

1. Instalar o `age`, gerar o par de chaves e guardar a privada no gerenciador de
   senhas, nunca no Infisical. Registrar a pública como `BACKUP_AGE_RECIPIENT` no
   ambiente do operador.
2. Rodar o dump real do ensaio e a restauração no local:

   ```bash
   scripts/lancamento/dump.sh cota-certa-ensaio && scripts/lancamento/restaurar_local.sh ~/cota-certa-backups/<ultimo>.dump.age
   ```

   Cronometrar e anotar na tabela. Esse passo prova também a cifra real.
3. Ensaiar o rollback da Web, promovendo um deploy anterior no projeto Pages do
   ensaio, e anotar o tempo.
4. Confirmar o backup diário e o PITR do plano Pro no projeto de produção (F17.1),
   além da retenção do Storage.
5. Ensaiar a migração ruim seguida da corretiva no ensaio, dentro da meta de 30 min.
