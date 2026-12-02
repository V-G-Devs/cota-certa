# Revisão do mapeamento de backend (01-backend.md)

Revisor: Claude, 2026-12-02. Fontes: `BRIEF-MAPEAMENTO.md`, `00-fonte/plano-cota-certa.md`, `00-fonte/telas-do-canvas.md`, `03-passo-a-passo.md` (L-01…L-55).

Resumo: 1 alta, 9 médias, 6 baixas. Nenhum trecho viola as regras de dinheiro, aposta ou prêmio. A violação encontrada foi um fato fiscal inventado.

| # | Gravidade | Onde | Problema | Correção aplicada |
|---|---|---|---|---|
| 1 | Alta | §2 `config_loteria`, §8.4 texto, pseudocódigo e casos | IR aplicado só "acima do limite configurado" (`limite_ir_ct`), com casos de teste de "limite hipotético 100.000". O plano diz apenas "IR 30% na fonte" e T43 mostra 0,30·B. Limite de isenção inventado e tratado como regra de cálculo. | Regra trocada para 30% sobre o bruto (`aliquota_ir_bp` = 3000). `limite_ir_ct` removido. Casos refeitos: 120.000 → IR 36.000 → 84.000; 100.001 → arredondamento pendente. Limite e unidade de incidência viraram pergunta ao contador em §9. |
| 2 | Média | §7 (RPC privilegiada) | "Restringir EXECUTE" genérico. No Postgres/Supabase, funções novas recebem EXECUTE para PUBLIC/anon/authenticated. RPCs internas como `aplicar_pagamento_verificado` em `public` permitiriam ao participante marcar a própria cota como paga. | Regras concretas: `SET search_path = ''`, ator por `auth.uid()`, `REVOKE EXECUTE` de PUBLIC/anon/authenticated, RPCs internas em esquema não exposto, só `service_role`. |
| 3 | Média | §7 Realtime | "Avisos mínimos em canais autorizados" sem dizer como. Postgres Changes entrega a linha inteira; publicar `pagamento` ou `participante_privado` expõe colunas privadas. | Tabelas privadas fora da publicação; Broadcast em canal privado com política em `realtime.messages` e payload mínimo. |
| 4 | Média | §7 RLS | Não estava explícito que tabelas-base (`participante`, `reserva`, `pagamento`, `sugestao`) não são legíveis por membros e que a lista de pagos não pode expor quem não pagou. Sugestões ocultas ao organizador antes do fechamento (plano etapa 6, L-33) não constavam. | Bullet de RLS por papel com view/RPC de pagos (nome curto e quantidade) e sugestões ocultas até o fechamento. |
| 5 | Média | §3 transições | Lock descrito como "adquire lock da linha", sem `SELECT ... FOR UPDATE`, exigido pelo brief e pelo passo a passo. | Texto explícito com `SELECT ... FOR UPDATE` no início de cada função e proibição de `UPDATE` direto do cliente. |
| 6 | Média | §7 auditoria e selo | "Sem edição/exclusão pelas interfaces" sem mecanismo. | `REVOKE UPDATE/DELETE/TRUNCATE` (inclusive `service_role`) e trigger de bloqueio em `evento_auditoria`, itens selados, `bilhete` e `resultado_confirmacao`. A ancoragem externa cobre o dono do esquema. |
| 7 | Média | §8.2 selo | "Proposta de formato canônico" sem formato. Sem isso o selo não é reproduzível entre Dart e TypeScript. | Proposta RFC 8785 (JCS), regras de dezenas/ordem/UTC, derivação do código `XXXX-XXXX` e vetor de teste calculado (`e0ef55f9…`, código E0EF-55F9). Marcado como proposta. |
| 8 | Média | §8.2 surpresinha | Compromisso publicado no fechamento, com as entradas já congeladas: o próprio servidor pode testar sementes antes de publicar. O texto só mencionava isso de forma vaga. | Risco explicitado; mitigação (compromisso da semente na publicação do bolão e entradas vinculadas no fechamento, ou valor externo) e nova lacuna em §9, porque o plano diz "no fechamento". |
| 9 | Média | §8.4 e §9 | Conflito do plano não apontado: combinado "sobra de centavos fica no caixa" (B05) e "sobra de arredondamento" (T43) contra o maior resto, que não deixa sobra. | Nota em 8.4 e nova lacuna em §9 ligada a L-46. |
| 10 | Média | §3 estados da cota | Nomes internos (`expirada`, `desistente`, `aguardando_pagamento`) não batiam com o passo a passo e o bilhete (`liberada`, `reembolsada`, `pagamento informado`, `registrada`, `premiada`…) e não havia tabela de correspondência. | Tabela de correspondência estado interno → rótulo do bilhete. |
| 11 | Baixa | §5 Pix, passo 1 | Conexão presumia escopo mínimo verificável; não se sabe se a API permite checar ausência de saque (L-04). | Nota: sem confirmação, "sem permissão de saque" é instrução ao organizador, não verificação do app; chave nunca em log. Lacuna em §9. |
| 12 | Baixa | §5 Pix, passo 3 | Faltava dizer que a Edge do webhook roda sem JWT e que a assinatura é a única barreira; não havia reconsulta antes de confirmar. | Incluído, com reconsulta da cobrança antes de confirmar a cota. |
| 13 | Baixa | §6 pg_cron | Chamadas `pg_net` para Edge precisam de token; o texto do job fica legível em `cron.job`. | Token lido do Vault, sincronizado do Infisical; nunca no comando. |
| 14 | Baixa | §7 Storage e segredos | Políticas de Storage genéricas; local das chaves dos organizadores e das chaves de cifra não definido (o texto presumia um segredo do Infisical por organizador). | Políticas por prefixo `bolao_id`, upload só por URL assinada. Armazenamento das chaves virou lacuna (Vault com chave-mestra no Infisical recomendado). |
| 15 | Baixa | §5 passo 6 | Card "Saldo na sua conta AbacatePay" (D04) exigiria ler saldo, fora do escopo da chave. | Saldo calculado pelos pagamentos confirmados; lacuna em §9. Incluída também a dúvida do "Pix de teste de R$ 0,01" (B04). |
| 16 | Baixa | §7 visitante, §3 encerramento | Nomes de pagos ao visitante sem conta (L-52), reputação no convite (L-51) e encerramento sem "Recebi" (L-17) sem referência às lacunas. | Referências e padrão seguro (só contagem ao visitante) adicionados. |

## Conferido sem alteração

- Regras: Pix vai à chave ou à conta AbacatePay do organizador; Passe na conta do app; sem saque, sem split, sem registro de aposta, sem pagamento automático de prêmio; reembolso por API só pós-MVP e com decisão expressa. Segredos via Infisical.
- Webhook: segredo da URL + assinatura sobre os bytes brutos, comparação em tempo constante, envelope único por provedor/ambiente/conta/evento, persistência antes do 200, mesmo ID com digest diferente vira ocorrência.
- Contas de 8.1: 40 × 2.500 = 100.000 → 166 jogos, 99.600, sobra 400; 36 × 2.500 = 90.000 → 150 jogos, sobra 0; C(8,6) = 28 → 16.800; 150 − 149 jogos → 600.
- Contas de 8.3: 8 dezenas/5 acertos → 3 quinas e 15 quadras; 8/6 → 1 sena, 12 quinas, 15 quadras; jogo 05 (04 10 17 22 44 55) contra 04 10 17 29 44 55 → 5 acertos, 1 quina. A duplicação dos jogos 02 e 05 em T34 é de fato um erro do plano.
- Maior resto 100/3 → 34, 33, 33 com desempate por número.
- Cobertura: etapas 1–12 e bilhete digital têm operações (§4) e tarefas (§6); os casos de borda do brief aparecem em §5, §8.5 ou §9.
- Mermaid: o flowchart, o erDiagram e o stateDiagram-v2 têm sintaxe válida.
