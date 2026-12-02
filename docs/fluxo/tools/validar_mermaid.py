"""Valida os diagramas Mermaid dos documentos de fluxo do Cota Certa.

Extrai cada bloco ```mermaid``` dos .md e renderiza com o mermaid-cli (mmdc).
Informa arquivo, linha de abertura do bloco e o erro de cada bloco que falhar.

Como rodar (o mermaid-cli NAO fica no repositorio):
  1. Numa pasta temporaria qualquer:
       npm init -y
       npm i @mermaid-js/mermaid-cli
  2. Se o Chromium do puppeteer nao tiver sido baixado, use o Chrome do sistema
     com um puppeteer-config.json, por exemplo:
       {"executablePath": "C:/Program Files/Google/Chrome/Application/chrome.exe"}
  3. Rode (a partir de qualquer lugar):
       uv run python docs/fluxo/tools/validar_mermaid.py --mmdc-dir <pasta_do_passo_1> \
           [--puppeteer-config <pasta>/puppeteer-config.json] [arquivo.md ...]
     Sem arquivos, valida todos os *.md de docs/fluxo.
  Sai com codigo 1 se algum bloco falhar.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

DOCS = Path(__file__).resolve().parent.parent


def extrair_blocos(md: Path):
    linhas = md.read_text(encoding="utf-8").splitlines()
    blocos, atual, inicio = [], None, 0
    for i, linha in enumerate(linhas, 1):
        s = linha.strip()
        if atual is None and re.match(r"^```+\s*mermaid\b", s):
            atual, inicio = [], i
        elif atual is not None and re.match(r"^```+\s*$", s):
            blocos.append((inicio, "\n".join(atual)))
            atual = None
        elif atual is not None:
            atual.append(linha)
    return blocos


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("arquivos", nargs="*")
    ap.add_argument("--mmdc-dir", required=True, help="pasta onde o mermaid-cli foi instalado")
    ap.add_argument("--puppeteer-config")
    a = ap.parse_args()

    mmdc_dir = Path(a.mmdc_dir).resolve()
    mmdc = mmdc_dir / "node_modules" / ".bin" / ("mmdc.cmd" if sys.platform == "win32" else "mmdc")
    arquivos = [Path(f).resolve() for f in a.arquivos] or sorted(DOCS.glob("*.md"))

    total = falhas = 0
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        for md in arquivos:
            blocos = extrair_blocos(md)
            nf = 0
            for linha, codigo in blocos:
                total += 1
                entrada = tmp / f"{md.stem}_{linha}.mmd"
                entrada.write_text(codigo, encoding="utf-8")
                cmd = [str(mmdc), "-q", "-i", str(entrada), "-o", str(entrada.with_suffix(".svg"))]
                if a.puppeteer_config:
                    cmd += ["-p", str(Path(a.puppeteer_config).resolve())]
                r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
                if r.returncode != 0:
                    nf += 1
                    falhas += 1
                    erro = "\n    ".join((r.stderr or r.stdout).strip().splitlines()[:8])
                    print(f"FALHOU {md.name}:{linha}\n    {erro}")
            print(f"{md.name}: {len(blocos)} blocos, {nf} falharam")
    print(f"TOTAL: {total} blocos, {falhas} falharam")
    sys.exit(1 if falhas else 0)


if __name__ == "__main__":
    main()
