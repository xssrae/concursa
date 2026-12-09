"""Registro dos tipos de coletor e leitura do sources.yaml."""

from __future__ import annotations

from collections.abc import Mapping
from pathlib import Path

import yaml

from ..coleta import Fonte
from .base import Coletor
from .dou_inlabs import ColetorDouInlabs
from .http import ClienteEducado, ErroDeColeta
from .lista_html import ColetorListaHtml

TIPOS: dict[str, type[Coletor]] = {
    "dou_inlabs": ColetorDouInlabs,
    "lista_html": ColetorListaHtml,
}


def carregar_fontes(
    caminho: Path, cliente: ClienteEducado, ambiente: Mapping[str, str]
) -> list[Fonte]:
    """Fontes ativas. Erros de configuração de uma fonte só aparecem ao executá-la."""
    dados = yaml.safe_load(caminho.read_text(encoding="utf-8")) or {}
    orgaos = dados.get("orgaos") or []
    fontes: list[Fonte] = []
    for posicao, opcoes in enumerate(dados.get("fontes") or [], start=1):
        if not opcoes.get("ativa", True):
            continue
        nome = str(opcoes.get("nome") or f"fonte-{posicao}")

        def coletar(nome: str = nome, opcoes: dict = opcoes):
            tipo = opcoes.get("tipo")
            if tipo not in TIPOS:
                raise ErroDeColeta(f"tipo de fonte desconhecido: {tipo}")
            return TIPOS[tipo](nome, opcoes, cliente, ambiente, orgaos).coletar()

        fontes.append((nome, coletar))
    return fontes
