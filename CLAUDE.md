# Cota Certa

App Flutter (Android, iOS e Web) + Supabase que organiza bolões entre amigos da Mega da Virada.
O app não recebe dinheiro e não registra apostas.
Projeto pessoal: não usa o Infisical da Prefeitura. Credenciais nunca em .env versionado, docker-compose ou código. A fonte dos segredos é o Infisical Cloud próprio do Gava (D-17), com cópias sincronizadas nos secrets do Supabase (Edge Functions) e nos GitHub Environments; o Vault é aplicado à mão.

## Skills do projeto
Escolhidas com /preparar-projeto em 2026-12-02 a partir do catálogo em C:\Cofre DEVS SEMEC\Dev\Skills baixadas.
- infisical-env: não se aplica (é da instância da Prefeitura). Este projeto usa o Infisical Cloud próprio do Gava, conforme a D-17 e o Manual §1.
- writing-plans (obra/superpowers): transformar o mapeamento do fluxo em plano de implementação.
- executing-plans (obra/superpowers): executar o plano passo a passo.
- requesting-code-review (obra/superpowers): revisão do que agy/Codex/sub-agentes produzirem.
- verification-before-completion (obra/superpowers): provar antes de dar como pronto.
- systematic-debugging (obra/superpowers): investigar bugs (webhooks Pix, tarefas agendadas).
- tdd (mattpocock/skills): testes primeiro em rateio, montagem/selo dos jogos e conferência.
- research (mattpocock/skills): pesquisa em fontes oficiais (AbacatePay, resultados, Bolão CAIXA).
- karpathy-guidelines (forrestchang/andrej-karpathy-skills): evitar complicação e explicitar suposições.
- domain-modeling (mattpocock/skills): glossário do domínio (cota, selo, rateio, bolão elástico) e ADRs.
- to-tickets (mattpocock/skills): quebrar o plano em tarefas verticais.

## Manual do desenvolvedor
Antes de programar, siga `docs/MANUAL-DO-DESENVOLVEDOR.md`: TDD (vermelho antes do verde), testes unitários, de integração e de fumaça em toda área tocada, e `scripts/portao-verde.sh` verde antes do PR. Uma branch por fase, PR para main, issues do Linear atualizadas.
