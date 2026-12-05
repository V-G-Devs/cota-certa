"""Portao de artefatos publicos, incluindo payloads JWT base64url."""
import base64
import json
from pathlib import Path
import re
import sys


def verificar(diretorios):
    if not diretorios:
        raise ValueError("informe os diretorios")
    for diretorio in diretorios:
        raiz = Path(diretorio)
        if not raiz.is_dir() or raiz.is_symlink():
            raise ValueError("diretorio invalido")
        arquivos = list(raiz.rglob("*"))
        if not any(p.is_file() for p in arquivos):
            raise ValueError("diretorio vazio")
        for arquivo in arquivos:
            if arquivo.is_symlink():
                raise ValueError("link simbolico")
            if not arquivo.is_file():
                continue
            dados = arquivo.read_bytes()
            if re.search(rb'sb_secret_[A-Za-z0-9_-]{20,}|"role"\s*:\s*"service_role"|CHAVE_CIFRA_CAMPOS|VAPID_PRIVATE_KEY|TAREFAS_TOKEN', dados):
                raise ValueError("marcador proibido")
            for payload in re.findall(rb"(?<![A-Za-z0-9_-])(?=[A-Za-z0-9_-]+\.([A-Za-z0-9_-]+)\.[A-Za-z0-9_-]*)", dados):
                try:
                    claims = json.loads(base64.urlsafe_b64decode(payload + b"=" * (-len(payload) % 4)))
                except (ValueError, UnicodeError):
                    continue
                if isinstance(claims, dict) and claims.get("role") == "service_role":
                    raise ValueError("JWT privilegiado")


if __name__ == "__main__":
    try:
        verificar(sys.argv[1:])
    except (ValueError, OSError):
        print("FALHA segredo no build (ou artefato invalido)", file=sys.stderr)
        sys.exit(1)
    print("BUILD LIMPO")
