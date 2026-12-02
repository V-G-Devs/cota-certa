import json, os, sys, datetime
root = r"C:\dev\Cota Certa\design\canvas\project"
P = 470
rows = [
 ("A","Entrada e início",["A01-Splash","A02-Onboarding","A03-Login","A04-Codigo","A05-Inicio","A06-Painel"]),
 ("B","Criar o bolão (organizador)",["B01-Criar-Nome","B02-Cotas","B03-Modo-Pagamento","B04-AbacatePay","B05-Combinados","B06-Publicado"]),
 ("C","Convite e reserva",["C01-WhatsApp","C02-Convite","C03-Reserva","C04-Lotado","C05-Limite-Plano"]),
 ("D","Pix e quem pagou",["D01-Pix-Simples","D02-Pix-Automatico","D03-Pessoas-Simples","D04-Pessoas-Automatico","D05-Cobrar-Grupo","D06-Chave-Mudou"]),
 ("E","Números, selo e lotérica",["E01-Sugerir-Numeros","E02-Jogos-Montados","E03-Lista-Selada","E04-Volante","E05-Digitacao","E06-Folha-PDF"]),
 ("F","Bilhete e prova dos bilhetes",["F01-Bilhetes","F02-Bilhete","F03-Camera","F04-Transparencia","F05-Verificacao"]),
 ("G","Sorteio, rateio e prêmios",["G01-Contagem","G02-Resultado","G03-Rateio","G04-Pagar-Premios","G05-Meu-Premio","G06-Encerrado"]),
 ("M","Animações do app",["M01-Anim-Logo","M02-Anim-Pix","M03-Anim-Selo","M04-Anim-Sorteio","M05-Anim-Premio","M06-Anim-Bilhete"]),
]
sizes = {"E06-Folha-PDF":(794,1123),"F05-Verificacao":(1280,800),"Main":(1440,2000)}
interactive = set(sys.argv[1].split(",")) if len(sys.argv)>1 and sys.argv[1] else set()
old = {}
ip = os.path.join(root,"canvas.json")
if os.path.exists(ip): old = json.load(open(ip,encoding="utf-8"))
boards, order, notes = {}, [], {}
DONE = set(os.environ.get("DONE","").split(","))
exists = lambda n: os.path.exists(os.path.join(root,n+".dc.html")) and (n[:1] in DONE or n in DONE)
if exists("Main"):
    boards["Main.dc.html"]={"x":0,"y":0,"w":1440,"h":2000,"title":"Marca · logo, paleta 2026 e tipografia"}; order.append("Main.dc.html")
notes["t0"]={"x":0,"y":-300,"text":"Cota Certa · Design do app","kind":"title1","maxW":2800}
y = 2420
for key,title,names in rows:
    x = 0; rowh = 844; roww=0
    for n in names:
        w,h = sizes.get(n,(390,844))
        if exists(n):
            e={"x":x,"y":y,"w":w,"h":h,"title":n}
            if n in interactive or n.startswith("M0"): e["is_interactive"]=True
            boards[n+".dc.html"]=e; order.append(n+".dc.html")
        rowh=max(rowh,h); roww=x+w; x += w+80
    notes["row"+key]={"x":0,"y":y-260,"text":title,"kind":"title1","maxW":roww}
    y += rowh+120+300
idx = {"v":3,"createdOnFiles":old.get("createdOnFiles",{"v":1,"at":datetime.datetime.now(datetime.UTC).strftime("%Y-%m-%dT%H:%M:%SZ")}),
 "title":"Cota Certa · Design do App","launch":{"view":"canvas"},"pages":[],"boards":boards,"order":order,"notes":notes,"designSystems":[]}
json.dump(idx,open(ip,"w",encoding="utf-8"),ensure_ascii=False,indent=1)
print(len(order),"boards")
