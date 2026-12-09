"""Interface comum dos coletores: um por tipo de fonte."""

from __future__ import annotations

from abc import ABC, abstractmethod
from collections.abc import Iterator, Mapping

from ..modelos import EditalColetado
from .http import ClienteEducado


class Coletor(ABC):
    def __init__(
        self,
        nome: str,
        opcoes: Mapping,
        cliente: ClienteEducado,
        ambiente: Mapping[str, str],
        orgaos: list[str] | None = None,
    ) -> None:
        self.nome = nome
        self.opcoes = opcoes
        self.cliente = cliente
        self.ambiente = ambiente
        self.orgaos = orgaos or []  # nomes canônicos, para deduplicar entre fontes

    @abstractmethod
    def coletar(self) -> Iterator[EditalColetado]:
        """Produz os editais da fonte. Falhas levantam ErroDeColeta."""
