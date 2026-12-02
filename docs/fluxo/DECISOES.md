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
- L-81 e L-82 decididas em D-08 e D-09.

## D-08 · Passe desligado na Virada 2026 (L-81)
A cobrança do Passe fica desligada pela configuração para os bolões de 2026. O código do Passe continua no plano, mas fora do caminho crítico; ligar depois é mudar a configuração. A Virada serve para medir uso e tamanho dos bolões, que definem o limite grátis.
Por quê: provavelmente não haverá canal de pagamento pronto (lojas em revisão, AbacatePay sem aceite escrito); cobrar só em um canal cria regra diferente por canal.

## D-09 · Passe não pago no limite do selo (L-82)
Quando o Passe estiver ligado: no horário limite o app sela mesmo assim. O Passe vira pendência do organizador, que não cria outro bolão até pagar; a pendência fica no histórico.
Por quê: o grupo já pagou e não pode ser punido pelo organizador; cancelar na véspera gera a desconfiança que o app existe para evitar.

## D-10 · Escopo das telas novas na primeira versão
Entram: X01 minha conta, X03 termos e 18+, X04 excluir conta (app e Web), X09 resultado manual com duas pessoas, X14 confirmar pagos em 2h (variante da tela de pagamentos), X17 declarar jogos não registrados, X20 denunciar. Em versão mínima: X15 devoluções (só registrar) e X06 fila de denúncias.
Depois: X02 trocar telefone e X05 exportar dados (por suporte/e-mail no começo), X07 suporte, X08 configuração e X10 auditoria (equipe usa o banco; o registro de auditoria continua gravado), X11–X13 e X16 do Passe (D-08), X18 repetir bolão e X19 dossiê.
Por quê: manter o que a LGPD e as lojas exigem e o que fecha o fluxo; o resto não prejudica ninguém se esperar.

## D-11 · Onde ficam as credenciais (projeto pessoal)
O Cota Certa é projeto pessoal: não usa o Infisical da Prefeitura. Onde os documentos dizem "Infisical", leia assim:
- Segredos do servidor (chave service_role, chave do AbacatePay, segredo dos webhooks, token das tarefas agendadas): secrets das Edge Functions do Supabase e Supabase Vault.
- Chaves dos organizadores no modo automático (quando existir): Supabase Vault, cifradas.
- Build do app: só a URL e a chave pública do Supabase, via `--dart-define`, vindas dos secrets do GitHub Actions (ou da máquina de quem faz o build).
- Desenvolvimento local: Supabase local (`supabase start`) com chaves de teste; arquivo `.env` local nunca versionado (já está no `.gitignore`).
A regra continua: nenhuma credencial real no código, em `.env` versionado ou em docker-compose.

## D-12 · Hospedagem: Supabase na nuvem, plano Pro
Backend no Supabase gerenciado, plano Pro (cerca de US$ 25/mês + computação e excedentes), com backup diário e sem pausa por inatividade. Não usar VM própria. Enquanto desenvolvemos, tudo roda localmente (`supabase start`); o projeto Pro só precisa existir perto do lançamento (por volta de 10/12). Região: preferir São Paulo (sa-east-1), pela latência e pela LGPD.
Por quê: comparado com Supabase numa VM (economia de uns R$ 80–100/mês), evita administrar backup, atualização e segurança no prazo da Virada.
Consequência registrada: sem conta na Google Play, as lojas ficam para depois da Virada; em 2026 o app sai só na Web (já era o plano).
Em aberto: custo do código de login por SMS (cerca de US$ 0,06 por SMS na Twilio) — avaliar código por WhatsApp, sessão longa e e-mail como alternativa (L-83).
