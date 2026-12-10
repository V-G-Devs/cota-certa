# F17.11 — Confirmações externas e portão de lançamento (PGX-380)

## Portão

```bash
psql service=cota-certa -v ON_ERROR_STOP=1 -f scripts/lancamento/portao.sql
# com o aceite escrito do AbacatePay registrado abaixo e o beta ligado:
psql service=cota-certa -v ON_ERROR_STOP=1 -v aceite_abacatepay=sim -f scripts/lancamento/portao.sql
# se a decisão do teto (linha 8) for 100 participantes e a v2 já estiver publicada:
psql service=cota-certa -v ON_ERROR_STOP=1 -v teto_participantes=100 -f scripts/lancamento/portao.sql
```

O portão falha nestes casos:

- o Passe está ligado (D-08);
- `abacatepay_beta` está ligado sem `-v aceite_abacatepay=sim`, com o erro
  `abacatepay_beta ligado sem aceite registrado`;
- qualquer conferência da `fumaca.sql` falha.

Se nada falhar, imprime `PORTAO ABERTO`. O portão é somente leitura. Só passe
`aceite_abacatepay=sim` quando a linha do AbacatePay abaixo estiver "confirmado".

Provado no Supabase local: `COTA_F17_LOCAL=1 bash scripts/testes/portao_integracao_test.sh`.
O teste cobre:

- calendário sem conferência: fecha;
- bootstrap: abre;
- Passe ligado: fecha, com ou sem aceite;
- beta ligado: fecha sem aceite e abre com ele. O teste liga a flag na v1 com o gatilho
  de imutabilidade desligado, o que só é possível no fixture local. Na produção, ligar o
  beta exige publicar uma v2, que a fumaça aceita;
- v2 publicada pela F15 com teto de 100: abre com `-v teto_participantes=100`
  (`lancamento_fumaca_test.sh`);
- falha da fumaça: fecha, mesmo com aceite;
- a `fumaca.sql` sozinha continua exigindo as duas flags desligadas.

Ainda não rodou no ensaio nem na produção.

## Regras do checklist

- **Situação:** "pendente", "confirmado" ou "regra provisória aceita pelo Gava", sempre
  com data.
- **Evidência:** cite o arquivo ou o e-mail (assunto e data). Documento com dado pessoal
  ou contrato fica **fora do repositório**, no cofre do Gava; aqui entra só a referência.
- O portão só abre na produção com todas as linhas em "confirmado" ou em "regra
  provisória aceita pelo Gava".

## Confirmações

| # | Item | Decisões | Responsável | Prazo | Situação | Evidência |
|---|---|---|---|---|---|---|
| 1 | Preço do código por SMS × WhatsApp e suporte do Supabase Auth (ver `sms-e-login.md`) | D-13.19, L-83 | Gava | 10/12/2026 | pendente | |
| 2 | Aceite escrito do AbacatePay para o modo automático; permissões da chave e valor mínimo. Sem ele, `abacatepay_beta` fica desligado | D-07, L-04, L-54 | Gava | antes de ligar o beta | pendente | |
| 3 | Advogado LGPD: termos de uso e privacidade, X03, papéis (organizador controlador), retenção, prazos de exclusão e exportação (30/15/7 dias), texto da denúncia | D-14.5, L-63, L-65, L-66, L-67 | Gava | antes do lançamento | pendente | |
| 4 | Contador: IR no rateio (líquido informado, estimativa de 30%), sem bloquear o app | D-13.25, D-14.5 | Gava | antes do lançamento | pendente | |
| 5 | Supabase Pro ativo com cobrança e alerta de gasto; Cloudflare e domínio `cotacerta.app` renovados até 2027 | D-12 | Gava | 10/12/2026 | pendente | |
| 6 | Número do concurso da Mega da Virada 2026, sorteio em 01/01/2027 (D-18) e `encerra_apostas_em` conferidos na fonte oficial da CAIXA e gravados por `seed_producao.sql`. Também conferir os horários de 31/12 em `politicas_prazo`: `aviso_registro_desde` 12:00, `alerta_equipe_registro` 15:00 e `limite_registro` igual ao encerramento das apostas | D-15, D-18; reconciliação, itens 17 e 27 | Gava | antes do seed de produção | parcial: falta o seed de produção | Número 3100 na API oficial de resultados da CAIXA (`numeroConcursoFinal_0_5`), consultada em 07/12/2026. Sorteio em 01/01/2027 às **11h de Brasília**, no Espaço da Sorte (Av. Paulista, 750), publicado pela CAIXA Notícias (11/2026), consultada em 10/12/2026. Apostas até 31/12 às 22h; o app encerra às 17h (D-18). Ensaio gravado em 10/12/2026: concurso 3100, sorteio `2027-01-01T11:00:00-03:00`, `FUMACA OK`. Em produção: `seed_producao.sql` com `sorteio_previsto_em=2027-01-01T11:00:00-03:00` |
| 7 | Hospedagem: Cloudflare Pages com Pages Functions para `/b` e `/v`, e painel `equipe.cotacerta.app` atrás do Cloudflare Access | reconciliação, item 25 | Gava | 12/12/2026 | pendente | |
| 8 | Carga (F17.8): `resultado-carga.md` com os limites aprovados e a decisão do teto (50 ou 100) | D-14.1, L-53 | Gava | 15/12/2026 | pendente | |
| 9 | Restauração (F17.9): `restaurar_local.sh` com `RESTAURACAO OK` sobre um dump de produção de até 24 h | — | Gava | antes de 22/12 | pendente | |
| 10 | Ensaio (F17.10): todas as caixas de `ensaio-geral.md` marcadas e o canário de 28/12 selado e cancelado com devolução | D-13.3 | Gava | 28/12/2026 | pendente | |
| 11 | Sem resposta do advogado até o lançamento: X03, X04 e X20 saem como regra provisória | D-14.5 | Gava | antes do lançamento | pendente | |
| 12 | Links do WhatsApp abrem o app: `cotacerta.app` serve `/.well-known/assetlinks.json` (pacote `app.cotacerta` + SHA-256 da chave de assinatura da Play) e `/.well-known/apple-app-site-association` (`<TeamID>.app.cotacerta`). Conferir tocando um link `/b/` no Android e no iPhone | PGX-408; `docs/MANUAL-DO-DESENVOLVEDOR.md` | Gava | depois da Play Console e da conta Apple | pendente | Sem os arquivos, o link abre no navegador, não no app |

## Antes de abrir o portão na produção

- [x] Fumaça para configuração v2+ (06/12/2026): confere a configuração vigente, o teto
  aprovado (`-v teto_participantes=50|100`), o histórico de versões e a referência do
  concurso. Recusa versão agendada ainda não vigente. Ver `runbook-migracoes.md`.
- [ ] Rodar `COTA_F17_LOCAL=1 bash scripts/testes/lancamento_fumaca_test.sh`.
- [ ] Rodar `COTA_F17_LOCAL=1 bash scripts/testes/portao_integracao_test.sh`.
- [ ] Rodar `supabase db lint` e `supabase test db`.
- [ ] No ensaio, com `abacatepay_beta` ligado e sem aceite, rodar o portão e ver
  `ERROR: abacatepay_beta ligado sem aceite registrado`.
- [ ] Na produção: `psql service=cota-certa -v ON_ERROR_STOP=1 -f scripts/lancamento/fumaca.sql`
  e depois `portao.sql`, que deve imprimir `PORTAO ABERTO`.

## Registro

| Data e hora | Onde | Comando | Resultado | Quem |
|---|---|---|---|---|
| | | | | |
