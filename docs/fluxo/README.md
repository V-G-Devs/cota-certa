# Mapeamento do fluxo — Cota Certa

Tudo o que o sistema vai fazer, passo a passo, para virar plano de implementação.
Atualizado em 2026-12-02 com as decisões D-01 a D-12: em 2026 o app sai só na Web, com Supabase Pro em São Paulo, modo simples primeiro e Passe desligado.
Feito em 2026-12-02: Codex mapeou o backend, agy (Gemini) mapeou o frontend, sub-agentes Claude escreveram o passo a passo e revisaram o trabalho do Codex e do agy.

## Comece por aqui
| Arquivo | O que tem |
|---|---|
| [Quadro branco do Claude](https://claude.ai/artifact/BETmg32cM5RmK9S8Q4bZon) | O caminho do bolão em 12 etapas, estados e decisões em aberto (responda nas linhas cinzas) |
| `fluxo-cota-certa.excalidraw` | Fluxo das 12 etapas, estados do bolão e arquitetura. Abra em excalidraw.com (menu > Abrir) |
| `DECISOES.md` | As decisões tomadas sobre as lacunas (D-01…D-12): valem sobre os outros documentos |
| `04-fluxos-de-apoio.md` | Conta do usuário, exclusão de conta e dados (LGPD), painel interno, Passe (Web e lojas), telas das decisões, repetir bolão e dossiê; 20 telas novas X01–X20; lacunas L-62…L-82 |
| `03-passo-a-passo.md` | Cada etapa: quem faz o quê, telas, o que o backend grava, diagramas de sequência, casos de borda, lacunas L-01…L-61 |
| `01-backend.md` | Arquitetura, modelo de dados, máquinas de estado, catálogo de operações, webhooks, tarefas agendadas, RLS, algoritmos (rateio, selo, surpresinha) |
| `02-frontend.md` | Navegação, rotas, cada tela (A01…G06) com dados, ações, estados e chamadas ao backend, push e WhatsApp, arquitetura Flutter |

## Apoio
- `00-fonte/` — o plano convertido do artefato e o índice das telas do canvas.
- `revisao/` — achados dos revisores (backend: 16; frontend: 42; fluxos de apoio: 17) e a checagem cruzada entre os documentos, com gravidade e correção aplicada.
- `BRIEF-MAPEAMENTO.md` e `prompts/` — o que foi pedido ao Codex e ao agy, e os registros das execuções.
- `tools/validar_mermaid.py` — confere se todos os diagramas Mermaid desenham (instruções no topo do script).
- `tools/gerar_excalidraw.py` — regenera o `.excalidraw` (`uv run python tools/gerar_excalidraw.py`).

Os nomes de tabelas, funções e eventos são propostas; o que o plano não decide está nas seções "Lacunas".
