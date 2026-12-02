"""Gera docs/fluxo/fluxo-cota-certa.excalidraw (abre em excalidraw.com: menu > Abrir)."""
import json, pathlib, random

random.seed(7)
OUT = pathlib.Path(__file__).resolve().parent.parent / "fluxo-cota-certa.excalidraw"
G = ("#b2f2bb", "#15803d")   # dentro do app
B = ("#a5d8ff", "#2563eb")   # servidor
O = ("#ffd8a8", "#c2410c")   # fora do app
Y = ("#fff3bf", "#b45309")
W = ("#ffffff", "#1e1e1e")
els = []


def base(t, id_, x, y, w, h, **kw):
    e = {"id": id_, "type": t, "x": x, "y": y, "width": w, "height": h, "angle": 0,
         "strokeColor": kw.get("stroke", "#1e1e1e"), "backgroundColor": kw.get("bg", "transparent"),
         "fillStyle": "solid", "strokeWidth": kw.get("sw", 2), "strokeStyle": kw.get("style", "solid"),
         "roughness": 1, "opacity": kw.get("opacity", 100), "groupIds": [], "frameId": None,
         "roundness": {"type": 3} if t == "rectangle" else None, "seed": random.randint(1, 2**30),
         "version": 1, "versionNonce": random.randint(1, 2**30), "isDeleted": False,
         "boundElements": [], "updated": 1, "link": None, "locked": False}
    els.append(e)
    return e


def text(id_, x, y, s, size=20, color="#1e1e1e", container=None, w=None, h=None, align="left"):
    lines = s.split("\n")
    w = w or max(len(l) for l in lines) * size * 0.55
    h = h or len(lines) * size * 1.25
    e = base("text", id_, x, y, w, h, stroke=color)
    e.update({"text": s, "originalText": s, "fontSize": size, "fontFamily": 5, "textAlign": align,
              "verticalAlign": "middle" if container else "top", "containerId": container,
              "lineHeight": 1.25, "autoResize": True, "roundness": None})
    return e


def box(id_, x, y, w, h, label, col, size=18, style="solid"):
    r = base("rectangle", id_, x, y, w, h, bg=col[0], stroke=col[1], style=style)
    n = len(label.split("\n"))
    th = n * size * 1.25
    t = text(id_ + "_t", x + 8, y + (h - th) / 2, label, size, "#1e1e1e", container=id_, w=w - 16, h=th, align="center")
    r["boundElements"].append({"id": t["id"], "type": "text"})
    return r


def zone(id_, x, y, w, h, col):
    base("rectangle", id_, x, y, w, h, bg=col[0], stroke=col[1], sw=1, opacity=35)


def arrow(id_, a, b, sa, sb, both=False, label=None):
    A = next(e for e in els if e["id"] == a); Bx = next(e for e in els if e["id"] == b)
    px = lambda e, f: (e["x"] + e["width"] * f[0], e["y"] + e["height"] * f[1])
    x0, y0 = px(A, sa); x1, y1 = px(Bx, sb)
    e = base("arrow", id_, x0, y0, abs(x1 - x0), abs(y1 - y0))
    e.update({"points": [[0, 0], [x1 - x0, y1 - y0]], "lastCommittedPoint": None,
              "startBinding": {"elementId": a, "focus": 0, "gap": 1, "fixedPoint": list(sa)},
              "endBinding": {"elementId": b, "focus": 0, "gap": 1, "fixedPoint": list(sb)},
              "startArrowhead": "arrow" if both else None, "endArrowhead": "arrow", "elbowed": False,
              "roundness": {"type": 2}})
    A["boundElements"].append({"id": id_, "type": "arrow"}); Bx["boundElements"].append({"id": id_, "type": "arrow"})
    if label:
        t = text(id_ + "_t", (x0 + x1) / 2 - 70, (y0 + y1) / 2 - 10, label, 16, container=id_)
        e["boundElements"].append({"id": t["id"], "type": "text"})


R, L, T, D = (1, .5), (0, .5), (.5, 0), (.5, 1)

# Cabeçalho e legenda
text("t1", 420, -20, "Cota Certa — como o app funciona", 36, "#0A1F1A")
text("t2", 430, 30, "12 etapas, do convite ao prêmio. O dinheiro e a aposta ficam fora do app. Decisões D-01 a D-12 aplicadas.", 18, "#555555")
box("lg1", 430, 70, 170, 40, "Dentro do app", G, 16)
box("lg2", 620, 70, 200, 40, "Servidor (automático)", B, 16)
box("lg3", 840, 70, 220, 40, "Fora do app (de propósito)", O, 16)

# Faixas e etapas
zone("L1", 20, 130, 1480, 190, ("#dbe4ff", "#4a9eed"))
text("L1t", 40, 138, "FAIXA 1 · Antes do fechamento (até 30/12)", 20, "#1e3a8a")
zone("L2", 20, 370, 1480, 190, ("#e5dbff", "#8b5cf6"))
text("L2t", 40, 378, "FAIXA 2 · Fechamento e registro (30 e 31/12)   ← segue da direita para a esquerda", 20, "#4c1d95")
zone("L3", 20, 610, 1480, 190, ("#d3f9d8", "#22c55e"))
text("L3t", 40, 618, "FAIXA 3 · Sorteio e prêmio (01/01 em diante)", 20, "#14532d")
X = [40, 420, 800, 1180]
etapas = [
    ("s1", X[0], 175, "1 · Organizador cria\nvalor da cota, nº de cotas,\nchave Pix, prazo, combinados", G),
    ("s2", X[1], 175, "2 · Convite\nlink no WhatsApp, abre\nno navegador, sem instalar", G),
    ("s3", X[2], 175, "3 · Reserva de cota\nnome + celular com código,\n18+, aceite dos combinados", G),
    ("s4", X[3], 175, "4 · Pix direto ao organizador\nQR / copia e cola com\na chave dele", O),
    ("s5", X[3], 415, "5 · Quem pagou\norganizador marca\n(AbacatePay em teste)", G),
    ("s6", X[2], 415, "6 · Números\nsugestões do grupo ou\nsurpresinha auditável", G),
    ("s7", X[1], 415, "7 · Fecha e sela\nmonta sozinho; organizador\ntoca Selar (ou sela no limite)", B),
    ("s8", X[0], 415, "8 · Registro na lotérica\nfolha de volantes / PDF\n(Bolão CAIXA: 2027)", O),
    ("s9", X[0], 655, "9 · Fotos dos bilhetes\nantes das 22h de 31/12,\nhash + carimbo de hora", G),
    ("s10", X[1], 655, "10 · Resultado\nbusca o sorteio, confere\ntodos os jogos, avisa", B),
    ("s11", X[2], 655, "11 · Rateio\nbruto, IR, líquido,\nvalor por cota ao centavo", B),
    ("s12", X[3], 655, "12 · Organizador paga\nPix a cada um, comprovante\ne \"Recebi\" do participante", O),
]
for i, x, y, lab, c in etapas:
    box(i, x, y, 300, 125, lab, c)
for a, b in [("s1", "s2"), ("s2", "s3"), ("s3", "s4"), ("s9", "s10"), ("s10", "s11"), ("s11", "s12")]:
    arrow(f"a_{a}_{b}", a, b, R, L)
for a, b in [("s5", "s6"), ("s6", "s7"), ("s7", "s8")]:
    arrow(f"a_{a}_{b}", a, b, L, R)
arrow("a_s4_s5", "s4", "s5", D, T)
arrow("a_s8_s9", "s8", "s9", D, T)

# Estados
text("stt", 40, 830, "Estado do bolão no banco (cada passagem é uma função que trava o bolão)", 20, "#0A1F1A")
estados = ["rascunho", "aberto", "fechado", "montado", "registrado", "sorteado", "rateado", "encerrado"]
for k, s in enumerate(estados):
    box(f"p{k}", 20 + k * 187, 875, 157, 56, s, G if s == "encerrado" else Y)
    if k:
        arrow(f"pa{k}", f"p{k-1}", f"p{k}", R, L)
box("pc", 20, 955, 220, 50, "+ cancelado", ("#ffc9c9", "#b91c1c"))
text("stn", 260, 968, "Etapas 1–6 → aberto · 7 → fechado/montado · 8–9 → registrado · 10 → sorteado · 11 → rateado · 12 → encerrado", 18, "#555555")

# Arquitetura
text("ar0", 40, 1070, "Como o sistema é montado", 32, "#0A1F1A")
box("u1", 20, 1150, 240, 80, "Organizador\n(navegador)", W)
box("u2", 20, 1290, 240, 90, "Participante\n(link do WhatsApp)", W)
box("app", 340, 1180, 280, 160, "App Flutter Web\nem 2026 só na Web;\nAndroid e iOS depois\nda Virada (D-12)", G)
box("ef", 720, 1120, 300, 140, "Edge Functions\nprévia do link, Pix, PDF,\nwebhooks · /b /v /verificar", B)
box("sb", 720, 1320, 300, 160, "Supabase Pro (São Paulo)\nPostgres + RLS · login por\ntelefone · fotos · tempo real\nsegredos no Vault (D-11)", B)
box("ab", 1180, 1100, 300, 160, "AbacatePay (beta, D-07)\ncotas: conta do organizador\n(sem saque) · Passe desligado\nem 2026 (D-08)", O)
box("cr", 1180, 1330, 300, 140, "Tarefas agendadas\nvencer reservas, fechar,\nbuscar resultado, conferir,\nratear, lembretes", B)
box("rs", 1180, 1540, 300, 100, "Resultado da loteria\nAPI (sem doc) + manual 2x", O)
box("pu", 720, 1550, 300, 110, "Avisos: WhatsApp e\nnavegador (D-04) +\ncarimbo de tempo externo", O)
box("fo", 340, 1450, 280, 190, "Fora do sistema\nPix entre pessoas (bancos)\nAposta na lotérica /\napp Loterias CAIXA\nO app só registra\no que aconteceu", Y, style="dashed")
arrow("au1", "u1", "app", R, (0, .3))
arrow("au2", "u2", "app", R, (0, .7))
arrow("aae", "app", "ef", (1, .25), L)
arrow("aas", "app", "sb", (1, .75), L)
arrow("aes", "ef", "sb", D, T)
arrow("aeab", "ef", "ab", R, L, both=True, label="cobrança / webhook")
arrow("asc", "sb", "cr", R, L, both=True)
arrow("arc", "rs", "cr", T, D)
arrow("asp", "sb", "pu", D, T)

# Fluxos de apoio (04-fluxos-de-apoio.md)
text("ap0", 40, 1700, "Fluxos de apoio (fora do caminho do bolão) · telas novas X01–X20", 32, "#0A1F1A")
apoio = [
    ("ap1", "Conta do usuário\nperfil, chave Pix do prêmio,\ntrocar telefone, sair, termos · X01–X03"),
    ("ap2", "Excluir conta e dados (LGPD)\nno app e por página Web, protocolo,\nexportar dados · X04–X05"),
    ("ap3", "Painel interno da equipe\ndenúncias, suporte, configuração,\nresultado manual 2 pessoas · X06–X10, X20"),
    ("ap4", "Passe do bolão\nWeb: AbacatePay (conta do app)\nlojas: RevenueCat · bloqueia só o selo"),
    ("ap5", "Telas das decisões\nconfirmar pagos em 2h, devoluções,\njogos não registrados · X14, X15, X17"),
    ("ap6", "Depois da 1ª versão\nrepetir bolão e\ndossiê em PDF · X18–X19"),
]
for k, (i, lab) in enumerate(apoio):
    box(i, 40 + (k % 3) * 490, 1770 + (k // 3) * 150, 460, 120, lab, W)

doc = {"type": "excalidraw", "version": 2, "source": "https://excalidraw.com", "elements": els,
       "appState": {"viewBackgroundColor": "#ffffff", "gridSize": None}, "files": {}}
OUT.write_text(json.dumps(doc, ensure_ascii=False, indent=1), encoding="utf-8")
print("ok", OUT, len(els), "elementos")
