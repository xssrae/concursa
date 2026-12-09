"""Fixtures comuns. Nenhum teste acessa a internet."""

from __future__ import annotations

import io
import socket
import zipfile
from datetime import date
from pathlib import Path

import pytest

from rastreador.banco import Banco
from rastreador.filtro import Filtro
from rastreador.modelos import Cargo, EditalColetado

FIXTURES = Path(__file__).parent / "fixtures"
CONFIG = Path(__file__).parent.parent / "config"
HOJE = date(2026, 12, 8)


@pytest.fixture(autouse=True)
def sem_internet(monkeypatch):
    """Falha se um teste tentar abrir conexão externa."""
    original = socket.socket.connect

    def conectar(self, endereco):
        if isinstance(endereco, tuple) and endereco[0] not in ("127.0.0.1", "::1"):
            raise RuntimeError(f"teste tentou acessar a rede: {endereco}")
        return original(self, endereco)

    monkeypatch.setattr(socket.socket, "connect", conectar)


@pytest.fixture
def banco(tmp_path) -> Banco:
    b = Banco(tmp_path / "editais.db")
    b.inicializar()
    return b


@pytest.fixture
def filtro() -> Filtro:
    return Filtro.de_arquivo(CONFIG / "keywords.yaml")


def edital(**campos) -> EditalColetado:
    padrao = {
        "orgao": "Órgão de Exemplo",
        "titulo": "Edital nº 1/2026",
        "link_oficial": "https://exemplo.gov.br/editais/1-2026",
        "fonte": "teste",
        "numero": "1/2026",
        "cargos": [Cargo("Analista de Tecnologia da Informação", 3, 1_250_000)],
    }
    return EditalColetado(**{**padrao, **campos})


def zip_do_dou(*arquivos: str) -> bytes:
    """Monta em memória um zip como o do INLABS a partir dos XML de tests/fixtures."""
    memoria = io.BytesIO()
    with zipfile.ZipFile(memoria, "w") as pacote:
        for nome in arquivos:
            pacote.writestr(nome, (FIXTURES / "dou" / nome).read_bytes())
    return memoria.getvalue()
