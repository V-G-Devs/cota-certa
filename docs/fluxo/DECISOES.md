# Decisões do fluxo — Cota Certa

Tomadas pelo Gava em 2026-12-02, a partir das lacunas do mapeamento. Valem sobre o que `01-backend.md`, `02-frontend.md` e `03-passo-a-passo.md` deixaram em aberto.

## D-01 · Pagamento não confirmado no fechamento (L-10)
Só entra no jogo a cota com pagamento confirmado. Depois do horário de fechamento, o organizador tem um prazo curto (padrão 2 horas, em configuração) para marcar quem pagou. O que não estiver confirmado ao fim do prazo fica de fora; a reserva vence e, se houve Pix, o organizador devolve pelo banco e registra a devolução no app.
Por quê: o bolão elástico monta os jogos com o dinheiro que entrou; o organizador não banca quem não pagou. O prazo protege o Pix feito em cima da hora.

## D-02 · Montagem e selo (L-11)
O app monta os jogos sozinho no horário de fechamento (formato escolhido na criação). O organizador revisa e toca "Selar". Se não tocar até o horário limite (em configuração), o app sela sozinho e avisa todos. `montado` = jogos montados e selados.
Por quê: a revisão pega erros; o selo automático no limite evita travar o registro na lotérica no dia 31.

## D-03 · Modo padrão (L-02, L-03)
Em 2026 o padrão é o bolão entre amigos. O Bolão CAIXA oficial sai do MVP e vira a primeira grande funcionalidade de 2027 (fluxo próprio: cotas fixas da lotérica, associação de recibos a participantes).
Por quê: o Bolão CAIXA quebra o bolão elástico e exige telas que não existem; não cabe até a Virada. Fica registrada a vantagem jurídica dele (cada um resgata a própria parte).

## D-04 · Avisos para quem só usa a Web (L-20)
Canal principal: mensagens prontas que o organizador posta no grupo do WhatsApp com um toque. Complementos: notificação do navegador onde houver suporte, página do bolão sempre atualizada e convite para instalar o app logo após a reserva. Sem SMS de aviso (só o código de login).
Por quê: custo do SMS; no iPhone a notificação da Web só funciona com o site instalado.

## D-05 · Registro incompleto às 22h de 31/12 (L-14)
O organizador declara no app os jogos não registrados. O prêmio vale só para os jogos registrados, e a devolução proporcional de cada cota é calculada e registrada no histórico antes do sorteio.
Por quê: deve ser raro; o que importa é ficar documentado para ninguém desconfiar depois.

## D-06 · Passe do bolão (L-01)
Preço fixo por bolão, grátis até um número de participantes (valores em configuração). Passou do limite, o app cobra o organizador, mas só bloqueia o **selo** até o pagamento; a reserva dos participantes nunca é bloqueada. Preço por faixa pode vir depois.
Por quê: não punir o participante por uma decisão do organizador e ainda garantir a cobrança.

## D-07 · Escopo até a Virada (L-55)
Primeiro o modo simples: Pix na chave do organizador e marcação manual de pagos, entre amigos, selo, fotos, resultado e rateio. O modo automático com AbacatePay entra em teste (beta), dependendo do aceite escrito do AbacatePay e de saber se dá para verificar que a chave não permite saque (L-04, L-54).
Por quê: prazo de cerca de 14 dias.

## Ajustes pendentes nos documentos antigos (anotados na revisão de 2026-12-02)
- `01-backend.md`: `fechar_bolao` ainda congela as cotas elegíveis no fechamento; pela D-01 a lista final só fecha ao fim do prazo de 2 horas (ver `04-fluxos-de-apoio.md`, fluxo 5).
- `01-backend.md` congela a configuração em `publicar_bolao`; o `04` propõe fixar na criação (L-69). Decidir na hora do plano de implementação.
- Em aberto: L-81 (sem canal para pagar o Passe) e L-82 (Passe não pago no limite do selo), no `04-fluxos-de-apoio.md` e no quadro branco.
