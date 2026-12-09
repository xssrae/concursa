"""Normalização de texto usada em filtro, busca e deduplicação."""

from __future__ import annotations

import unicodedata


def normalizar(texto: str) -> str:
    """Minúsculas, sem acentos e com espaços simples. "nº" vira "no"."""
    decomposto = unicodedata.normalize("NFKD", texto or "")
    sem_acento = "".join(c for c in decomposto if not unicodedata.combining(c))
    return " ".join(sem_acento.casefold().split())
