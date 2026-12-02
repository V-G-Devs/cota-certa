Você está mapeando o FRONTEND (app Flutter + Web do convite) do app Cota Certa. Trabalhe só nesta pasta do projeto. Não crie código, só Markdown. Não use rede.

Leia primeiro docs/fluxo/BRIEF-MAPEAMENTO.md e as fontes que ele lista (docs/fluxo/00-fonte/plano-cota-certa.md e docs/fluxo/00-fonte/telas-do-canvas.md).

Escreva o arquivo docs/fluxo/02-frontend.md com:
1. Mapa de navegação completo (diagrama mermaid flowchart) de todas as telas, separando: entrada (splash, onboarding, login por telefone, código), visão do organizador, visão do participante, Web do convite sem conta.
2. Rotas (ex.: /b/:codigo, /bolao/:id/pagamentos ...) com a tela correspondente (código A01…G06 e T05…T47), quem acessa e se exige login.
3. Para CADA tela: objetivo, dados que mostra, de onde vêm (tabela/RPC/Realtime), ações e o que cada ação chama no backend, estados de interface (carregando, vazio, erro, sem conexão, sucesso), e para qual tela vai em seguida.
4. Notificações (push) e links do WhatsApp: qual texto, quando, para quem, para onde abre (deep link).
5. Estado do app e arquitetura Flutter sugerida (pastas por funcionalidade, gerência de estado, cache offline, roteamento com deep links na Web).
6. Animações (M01–M06) e em que momento aparecem.
7. Lacunas e decisões em aberto.
Seja exaustivo; cite etapa e telas.
