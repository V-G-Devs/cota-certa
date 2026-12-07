# AbacatePay API v2 — fatos para a F16

Consulta em 2026-12-07 na documentação oficial (https://docs.abacatepay.com). Base para a F16.3
(`supabase/functions/_shared/infra/abacatepay.ts`) e para as tarefas seguintes.

## Fatos

| Assunto | Fato | Fonte |
|---|---|---|
| Base | `https://api.abacatepay.com/v2`, o mesmo servidor para produção e modo de teste. | pages/reference/introduction |
| Autenticação | `Authorization: Bearer <chave>`. Chave de teste começa com `abc_dev_`, chave de produção com `abc_prod_`. | pages/comecar/chaves-de-api, pages/comecar/modo-teste |
| Envelope | Sucesso: `{ data, success: true, error: null }`. Erro: `{ data: null, success: false, error: "msg" }`. | pages/reference/introduction |
| Criar Pix | `POST /transparents/create` com `{ method: "PIX", data: { amount, description, expiresIn, externalId, metadata } }`. `amount` em centavos inteiros, **mínimo 100**. `expiresIn` em segundos, **mínimo 300**. | pages/transparents/create |
| Resposta da cobrança | `id` (`pix_char_…`), `amount`, `status`, `devMode`, `brCode`, `brCodeBase64` (data URL PNG), `platformFee`, `receiptUrl`, `expiresAt`, `createdAt`, `updatedAt`, `metadata`. | pages/transparents/create |
| Status | `PENDING`, `EXPIRED`, `CANCELLED`, `PAID`, `UNDER_DISPUTE`, `REFUNDED`, `REDEEMED`, `APPROVED`, `FAILED`. O Pix pago chega como `PAID`. | pages/transparents/create |
| Consultar Pix | `GET /transparents/check?id=pix_char_…` devolve `id`, `status` e `expiresAt` (não traz `amount`). Erro: `Pix QR Code not found`. | pages/transparents/check |
| Listar | `GET /transparents/list` com os filtros `id`, `status`, `externalId`, `method`, `startDate`, `endDate`, `limit`, `after` e `before`. **Não filtra por metadata.** | pages/transparents/list |
| Webhook: criar | `POST /webhooks/create` com `{ name, endpoint, secret, events }`. `endpoint` precisa ser HTTPS, `secret` tem **no mínimo 32 caracteres**, e a resposta traz `id` (`webh_…`) sem o segredo. | pages/webhooks/create |
| Webhook: remover | `POST /webhooks/delete?id=webh_…`. | pages/webhooks/delete |
| Segurança do webhook | O segredo chega em `?webhookSecret=` (e no header `X-Webhook-Secret`). `X-Webhook-Signature` = base64(HMAC-SHA256(corpo cru, chave pública da AbacatePay)). A chave pública é a mesma para todas as contas. Responder 401 faz a AbacatePay não tentar de novo, e qualquer 2xx conta como entregue. | pages/notificacoes/seguranca, llms.txt |
| Evento pago | `transparent.completed`: `{ id: "log_…", event, apiVersion: 2, devMode, data: { transparent: { id, externalId, amount, platformFee, status: "PAID", metadata, … }, customer: { name, email, taxId mascarado }, payerInformation } }`. | pages/webhooks/events/transparent |
| Permissões | `TRANSPARENT:CREATE` (criar e simular), `TRANSPARENT:READ` (consultar, listar), `WEBHOOK:CREATE`, `WEBHOOK:READ`, `WEBHOOK:DELETE`, `REFUND:CREATE`, `WITHDRAW:CREATE`, `WITHDRAW:READ`, `SUB_ACCOUNT:*`. Permissão faltando dá **401** `Insufficient permissions`. Nenhum endpoint mostra as permissões de uma chave. | pages/comecar/chaves-de-api |
| Simular | `POST /transparents/simulate-payment`, só no modo de teste e com `TRANSPARENT:CREATE`. O corpo exato não foi confirmado. | pages/transparents/simulate-payment |
| Erros HTTP | 400 regra de negócio ou não encontrado; 401 chave inválida, expirada ou sem permissão; 422 esquema; 429 acima de 100 req/s; 5xx tentar de novo com backoff. | pages/reference/introduction |

## Divergências com o plano da F16

1. **Pix de teste de R$ 0,01 (D-14.1) não é possível**, porque o mínimo é 100 centavos. A F16 usa
   R$ 1,00, que o próprio organizador paga para a própria conta. A decisão D-14.1 precisa ser
   revista com o Gava.
2. **A cobrança não é achada pela metadata.** A F16 grava o id do `pagamento` em `externalId`, além
   de `metadata.referencia`, e procura pela listagem com o filtro `externalId`.
3. **Falta de permissão vem como 401**, não como 403. O cliente diferencia pelo texto
   `Insufficient permissions` (`sem_permissao`) e trata o resto como `nao_autorizado`.
4. **A consulta não traz o valor.** Para conferir "PAID, valor igual e id igual", a reconsulta usa a
   listagem por `id` (que devolve o objeto completo, com `amount`). A consulta simples serve só para
   o status.
5. **O payload do webhook traz nome, e-mail e CPF mascarado do pagador.** O `payload_min` fica só com
   `{event, transparent: {id, amount, status}}`, como o plano manda.
6. **A validade mínima da cobrança é de 300 s.** Reserva com menos de 5 min restantes não gera cobrança
   automática (erro `reserva_quase_vencida`).

## Chave pública HMAC

Valor copiado da constante `ABACATEPAY_PUBLIC_KEY` em pages/notificacoes/seguranca (256 caracteres).
Ele fica como padrão no código e pode ser sobrescrito pelo secret `ABACATEPAY_CHAVE_PUBLICA_HMAC`.
