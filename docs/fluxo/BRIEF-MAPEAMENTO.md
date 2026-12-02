# Briefing do mapeamento de fluxo — Cota Certa

Objetivo: documentar TUDO o que o sistema vai fazer, passo a passo, para depois virar plano de implementação.
Escreva em português do Brasil, frases curtas, sem emojis. Markdown. Diagramas em blocos ```mermaid``` quando ajudarem.

## Fontes (leia antes de escrever)
1. `docs/fluxo/00-fonte/plano-cota-certa.md` — o plano do sistema (12 etapas, regras, debate, decisões, técnico). É a fonte de verdade.
2. `docs/fluxo/00-fonte/telas-do-canvas.md` — índice das 47 telas desenhadas (códigos A01…G06) e links entre elas.
3. `design/canvas/AGENT-BRIEF.md` — dados de exemplo e regras de texto.

## Stack decidida
- App: Flutter (mesmo código para Android, iOS e Web). A Web abre pelo link do convite (`cotacerta.app/b/CODIGO`) sem instalar e sem conta.
- Backend: Supabase — Postgres com RLS, Auth por telefone (código SMS/WhatsApp), Storage (fotos dos bilhetes), Realtime, Edge Functions (Deno/TypeScript), tarefas agendadas (pg_cron).
- Integrações externas: AbacatePay (modo automático: conta do ORGANIZADOR, chave sem permissão de saque, webhook de Pix pago; e conta do APP para vender o passe do bolão), API de resultados da loteria (sem documentação oficial; fallback manual com dupla confirmação), carimbo de tempo externo, push (FCM), WhatsApp só por link de compartilhamento (sem API).

## Regras que não podem ser violadas
- O app nunca recebe, guarda ou movimenta o dinheiro do bolão. Nunca "checkout", "compre".
- Não registra apostas (não existe API pública da Caixa). Não paga prêmios automaticamente.
- Dinheiro sempre em centavos (inteiros). Valores, prazos, faixas, IR ficam em tabela de configuração.
- Toda transição de estado do bolão é uma função no banco que trava a linha (evita corrida).
- Lista de jogos selada com hash público; histórico (log de auditoria) encadeado, sem edição/exclusão; fotos com hash + carimbo de tempo.
- LGPD: participantes veem só nome curto e quantidade de quem pagou; nunca telefone, comprovante ou CPF de outros.
- Credenciais nunca no código: secrets do Supabase e Vault (D-11; projeto pessoal, sem o Infisical da Prefeitura).

## Convenções de saída
- Cite a etapa (1–12) e os códigos de tela (T05…T47 do plano e A01…G06 do canvas) sempre que falar de uma tela.
- Quando algo não estiver definido no plano, NÃO invente como fato: escreva em uma seção "Lacunas e decisões em aberto" com a pergunta e uma recomendação.
- Seja exaustivo nos casos de borda (reserva vencida, Pix expirado, pagamento a mais, chave Pix trocada, organizador some, foto atrasada, resultado provisório, jogo registrado errado, desistência, lista de espera, plano grátis cheio).
