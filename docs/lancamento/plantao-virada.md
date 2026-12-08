# F17.10 — Plantão da Virada (30/12 08:00 a 02/01)

Roteiro do plantão da Mega da Virada 2026. O sorteio (concurso 3100) é em 01/01/2027, em horário que a CAIXA ainda vai publicar (D-18). Quando sair, ajuste as janelas de sorteio e resultado abaixo.

Os horários são os da configuração publicada (D-15). Se a configuração mudar, confira
`politicas_prazo` e atualize esta página antes de 30/12.

## Escala

Sempre **duas pessoas**: uma de plantão e outra de reserva. Quem estiver de plantão roda as
checagens e registra cada uma na tabela de registro. A reserva atende em até 15 min.

| Janela | Plantão | Reserva |
|---|---|---|
| 30/12 08:00–20:00 | | |
| 30/12 20:00–31/12 08:00 | | |
| 31/12 08:00–20:00 | | |
| 31/12 20:00–01/01 02:00 (sorteio e resultado) | | |
| 01/01 08:00–02/01 20:00 (rateio e repasses) | | |

As duas pessoas do X09 precisam do papel `resultado` e de logins diferentes. Nenhuma delas
pode organizar um bolão do concurso. As duas ficam livres das 20:00 de 31/12 até o
resultado oficial.

## Checagens

Comando de todas as checagens:

```bash
bash scripts/lancamento/saude.sh cota-certa
```

Sai 1 quando `ok` é falso. Qualquer `✗` vira ação na hora.

| Quando | O que olhar além do `saude.sh` | Se der errado |
|---|---|---|
| 30/12 17:45 | Jobs `fechar_boloes` e `repedir_montagens` ativos; fila de envio de push vazia | Corrigir antes das 18:00; se um job não volta, acionar o suporte do Supabase |
| 30/12 18:05 | Todos os bolões com `fecha_em` às 18:00 estão `fechado` e com candidata | Rodar `select interno.fechar_vencidos()`; ver "Critérios de rollback" |
| 30/12 20:05 | Fechamentos máximos (20:00) concluídos; conciliações correndo | Idem |
| 30/12 22:05 | Selos automáticos concluídos (fechamento + `selo_apos_fechamento`) | `select interno.selar_vencidos()`; abrir ocorrência com os bolões afetados |
| 31/12 08:00 | Abertura das lotéricas: nenhum bolão `fechado` sem selo | Contato direto com o organizador pelo painel |
| 31/12 12:00 | Avisos de registro pendente (bolão em `montado`) e "Cobrar o organizador" saíram | Conferir `notificacao` e a Edge `enviar_push_pendente` |
| 31/12 15:00 | Alerta à equipe sobre bolões sem registro | Mensagem pronta para os organizadores atrasados |
| 31/12 17:00 | Encerramento das apostas e limite do registro; concurso em `apostas_encerradas` | Bolões sem registro ficam "registro não declarado" no sorteio (D-13.4) |
| 31/12 20:00 | Sorteio; busca automática do resultado (`buscar_resultado`) disparada | Se a API falhar ou divergir, ir para "Resultado manual" |
| Depois do resultado oficial | `aplicar_resultado` em todos os bolões do concurso; avisos de prêmio enviados | Reprocessar pela Edge `processar_resultado`; abrir ocorrência |
| 01/01 e 02/01, 10:00 e 18:00 | Rateios processados (`processar_rateio`); repasses e "Recebi" andando | Lembrete pelas mensagens prontas |

## Resultado manual (X09)

Use quando a API falha, demora mais de 30 min depois do sorteio ou diverge da fonte
oficial.

1. Pessoa 1 do papel `resultado` propõe no X09, com a fonte (página oficial da CAIXA).
2. Pessoa 2, outra pessoa com outro login, confere o **mesmo hash** contra a fonte e
   confirma.
3. A segunda confirmação torna a versão oficial e enfileira `aplicar_resultado`.
4. Se houver correção, ela cria uma nova versão e as duas confirmações recomeçam.

## Contatos

| Quem | Canal | Quando |
|---|---|---|
| Suporte do Supabase (plano Pro) | Painel do Supabase → Support, severidade alta | Banco, Auth ou Edge fora do ar; job que não volta |
| Provedor de SMS | Painel do provedor (ver `sms-e-login.md`) | Código de login não chega; gasto fora do normal |
| AbacatePay (beta, se ligado) | Canal do beta fechado | Webhook parado ou cobrança divergente |
| Cloudflare | Painel → Support | Web ou rotas `/b` e `/v` fora do ar |

Os contatos pessoais da escala ficam fora do repositório, no cofre do Gava.

## Critérios de rollback

Siga `rollback.md` ("Rollback por camada") quando:

- **Web:** um deploy novo quebra login, reserva ou convite. Voltar a tag anterior no Pages
  (meta: menos de 2 min).
- **Edge Functions:** uma função publicada dá 5xx acima de 1% por 5 min. Republicar a
  versão da tag anterior.
- **Banco:** não há rollback. A correção é uma nova migração, depois do dump.
  Restaurar só com perda de dados, por decisão das duas pessoas do plantão e registrada
  em ocorrência.
- **Configuração:** um prazo errado em vigor. Nova versão por `propor_configuracao` e
  `publicar_configuracao`, com dois operadores.

Congelamento de funcionalidades desde 22/12: no plantão só entram correções de incidente,
com PR e portão verde.

## Registro do plantão

| Data e hora | Checagem | `ok` | Ação | Quem |
|---|---|---|---|---|
| | | | | |
