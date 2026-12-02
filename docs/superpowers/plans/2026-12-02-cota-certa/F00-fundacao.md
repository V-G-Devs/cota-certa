# F00 — Fundação: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** deixar o monorepo do Cota Certa de pé: Supabase local com pg_cron, pgcrypto e pgTAP, módulo Deno vazio e testado, app Flutter Web com o tema da paleta 2026, `go_router` e `riverpod`, o `nucleo/` do plano mestre e CI verde no GitHub Actions.

**Depende de:** nada (primeira fase).

**Entrega:** `supabase db reset && supabase test db`, `deno test supabase/functions/_shared/dominio` e `cd app && flutter analyze && flutter test` passam na máquina e no CI; `flutter build web` gera o site com a tela A01 mínima.

**Decisões aplicadas:** D-11 (segredos fora do código; o build recebe só URL e chave pública por `--dart-define`), D-12 (só Web em 2026; Supabase local no desenvolvimento), D-13.19 (login por SMS: aqui só os números de teste do Supabase local), Global Constraints do plano mestre (dinheiro em centavos inteiros, fuso de São Paulo, textos em pt-BR sem emojis).

**Telas:** A01 só como placeholder mínimo e estático (a A01 completa, com sessão e redirecionamento, é da F03; reconciliação, item 12) e a página "não encontrada" do `go_router`.

**Architecture:** monorepo com `supabase/` (CLI do Supabase, migrações numeradas, pgTAP em `supabase/tests/database/`), módulo Deno puro em `supabase/functions/_shared/dominio/` e `app/` (Flutter Web). Nada de regra de negócio aqui: só as fundações que todas as fases usam com os nomes fixos do plano mestre.

**Tech Stack:** Supabase CLI, Postgres 15+, pg_cron, pgcrypto, pgTAP, Deno 2, Flutter estável (Web), `flutter_riverpod`, `go_router`, `supabase_flutter`, `flutter_localizations`, GitHub Actions.

**Spec:** `docs/fluxo/DECISOES.md`, `docs/fluxo/01-backend.md` §1, `docs/fluxo/02-frontend.md` §2 (rotas), §5 (arquitetura Flutter), §5.4a (configuração e segredos); paleta em `design/canvas/kit/cc-kit.css` e `design/canvas/AGENT-BRIEF.md`; plano mestre `00-plano-mestre.md`.

## Global Constraints

Valem as do plano mestre. As que esta fase toca diretamente:
- Nenhuma credencial em código, `.env` versionado ou docker-compose. O app recebe só `SUPABASE_URL` e `SUPABASE_ANON_KEY` por `--dart-define` (D-11).
- Dinheiro sempre em centavos `int`; formatar sem `double`.
- Horários exibidos no fuso de São Paulo.
- Textos em português do Brasil, frases curtas, sem emojis. Nunca "checkout" ou "compre".
- Migrações em `supabase/migrations/NNNN_<assunto>.sql`, NNNN = fase×100 + k; F00 usa a faixa `0001…0099`.
- Testes de banco em `supabase/tests/database/Fnn_<assunto>.test.sql`; cenários em `_apoio/<fase>_cenarios.psql` com `\ir`; esquema `testes` criado na F02. A F00 só documenta isso no README e não cria `_apoio/`.

## Review Focus

1. Build sem `--dart-define`: o app abre uma tela que diz o que falta, nunca uma tela branca. Teste em F00.6.
2. Horário perto da meia-noite UTC: `formatarDataHora` mostra o dia de São Paulo (02:59 UTC de 31/12 é 30/12 23:59). Teste em F00.5.
3. Valores grandes ou negativos em `formatarCentavos` (prêmio de bilhões de centavos, devolução negativa) sem `double`. Teste em F00.5.
4. Link quebrado (`/qualquer-coisa`) abre "Página não encontrada" com volta ao início. Teste em F00.6.
5. Código de erro de RPC que o app não conhece vira mensagem genérica, não o código cru. Teste em F00.5.

---

### Tarefa F00.1: Repositório e convenções

O repositório já existe: `https://github.com/V-G-Devs/cota-certa` (privado, branch `main`). A pasta local `C:\dev\Cota Certa` já é um clone dele, com `CLAUDE.md`, `README.md`, `.gitignore` (já ignora `.env`, `.env.*`, `node_modules/`, `*.log` e quadros de vídeo do `design/`), `design/` e `docs/`. Esta tarefa não cria repositório: usa o clone (ou `git clone https://github.com/V-G-Devs/cota-certa.git` numa máquina nova) e completa as regras.

**Files:**
- Modify: `.gitignore` (acrescenta as linhas que faltam, sem apagar as existentes), `README.md` (seções "Como rodar" e "Convenções")
- Create: `.gitattributes`

**Interfaces:**
- Consumes: clone de `https://github.com/V-G-Devs/cota-certa` na branch `main`, com `origin` apontando para ele.
- Produces: regras de ignorar e de fim de linha que todas as fases seguem; README com os três comandos e as convenções de migração e de testes de banco (reconciliação, itens 13 e 14).

- [ ] **Step 1: Escrever a verificação que falha**

```bash
git remote get-url origin
git check-ignore -q .env && echo ".env ignorado" || echo ".env NAO ignorado"
git check-ignore -q app/build/web/index.html && echo "build ignorado" || echo "build NAO ignorado"
git check-ignore -q supabase/.temp/cli-latest && echo "temp ignorado" || echo "temp NAO ignorado"
```

- [ ] **Step 2: Rodar e ver falhar**

Expected: `https://github.com/V-G-Devs/cota-certa.git`, `.env ignorado`, `build NAO ignorado`, `temp NAO ignorado`.

- [ ] **Step 3: Completar `.gitignore`, criar `.gitattributes` e documentar as convenções**

`.gitignore` acrescenta: `supabase/.branches/`, `supabase/.temp/`, `app/build/`, `app/.dart_tool/`, `.dart_tool/`, `.claude/settings.local.json`. Mantém as linhas atuais.
`.gitattributes`: `* text=auto eol=lf`; `*.png *.woff2 *.ttf *.otf *.mp4 *.gif binary`.
README, seção "Como rodar": pré-requisitos (Docker, Supabase CLI, Deno 2, Flutter estável) e os três comandos do plano mestre.
README, seção "Convenções":
- Migrações: `supabase/migrations/NNNN_<assunto>.sql`, com NNNN = fase×100 + k, quatro dígitos (F00 `0001…0099`, ex.: `0001_extensoes.sql`; F02 `0204_auditoria.sql`; F14 `1401_avisos.sql`).
- Testes de banco (pgTAP): `supabase/tests/database/Fnn_<assunto>.test.sql`. O apoio comum fica no esquema `testes`, criado na F02 por `supabase/tests/database/F02_00_apoio.test.sql`. Os cenários de cada fase ficam em `supabase/tests/database/_apoio/<fase>_cenarios.psql` e entram no teste com `\ir _apoio/<fase>_cenarios.psql`.
- Funções `security definer` com `set search_path = ''` e objetos qualificados (`public.`, `interno.`); RPCs do app com o comentário `rpc:anon` ou `rpc:autenticado`.
- Segredos só nos secrets do Supabase (Edge Functions e Vault) e do GitHub; nunca em código ou `.env` versionado.

- [ ] **Step 4: Rodar e ver passar**

```bash
git check-ignore -q .env && echo ".env ignorado"
git check-ignore -q app/build/web/index.html && echo "build ignorado"
git check-ignore -q supabase/.temp/cli-latest && echo "temp ignorado"
grep -q "_apoio/<fase>_cenarios.psql" README.md && grep -q "NNNN_<assunto>.sql" README.md && echo "convencoes ok"
```
Expected: `.env ignorado`, `build ignorado`, `temp ignorado` e `convencoes ok`.

- [ ] **Step 5: Commit**

```bash
git add .gitignore .gitattributes README.md
git commit -m "chore(f00): regras de ignorar, fim de linha e convencoes no readme"
git push origin main
```

---

### Tarefa F00.2: Supabase local com pg_cron, pgcrypto e pgTAP

**Files:**
- Create: `supabase/config.toml` (via `supabase init`), `supabase/migrations/0001_extensoes.sql`, `supabase/seed.sql`
- Test: `supabase/tests/database/F00_extensoes.test.sql`

**Interfaces:**
- Consumes: nada.
- Produces: extensões `pgcrypto` (schema `extensions`) e `pg_cron` (schema `pg_catalog`, schema `cron` utilizável pelo `postgres`); `extensions.digest(text, 'sha256')` disponível para o banco calcular o selo em `selar_lista` (F08, com `interno.canonico_lista_v1`; reconciliação, item 15); números de telefone de teste para OTP local que F03 usa: `5569900000001` e `5569900000002`, código `123456`; `seed.sql` vazio que F02 completa com `config_loteria` e o concurso da Virada 2026 (31/12/2026 20:00, número 0 no desenvolvimento; reconciliação, item 17). O esquema `testes` e os arquivos `_apoio/` não são criados aqui: são da F02.

- [ ] **Step 1: Escrever o teste pgTAP que falha**

```sql
-- supabase/tests/database/F00_extensoes.test.sql
begin;
create extension if not exists pgtap with schema extensions;
select plan(5);
select has_extension('pgcrypto');
select has_extension('pg_cron');
select has_schema('cron');
select is(
  encode(extensions.digest('abc', 'sha256'), 'hex'),
  'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
  'sha256 de texto disponível');
-- mesmo texto canônico do vetor do selo (01 §8.2): o banco tem de chegar ao mesmo hash que o Deno e o Dart
select is(
  encode(extensions.digest(convert_to('{"bolao_id":"00000000-0000-0000-0000-000000000001","concurso":3100,"config_versao":1,"formato":"so6","jogos":[{"custo_ct":600,"dezenas":[6,10,17,23,41,58],"ordem":1},{"custo_ct":600,"dezenas":[3,10,17,29,44,51],"ordem":2}],"selada_em":"2026-12-30T23:04:00Z","v":"lista-v1"}', 'UTF8'), 'sha256'), 'hex'),
  'c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541',
  'selo C028-3EBE recomputado no banco');
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `supabase init` (aceitar os padrões), `supabase start`, `supabase test db`
Expected: FAIL em `has_extension('pg_cron')` e `has_schema('cron')` (`Failed 2/5`).

- [ ] **Step 3: Configurar e criar a migração**

`supabase/config.toml`: `project_id = "cota-certa"`; `[db.seed] enabled = true`, `sql_paths = ["./seed.sql"]`; `[auth] site_url = "http://localhost:3000"`, `additional_redirect_urls = ["http://localhost:3000"]`; `[auth.sms] enable_signup = true`, `enable_confirmations = true`; `[auth.sms.test_otp]` com `5569900000001 = "123456"` e `5569900000002 = "123456"` (só local; não são segredos). Nenhum provedor SMS real nem chave no arquivo (D-11).
`0001_extensoes.sql`: `create extension if not exists pgcrypto with schema extensions;` `create extension if not exists pg_cron with schema pg_catalog;` `grant usage on schema cron to postgres;`.
`seed.sql`: só o cabeçalho em comentário ("dados de desenvolvimento; F02 acrescenta config_loteria e o concurso da Virada 2026, sorteio em 31/12/2026 20:00, número 0 até a F17 confirmar").

- [ ] **Step 4: Rodar e ver passar**

Run: `supabase db reset && supabase test db`
Expected: `All tests successful.`

- [ ] **Step 5: Commit**

```bash
git add supabase/config.toml supabase/migrations/0001_extensoes.sql supabase/seed.sql supabase/tests/database/F00_extensoes.test.sql
git commit -m "chore(f00): supabase local com pg_cron, pgcrypto e pgtap"
```

---

### Tarefa F00.3: Deno e o módulo de domínio vazio

**Files:**
- Create: `deno.json`, `supabase/functions/_shared/dominio/versao.ts`
- Test: `supabase/functions/_shared/dominio/versao_test.ts`

**Interfaces:**
- Consumes: nada.
- Produces: `export const VERSOES = { lista: "lista-v1", semente: "semente-v1", sorteio: "sorteio-v1", entrada: "entrada-v1", montagem: "montagem-v1" } as const;` (F01 usa estes rótulos nos textos canônicos). Testes importam `jsr:@std/assert@1` com especificador completo, sem depender do `deno.json`.

- [ ] **Step 1: Escrever o teste que falha**

```ts
// supabase/functions/_shared/dominio/versao_test.ts
import { assertEquals } from "jsr:@std/assert@1";
import { VERSOES } from "./versao.ts";

Deno.test("rótulos de versão dos textos canônicos", () => {
  assertEquals(VERSOES, {
    lista: "lista-v1",
    semente: "semente-v1",
    sorteio: "sorteio-v1",
    entrada: "entrada-v1",
    montagem: "montagem-v1",
  });
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `deno test supabase/functions/_shared/dominio`
Expected: FAIL com `Module not found ".../versao.ts"`.

- [ ] **Step 3: Criar `versao.ts` e `deno.json`**

`deno.json` na raiz: `fmt` (`lineWidth: 100`, `include: ["supabase/functions/"]`), `lint` (`include: ["supabase/functions/"]`), `tasks.dominio = "deno test supabase/functions/_shared/dominio"`. Sem `imports` obrigatório.

- [ ] **Step 4: Rodar e ver passar**

Run: `deno fmt --check && deno lint && deno test supabase/functions/_shared/dominio`
Expected: `ok | 1 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add deno.json supabase/functions/_shared/dominio/versao.ts supabase/functions/_shared/dominio/versao_test.ts
git commit -m "chore(f00): configura deno e o modulo de dominio"
```

---

### Tarefa F00.4: App Flutter Web com o tema da paleta 2026

**Files:**
- Create: `app/` (via `flutter create`), `app/lib/nucleo/tema.dart`, `app/assets/fonts/` (TTF), `app/analysis_options.yaml`
- Modify: `app/pubspec.yaml`
- Test: `app/test/nucleo/tema_test.dart`

**Interfaces:**
- Consumes: paleta de `design/canvas/kit/cc-kit.css`.
- Produces: `ThemeData temaCotaCerta()`; `abstract final class CoresCotaCerta` com `tinta 0xFF0A1F1A`, `tintaElevada 0xFF123029`, `esmeralda 0xFF0E7A57`, `esmeraldaPressionada 0xFF0A5E43`, `menta 0xFF3DDC97`, `ouro 0xFFF5B83D`, `nuvem 0xFFF4F1EA`, `papel 0xFFFFFFFF`, `linha 0xFFE2DDD2`, `textoSecundario 0xFF56655F`, `vermelho 0xFFB42318`, `azul 0xFF1D5FA8`; famílias de fonte `ClashDisplay` (títulos) e `Satoshi` (texto).

- [ ] **Step 1: Criar o projeto e escrever o teste que falha**

Run: `flutter create --platforms=web --project-name cota_certa --org app.cotacerta --empty app`, depois em `app/`: `flutter pub add flutter_riverpod go_router supabase_flutter crypto` e `flutter pub add flutter_localizations --sdk=flutter`.

```dart
// app/test/nucleo/tema_test.dart
import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final tema = temaCotaCerta();
  test('cores da paleta 2026', () {
    expect(tema.colorScheme.primary, const Color(0xFF0E7A57));
    expect(tema.colorScheme.onPrimary, const Color(0xFFFFFFFF));
    expect(tema.colorScheme.secondary, const Color(0xFF3DDC97));
    expect(tema.colorScheme.onSecondary, const Color(0xFF0A1F1A));
    expect(tema.colorScheme.tertiary, const Color(0xFFF5B83D));
    expect(tema.colorScheme.onTertiary, const Color(0xFF0A1F1A));
    expect(tema.colorScheme.onSurface, const Color(0xFF0A1F1A));
    expect(tema.colorScheme.error, const Color(0xFFB42318));
    expect(tema.scaffoldBackgroundColor, const Color(0xFFF4F1EA));
  });
  test('títulos em Clash Display e texto em Satoshi', () {
    expect(tema.textTheme.headlineMedium!.fontFamily, 'ClashDisplay');
    expect(tema.textTheme.bodyMedium!.fontFamily, 'Satoshi');
  });
  test('botão principal com 52 de altura e raio 16', () {
    final estilo = tema.filledButtonTheme.style!;
    expect(estilo.minimumSize!.resolve({})!.height, 52);
    final forma = estilo.shape!.resolve({})! as RoundedRectangleBorder;
    expect(forma.borderRadius, BorderRadius.circular(16));
  });
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/nucleo/tema_test.dart`
Expected: FAIL com `Target of URI doesn't exist: 'package:cota_certa/nucleo/tema.dart'`.

- [ ] **Step 3: Implementar `ThemeData temaCotaCerta()` em `app/lib/nucleo/tema.dart`**

Material 3; `ColorScheme` montado à mão com as cores acima (`surface` = papel); `fontFamily: 'Satoshi'`; `display*`, `headline*` e `title*` com `ClashDisplay` peso 600; `FilledButton` com `minimumSize: Size.fromHeight(52)` e raio 16; alvo de toque mínimo 44. Menta nunca como cor de texto sobre fundo claro (contraste). Fontes: baixar os TTF de Clash Display (600) e Satoshi (400, 500, 700) do Fontshare (licença gratuita) para `app/assets/fonts/` e declarar no `pubspec.yaml`; os `.woff2` de `design/fonts/` não servem como fonte de asset no Flutter. `analysis_options.yaml` inclui `package:flutter_lints/flutter.yaml`.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app
git commit -m "feat(f00): app flutter web com o tema da paleta 2026"
```

---

### Tarefa F00.5: Núcleo: formatação de dinheiro e data, erros

**Files:**
- Create: `app/lib/nucleo/formatacao.dart`, `app/lib/nucleo/erros.dart`
- Test: `app/test/nucleo/formatacao_test.dart`, `app/test/nucleo/erros_test.dart`

**Interfaces:**
- Consumes: `supabase_flutter` (`PostgrestException`).
- Produces: `String formatarCentavos(int centavos)`; `String formatarDataHora(DateTime instante)` (formato `dd/MM HH:mm` no fuso de São Paulo); `class ErroApp implements Exception { final String codigo; final String mensagem; const ErroApp(this.codigo, this.mensagem); }`; `String mensagemDoCodigo(String codigo)`; `ErroApp erroDePostgrest(PostgrestException e)`. Cada fase acrescenta os seus códigos ao mapa `const Map<String, String> _mensagens` de `erros.dart`.

- [ ] **Step 1: Escrever os testes que falham**

```dart
// app/test/nucleo/formatacao_test.dart
test('centavos em reais', () {
  expect(formatarCentavos(0), 'R\$ 0,00');
  expect(formatarCentavos(5), 'R\$ 0,05');
  expect(formatarCentavos(90000), 'R\$ 900,00');
  expect(formatarCentavos(123456), 'R\$ 1.234,56');
  expect(formatarCentavos(100000000000), 'R\$ 1.000.000.000,00');
  expect(formatarCentavos(-150), '-R\$ 1,50');
});
test('data e hora em São Paulo', () {
  expect(formatarDataHora(DateTime.utc(2026, 12, 30, 23, 4)), '30/12 20:04');
  expect(formatarDataHora(DateTime.utc(2026, 12, 31, 2, 59)), '30/12 23:59');
  expect(formatarDataHora(DateTime.utc(2026, 12, 30, 21)), '30/12 18:00');
});
```

```dart
// app/test/nucleo/erros_test.dart
test('mensagens conhecidas e genérica', () {
  expect(mensagemDoCodigo('bolao_inexistente'), 'Bolão não encontrado.');
  expect(mensagemDoCodigo('sem_permissao'), 'Você não tem permissão para isso.');
  expect(mensagemDoCodigo('codigo_que_nao_existe'), 'Algo deu errado. Tente de novo.');
});
test('PostgrestException P0001 vira ErroApp com o código da RPC', () {
  final e = erroDePostgrest(const PostgrestException(message: 'sem_permissao', code: 'P0001'));
  expect(e.codigo, 'sem_permissao');
  expect(e.mensagem, 'Você não tem permissão para isso.');
});
test('outro código do Postgres vira erro_inesperado', () {
  final e = erroDePostgrest(const PostgrestException(message: 'permission denied', code: '42501'));
  expect(e.codigo, 'erro_inesperado');
  expect(e.mensagem, 'Algo deu errado. Tente de novo.');
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/nucleo`
Expected: FAIL com `Target of URI doesn't exist: 'package:cota_certa/nucleo/formatacao.dart'`.

- [ ] **Step 3: Implementar**

`formatarCentavos`: só aritmética inteira (`~/ 100`, `% 100`, separador de milhar `.` a cada três dígitos, espaço comum entre `R$` e o número, sinal antes de `R$`); não usar `NumberFormat.currency` (põe espaço não separável e passa por `double`). `formatarDataHora`: `instante.toUtc().subtract(const Duration(hours: 3))` e formata `dd/MM HH:mm`. Suposição explícita: o Brasil não tem horário de verão desde 2019; se voltar, trocar por `package:timezone` com `America/Sao_Paulo` sem mudar a assinatura. `erroDePostgrest`: `code == 'P0001'` usa `message` como código; qualquer outro vira `erro_inesperado`.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/nucleo/formatacao.dart app/lib/nucleo/erros.dart app/test/nucleo
git commit -m "feat(f00): formatacao de centavos e data e traducao de erros de rpc"
```

---

### Tarefa F00.6: Inicialização, Supabase, rotas e A01 mínima

A `TelaAbertura` daqui é um placeholder: marca, slogan e concurso, sem sessão, sem botão de entrar e sem animação. A A01 completa (e A02–A05) é da F03, que substitui o corpo desta tela mantendo a rota `/` (reconciliação, item 12).

**Files:**
- Create: `app/lib/main.dart` (substitui o gerado), `app/lib/app.dart`, `app/lib/rotas.dart`, `app/lib/nucleo/supabase.dart`, `app/lib/nucleo/tela_nao_encontrada.dart`, `app/lib/nucleo/tela_sem_configuracao.dart`, `app/lib/funcionalidades/entrada/telas/tela_abertura.dart`
- Test: `app/test/app_test.dart`

**Interfaces:**
- Consumes: `temaCotaCerta()` (F00.4), `erroDePostgrest`, `ErroApp` (F00.5).
- Produces (nomes fixos do plano mestre):
  - `final supabaseProvider = Provider<SupabaseClient>((ref) => Supabase.instance.client);`
  - `Future<T> chamarRpc<T>(Ref ref, String nome, Map<String, dynamic> params, T Function(dynamic) converter)` — chama `ref.read(supabaseProvider).rpc(nome, params: params)`; `PostgrestException` vira `erroDePostgrest(e)`; outra exceção vira `ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado'))`.
  - `final rotasProvider = Provider<GoRouter>` com `initialLocation: '/'`, rota `/` → `TelaAbertura` e `errorBuilder` → `TelaNaoEncontrada`. Cada fase acrescenta as suas rotas da tabela de `02-frontend.md` §2 nesta lista.
  - `class AppCotaCerta extends ConsumerWidget` (`MaterialApp.router`, título "Cota Certa", `theme: temaCotaCerta()`, `locale: Locale('pt', 'BR')`, delegates de `flutter_localizations`).
  - `class TelaSemConfiguracao extends StatelessWidget` — mostrada por `main` quando `SUPABASE_URL` ou `SUPABASE_ANON_KEY` vierem vazios.

- [ ] **Step 1: Escrever os testes que falham**

```dart
// app/test/app_test.dart
testWidgets('A01 mostra marca, slogan e concurso', (tester) async {
  await tester.pumpWidget(const ProviderScope(child: AppCotaCerta()));
  await tester.pumpAndSettle();
  expect(find.text('Cota Certa'), findsOneWidget);
  expect(find.text('Bolão entre amigos, tudo certinho.'), findsOneWidget);
  expect(find.text('Mega da Virada 2026'), findsOneWidget);
});
testWidgets('rota desconhecida mostra página não encontrada', (tester) async {
  final container = ProviderContainer();
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AppCotaCerta()));
  container.read(rotasProvider).go('/nao-existe');
  await tester.pumpAndSettle();
  expect(find.text('Página não encontrada'), findsOneWidget);
  await tester.tap(find.text('Voltar ao início'));
  await tester.pumpAndSettle();
  expect(find.text('Cota Certa'), findsOneWidget);
});
testWidgets('build sem configuração explica o que falta', (tester) async {
  await tester.pumpWidget(const MaterialApp(home: TelaSemConfiguracao()));
  expect(find.text('Configuração ausente'), findsOneWidget);
  expect(find.textContaining('SUPABASE_URL'), findsOneWidget);
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/app_test.dart`
Expected: FAIL com `Target of URI doesn't exist: 'package:cota_certa/app.dart'`.

- [ ] **Step 3: Implementar**

`main()`: `usePathUrlStrategy()`; lê `const String.fromEnvironment('SUPABASE_URL')` e `'SUPABASE_ANON_KEY'`; se algum vazio, `runApp(const MaterialApp(home: TelaSemConfiguracao()))`; senão `await Supabase.initialize(url:, anonKey:)` e `runApp(const ProviderScope(child: AppCotaCerta()))`. Nunca chave `service_role` nem outro segredo no app (D-11). `TelaAbertura` (A01 mínima): fundo Tinta Floresta, símbolo de `design/logo/simbolo.svg` exportado como PNG em `app/assets/` (ou só o texto, se o SVG exigir pacote extra), "Cota Certa", "Bolão entre amigos, tudo certinho.", "Mega da Virada 2026"; sem animação M01 (fica para quando houver sessão). `TelaNaoEncontrada`: "Página não encontrada" e botão "Voltar ao início" (`context.go('/')`).

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test && flutter build web --release --dart-define=SUPABASE_URL=http://127.0.0.1:54321 --dart-define=SUPABASE_ANON_KEY=chave-publica-local`
Expected: `No issues found!`, `All tests passed!` e `✓ Built build/web`. A chave local vem de `supabase status` e nunca é commitada.

- [ ] **Step 5: Commit**

```bash
git add app/lib app/test app/assets app/pubspec.yaml app/pubspec.lock
git commit -m "feat(f00): inicializacao, supabase, rotas e tela de abertura minima"
```

---

### Tarefa F00.7: CI no GitHub Actions

**Files:**
- Create: `.github/workflows/ci.yml`

**Interfaces:**
- Consumes: o repositório existente `https://github.com/V-G-Devs/cota-certa` (privado; F00.1); os três comandos do plano mestre; secret `SUPABASE_ANON_KEY` e variável `SUPABASE_URL` do repositório no GitHub (D-11). Enquanto não existirem (projeto Pro só por volta de 10/12, D-12), o build usa os valores do Supabase local, que não são segredos.
- Produces: workflow `ci` com os jobs `banco`, `dominio` e `app`, que todas as fases mantêm verdes; artefato `web` com `app/build/web`.

- [ ] **Step 1: Escrever o workflow com um passo que falha de propósito**

Criar `ci.yml` (gatilhos `push` e `pull_request`) e, no job `dominio`, rodar `deno test supabase/functions/_shared/dominio/inexistente_test.ts` para provar que o CI acusa falha.

- [ ] **Step 2: Rodar e ver falhar**

Run: `git push` e `gh run watch`
Expected: job `dominio` com `error: Module not found`, run `failure`.

- [ ] **Step 3: Escrever os jobs reais**

`banco`: `supabase/setup-cli@v1` (versão `latest`), `supabase db start`, `supabase test db`. `dominio`: `denoland/setup-deno@v2` (`deno-version: v2.x`), `deno fmt --check`, `deno lint`, `deno test supabase/functions/_shared/dominio`. `app`: `subosito/flutter-action@v2` (`channel: stable`, `cache: true`), em `app/`: `flutter pub get`, `flutter analyze`, `flutter test`, `flutter build web --release --dart-define=SUPABASE_URL=${{ vars.SUPABASE_URL || 'http://127.0.0.1:54321' }} --dart-define=SUPABASE_ANON_KEY=${{ secrets.SUPABASE_ANON_KEY || 'chave-publica-local' }}`, `actions/upload-artifact@v4` com `app/build/web`. Nenhum segredo escrito no arquivo.

- [ ] **Step 4: Rodar e ver passar**

Run: `git push` e `gh run watch`
Expected: jobs `banco`, `dominio` e `app` com `success` no repositório `V-G-Devs/cota-certa` (`gh run list --repo V-G-Devs/cota-certa --workflow ci --limit 1` mostra `completed success`).

- [ ] **Step 5: Commit**

```bash
git add .github/workflows/ci.yml
git commit -m "ci(f00): banco, dominio e app com build web"
```

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful.` (inclui o selo `C028-3EBE` recomputado no banco).
- `deno fmt --check && deno lint && deno test supabase/functions/_shared/dominio` → `ok | 1 passed | 0 failed`.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`.
- `flutter build web --release` com os dois `--dart-define` → `✓ Built build/web`; abrir `build/web` mostra A01 mínima; `/nao-existe` mostra "Página não encontrada".
- GitHub Actions: workflow `ci` verde nos três jobs.
- `git grep -n -i -E "service_role|sk_live|secret" -- ':!docs' ':!design'` não encontra segredo.

## Riscos e pontos de atenção

- Fontes: o canvas usa `.woff2`, que o Flutter não carrega como asset. É preciso baixar os TTF do Fontshare (conferir a licença) ou converter; sem isso o tema cai na fonte padrão e o teste de `fontFamily` ainda passa, então revisar visualmente.
- Fuso fixo em UTC−3 em `formatarDataHora`: decisão consciente (sem horário de verão desde 2019). O plano mestre pede o fuso "lido da configuração"; a configuração só existe em F02. Se o Brasil voltar a ter horário de verão, trocar por `package:timezone` sem mudar a assinatura.
- `supabase/config.toml` muda entre versões do CLI; manter os ajustes mínimos listados e não copiar chaves de `supabase status` para arquivos versionados.
- O CI roda no repositório existente `V-G-Devs/cota-certa` (privado) e depende dos secrets do build (D-11). Conferir que o GitHub Actions está habilitado no repositório antes da F00.7. O projeto Supabase Pro só existe por volta de 10/12 (D-12); até lá o build usa a URL local.
- pg_cron no Supabase local fica em `pg_catalog`; F08/F14 agendam jobs com `cron.schedule` e o token de serviço lido do Vault, nunca no texto do job (01 §6).
- A01 aqui é um placeholder estático. A A01 completa e o redirecionamento por sessão são da F03; o atalho por convite (`/b/:codigo` pula A01/A02) é da F05.
