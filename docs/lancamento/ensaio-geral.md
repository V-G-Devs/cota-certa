# F17.10 — Ensaio geral ponta a ponta (PGX-379)

## Situação

Esta é uma entrega de repositório: roteiro, preparo e teste do preparo. O ensaio em celulares
reais **ainda não rodou**. O canário de 28/12 na produção também não.

O que já foi provado no Supabase local:

- `COTA_F17_LOCAL=1 bash scripts/testes/ensaio_integracao_test.sh`: faz o reset local e testa
  as guardas. Roda `carga/preparar_ensaio.sql` duas vezes, e o concurso 9999 não se duplica.
  Em seguida o operador A propõe a configuração. A publicação pelo mesmo operador é recusada
  (`revisao_exige_outro_operador`), e o operador B publica. A versão nova precisa ter
  conciliação de 30 min, selo 60 min depois do fechamento, fechamento padrão em D 18:00 e
  limite do registro em D+1 17:00. Termina com um reset final.

Responsável pelas pendências externas: Gava.

## Preparo (no `cota-certa-ensaio`)

D é o dia do ensaio que faz o papel de 30/12. D+1 faz o papel de 31/12.

```bash
read -r -p 'Referencia de ensaio: ' REF_ENSAIO
D=2026-12-17
psql service=cota-certa-ensaio -v confirmo_ensaio=sim -v ref_ensaio="$REF_ENSAIO" -v dia=$D \
  -v saida=$HOME/ensaio/operadores.sql -f carga/preparar_ensaio.sql
# Operador A (login próprio, papel configuracao):
psql service=cota-certa-ensaio-eq-a -f $HOME/ensaio/operadores.sql
# Operador B (OUTRO login), com o id que o passo anterior imprimiu:
psql service=cota-certa-ensaio-eq-b -c "select public.publicar_configuracao('<id>', 'Conferido: ensaio geral')"
```

Resultado:

- Concurso **9999 "Ensaio Geral (ficticio)"**: apostas encerram em D+1 17:00 e o sorteio é
  em D+1 20:00.
- Configuração nova, só no ensaio:
  - conciliação de **30 min**;
  - selo **60 min** depois do fechamento;
  - fechamento padrão e máximo, abertura das lotéricas, aviso e alerta de registro e limite
    do registro deslocados para D e D+1.
- Bolões abertos antes da publicação continuam na versão antiga (configuração congelada).
  Crie o `ENSAIO26` **depois** de publicar.

Antes de começar:

- [ ] `bash scripts/lancamento/saude.sh cota-certa-ensaio` sai com `ok: true`.
- [ ] Vault do ensaio com o marcador `ambiente=ensaio` (`runbook-projeto-supabase.md`).
  O `preparar_ensaio.sql` recusa banco sem ele. O arquivo dos operadores só roda numa
  conexão cujo host ou usuário contém o ref do ensaio.
- [ ] Web do ensaio no ar (`https://<ensaio>.pages.dev`), com prévia em `/b` e `/v`.
- [ ] Quatro pessoas com celular real. Pelo menos um Android e um iPhone. Os links são
  abertos pelo navegador interno do WhatsApp.
- [ ] Dois operadores com papel `resultado`, para o X09, e um com `triagem` e
  `moderacao`, para X06 e suspensão.

## Bolão `ENSAIO26`

Dez cotas, quatro pessoas: Organizador (O), P1, P2 e P3. Fechamento em D às 14:00, o que
dá conciliação até 14:30 e selo automático às 15:00. Ajuste os horários ao dia e anote o
real.

Marque cada caixa com o horário e quem fez. Uma falha vira issue na fase dona (F03–F16),
com o passo e o print.

### 1. Criar e publicar (D, manhã)

| OK | Passo | Tela | Esperado | Horário | Quem |
|---|---|---|---|---|---|
| [ ] | Login do organizador por código SMS | A04 | Código chega; entra sem erro de captcha | | O |
| [ ] | Criar o bolão `ENSAIO26` no concurso 9999, 10 cotas, máx. 4 por pessoa, Pix simples | B01–B04 | Rascunho salvo; prévia da cota e do total | | O |
| [ ] | Prazo de fechamento D 14:00 | B05 | Aceito; mostra a linha do tempo com conciliação 14:30 e selo 15:00 | | O |
| [ ] | Publicar | B06 | Código do convite e hash da semente visíveis | | O |

### 2. Convite e reservas

| OK | Passo | Tela | Esperado | Horário | Quem |
|---|---|---|---|---|---|
| [ ] | Mandar o link `/b/...` no grupo do WhatsApp | C01 | Prévia com nome, valor da cota e prazo (Open Graph) | | O |
| [ ] | Abrir o convite sem conta | C02 | Resumo do bolão; botão de reservar | | P1 |
| [ ] | Reservar 2 cotas com login por código | C03, A04 | Reserva com números e prazo de pagamento | | P1 |
| [ ] | Reservar 3 cotas (Android) | C03 | Idem | | P2 |
| [ ] | Reservar 2 cotas (iPhone) e **não pagar** | C03 | Reserva fica pendente | | P3 |
| [ ] | Organizador reserva 2 cotas para si | C03 | Idem | | O |

### 3. Pagamento e conciliação

| OK | Passo | Tela | Esperado | Horário | Quem |
|---|---|---|---|---|---|
| [ ] | Copiar o Pix simples e tocar em "Já paguei" | D01 | Estado "informado" | | P1, P2 |
| [ ] | Confirmar os pagos em lote | D03 | P1 e P2 pagos; P3 segue reservado | | O |
| [ ] | Mensagem pronta de cobrança para P3 | D03 | Texto copiado, sem dados sensíveis | | O |

### 4. Fechamento, prazo e selo (D, 14:00–15:00)

| OK | Passo | Tela | Esperado | Horário | Quem |
|---|---|---|---|---|---|
| [ ] | Fechamento automático às 14:00 | — | Bolão `fechado`; candidata montada em menos de 5 min | | sistema |
| [ ] | X14 dentro do prazo: P3 paga e o organizador confirma antes das 14:30 | X14 | Cota de P3 entra; candidata remontada | | P3, O |
| [ ] | Um Pix depois do prazo (outra reserva ou valor) | X15 | Tratado como fora do prazo, com devolução indicada | | P2, O |
| [ ] | Painel mostra "Selo automático às 15:00" | E02 | Horário certo | | O |
| [ ] | **Não selar à mão**: deixar o selo automático acontecer | — | Às 15:00 a lista é selada sozinha; evento na cadeia | | sistema |

### 5. Verificação, folha e registro

| OK | Passo | Tela | Esperado | Horário | Quem |
|---|---|---|---|---|---|
| [ ] | Verificação pública `/v/...` num aparelho sem conta | F05 | Lista e hash conferem | | P3 |
| [ ] | "Refaça o sorteio" no mesmo aparelho | F05 | Mesmos jogos da lista selada | | P3 |
| [ ] | Folha da lotérica e PDF | E04–E06 | PDF abre no celular; jogos e total batem | | O |
| [ ] | Registro em D+1 antes das 17:00 com **um jogo não registrado** | X17 | Devolução proporcional calculada para quem tinha esse jogo | | O |
| [ ] | Fotos dos bilhetes pela câmera e pela galeria | F03 | As duas sobem; aparecem na Transparência | | O |

### 6. Resultado, rateio e encerramento (D+1, depois das 20:00)

| OK | Passo | Tela | Esperado | Horário | Quem |
|---|---|---|---|---|---|
| [ ] | Resultado manual do concurso 9999: proposta por um operador | X09 | Versão provisória; G01 mostra "conferência pendente" | | eq. resultado 1 |
| [ ] | Confirmação por **outra** pessoa com o mesmo hash | X09 | Versão oficial; conferência dispara | | eq. resultado 2 |
| [ ] | Conferência | G02 | Acertos por jogo corretos | | todos |
| [ ] | Rateio com líquido informado | G03 | Valores por cota batem com a planilha de conferência | | O |
| [ ] | Repasses e "Recebi" | G04–G05 | Cada participante confirma | | P1, P2, P3 |
| [ ] | Encerramento | G06 | Bolão `encerrado` | | O |

### 7. Apoio, equipe e avisos

| OK | Passo | Tela | Esperado | Horário | Quem |
|---|---|---|---|---|---|
| [ ] | Denúncia do bolão pelo membro e acompanhamento do protocolo | X20 | Protocolo `OC-...` | | P2 |
| [ ] | Triagem da denúncia | X06 | Decisão registrada na trilha da equipe | | eq. triagem |
| [ ] | Suspensão e revogação pelo SQL (`decidir_suspensao`, `revogar_papel_equipe`) | — | Efeito imediato; trilha da equipe íntegra | | eq. moderação |
| [ ] | Avisos do navegador (Android e iPhone com a Web instalada) e mensagens prontas | — | Chegam nos marcos (reserva, fechamento, selo, resultado) | | todos |

## Ver passar

- [ ] Todas as caixas acima marcadas.
- [ ] `bash scripts/lancamento/saude.sh cota-certa-ensaio` termina com `ok: true`.
- [ ] Cadeia de auditoria do `ENSAIO26` íntegra. O plano cita `verificar_cadeia`; a função
  existente é `interno.primeira_quebra_cadeia`, e nulo quer dizer sem quebra:

  ```sql
  select interno.primeira_quebra_cadeia(b.id) is null as cadeia_ok
    from public.bolao b
   where b.nome = 'ENSAIO26';
  ```

- [ ] Tempos de rollback medidos e anotados em `rollback.md` ("Tempos medidos").

## Canário na produção (28/12)

Segundo ensaio, com um bolão real pequeno da equipe no concurso da Virada (D-13.3):

- [ ] Criar e publicar com 4 cotas entre pessoas da equipe; Pix real de valor pequeno.
- [ ] Conciliar, fechar e **selar** (validar até o selo).
- [ ] Cancelar com devolução e conferir as devoluções registradas e feitas.
- [ ] `saude.sh` da produção com `ok: true` antes e depois.

## Resultado

| Data | Onde | Passada | Falhas (issues) | Resultado |
|---|---|---|---|---|
| | `cota-certa-ensaio` | 1ª | | |
| 28/12/2026 | produção (canário) | — | | |

## Pendências externas

- [ ] Primeira passada no ensaio e as issues abertas nas fases donas.
- [ ] Repetir até o roteiro passar inteiro.
- [ ] Canário de 28/12 selado e cancelado com devolução na produção.
- [ ] Depois do ensaio: remover o concurso 9999 e a configuração de ensaio, ou resetar o
  projeto de ensaio, antes da carga ou do próximo ensaio.
