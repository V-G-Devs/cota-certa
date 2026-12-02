# Revisão do mapeamento de frontend (`02-frontend.md`)

Revisor: Claude, 2026-12-02. Autor revisado: agy/Gemini.
Fontes conferidas: `BRIEF-MAPEAMENTO.md`, `00-fonte/plano-cota-certa.md`, `00-fonte/telas-do-canvas.md`, `03-passo-a-passo.md` (lacunas L-01…L-55), catálogo de operações e máquina de estados de `01-backend.md`, `design/canvas/AGENT-BRIEF.md` (só para conferir 44 px e contraste 4,5:1).

Resumo: **42 achados** — 4 de gravidade alta, 16 média, 22 baixa. Todos corrigidos no `02-frontend.md` (texto ajustado ou transformado em suposição/lacuna). A seção "Revisão (Claude, 2026-12-02)" no fim do `02` resume as mudanças.

Sem achados nestes pontos: o app não aparece recebendo dinheiro do bolão nem registrando aposta; prêmio sempre pago pelo organizador fora do app; nenhuma credencial no texto; as 40 telas do canvas (`A01`–`G06`) estão todas cobertas (o brief fala em "47 telas", mas o índice do canvas tem 40); toque de 44 px e contraste 4,5:1 conferem com o `AGENT-BRIEF`.

Não verificado: descrições das animações `M01`–`M06` e paleta (`Main.dc.html` fora das fontes).

## Alta

| # | Onde | Problema | Correção aplicada |
|---|---|---|---|
| A1 | `F03` (Edge `registrar-foto-bilhete`) | Dizia que o envio da última foto muda o bolão para `registrado`. Contradiz o `03` (Etapa 8, passo 6) e o `01-backend` (`concluir_registro` após conferência do valor pago). | Transição movida para `E04` (`concluir_registro`); `F03` não muda estado; fotos com trilha própria. |
| A2 | `B01`–`B05`, `§5.2` | Rascunho só em memória e `criar_e_publicar_bolao` criando o bolão direto em `aberto`. Contradiz o estado `rascunho` do plano, do `03` (Etapa 1, passo 2 e "organizador sai no meio") e do `01-backend`. | `B01` chama `criar_bolao`, passos seguintes `editar_rascunho`, `B05` chama `publicar_bolao`; `A05` retoma rascunhos (L-18). |
| A3 | `C02` | "Ana P., Bruno L., Dona Cida e mais 19" mostrado a visitante sem conta como fato. Conflita com a regra LGPD (só nome curto de quem pagou) e é lacuna L-52 do `03`. | Vira contagem até decisão, com referência a L-52. |
| A4 | `§6` `M02` e `minhaCotaProvider` | Animação "Pix recebido na conta do organizador" usada também no modo simples, onde o app não vê o Pix. O plano separa os selos ("Marcado como pago pelo organizador"). Texto falso sobre dinheiro. | No modo simples o texto passa a ser "Marcado como pago pelo organizador". |

## Média

| # | Onde | Problema | Correção aplicada |
|---|---|---|---|
| M1 | `D03` (fonte de dados) | "Organizador vê telefone" de todos. Canvas não mostra telefone; plano só cita nome e celular no modo "aprovar cada participante". | Removido como fato; nova lacuna 17. |
| M2 | `D03` (`cancelar_cota_com_devolucao`), `D02`, `D04` | Texto dava a entender que o app devolve dinheiro. | Organizador devolve pelo banco e registra (`registrar_devolucao`); reembolso pelo app só pós-MVP. |
| M3 | Mermaid `§1` | `C03 --> C05`: participante navegando para a tela do Passe, que é do organizador. | Aresta pontilhada "push ao organizador"; acrescentada `C03 --> C04`. |
| M4 | `G04` x `G05` | `G04` tinha botão manual "Encerrar bolão"; `G05` e o `03` dizem que encerra sozinho. | Encerramento automático (suposição L-17); sem botão manual. |
| M5 | `§5.4` | `PasseCheckoutService`: "checkout" é palavra proibida. | Renomeado `PassePagamentoService`; nota no `C05`. |
| M6 | `§4.1` "Resultado conferido" | Push disparado também com resultado provisório. `03` L-43 recomenda só com oficial. | Push só com resultado oficial, com referência a L-43. |
| M7 | `F03` | Foto "após o encerramento/sorteio" com selo vermelho. Plano: vermelho só depois do sorteio; entre 22h e o sorteio é L-39. | Separado em dois casos; L-39 e L-40 (print/galeria) citadas. |
| M8 | `E02` estado vazio | "Sugere estender prazo" (não está no plano) e "R$ 6,00" fixo no texto (deve vir da configuração). | Preço lido de `config_loteria`; recomendação do `03` (cancelar com devolução fora do app, L-12). |
| M9 | `D04` | Card "Saldo na sua conta AbacatePay" lido da conta: a chave só cria e lê cobranças Pix. | Saldo calculado pelo app a partir das cobranças confirmadas menos taxas; confirmar API (L-04). |
| M10 | `B03`, `D01` | Nome do recebedor tratado como dado confiável, sem dizer de onde vem. Se for digitado pelo organizador, o "confira o nome no banco" perde valor. | Nova lacuna 14. |
| M11 | Rota `/bolao/:id/pix/:cotaId`, `D01` | Um Pix cobre a reserva inteira (2 cotas, um identificador), mas a rota e `informar_pagamento(cota_id)` usam uma cota. | Nova lacuna 15 (endereçar pela reserva/pagamento). |
| M12 | `A06`, `D03`, telas complementares | Push "Novo pedido de aprovação" levava a `D03` sem ação de aprovar; faltavam cadastro manual, co-organizador, troca de chave pelo organizador, conferência na lotérica, recibos do Bolão CAIXA, devolução/transferência, lista de pagos do participante, cancelamento. | Ações adicionadas em `D03`; 10 linhas novas na tabela de telas complementares, todas marcadas "não desenhada" (L-21, L-03, L-16, L-30, L-37). |
| M13 | `B03` | Faltava a declaração da taxa do AbacatePay (paga pelo organizador ou descontada do orçamento). | Ação adicionada com L-05. |
| M14 | Lacuna 2 do `02` | Recomendava pré-selecionar Bolão CAIXA sempre; o `03` (L-02) recomenda "entre amigos" como padrão técnico e CAIXA em grupos presenciais. | Recomendação alinhada ao `03` e ao roadmap. |
| M15 | `G05`, `§4.1` | "5 dias" contado do resgate em um lugar e do rateio em outro; `03` conta do sorteio. Se o organizador não confirma o rateio, o aviso nunca dispararia. | Marco em aberto (nova lacuna 19), recomendação: a partir do resultado oficial. |
| M16 | `E02` | Sem tratamento de pagamentos `informado`/`divergente`/"verificando" no selo e sem o conflito formato da criação x revisão. | Referências a L-10 e L-11 adicionadas. |

## Baixa

| # | Onde | Problema | Correção aplicada |
|---|---|---|---|
| B1 | `A06` | `Fechar e montar jogos` sem a restrição "abre em 30/12 18:00" do canvas nem o fechamento automático. | Botão só habilita no horário; pg_cron fecha sozinho; nova lacuna 16. |
| B2 | `B03` | Teto da data de fechamento "antes de 31/12 22:00" como fato. | Teto da configuração (L-13). |
| B3 | `B04` | Rejeição de chave com permissão de saque como fato. | "Se a API permitir detectar" (L-04). |
| B4 | Cabeçalhos e rotas | `B06 / T11` (T11 é o convite `C01`); `C04 / T13` (sem T no plano); `D03`/`D04 = T23–T24` (plano: T23); `D05`, `G06`, `T47`, `T39` sem marca de suposição. | Corrigidos ou marcados "suposição". |
| B5 | Lacuna 6 | Recomendação de arredondamento indecisa ("maior resto ou truncamento"). | Maior resto, como canvas `G03` e L-46. |
| B6 | `G06`, `B01` | "Repetir este bolão" tratado como MVP (plano: depois do MVP/2027); reputação do canvas exibida sem ressalva (debate: só gravar em 2026). | Prioridade e L-51 anotadas. |
| B7 | `§4.1` | Horários de push inventados apresentados como regra. | Nota: só alguns vêm do plano; resto é sugestão; L-20 para quem usa só a Web. |
| B8 | `§4.1` | Faltavam avisos "Bolão fechado / jogos prontos" e "Registro concluído" previstos no `03`. | Duas linhas novas. |
| B9 | `D01` | "Voltar" para `F02`/`A05` (canvas: `C03`); campo de observação inventado. | Voltar corrigido; observação marcada como sugestão. |
| B10 | `D02` | Botão `Verificar agora` não está no canvas nem no plano; botão "simular Pix pago" do protótipo não citado. | Marcado como sugestão; demo excluída do app. |
| B11 | `D05` | Toggle "ligado por padrão" sem fonte. | "Estado inicial não definido"; só nomes de quem pagou. |
| B12 | `E01` | Mínimo de 1 dezena inventado; sigilo para o organizador não citado. | Marcados (sugestão, L-33). |
| B13 | `C02` | Bolão pausado tratado como erro; estados rascunho/fechado/cancelado sem lacuna. | Pausa como aviso; L-23. |
| B14 | `§5.1` | Credenciais por `--dart-define` sem dizer que só valores públicos entram no app. | Nota: só URL e chave anon; nunca service_role, chave AbacatePay ou segredo de webhook. |
| B15 | `§5.2` | `bolaoStreamProvider` sem `rascunho` e `cancelado`. | Estados completados. |
| B16 | Nomes de RPC | Divergiam do catálogo do `01-backend` (`selar_lista_jogos`, `informar_pagamento_cota`, `criar_e_publicar_bolao`). | Renomeados; nota de que o `01-backend` prevalece. |
| B17 | `G03` | Visibilidade do comprovante de resgate não citada. | L-45. |
| B18 | `F03`/`F04` | Como o código do bilhete é borrado não está definido. | Nova lacuna 18. |
| B19 | `E03` | "Voltar" para `A06`; canvas liga a `E02`. | Corrigido. |
| B20 | `B05` | "Aprovar cada participante" posto em `B05` sem estar no canvas; tipo de bolão sem lembrar que o padrão é indecidido. | Marcado como sugestão; L-02. |
| B21 | `B02` | Valores padrão (R$ 25, 40, 4) apresentados como padrão do app; são dados do protótipo. | Marcado como exemplo; bloqueio por arrecadação mínima ligado a L-12. |
| B22 | Mermaid `§1` | Faltavam arestas que o texto cita: `F02 → D01/D02`, `D01/D02 → D06`, `E02 → C05`, `G03 → G05`, `D04 → B04`, `A06 → E03/E04`. Sintaxe estava válida (rótulos entre aspas, ids sem acento). | Arestas adicionadas; nova aresta pontilhada usa `-.->|"..."|`. |

## Lacunas que continuam abertas

Do `03`: L-01, L-02, L-03, L-04, L-05, L-06, L-07, L-08, L-09, L-10, L-11, L-12, L-13, L-14, L-16, L-17, L-18, L-20, L-21, L-23, L-24, L-26, L-27, L-29, L-30, L-31, L-33, L-36, L-37, L-39, L-40, L-43, L-44, L-45, L-48, L-49, L-50, L-51, L-52.

Novas no `02` (sugiro levar ao `03`): 14 nome do recebedor do Pix; 15 Pix por reserva x por cota; 16 fechamento antecipado; 17 telefone dos participantes para o organizador; 18 como o código do bilhete é borrado; 19 marco dos 5 dias de "prêmio pendente".
