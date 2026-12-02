# Checagem cruzada final — 01 a 04 contra DECISOES.md (2026-12-02)

Escopo: `01-backend.md`, `02-frontend.md`, `03-passo-a-passo.md` e `04-fluxos-de-apoio.md`, depois da atualização de cada um com D-01 a D-12. Regra usada: decisão vale sobre tudo; sem decisão, nomes técnicos do `01` e sequência de passos do `03`. Seções "Revisão (Claude, 2026-12-02)" e "Atualização com as decisões" ficaram intactas como registro histórico (exceto notas "Resolvido na checagem cruzada").

## Divergências corrigidas (15)

| # | Divergência | Versão adotada | Onde mudou |
|---|---|---|---|
| 1 | Passe no selo: o `01` dizia "Passe não impede o selo"; `02`, `03` e `04` dizem que, com o Passe ligado e não pago, só o selo manual é recusado antes do limite e no limite o app sela mesmo assim. | D-06 + D-09: recusa só o selo **manual** antes de `selo_limite_em` (evento `selo_bloqueado_passe`); no limite sela e grava `passe_pendente`; o selo nunca espera o Passe além do limite. O `selo_bloqueado_passe` do `04`, fluxo 5, está correto e foi mantido. | `01` §3 (`selar_lista`) e nota na seção final; `04` fluxo 5, passo 5. |
| 2 | `04`, fluxo 5, não citava `selo_limite_em` nem os nomes dos campos. | Nomes do `01`: `conciliacao_ate`, `selo_limite_em`, ambos fixados por `fechar_bolao`. | `04` fluxo 5 (passo 1 e "Dados e RLS"); `02` §5.2 (provider de configuração). |
| 3 | Evento da devolução: `devolucao_declarada` (`04`) × `devolucao_registrada` (`01`). | `devolucao_registrada` (`01`). | `04` fluxo 5, passo 4. |
| 4 | Rotas das telas X: o `04` não tinha; o `02` propôs X03, X14, X15 e X17. | Rotas do `02` adotadas no `04` (coluna nova em "Telas novas a desenhar"), ainda como propostas; X06 e X09 no painel interno. | `04` tabela de telas; `02` nota das rotas e item de contradição marcado como resolvido. |
| 5 | Confirmação manual de pagamento: `confirmar_pagamento_manual`, `rejeitar_pagamento_informado`, `marcar_pagamento_divergente` (`02`, `03`) × `conciliar_pagamentos_manuais` (`01`, `04`). | `conciliar_pagamentos_manuais` com decisão `confirmar` / `nao_encontrei` / `divergente`. | `02` D03, D04; `03` etapa 5 (texto e diagrama). |
| 6 | Nomes de função e evento do `03` fora do `01`: `confirmar_pagamento` (automático), `vencer_reserva`, `marcar_sorteado`, `pagamento_confirmado_manual`/`_automatico`, `pagamento_nao_encontrado`, `reserva_vencida`, `cota_reservada`. | `aplicar_pagamento_verificado`, `expirar_reservas`, `aplicar_resultado`, `pagamento_confirmado` (com origem), `pagamento_nao_localizado`, `reserva_expirada`, `cotas_reservadas`. | `03` etapas 3, 4, 5 e 10 (texto e diagramas). |
| 7 | 18 RPCs do `02` com nomes próprios (ex.: `simular_montagem_jogos`, `obter_convite_publico`, `entrar_lista_espera`, `salvar_sugestao_dezenas`, `optar_surpresinha`, `marcar_jogo_registrado`, `desmarcar_jogo_registrado`, `marcar_premio_enviado`, `abrir_denuncia`, `rpc_registrar_push_token`, `desistir_cota`, `cadastrar_participante_manual`, `solicitar_aprovacao_bolao`). | Catálogo do `01` §4 (`simular_jogos`, `obter_convite`, `entrar_fila`, `salvar_sugestao`, `marcar_registro_jogo`, `corrigir_registro_jogo`, `declarar_repasse`, `abrir_ocorrencia`, `registrar_dispositivo`, `registrar_desistencia`, `reservar_presencial` etc.). | `02` §3. |
| 8 | 9 Edge Functions do `02` em kebab-case com nomes próprios (`criar-cobranca-passe`, `gerar-pix-estatico`, `consultar-cobranca-abacatepay`, `gerar-pdf-folha`, `registrar-foto-bilhete`, `og-convite` etc.). | Nomes do `01` (`iniciar_compra_passe`, `gerar_pix_cota`, `reconciliar_cobrancas`, `gerar_folha_pdf`, `publicar_evidencia`, `gerar_previa_convite`, `conectar_abacatepay`...). | `02` B04, C02, C05, D01, D02, D04, E06, F03, §5. |
| 9 | "Desfazer confirmação": `02` até o fechamento × `03` até o fim do prazo de 2 h. | `03` (sequência; coerente com D-01). | `02` D03. |
| 10 | Horário de exemplo do selo: vetor de teste do `01` com 30/12 18:04 (antes do fim das 2 h) × `02` com 20:04. | 20:04 (fechamento 18:00, prazo até 20:00, selo depois). Hash do vetor recalculado: `c0283ebe…e541`, código `C028-3EBE`. | `01` §8.2; `03` jornada 1 ("Selar" às 20:04). |
| 11 | Fechamento antecipado: `01` "organizador autorizado / modo normal" e `03` "fechamento manual" × `02` lacuna 16 (sem fechamento antecipado no MVP). | Sem fechamento antecipado na 1ª versão; o organizador só pode tocar a partir do `fecha_em` (`02` e etapa 7 do `03`). | `01` §3 (`fechar_bolao`); `03` diagrama e tabela de estados. |
| 12 | Congelamento da configuração dentro do `01`: §3 em `publicar_bolao`, §8.2 "congelar configuração" no fechamento. | §3 (`publicar_bolao`), com L-69 em aberto. | `01` §8.2 (pseudocódigo). |
| 13 | `03`, etapa 7, sem nomes de transição e campos (`montar_jogos`, `finalizar_conciliacao`, `conciliacao_ate`, `selo_limite_em`). | Nomes do `01`; o bolão continua `fechado` em `finalizar_conciliacao`. | `03` etapa 7, passos 1, 2 e 4. |
| 14 | Prazo de 2 h com horário de exemplo só no `02`/jornada. | 18:00 → 20:00 citado também na etapa 7 do `03`. | `03` etapa 7, passo 1. |
| 15 | Seção "Ajustes pendentes" do DECISOES.md desatualizada (`fechar_bolao` já corrigido, L-81/L-82 já decididas). | Substituída por "Pendências para decidir (consolidadas em 2026-12-02)". | `DECISOES.md`. |

## Conferido e coerente (sem mudança)

- Estados do bolão (`rascunho → aberto → fechado → montado → registrado → sorteado → rateado → encerrado`, `cancelado`), `montado` = montado e selado (D-02) e `finalizar_conciliacao` como `fechado → fechado` nos quatro documentos.
- Estados da cota e do pagamento: não confirmado ao fim das 2 h vai a liberada/expirada, com devolução em X15 (D-01).
- Tarefas agendadas: fechar e montar no `fecha_em`, finalizar a conciliação no `conciliacao_ate`, selo automático no `selo_limite_em`, lembrete de declarar jogos não registrados perto de 31/12 22:00.
- `concluir_registro` + X17 + devolução proporcional antes do sorteio (D-05) iguais em 01–04.
- Passe: desligado em 2026 (D-08), nunca bloqueia reserva nem gera fila (D-06), pendência do organizador que impede criar outro bolão (D-09).
- Web só em 2026; lojas, RevenueCat e push FCM depois da Virada (D-12). Avisos pela D-04, sem SMS de aviso. Bolão CAIXA marcado 2027 (D-03). AbacatePay automático em beta (D-07).
- Infisical só aparece como "sem Infisical (D-11)" e em registros históricos de revisão.
- Prioridade das telas X igual à D-10 em 02, 03 e 04.

## Não corrigido (registrado)

- Nomes de tabela no "De onde vêm" do `02` (`boloes`, `cotas`, `eventos_auditoria`, `lista_espera`, `planos_compras`, `config_planos`...) diferem do modelo de dados do `01` (`bolao`, `cota`, `fila_entrada`, `compra`...). São indicativos de tela; o modelo do `01` prevalece. Alinhar no plano de implementação.
- Alguns nomes de evento do `03` sem par no `01` (`regras_travadas`, `semente_comprometida`, `resultado_oficial`, `cobranca_compartilhada`...) foram mantidos; o `01` não fixa nomes para eles.
- `cobrar_fotos_organizador` e `marcar_notificacao_lida` (`02`) não têm operação no catálogo do `01`: entrou na pendência 15 do DECISOES.md.

## Pendências consolidadas

19 itens em `DECISOES.md`, seção "Pendências para decidir (consolidadas em 2026-12-02)": troca de formato em E02; horário limite padrão do selo; cancelamento (L-16/L-12); bolão parado em `montado`; arredondamento da devolução (L-46/L-77); "instalar" na Web; telas não-X; foto só pela câmera na Web; offline na lotérica; momento de congelar a configuração (L-69); L-75; compromisso da semente × 2 h; onde guardar a pendência do Passe; alcance da D-09 (estorno e rascunhos); operações de X01/X04 no catálogo; X16 × E02; publicar configuração sem X08; suspensão na X06 mínima; custo do SMS (L-83).

## Mermaid

`tools/validar_mermaid.py` em todos os arquivos: 25 blocos (01: 3, 02: 1, 03: 15, 04: 6), 0 falhas.
