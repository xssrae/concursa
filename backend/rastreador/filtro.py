"""Filtro de editais de TI por palavras-chave (config/keywords.yaml)."""

from __future__ import annotations

import re
from collections.abc import Iterable
from pathlib import Path

import yaml

from .texto import normalizar

# "Programador(a)", "Engenheiro(a)" -> forma base, para casar com a palavra-chave.
_FLEXAO = re.compile(r"\((?:a|o|as|os|es|s)\)")
# Palavras que indicam que um trecho do texto está falando de um cargo.
_CONTEXTO_DE_CARGO = re.compile(
    r"\b(?:cargos?|empregos?|areas?|especialidades?|perfil|funcao|funcoes|analista|tecnico)\b"
)
_SEPARADOR_DE_TRECHO = re.compile(r"[\n;]|\.\s")


def _preparar(texto: str) -> str:
    texto = _FLEXAO.sub("", normalizar(texto))
    return re.sub(r"\bt\.i\.", "ti", texto)


def _compilar(palavra: str) -> re.Pattern[str]:
    base = _preparar(palavra)
    # Siglas curtas (TI, DBA) só casam exatas; as demais aceitam plural e feminino.
    sufixo = "" if len(base) <= 3 else r"(?:es|as|a|s)?"
    return re.compile(rf"(?<!\w){re.escape(base)}{sufixo}(?!\w)")


class Filtro:
    def __init__(
        self,
        palavras: Iterable[str],
        somente_em_cargo: Iterable[str] = (),
        excluir: Iterable[str] = (),
    ) -> None:
        self._palavras = [(p, _compilar(p)) for p in palavras]
        self._somente_em_cargo = [(p, _compilar(p)) for p in somente_em_cargo]
        self._excluir = [_preparar(p) for p in excluir]

    @classmethod
    def de_arquivo(cls, caminho: Path) -> Filtro:
        dados = yaml.safe_load(caminho.read_text(encoding="utf-8")) or {}
        if not dados.get("palavras"):
            raise ValueError(f"{caminho}: a lista 'palavras' está vazia")
        return cls(
            dados["palavras"],
            dados.get("somente_em_cargo") or (),
            dados.get("excluir") or (),
        )

    def _limpar(self, texto: str) -> str:
        texto = _preparar(texto)
        for frase in self._excluir:
            texto = texto.replace(frase, " ")
        return texto

    def casar(self, titulo: str, cargos: Iterable[str] = (), texto: str = "") -> list[str]:
        """Devolve as palavras-chave encontradas; lista vazia significa "não é de TI"."""
        destaque = self._limpar(" ; ".join([titulo, *cargos]))
        trechos = [self._limpar(t) for t in _SEPARADOR_DE_TRECHO.split(texto) if t.strip()]
        corpo = " ; ".join(trechos)
        em_contexto = " ; ".join(t for t in trechos if _CONTEXTO_DE_CARGO.search(t))

        achadas = [
            palavra
            for palavra, padrao in self._palavras
            if padrao.search(destaque) or padrao.search(corpo)
        ]
        achadas += [
            palavra
            for palavra, padrao in self._somente_em_cargo
            if padrao.search(destaque) or padrao.search(em_contexto)
        ]
        return achadas
