# Cota Certa

App (Flutter: Android, iOS e Web + Supabase) que organiza bolões entre amigos da Mega da Virada.
O app não recebe dinheiro e não registra apostas: o Pix vai direto ao organizador e a aposta é feita na lotérica.

## Pastas
- `design/logo` — logo (símbolo, versão mono, ícone do app, render 3D, manual `LOGO.md`).
- `design/fonts` — fontes do Fontshare (Clash Display, Satoshi).
- `design/canvas` — telas do app (artboards `.dc.html` do canvas de design), kit visual `kit/cc-kit.css` e briefing.
  Canvas publicado: https://claude.ai/artifact/6HvC6mNccXXsj2rhWDdVQ6
- `design/videos` — vídeos MP4/GIF das animações e scripts de gravação (`tools/`).

## Como rodar
Pré-requisitos: Docker, Supabase CLI, Deno 2 e Flutter estável.

- Banco: `supabase db reset && supabase test db` (espera `All tests successful`).
- Domínio: `deno test supabase/functions/_shared/dominio` (espera `ok | N passed | 0 failed`).
- App: `cd app && flutter analyze && flutter test` (espera `No issues found!` e `All tests passed!`).

Tudo de uma vez: `scripts/portao-verde.sh` (regras em `docs/MANUAL-DO-DESENVOLVEDOR.md`).

O app recebe só `SUPABASE_URL` e `SUPABASE_ANON_KEY` por `--dart-define`.

## Convenções
- Migrações: `supabase/migrations/NNNN_<assunto>.sql`, com NNNN = fase×100 + k, quatro dígitos (F00 `0001…0099`, ex.: `0001_extensoes.sql`; F02 `0204_auditoria.sql`; F14 `1401_avisos.sql`).
- Testes de banco (pgTAP): `supabase/tests/database/Fnn_<assunto>.test.sql`. O apoio comum fica no esquema `testes`, criado na F02 por `supabase/tests/database/F02_00_apoio.test.sql`. Os cenários de cada fase ficam em `supabase/tests/database/_apoio/<fase>_cenarios.psql` e entram no teste com `\ir _apoio/<fase>_cenarios.psql`.
- Funções `security definer` com `set search_path = ''` e objetos qualificados (`public.`, `interno.`); RPCs do app com o comentário `rpc:anon` ou `rpc:autenticado`.
- Segredos só nos secrets do Supabase (Edge Functions e Vault) e do GitHub; nunca em código ou `.env` versionado.
