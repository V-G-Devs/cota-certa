# Briefing comum: telas do app Cota Certa (canvas de design)

Você escreve **artboards** (arquivos `.dc.html`) para um canvas de design. NÃO publique nada e NÃO chame ferramentas de artefato:
só escreva os arquivos em `C:\dev\Cota Certa\design\canvas\project\`. Quem publica é o agente principal.
Não leia de volta, não renderize, não abra navegador, não instale nada. Escreva cada arquivo uma vez, com cuidado.

## O produto (resumo)
Cota Certa é um app brasileiro (Flutter: Android, iOS e Web) que organiza **bolões entre amigos da Mega da Virada 2026**:
organizador cria o bolão → convite pelo WhatsApp (abre na Web sem instalar) → participante reserva cotas (nome + celular com código, 18+, aceite dos combinados) →
paga por **Pix direto ao organizador** (o app NUNCA recebe dinheiro) → organizador marca quem pagou (modo simples) ou o AbacatePay do próprio organizador confirma sozinho (modo automático) →
participantes sugerem dezenas ou surpresinha auditável → fechamento: o app monta os jogos com o dinheiro pago e **sela a lista com código público** →
organizador registra na lotérica (folha de volantes, digitação/ditado, PDF A4) → fotos dos bilhetes com hash e horário, antes das 22h de 31/12 →
resultado conferido sozinho → rateio ao centavo (IR 30% retido na fonte) → organizador paga os prêmios por Pix e o participante toca "Recebi".

Fatos: apostas encerram 31/12/2026 às 22h · sorteio 01/01/2027 às 11h · aposta simples R$ 6,00 · IR 30% · resgate em 90 dias.

### Regras de texto (obrigatórias)
- Português do Brasil, tom amigo e claro, frases curtas. `lang="pt-BR"` no `<html>`.
- Proibido: "compre sua cota", "checkout", "o Cota Certa recebeu", "R$ 1 bilhão", logo/nome/trevo/cores da CAIXA. Use "reservar cota", "pague direto ao organizador".
- Sempre que falar de dinheiro: "O pagamento vai direto para o organizador. O Cota Certa não recebe nem guarda dinheiro."
- Formato de jogo nunca é vendido como "aumenta a chance".
- Valores de prêmio que ainda não existem aparecem como `R$ [oficial]` ou "R$ —", nunca inventados.

### Dados de exemplo (use estes, de forma consistente)
- Bolão: **Bolão da Firma 2026** · código `FIRMA26` · link `cotacerta.app/b/FIRMA26` · Mega da Virada 2026, concurso 3100.
- Organizador: **Carlos A. Silva** (iniciais CA). Co-organizadora: Ana P.
- Participante principal: **Bruno Lima** (Bruno L., BL), celular (11) 9 8123-4321, cota 07, 2 cotas reservadas antes, depois 1 cota no bilhete.
- Outros: Ana P., Helena M., Gustavo S., Dona Cida, Felipe R., Igor G., Juliana T., Marcos V.
- Cota R$ 25,00 · 40 cotas · máx. 4 por pessoa · fecha 30/12 às 18:00 · 28 de 40 reservadas, 22 pagas (antes do fechamento); no fechamento: 36 cotas pagas = R$ 900,00 = 150 jogos de 6.
- Selo da lista: `A3F9-77C2`, selada 30/12 18:04. Verificação do bilhete: `CC-FIRMA26-07-K7Q2`, `cotacerta.app/v/K7Q2`.
- Jogos: 01 = 06 10 17 23 41 58 · 02 = 03 10 17 29 44 51 · 03 = 02 11 19 33 47 60 · 04 = 05 12 26 38 49 55 · 05 = 04 10 17 22 44 55.
- Resultado (exemplo): 04 10 17 29 44 55 → jogo 05 fez quina, jogo 02 fez quadra (+2 outras quadras). "1 quina · 3 quadras".
- Pix ID da cota: `FIRMA26C07`.

## Identidade visual 2026
- Paleta: Tinta Floresta `#0A1F1A` (fundo escuro/texto) · Esmeralda `#0E7A57` (primária) · Menta Lume `#3DDC97` (acento elétrico, só em fundo escuro ou como fundo com texto Tinta) · Ouro Virada `#F5B83D` (prêmio, festa; texto Tinta por cima) · Nuvem `#F4F1EA` (fundo claro).
- Tipos: **Clash Display** (títulos, números grandes) + **Satoshi** (texto). Já vêm no kit, não carregue outras fontes.
- Estética: app premium 2026, calmo e confiável no dia a dia (fundo Nuvem, cartões brancos arredondados 24px, sombra suave), e **momentos de festa no escuro** (Tinta Floresta + Menta + Ouro) em splash, selo, sorteio e prêmio. Muito respiro, números grandes em Clash, hierarquia clara. Nada de gradiente "AI", nada de borda colorida à esquerda em cartões, nada de emoji (ícones = SVG inline de traço).
- Logo (símbolo = bola dividida em 3 cotas: ouro, esmeralda, menta; o vazio entre elas forma um ✓):
  - símbolo colorido: `/_blob/1c365ebbfe22c66d4cd4ab0989fc9fd6` (svg 512×512, fundo transparente)
  - símbolo mono (Tinta): `/_blob/a5b4d97d04716f5546fa2bfbbc32ee67`
  - ícone do app (fundo Tinta, quadrado): `/_blob/06717b6be0be8ba725f6fe2065fc9c4d`
  - render 3D do ícone (png 1024): `/_blob/7af6020b278544335aa8cce6f5e5b8a0`
  - mockup da marca (png 1376×768): `/_blob/835b6d0dfbbfcc8b6b1c1f225a9fa905`
  - Use com `<img src="/_blob/..." alt="Cota Certa">`. Wordmark = texto "Cota Certa" em Clash Display 600, com "Certa" em Esmeralda (claro) ou Menta (escuro).
  - Para animar o símbolo (montagem das fatias), copie os paths inline (viewBox 0 0 512 512):
    ```
    <path fill="#F5B83D" d="M 42.33 188.75 A 224 224 0 0 1 364.13 59.83 L 194.80 285.60 A 14 14 0 0 1 175.20 288.40 Z"/>
    <path fill="#0E7A57" d="M 270.68 277.75 L 368.00 449.99 A 224 224 0 0 1 32.05 251.04 L 175.20 358.40 A 28 28 0 0 0 214.40 352.80 Z"/>
    <path fill="#3DDC97" d="M 409.41 92.78 A 224 224 0 0 1 368.00 449.99 L 269.48 279.35 Z"/>
    ```

## O KIT (obrigatório em toda tela)
Folha de estilo compartilhada: `/_blob/dc0888baf90dcb4bb18e3f21929d2e41` (cópia local para você LER: `C:\dev\Cota Certa\design\canvas\kit\cc-kit.css`).
**Leia o cc-kit.css inteiro antes de escrever** e use as classes dele (`cc-screen`, `cc-safe-top`, `cc-top`, `cc-body`, `cc-foot`, `cc-tabbar`, `cc-btn`, `cc-card`, `cc-item`, `cc-st--*`, `cc-ball`, `cc-grid60`, `cc-ticket`, `cc-perf`, `cc-banner`, `cc-seal`, `cc-seg`, `cc-chip`, `cc-input`, `cc-prog`, `cc-steps`, animações `cc-a-rise` com `style="--d:.1s"`, `cc-a-pop`, `cc-a-fill`, `cc-a-roll`, `cc-a-stamp`, `cc-a-pulse`, `cc-skel`...).
Ajustes pontuais vão em `style="..."` inline (é o que o painel de propriedades edita). Regras novas que precisar (keyframes próprios etc.) vão no `<helmet><style>` do arquivo.

### Estrutura de uma tela de celular (390×844)
- Raiz: `<div class="cc-screen">` (ou `cc-screen cc-screen--ink` para tela escura). **Não** desenhe barra de status falsa (hora, bateria): use `<div class="cc-safe-top"></div>` vazio.
- Depois `cc-top` (botão voltar `cc-iconbtn` com `aria-label="Voltar"` + título), `cc-body` (conteúdo), e `cc-foot` (ação principal fixa) OU `cc-tabbar` nas telas principais.
- Tab bar (telas raiz): 4 abas `<a class="cc-tab">` com ícone SVG 24px de traço + rótulo: **Bolões · Bilhetes · Avisos · Perfil**. Marque a atual com `cc-tab--on`.
- O conteúdo tem que CABER em 844px de altura. Se não couber, corte a lista com "… e mais 147 jogos" em vez de estourar.
- Dê entrada animada suave aos blocos principais (`cc-a-rise` com `--d` escalonado de .05s a .4s). Em cada tela, um detalhe de micro-animação coerente (barra que enche, selo que carimba, pulso no "aguardando Pix") — sem exagero.

## Formato do arquivo `.dc.html` (siga EXATAMENTE)
```html
<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<title>Nome curto da tela</title>
<script src="./support.js"></script>
<link rel="stylesheet" href="/_blob/dc0888baf90dcb4bb18e3f21929d2e41">
</head>
<body>
<x-dc>
<helmet>
<style>
body{margin:0}
a{color:#0E7A57}a:hover{color:#0A5E43}
</style>
</helmet>
<div class="cc-screen">
  ...
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{"$preview":{"width":390,"height":844}}'>
class Component extends DCLogic {
renderVals() {
return {};
}
}
</script>
</body>
</html>
```
Regras que quebram em silêncio:
- Mantenha a linha `<script src="./support.js"></script>` EXATAMENTE assim, e o `<link>` do kit logo depois dela.
- Feche todo elemento não-vazio, aspas em todo atributo. Nada de `<button>` dentro de `<a>`.
- `{{hole}}` é só busca pontual em `renderVals()` (ex.: `{{ item.nome }}`), NUNCA expressão (`{{a+b}}`, `{{!x}}`).
- Repetição: `<sc-for list="{{ jogos }}" as="j" hint-placeholder-count="3">…{{ j.n }}…</sc-for>`; condição: `<sc-if value="{{ pago }}" hint-placeholder-val="{{ true }}">…</sc-if>`.
- Eventos: `onClick="{{ toggle }}"` onde `toggle` é função devolvida por `renderVals()`; estado com `this.state` / `this.setState`. Handler por item: monte no `renderVals()` (`itens: xs.map(x => ({...x, pick: () => this.setState({sel:x.id})}))`).
- Texto que a pessoa vai querer reescrever fica LITERAL no markup, não em props. `data-props` só para alavancas (ex.: um enum de estado). Aspas simples no atributo `data-props`.
- JS clássico (`class Component extends DCLogic`), sem import/export, sem `innerHTML`/`appendChild`, sem `window.X`, sem rede, sem `<iframe>`, sem listener global de teclado.
- Acessível mesmo sendo mockup: `<button>`, `<a href>`, `<input>` com `<label>`; `aria-label` em botão só de ícone; SVG decorativo com `aria-hidden="true"`. Contraste de texto ≥ 4,5:1 (as cores do kit já passam; Menta só em fundo escuro ou como fundo).
- Toque ≥ 44px. Sem lorem ipsum, sem números inventados fora dos dados de exemplo.
- Links entre telas (protótipo): `<a href="B02-Cotas.dc.html" class="cc-btn">Continuar</a>` funciona; use nos botões principais quando a próxima tela estiver no mesmo canvas (nomes de arquivo no final deste briefing).
- Telas que trocam de estado ao tocar (ex.: Pix aguardando → confirmado) usam `state` + `<sc-if>`; diga no seu relatório final quais arquivos são interativos.

## Nomes de arquivo de TODAS as telas (para links)
Main.dc.html (marca)
A01-Splash · A02-Onboarding · A03-Login · A04-Codigo · A05-Inicio · A06-Painel
B01-Criar-Nome · B02-Cotas · B03-Modo-Pagamento · B04-AbacatePay · B05-Combinados · B06-Publicado
C01-WhatsApp · C02-Convite · C03-Reserva · C04-Lotado · C05-Limite-Plano
D01-Pix-Simples · D02-Pix-Automatico · D03-Pessoas-Simples · D04-Pessoas-Automatico · D05-Cobrar-Grupo · D06-Chave-Mudou
E01-Sugerir-Numeros · E02-Jogos-Montados · E03-Lista-Selada · E04-Volante · E05-Digitacao · E06-Folha-PDF
F01-Bilhetes · F02-Bilhete · F03-Camera · F04-Transparencia · F05-Verificacao
G01-Contagem · G02-Resultado · G03-Rateio · G04-Pagar-Premios · G05-Meu-Premio · G06-Encerrado
M01-Anim-Logo · M02-Anim-Pix · M03-Anim-Selo · M04-Anim-Sorteio · M05-Anim-Premio · M06-Anim-Bilhete
(cada um termina em `.dc.html`)

## Relatório final (curto)
Liste: arquivos escritos, tamanho de cada artboard (largura×altura), quais são interativos, e qualquer coisa que você não conseguiu fazer.
