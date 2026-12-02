# Telas do canvas

Índice das telas desenhadas em `design/canvas/project/*.dc.html` (sem `Main.dc.html` e sem as animações `M01`–`M06`). Para cada tela: arquivo, título (`<title>`), resumo do conteúdo visível, ações/botões e links (`href`) para outras telas. Textos como `{{ … }}` são campos dinâmicos do protótipo.

Exemplo usado em todas as telas: **Bolão da Firma 2026** (código `FIRMA26`), organizador **Carlos A. Silva**, participante **Bruno L.**, cota de R$ 25, 40 cotas, lista selada `A3F9-77C2`, concurso 3100.

Total: **40 telas** em 7 grupos (A–G).

## A — Entrada e início

### A01-Splash.dc.html — "Splash"
- Logo "Cota Certa", slogan "Bolão entre amigos, tudo certinho.", selo "Mega da Virada 2026".
- Ação: a tela inteira avança.
- Links: `A02-Onboarding.dc.html`

### A02-Onboarding.dc.html — "Onboarding"
- Três slides: (1) "Organize o bolão da galera" com exemplo de convite e lista Pagou/Pix pendente; (2) "O dinheiro vai direto para quem organiza" (Pix de R$ 25 direto para Carlos; o app só organiza); (3) "Tudo selado e conferido" (lista selada A3F9-77C2, foto antes das 22h de 31/12, conferência automática "1 quina · 3 quadras").
- Botões: Pular, Continuar, Começar.
- Links: `A03-Login.dc.html` (Pular, Começar)

### A03-Login.dc.html — "Entrar"
- "Entrar com seu celular", sem senha; campo do celular (+55) e escolha SMS/WhatsApp para o código de 6 dígitos. Aviso de 18+ e aceite de Termos de uso e Política de privacidade.
- Botão: Receber código.
- Links: `A04-Codigo.dc.html`

### A04-Codigo.dc.html — "Código"
- "Digite o código" enviado por SMS para (11) 9 8123-4321 (link "trocar"), reenviar em 0:42, opção "Receber pelo WhatsApp". Aviso: ninguém do Cota Certa pede o código, nem o organizador.
- Botão: Confirmar.
- Links: `A03-Login.dc.html` (voltar, trocar), `A05-Inicio.dc.html` (Confirmar)

### A05-Inicio.dc.html — "Início"
- "Oi, Bruno". Card de destaque do Bolão da Firma 2026: faltam 4 dias para fechar (30/12 18:00), sorteio 01/01 11h, 22 pagas / 28 reservadas de 40. Aviso "registre até 30/12". Lista "Seus bolões" (Firma — participa, paga; Família — organiza, 9 de 12 pagas; Futebol de Quinta — fechado). Barra inferior: Bolões, Bilhetes, Avisos, Perfil.
- Botões: Criar bolão, Entrar com código (`#entrar-codigo`), avisos, perfil.
- Links: `F02-Bilhete.dc.html` (cards do bolão), `B01-Criar-Nome.dc.html` (Criar bolão), `A05-Inicio.dc.html` (Bolões), `F01-Bilhetes.dc.html` (Bilhetes)

### A06-Painel.dc.html — "Painel do organizador"
- Bolão da Firma 2026 (código FIRMA26), abas Resumo/Pessoas/Jogos/Transparência. 22 de 40 cotas pagas, R$ 550 "direto na sua conta"; 22 pagas, 28 reservadas, 12 livres. Linha de etapas: Aberto → Fechamento 30/12 18:00 → Registro → Fotos até 31/12 22h → Sorteio 01/01 11h.
- Ações: Confirmar 3 pagamentos informados; Enviar convite no WhatsApp (12 cotas livres); Cobrar quem falta; Fechar e montar jogos (abre em 30/12 18:00).
- Links: `A05-Inicio.dc.html` (voltar), `F04-Transparencia.dc.html`, `D03-Pessoas-Simples.dc.html`, `C01-WhatsApp.dc.html`, `D05-Cobrar-Grupo.dc.html`

## B — Criar bolão (organizador)

### B01-Criar-Nome.dc.html — "Criar bolão · Nome"
- Passo 1 de 4: nome do bolão (aparece no convite), concurso Mega da Virada 2026 (concurso 3100, sorteio 01/01/2027 11h), cor do bolão (Floresta, Esmeralda, Ouro, Menta), opção "Repetir um bolão anterior".
- Botão: Continuar.
- Links: `A05-Inicio.dc.html` (voltar), `B02-Cotas.dc.html`

### B02-Cotas.dc.html — "Criar bolão · Cotas e jogos"
- Passo 2 de 4: abas "Pelo valor da cota" / "Pelos jogos"; valor da cota, quantidade de jogos de 6, quantidade de cotas, máx. por pessoa (−/+). Simulação dinâmica: arrecadação, jogos de 6, custo, sobra. Notas sobre bolão elástico e "jogos maiores não aumentam sua chance por real".
- Botão: Continuar.
- Links: `B01-Criar-Nome.dc.html` (voltar), `B03-Modo-Pagamento.dc.html`

### B03-Modo-Pagamento.dc.html — "Criar bolão · Pagamento"
- Passo 3 de 4: "Como a galera vai te pagar". Opções Simples ("Padrão para a Virada", sem taxa) e Automático (beta, AbacatePay). Chave Pix (celular), recebe Carlos A. Silva, chave travada no bolão. Fechamento 30/12/2026 18:00 (Alterar).
- Botões: Conectar AbacatePay, Continuar.
- Links: `B02-Cotas.dc.html` (voltar), `B04-AbacatePay.dc.html`, `B05-Combinados.dc.html`

### B04-AbacatePay.dc.html — "Conectar AbacatePay"
- Beta, confirmação automática. Passos: criar conta com CPF (Feito), criar chave de API com só "Criar e ler cobrança Pix" e "Criar webhook" (Agora), colar a chave. Card "Sem permissão de saque". Estados de teste: "Testando conexão… Pix de teste de R$ 0,01" → "Conexão ok".
- Botão: Conectar e testar.
- Links: `B03-Modo-Pagamento.dc.html` (voltar)

### B05-Combinados.dc.html — "Criar bolão · Combinados"
- Passo 4 de 4: combinados (prêmio por cota paga, prêmio pequeno também divide, sobra de centavos no caixa, desistência, regras travam no 1º pagamento, sem taxa do organizador). Seleção de números: Sugestões do grupo / Surpresinha / Eu escolho. Tipo de bolão: Bolão entre amigos ou Bolão CAIXA oficial (recibo por cota).
- Botão: Publicar bolão.
- Links: `B03-Modo-Pagamento.dc.html` (voltar), `B06-Publicado.dc.html`

### B06-Publicado.dc.html — "Bolão publicado"
- "Bolão publicado! Agora é só chamar a galera." Prévia de como aparece no WhatsApp (0 de 40), link cotacerta.app/b/FIRMA26, código FIRMA26 (Copiar). Aviso "Só convide quem você conhece".
- Botões: Enviar no WhatsApp, Copiar link, Mostrar QR para imprimir.
- Links: `A06-Painel.dc.html` (fechar), `C01-WhatsApp.dc.html`

## C — Convite e reserva (convidado)

### C01-WhatsApp.dc.html — "C01 · Convite no grupo"
- Simulação do grupo "Firma · Galera do RH": Ana pergunta do bolão; Carlos envia a mensagem pronta com prévia do link (28 de 40 reservadas) e o texto do convite; Bruno responde "tô dentro, reservei 2".
- Ação: tocar na prévia ou no link.
- Links: `C02-Convite.dc.html` (prévia e link)

### C02-Convite.dc.html — "C02 · Convite do bolão"
- Página web do convite: Bolão da Firma 2026, organizador Carlos (celular verificado), R$ 25 por cota, 12 restantes, 4 dias para fechar, 28 de 40 reservadas / 22 pagas. "Como funciona" em 3 passos, quem já está dentro, combinados resumidos (até 4 cotas, reserva 48 h, prêmio ao centavo, lista selada).
- Botão: Quero participar.
- Links: `C03-Reserva.dc.html`

### C03-Reserva.dc.html — "C03 · Reservar cotas"
- Quantidade de cotas (−/+, máx. 4, restam 12) e total; campos nome e celular (com código); checkboxes "cota dividida", "18 anos ou mais", "aceito os combinados" (link "ler"). Prévia do bilhete "Cota 07 · reservada — NÃO VÁLIDO ATÉ O PAGAMENTO". Validação: "Marque os dois aceites para continuar."
- Botão: Reservar e ver o Pix · total.
- Links: `C02-Convite.dc.html` (voltar, ler combinados), `D01-Pix-Simples.dc.html`

### C04-Lotado.dc.html — "C04 · Convite lotado"
- Convite com seletor de estado: "Bolão lotado" (40 de 40; lista de espera, "Você seria o 3º da fila") e "Pede aprovação" (organizador ligou "aprovar cada participante"; ele vê só nome e celular). Aviso contra links de desconhecidos.
- Botões: Ver estado, Entrar na lista de espera (→ "Você é o 3º da fila"), Pedir para participar (→ "Pedido enviado ao Carlos").
- Links: nenhum.

### C05-Limite-Plano.dc.html — "C05 · Limite do plano grátis"
- "Seu bolão está bombando!": 3 pessoas esperando (Igor G., Juliana T., Marcos V.); plano grátis até 3 participantes. Passe por bolão, pagamento único (preços em discussão, faixa "mais escolhido"). Inclui lista selada, prova dos bilhetes, termo em PDF.
- Botões: Liberar mais vagas · preço, Agora não.
- Links: `A06-Painel.dc.html` (voltar)

## D — Pagamento e controle

### D01-Pix-Simples.dc.html — "Pague sua cota (Pix simples)"
- Reserva válida por 47:59 h; valor R$ 50,00 (2 cotas); "Para Carlos A. Silva — confira esse nome no seu banco"; Pix copia e cola; identificador da cota FIRMA26C07. Estado após "Já paguei": "Você avisou que pagou. O Carlos vai conferir no extrato".
- Botões: Copiar Pix copia e cola (→ "Pix copiado"), Já paguei (→ "Pagamento informado ao Carlos").
- Links: `C03-Reserva.dc.html` (voltar)

### D02-Pix-Automatico.dc.html — "Pix automático"
- Mesmo layout com selo "Automático", "Cobrança gerada pelo AbacatePay do Carlos", "Esperando seu Pix". Estado confirmado: "Pix recebido na conta do organizador · Confirmado às 10:07", recibo com valor, destinatário e identificador.
- Botões: Copiar Pix copia e cola, "Demonstração: simular Pix pago", Ver meu bilhete.
- Links: `C03-Reserva.dc.html` (voltar), `F02-Bilhete.dc.html`

### D03-Pessoas-Simples.dc.html — "Pessoas (modo simples)"
- Organizador, Pix simples: 22 de 40 pagas, R$ 550. Filtros Todos 28 / Informados 3 / Reservados 4 / Pagos 22 / Divergentes 1. Lista: Bruno (informado, "procure R$ 50,00 com FIRMA26C07 no extrato"), Helena (reservada), Ana (paga), Gustavo (divergente), Dona Cida (paga, em dinheiro), Carlos (autodeclarada).
- Botões: Cobrar no grupo, Confirmar, Não encontrei.
- Links: `A06-Painel.dc.html` (voltar), `D05-Cobrar-Grupo.dc.html`

### D04-Pessoas-Automatico.dc.html — "Pessoas (modo automático)"
- 31 de 40 pagas, R$ 775, "confirmados automaticamente pelo seu AbacatePay". Lista: Bruno e Ana (pago, Pix recebido), Helena (aguardando, vence em 18h), Igor (expirou, cota liberada). Saldo na conta AbacatePay R$ 775,00 − taxas.
- Botão: Lembrar quem falta.
- Links: `A06-Painel.dc.html` (voltar), `D05-Cobrar-Grupo.dc.html`

### D05-Cobrar-Grupo.dc.html — "Cobrar no grupo"
- Mensagem pronta editável ("22 de 40 cotas pagas ✓ Faltam 18 cotas… cotacerta.app/b/FIRMA26"). Opção "Incluir lista de quem já pagou"; por padrão não cita quem não pagou ("Ninguém é exposto").
- Botões: Enviar no WhatsApp, Copiar texto.
- Links: `D03-Pessoas-Simples.dc.html` (voltar), `C01-WhatsApp.dc.html`

### D06-Chave-Mudou.dc.html — "A chave Pix mudou"
- Alerta de segurança ao participante: Carlos trocou a chave em 05/12 14:20; antes (celular ••••4321) × agora (e-mail c••••@email.com). Bolão pausado por 24h, pagamentos voltam 06/12 14:20.
- Botões: Confirmar com o Carlos no WhatsApp, Está tudo certo, Algo estranho? Denunciar (vai para a equipe do Cota Certa).
- Links: `A05-Inicio.dc.html` (voltar), `C01-WhatsApp.dc.html`, `D01-Pix-Simples.dc.html`

## E — Números, fechamento e lotérica

### E01-Sugerir-Numeros.dc.html — "E01 Sugerir números"
- "Sugira até 6 dezenas" (ninguém vê as dos outros antes do fechamento); 18 pessoas já sugeriram, 108 dezenas; grade 1–60 e "Suas escolhidas x de 6". Mensagens: "Já tem 6…", "Dezenas salvas. Dá para trocar até 30/12 às 18:00".
- Botões: Salvar minhas dezenas, Deixar no surpresinha.
- Links: `A06-Painel.dc.html` (voltar)

### E02-Jogos-Montados.dc.html — "E02 Jogos montados"
- Fechado 18:00; pago 36 cotas, R$ 900,00. Seletor de formato dos jogos com linhas quantidade/dezenas/valor; total R$ 900,00, sobra R$ 0,00. Nota sobre chance por real. Primeiros jogos de 6 (01–04). "42 dezenas sugeridas usadas · surpresinha auditável: hash da semente publicado".
- Botão: Selar lista e avisar o grupo.
- Links: `A06-Painel.dc.html` (voltar), `E03-Lista-Selada.dc.html`

### E03-Lista-Selada.dc.html — "E03 Lista selada"
- Código público A3F9-77C2, selada 30/12 18:04, 150 jogos de 6, R$ 900,00. "Ninguém, nem o organizador, troca um jogo sem que todos vejam." Surpresinha auditável: semente revelada.
- Botões: Verificar, Avisar o grupo no WhatsApp, Ir para a folha da lotérica.
- Links: `E02-Jogos-Montados.dc.html` (voltar), `F04-Transparencia.dc.html` (Verificar), `E04-Volante.dc.html`

### E04-Volante.dc.html — "E04 Volante"
- Folha para a lotérica, abas Volante/Digitação/PDF; "Registrados x de 150", Volante 1, Jogo 05 na grade 1–60 (04 10 17 22 44 55). Dica "Registre até 30/12".
- Botões: Marquei no volante, Jogo 04 / Jogo 06 (navegação).
- Links: `E03-Lista-Selada.dc.html` (voltar), `E05-Digitacao.dc.html`, `E06-Folha-PDF.dc.html`

### E05-Digitacao.dc.html — "E05 Digitação"
- "Jogo x de 150", volante; "Dite para o atendente" com números grandes. Confirmação "Jogo x registrado" com Desfazer; "Confira no cupom antes de seguir". Tela sempre acesa.
- Botões: Ler em voz alta, Copiar (para o app oficial), Registrei este jogo, Desfazer.
- Links: `E04-Volante.dc.html` (voltar, aba Volante), `E06-Folha-PDF.dc.html`

### E06-Folha-PDF.dc.html — "E06 Folha PDF"
- Folha A4 "Folha de registro na lotérica": organizador, bolão, 150 jogos selados em 30/12 18:04 (A3F9-77C2), concurso 3100. Instruções em 3 passos; tabela Nº/Dezenas/Volante/Registrado/Nº no bilhete (jogos 01–22, resto nas próximas páginas). Total esperado R$ 900,00 (150 × R$ 6,00); QR que abre o checklist; "Página 1 de 7".
- Botões: nenhum (documento).
- Links: nenhum.

## F — Bilhetes e transparência

### F01-Bilhetes.dc.html — "F01 · Bilhetes"
- Carteira com 3 bilhetes empilhados: Futebol (encerrado), Família cota 03 (reservada, não válido até o pagamento), Firma cota 07 (paga ✓, titular Bruno Lima, 150 jogos, lista A3F9-77C2). "Caminho do bilhete": reservada → informado → paga → registrada → premiada → prêmio enviado → recebido. Barra inferior.
- Ação: tocar no bilhete da frente.
- Links: `F02-Bilhete.dc.html`, `A05-Inicio.dc.html` (Bolões), `F01-Bilhetes.dc.html` (Bilhetes)

### F02-Bilhete.dc.html — "F02 · Meu bilhete"
- Seletor de estado reservada/paga/premiada. Bilhete: cota 07 de 36, titular Bruno Lima, R$ 25,00, participação 1/36 = 2,78%, "marcado como pago por Carlos A. Silva · 03/12 11:30"; versão premiada "Quina + 3 quadras · sua parte R$ [oficial]". Jogos do bolão, verificação pública CC-FIRMA26-07-K7Q2.
- Botões: Compartilhar, Combinados.
- Links: `F01-Bilhetes.dc.html` (voltar), `F05-Verificacao.dc.html` (cotacerta.app/v/K7Q2)

### F03-Camera.dc.html — "F03 · Foto do bilhete"
- Câmera, "Foto 7 de 30", prazo até 31/12 22h (faltam 12h18). Moldura sobre bilhete da lotérica (concurso 3100, jogos 01–05). "Enquadre o bilhete inteiro, com o código visível"; hash e horário do servidor em cada foto; miniaturas "+3 ✓".
- Ação: disparador da câmera.
- Links: `F04-Transparencia.dc.html` (fechar)

### F04-Transparencia.dc.html — "F04 · Transparência"
- Linha do tempo: jogos selados 30/12 18:04 (A3F9-77C2) ✓; 150 de 150 registrados 31/12 09:40 ✓; 30 fotos 31/12 09:52 ✓; sorteio 01/01 11:00 pendente. Galeria de 30 fotos com código borrado (jogos 1–30).
- Botões: Ver todas, Ver histórico completo, Algo não bate? Avisar.
- Links: `F01-Bilhetes.dc.html` (voltar)

### F05-Verificacao.dc.html — "F05 · Verificação pública"
- Página pública cotacerta.app/v/K7Q2: "Esta cota é verdadeira", Cota 07, paga e incluída nos jogos, lista selada A3F9-77C2, 30 fotos antes das 22h de 31/12. Privacidade: sem telefone, valores nem fotos. "Refaça o sorteio você mesmo" com a semente revelada → "Igual ao jogo 03 da lista selada ✓".
- Botão: refazer sorteio (texto dinâmico).
- Links: `Main.dc.html` (logo)

## G — Sorteio, rateio e prêmios

### G01-Contagem.dc.html — "Contagem para o sorteio"
- "Hoje é o dia." Contagem regressiva (horas:minutos:segundos) para 11h de 01/01/2027. Checklist: 150 jogos registrados, lista selada A3F9-77C2, 30 fotos com hash, 36 cotas pagas · R$ 900,00. "Vamos conferir tudo sozinhos e te avisar."
- Botão: Ver meus jogos.
- Links: `F01-Bilhetes.dc.html`

### G02-Resultado.dc.html — "Resultado do sorteio"
- Dezenas 04 10 17 29 44 55; "Resultado oficial · conferido às 11:17" ou "Provisório · aguardando confirmação". "O bolão foi premiado! 1 quina · 3 quadras", valores R$ [oficial]. Jogo 05 (quina), Jogo 02 (quadra), "+2 com quadra; 150 conferidos".
- Botões: Repetir animação, Ver divisão do prêmio, Avisar o grupo.
- Links: `G01-Contagem.dc.html` (voltar), `G03-Rateio.dc.html`

### G03-Rateio.dc.html — "Divisão do prêmio"
- Chips Estimado/Oficial/Recebido. De onde vem o dinheiro: quina e quadras, bruto, IR 30%, líquido; 36 cotas, valor por cota (maior resto). Quem recebe quanto (Ana 2 partes, Bruno 1 parte). Campo do valor recebido no resgate com comprovante; nota do Termo de Rateio.
- Botões: Ver as 36 cotas, Confirmar rateio.
- Links: `G02-Resultado.dc.html` (voltar), `G04-Pagar-Premios.dc.html` (ambos)

### G04-Pagar-Premios.dc.html — "Pagar os prêmios"
- Organizador: x de 36 cotas pagas; abas A pagar / Enviados / Confirmados (4). Bruno (chave Pix, valor; → "Comprovante anexado. Aguardando Bruno tocar em Recebi"), Ana (sem chave Pix), Gustavo e Helena (enviado 04/01), Felipe e Dona Cida (recebido). "Você paga pelo seu banco."
- Botões: Copiar chave, Copiar valor, Marcar como pago · anexar comprovante, Pedir chave no WhatsApp.
- Links: `G03-Rateio.dc.html` (voltar)

### G05-Meu-Premio.dc.html — "Seu prêmio"
- Participante: R$ [oficial], 1 cota de 36, líquido com IR já retido. Linha do tempo: premiado, rateio divulgado, Carlos recebeu (03/01), Carlos enviou (04/01), "Confirme que recebeu" → "Ciclo encerrado. Obrigado por confiar!".
- Botões: Recebi, Não recebi, Ver resumo do bolão.
- Links: `A05-Inicio.dc.html` (voltar), `G06-Encerrado.dc.html`

### G06-Encerrado.dc.html — "Bolão encerrado"
- Resumo final: 36 cotas pagas, R$ 900,00 em 150 jogos, prêmio dividido ao centavo, 36 de 36 confirmaram, lista selada A3F9-77C2, 30 fotos e comprovantes. Reputação "Carlos organizou 3 bolões · prêmios pagos". "Repetir este bolão" com escolha do próximo concurso especial.
- Botões: Baixar dossiê em PDF, Repetir este bolão.
- Links: `A05-Inicio.dc.html` (voltar), `B01-Criar-Nome.dc.html` (Repetir este bolão)

## Correspondência aproximada com as telas do plano (T05…T47)

| Canvas | Plano |
|---|---|
| A03–A04 | T02–T03 (entrada por celular e código) |
| B01–B05 | T05–T09 (criar bolão; B02 = T06, B03 = T07, B04 = T07a) |
| C01–C02 | T11–T13 (convite; C02 = T12) |
| C03, C05 | T14, T17 |
| D01–D02 | T18 (simples e automático) |
| D03–D05 | T23–T26 |
| E01 | T27 |
| E02–E03 | T29–T31 (E02 = T30) |
| E04–E06 | T32–T34 |
| F03–F04 | T36–T39 (F04 = T38) |
| F01–F02, F05 | T20–T22 (F02 = T20) |
| G01–G02 | T40–T42 (G02 = T41) |
| G03 | T43 |
| G04–G05 | T45, T44 |
