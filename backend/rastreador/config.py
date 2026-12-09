"""Configuração por variáveis de ambiente. Nenhum segredo fica no código."""

from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path

_RAIZ = Path(__file__).resolve().parent.parent


def carregar_dotenv(caminho: Path | None = None) -> None:
    """Lê um .env simples (CHAVE=valor) sem sobrescrever o ambiente já definido."""
    caminho = caminho or Path.cwd() / ".env"
    if not caminho.is_file():
        return
    for linha in caminho.read_text(encoding="utf-8-sig").splitlines():
        linha = linha.strip()
        if not linha or linha.startswith("#") or "=" not in linha:
            continue
        chave, valor = linha.split("=", 1)
        valor = valor.strip()
        if len(valor) >= 2 and valor[0] == valor[-1] and valor[0] in "\"'":
            valor = valor[1:-1]
        os.environ.setdefault(chave.strip(), valor)


@dataclass(frozen=True)
class Config:
    banco: Path
    config_dir: Path
    api_token: str
    contato: str

    @classmethod
    def do_ambiente(cls) -> Config:
        return cls(
            banco=Path(os.environ.get("RASTREADOR_DB") or Path.cwd() / "data" / "editais.db"),
            config_dir=Path(os.environ.get("RASTREADOR_CONFIG_DIR") or _RAIZ / "config"),
            api_token=os.environ.get("RASTREADOR_API_TOKEN", ""),
            contato=os.environ.get("RASTREADOR_CONTATO", "").strip(),
        )
