Você é o Codex, mapeando o BACKEND do app Cota Certa. Trabalhe só dentro de C:\dev\Cota Certa. Não rode comandos de rede, não instale nada, não crie código-fonte: apenas leia e escreva Markdown.

Leia primeiro: docs/fluxo/BRIEF-MAPEAMENTO.md (regras e convenções) e depois as fontes que ele lista (docs/fluxo/00-fonte/plano-cota-certa.md é a fonte de verdade).

Escreva o arquivo docs/fluxo/01-backend.md com as seções:
1. Visão geral da arquitetura (diagrama mermaid flowchart: App Flutter / Web do convite -> Supabase Auth, PostgREST+RLS, RPCs, Edge Functions, Storage, Realtime, pg_cron; externos AbacatePay, API de resultados, carimbo de tempo, FCM).
2. Modelo de dados: cada tabela (bolao, cota, participante, pagamento, sugestao, jogo, bilhete, resultado, rateio, premio_participante, evento_auditoria, plano/compra, config_loteria, chave_pix_historico, etc. conforme o plano) com colunas principais, tipos (dinheiro em centavos bigint), chaves, índices e restrições importantes. Diagrama mermaid erDiagram.
3. Máquina de estados do bolão (mermaid stateDiagram-v2): rascunho, aberto, fechado, montado, registrado, sorteado, rateado, encerrado, cancelado. Para cada transição: função do banco (nome), quem pode chamar, pré-condições, efeitos, evento de auditoria gerado. Também estados da cota (livre, reservada, aguardando_pagamento, paga, expirada, desistente...) e do pagamento.
4. Catálogo de operações (API): tabela com nome (RPC ou Edge Function), quem chama, entrada, saída, regras/validações, etapa(s) do plano e telas que usam. Cubra todas as etapas 1–12.
5. Webhooks e integrações: AbacatePay (criar cobrança na conta do organizador, webhook pago, idempotência, verificação de assinatura, conciliação, chave sem saque), passe do bolão pago na conta do app, API de resultados com fallback manual e dupla confirmação, carimbo de tempo, push.
6. Tarefas agendadas (pg_cron): expirar reservas, lembretes, fechar no prazo, buscar resultado, avisos de foto pendente, etc., com horário/frequência sugeridos.
7. Segurança e RLS: políticas por papel (organizador, participante, visitante do link, serviço), LGPD, segredos via Infisical, auditoria encadeada (hash do evento anterior), selo da lista (SHA-256), surpresinha auditável por semente.
8. Algoritmos críticos: rateio por maior resto em centavos com IR 30% sobre faixa acima do limite, selo, conferência de acertos, bolão elástico — com pseudocódigo e casos de teste exemplares.
9. Lacunas e decisões em aberto.
Seja exaustivo e preciso; cite etapa e telas.
