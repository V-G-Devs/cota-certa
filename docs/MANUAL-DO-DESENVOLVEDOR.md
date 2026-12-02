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

## 6. Regras de código (resumo das Global Constraints)

- Dinheiro sempre em centavos inteiros (`bigint`/`int`, sufixo `_ct`); nunca `float`/`double`. Multiplicações que passam de 2^53 usam `BigInt`.
- Horário `timestamptz`; fuso `America/Sao_Paulo`.
- Toda transição de estado do bolão é RPC `security definer`, `set search_path = ''`, com `select … for update` na linha do bolão.
- Erros de RPC: `P0001` com o código `snake_case` na mensagem; o app traduz em `app/lib/nucleo/erros.dart`.
- Segredos só nos secrets do Supabase/Vault e do GitHub. Nunca chave em código, `.env` versionado ou saída de log commitada.
- Textos de interface em pt-BR, frases curtas, sem emojis; nunca "checkout" nem "compre".

## 7. Antes de dizer "pronto"

- [ ] Todos os testes da tarefa foram vistos falhando e depois passando.
- [ ] Unitários, integração e fumaça da área existem e rodam.
- [ ] `scripts/portao-verde.sh` verde (ou `--sem-banco` com o motivo anotado).
- [ ] Issue do Linear atualizada.
- [ ] CI verde no PR.
