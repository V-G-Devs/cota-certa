# Manual da Marca — Cota Certa

Guia oficial de identidade visual, construção geométrica e aplicação do símbolo da marca **Cota Certa** (Flutter: Android, iOS e Web).

---

## 1. Entregáveis desta pasta

| Arquivo | Especificação | Uso principal |
|---|---|---|
| `conceito-1.svg` | `viewBox="0 0 512 512"`, formas puras | Proposta 1 — Esfera de cotas com check negativo (**escolhido**) |
| `conceito-2.svg` | `viewBox="0 0 512 512"`, formas puras | Proposta 2 — Bilhete selado com picote em check e esfera dourada |
| `conceito-3.svg` | `viewBox="0 0 512 512"`, formas puras | Proposta 3 — Monograma "C" aberto que vira check + ponto Virada |
| `simbolo.svg` | `viewBox="0 0 512 512"`, 3 `<path>` | Símbolo oficial colorido (fundo transparente) |
| `simbolo-mono.svg` | `viewBox="0 0 512 512"`, 2 `<path>` | Versão monocromática em Tinta Floresta (`#0A1F1A`) |
| `app-icon.svg` | `viewBox="0 0 1024 1024"`, `<rect>` + 3 `<path>` | Ícone de app oficial com fundo `#0A1F1A` e cantos retos |
| `app-icon-render.png` | `1024 × 1024 px` | Render 3D tátil do ícone para lojas, apresentações e landing page |
| `mockup-marca.png` | Composição editorial | Aplicação da marca em app mobile, ícone e papelaria |
| `LOGO.md` | Documentação | Este manual da marca |

---

## 2. Conceito Escolhido e Justificativa

Entre os três caminhos explorados:
- **Conceito 1 (`conceito-1.svg` — Escolhido):** **Esfera de Cotas + Check em Espaço Negativo**.
- **Conceito 2 (`conceito-2.svg`):** Bilhete geométrico com picote lateral que desemboca em um check negativo, acolhendo a esfera dourada no picote direito. Forte associação ao comprovante/jogo selado, porém com silhueta retangular menos compacta em `16 px`.
- **Conceito 3 (`conceito-3.svg`):** Monograma "C" aberto de onde emerge o check em Menta Lume acompanhado pelo ponto Ouro Virada. Direto como inicial, mas menos expressivo na metáfora coletiva das cotas.

### Por que o Conceito 1 venceu
1. **Síntese imediata dos valores da marca:** Em uma única forma fechada, une a **bola de sorteio** (círculo perfeito), a **divisão justa em cotas** (três fatias equilibradas de ~1/3 da área preenchida) e a **confiança verificável / "tudo certinho"** (o recorte negativo em forma de `✓`).
2. **Performance superior em 16 px (favicon) e ícone de app:** O perímetro circular fechado maximiza o preenchimento óptico em qualquer máscara (círculo Android, *squircle* iOS ou aba de navegador), enquanto o canal negativo largo (`56 px` no grid `512 × 512`) permanece aberto e nítido mesmo a `16 × 16 px`.
3. **Resiliência monocromática total:** Na redução para 1 cor (`simbolo-mono.svg`), as duas fatias verdes se fundem naturalmente em um único arco inferior-direito, preservando um check em espaço negativo 100% puro, sem linhas extras nem ruído visual.
4. **Identidade 100% original e segura:** Totalmente livre de trevo de 4 folhas, cifrão, referências a valores de prêmio ou cores/elementos da CAIXA / Loterias CAIXA.

### Simbolismo das três fatias
- **Ouro Virada (`#F5B83D`) — Fatia superior-esquerda (`29,5%`):** Encaixada diretamente no vértice do check, representa a celebração do Ano Novo entre amigos e a cota certa em seu lugar.
- **Menta Lume (`#3DDC97`) — Fatia direita (`27,9%`):** Energia digital, agilidade do Pix conferido e transparência em tempo real.
- **Esmeralda (`#0E7A57`) — Fatia inferior-esquerda (`24,2%`):** Base sólida de confiança, organização e jogos selados com código público.
- **Canal Negativo (`18,4%`):** O check (`✓`) formado pelo próprio encontro das fatias — a confirmação visual de que está tudo certinho.

---

## 3. Construção Geométrica

O símbolo foi construído com precisão matemática pura (apenas arcos circulares e retas tangentes, sem curvas arbitrárias):

### Grid base (`simbolo.svg` — `512 × 512 px`)
- **Unidade modular (`u`):** `u = 56 px` (exatamente a largura do canal negativo do check).
- **Círculo externo:** Centro `C = (256, 256)`, raio `R = 224 px` (`4u`), diâmetro `D = 448 px` (`8u`, ocupando `87,5%` do canvas com margem de `32 px`).
- **Eixo do Check (terna pitagórica 3–4–5):**
  - Vértice central do check: `V = (192, 336)`.
  - Braço esquerdo (entrada às ~9h15): direção unitária `uL = (-0,8; -0,6)` (`36,87°` em relação à horizontal), comprimento de eixo `196,02 px`.
  - Braço direito (saída às ~1h15): direção unitária `uR = (+0,6; -0,8)` (`53,13°` em relação à horizontal), comprimento de eixo `326,38 px`.
  - **Ângulo interno:** exatamente **`90°`** (`uL · uR = 0`).
  - **Proporção entre braços:** **`1 : 1,67`** (próxima à razão áurea `φ = 1,618`).
  - **Largura constante do recorte negativo:** `1u = 56 px` (`h = 28 px` para cada lado da linha central).
- **Arredondamentos ópticos:**
  - Ponta interna da fatia Ouro Virada: raio `r = 14 px` (`0,25u`), suavizando o encaixe interno do "V".
  - Cotovelo externo da fatia Esmeralda: raio `r = 28 px` (`0,5u`), **concêntrico ao vértice `V = (192, 336)`**, garantindo transição perfeitamente contínua entre os dois braços.
- **Divisão radial das cotas verdes:**
  - Semi-reta radial partindo do centro geométrico `C = (256, 256)` no ângulo exato de **`60°`** (posição de 5 horas) até `(368,00; 449,99)`.
  - As três fatias dividem o perímetro de forma equilibrada: `101,4°` (Ouro Virada), `106,8°` (Menta Lume) e `121,3°` (Esmeralda).
  - *Detalhe técnico de renderização:* em `simbolo.svg`, a borda reta interna da fatia Esmeralda avança `1,5 px` sob a fatia Menta Lume (sem tocar o arco externo) para evitar qualquer fresta de antialiasing em telas de alta densidade. Em `simbolo-mono.svg`, os dois blocos verdes formam um único `<path>` contínuo.

### Grid do Ícone de App (`app-icon.svg` — `1024 × 1024 px`)
- Fundo sólido **Tinta Floresta (`#0A1F1A`)** de ponta a ponta com **cantos retos** (as lojas iOS e Android aplicam o recorte de cantos automaticamente).
- Símbolo centralizado em `(512, 512)` com fator de escala exato **`1,5×`**:
  - Raio externo: `R = 336 px` (diâmetro `672 px` = **`65,625%`** do canvas).
  - Largura do canal do check: `84 px`.
  - Margem livre uniforme: `176 px` em cada um dos quatro lados — respeitando integralmente a *safe zone* circular de `66%` do Android Adaptive Icon e mantendo proporção nobre no *squircle* do iOS.

---

## 4. Paleta Cromática 2026

| Cor | HEX | Papel na marca | Aplicação principal |
|---|---|---|---|
| **Tinta Floresta** | `#0A1F1A` | Fundo escuro / Texto | Fundo do ícone de app, dark mode, wordmark em fundos claros e `simbolo-mono.svg` |
| **Esmeralda** | `#0E7A57` | Primária | Fatia inferior-esquerda do símbolo, destaque de "Certa" em fundos claros, CTAs |
| **Menta Lume** | `#3DDC97` | Acento elétrico | Fatia direita do símbolo, destaque de "Certa" em fundos escuros, estados confirmados |
| **Ouro Virada** | `#F5B83D` | Dourado / Prêmio | Fatia superior-esquerda do símbolo, badges de Virada e destaques comemorativos |
| **Nuvem** | `#F4F1EA` | Fundo claro | Superfície clara principal (off-white quente), wordmark em fundos escuros |

### Versões cromáticas permitidas
1. **Colorida principal sobre Tinta Floresta (`#0A1F1A`):** Uso preferencial para ícone de app, *splash screen*, cabeçalhos escuros e campanhas de Virada.
2. **Colorida principal sobre Nuvem (`#F4F1EA`) ou branco (`#FFFFFF`):** Uso padrão em interface clara, web, comprovantes e convites.
3. **Monocromática escura (`simbolo-mono.svg` em `#0A1F1A`):** Carimbos, impressões em 1 cor, marcas d'água e situações de contraste restrito sobre fundos claros.
4. **Monocromática clara (`#F4F1EA` ou `#FFFFFF`):** Aplicação em 1 cor sobre fundos escuros ou fotográficos com alto contraste.

---

## 5. Tipografia e Assinatura (Lockup)

- **Wordmark:** **Clash Display** (Fontshare), pesos **Semibold (`600`)** e **Bold (`700`)**.
- **Composição do nome:** `Cota` (Semibold) + espaço + `Certa` (Bold, com destaque cromático):
  - Sobre **Nuvem (`#F4F1EA`)**: `Cota` em Tinta Floresta (`#0A1F1A`) e **`Certa`** em Esmeralda (`#0E7A57`).
  - Sobre **Tinta Floresta (`#0A1F1A`)**: `Cota` em Nuvem (`#F4F1EA`) e **`Certa`** em Menta Lume (`#3DDC97`) — ou Ouro Virada (`#F5B83D`) em peças especiais de Virada.
- **Proporção no lockup horizontal:**
  - Altura das maiúsculas do wordmark: `55%` a `60%` do diâmetro `D` do símbolo (`~4,5u`).
  - Distância entre o símbolo e o wordmark: **`1,5u`** (`~19%` de `D`).
  - Alinhamento óptico centralizado no eixo horizontal do símbolo.

---

## 6. Área de Respiro (Clear Space)

Para preservar a leitura limpa do símbolo e o impacto do recorte negativo, mantenha sempre uma zona livre de textos, bordas, ícones ou outros elementos gráficos ao redor da marca:

- **Unidade de medida:** `u` = largura do canal negativo do check (`1/8` do diâmetro `D` do símbolo; no grid `512 × 512`, `u = 56 px`).
- **Área de respiro mínima (todos os lados):** **`2u`** (`25%` do diâmetro `D` do símbolo — equivalente a `112 px` no grid `512 × 512`).
- **Em lockup horizontal (símbolo + wordmark):** manter ao menos **`2u`** ao redor do conjunto inteiro.
- **Em ícone de app (`1024 × 1024`):** a margem interna já está travada em `176 px` (`~2,1u`), respeitando automaticamente a área de respiro e as máscaras das lojas.

```text
          ┌──────────── 2u ────────────┐
          │                            │
         2u    ╭──────────────────╮   2u
          │    │   Símbolo (8u)   │    │
          │    ╰──────────────────╯    │
          │                            │
          └──────────── 2u ────────────┘
```

---

## 7. Tamanhos Mínimos

| Aplicação | Dimensão mínima | Versão recomendada |
|---|---|---|
| **Favicon / Micro-ícone Web** | `16 × 16 px` | `simbolo.svg` ou `simbolo-mono.svg` (sem wordmark) |
| **Ícone de UI / Avatar / Badge** | `24 × 24 px` | `simbolo.svg` |
| **Ícone de App (home screen)** | `48 × 48 dp` / `60 × 60 pt` | `app-icon.svg` |
| **Assinatura completa (digital)** | `120 px` de largura total | Símbolo + wordmark `Cota Certa` |
| **Símbolo isolado (impresso)** | `10 × 10 mm` (`12 mm` ideal) | `simbolo.svg` ou `simbolo-mono.svg` |
| **Assinatura completa (impresso)** | `28 mm` de largura total | Símbolo + wordmark `Cota Certa` |

> **Regra de ouro:** abaixo de `24 px` de altura de símbolo, **nunca** acompanhe o símbolo do wordmark "Cota Certa" — utilize apenas o símbolo isolado.

---

## 8. Usos Corretos e Incorretos

### Usos corretos (Faça)
- Use os arquivos vetoriais oficiais (`simbolo.svg`, `simbolo-mono.svg`, `app-icon.svg`) sempre em escala proporcional (`1:1`).
- Aplique preferencialmente sobre **Tinta Floresta (`#0A1F1A`)** ou **Nuvem (`#F4F1EA`)** para garantir o contraste do recorte negativo em check.
- Use `app-icon.svg` com cantos retos ao configurar builds iOS/Android; deixe o sistema operacional aplicar o arredondamento nativo.
- Em fundos fotográficos ou coloridos fora da paleta, insira o símbolo dentro de um contêiner Tinta Floresta (`#0A1F1A`) ou Nuvem (`#F4F1EA`), ou aplique a versão monocromática com contraste mínimo WCAG AA (`>= 4,5:1`).
- Mantenha a comunicação sempre alinhada à proposta real do app: organização transparente de bolões entre amigos, sem vender apostas e sem intermediar dinheiro.

### Usos incorretos (Não faça)
- **Não** rotacione, espelhe ou incline o símbolo — o ângulo do check (`36,87°` / `53,13°`) é parte fixa da identidade.
- **Não** distorça a proporção `1:1` (nunca estique horizontal ou verticalmente).
- **Não** troque as cores das fatias entre si, não substitua por cores fora da paleta (especialmente azul ou laranja) e não aplique degradês arbitrários no vetor principal.
- **Não** adicione contornos (`stroke`), sombras projetadas pesadas, brilhos externos excessivos ou fundos ruidosos atrás do símbolo vazado.
- **Não** preencha o canal negativo do check com uma quarta cor fixa — o check deve sempre revelar o fundo sobre o qual a marca está aplicada.
- **Não** associe a logo a trevos de 4 folhas, cifrões (`$` / `R$`), textos como `"R$ 1 bilhão"`, ou qualquer nome, cor ou símbolo da **CAIXA / Loterias CAIXA**.
- **Não** arredonde manualmente os cantos do `app-icon.svg` ao subir para a App Store ou Google Play.

---

## 9. Notas Rápidas para Flutter (Android, iOS e Web)

- **Ícone iOS / Web / Store:** renderizar `app-icon.svg` em PNG `1024 × 1024` sem transparência (fundo `#0A1F1A`, cantos retos).
- **Android Adaptive Icon:** configurar `adaptive_icon_background: "#0A1F1A"` e usar `simbolo.svg` centralizado na *safe zone* (`~66%` do canvas `1024 × 1024`, idêntico à escala de `app-icon.svg`) como `adaptive_icon_foreground`.
- **Favicon Web:** exportar `simbolo.svg` diretamente como SVG favicon (`<link rel="icon" type="image/svg+xml" href="simbolo.svg">`) e fallbacks PNG em `16×16`, `32×32` e `180×180` (com fundo `#0A1F1A` para `apple-touch-icon`).
- **UI interna (`flutter_svg`):** usar `simbolo.svg` (colorido) e `simbolo-mono.svg` (passando `ColorFilter.mode(..., BlendMode.srcIn)` quando precisar adaptar para branco/Nuvem em botões ou barras escuras).
