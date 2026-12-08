# Equipe do Cota Certa — runbook

Como dar acesso a uma pessoa da equipe, como ela chama as RPCs "só pelo SQL" e como tirar o acesso.
Base: F02 (`equipe_papel`, papel de banco `cota_equipe`, `interno.exigir_papel_equipe`) e F15.1
(`auditoria_equipe`, `public.operador_sql`, `interno.conceder_papel_equipe`, `interno.revogar_papel_equipe`).

Regras que não mudam:
- Cada pessoa tem **login Postgres próprio** (`eq_<apelido>`), membro de `cota_equipe`. Nunca login compartilhado.
- **Senha nunca em arquivo**, commit, issue ou chat. Ela é definida com `\password` dentro do `psql`.
- Papéis vigentes ficam em `public.equipe_papel`; toda concessão e revogação vai para `public.auditoria_equipe`
  (append-only, encadeada por hash). Revogar nunca apaga a linha.
- Papéis aceitos: `resultado`, `triagem`, `moderacao`, `suporte`, `configuracao`, `auditoria`, `privacidade`.
- Ninguém concede papel a si mesmo. Depois que existe um papel `auditoria` vigente, só quem tem `auditoria`
  concede ou revoga, pelo próprio login.

## 1. A pessoa cria a conta no app

Ela entra uma vez no app (login por SMS) para ter um `perfil`. Pegue o `perfil.id` dela pelo SQL do dono
(por exemplo, pelo número informado por ela, sem copiar o telefone para nenhum outro lugar).

## 2. O dono cria o login (psql, sem senha em arquivo)

Use `supabase/equipe/criar_membro.sql` com as variáveis `psql`:

```bash
psql "$URL_DO_BANCO_COMO_DONO" -v login=eq_bia -f supabase/equipe/criar_membro.sql
```

Depois, ainda no `psql` do dono, a senha é digitada no terminal:

```sql
\password eq_bia
```

## 3. Conceder os papéis

**Bootstrap** (nenhum papel `auditoria` vigente ainda): o dono (`postgres`) concede o primeiro `auditoria`:

```sql
select interno.conceder_papel_equipe('<perfil_id>'::uuid, array['auditoria'], 'eq_gava', 'bootstrap da equipe');
```

**Depois do bootstrap**: quem tem `auditoria` concede pelo próprio login:

```sql
begin;
select interno.conceder_papel_equipe('<perfil_id da bia>'::uuid, array['triagem'], 'eq_bia', 'entrada na triagem');
commit;
```

## 4. Conectar com o login próprio

Em produção, pela **porta de sessão do pooler** (não a de transação), com o usuário `eq_<apelido>.<ref do projeto>`.
Localmente: `psql -h 127.0.0.1 -p 54322 -U eq_bia -d postgres`.

## 5. Chamar uma RPC "só pelo SQL"

Sempre dentro de `begin … commit`, para ver o resultado antes de confirmar:

```sql
begin;
select public.operador_sql('moderacao');   -- devolve o seu perfil_id; sem o papel: sem_permissao
-- select public.decidir_suspensao(...);   -- RPCs da F15.7+ (exemplo)
commit;   -- ou rollback;
```

## 6. Painel interno (X06/X09)

Antes de usar o painel, ative o TOTP (MFA) na sua conta. O painel exige `aal2` e a Edge passa o seu
`perfil_id` às RPCs `interno.*` (forma `interno.exigir_papel_equipe(p_operador_id, p_papel)`).

O GoTrue só cadastra o TOTP se a conta tiver e-mail, e o app entra só por SMS. Por isso, ao ganhar
um papel, o operador sem e-mail recebe `painel-<auth id>@cotacerta.app` (migração 1820, PGX-411). Esse
e-mail não é confirmado, não recebe mensagens e o login por e-mail continua desligado. É o nome que
aparece no aplicativo autenticador.

## 7. Revogar

Quem tem `auditoria`:

```sql
begin;
select interno.revogar_papel_equipe('<perfil_id>'::uuid, 'triagem', 'saiu da equipe');
commit;
```

Se a pessoa sai de vez, o dono também desliga o login: `alter role eq_bia nologin;` (não apague o papel de
banco enquanto houver objetos ou linhas que o citem; `equipe_papel.db_role` fica como histórico).

## 8. Mudar a configuração

Conecte-se com seu login e o papel `configuracao`. Consulte a versão mais recente da modalidade
antes de propor. Use um instante com fuso explícito para agendar a vigência.

```sql
begin;
select public.propor_configuracao(
  'megasena', 1, '{"politicas_prazo":{"prazo_repasse_dias":7}}',
  now() + interval '1 hour', 'Revisão do prazo de repasse'
);
commit;
```

Um segundo operador com `configuracao` revisa preço, IR, faixas, prazos e interruptores antes de publicar.
Use o identificador devolvido pela proposta.

```sql
begin;
select public.publicar_configuracao('<proposta_id>'::uuid, 'Conferi o prazo de repasse');
commit;
```

A nova versão vale para rascunhos a partir da vigência. Bolões publicados mantêm a versão congelada.
Se a base mudou, prepare outra proposta sobre a versão mais recente. Para reverter, proponha os valores
anteriores e publique uma nova versão.

## 9. Exportar dados do titular

Verifique a identidade do titular no canal de suporte. Com seu login e o papel `privacidade`, registre
o pedido e guarde apenas o protocolo no atendimento.

```sql
select interno.autorizar_exportacao_titular('<perfil_id>'::uuid);
```

Configure `PGSERVICE` com um serviço privado fora do repositório para seu login de equipe. Com `psql`,
`openssl` e `7z` disponíveis, defina `COTA_EXPORT_DIR` para um diretório privado fora do repositório e rode
`supabase/equipe/exportar_titular.sh <protocolo> <perfil_id>`. Em Windows, `SEVEN_ZIP` pode ser o caminho
do executável dentro do Git Bash. Anote o prazo de até 15 dias corridos no atendimento.

Entregue o ZIP por um canal verificado. Passe a senha por outro canal verificado e remova o pacote
ao completar sete dias. Encerre a ocorrência após registrar a entrega.
