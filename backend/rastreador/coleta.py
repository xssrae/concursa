"""Orquestra a coleta: cada fonte é isolada, e a falha de uma não para as demais."""

from __future__ import annotations

import logging
from collections.abc import Callable, Iterable
from dataclasses import dataclass, field

from .banco import Banco
from .filtro import Filtro
from .modelos import ALTERACAO, EditalColetado

log = logging.getLogger(__name__)

Fonte = tuple[str, Callable[[], Iterable[EditalColetado]]]
"""(nome, função que produz os editais). A função pode falhar a qualquer momento."""


@dataclass
class ResultadoFonte:
    fonte: str
    ok: bool = True
    encontrados: int = 0
    novos: int = 0
    atualizados: int = 0
    erro: str | None = None


@dataclass
class Resumo:
    execucao_id: int
    fontes: list[ResultadoFonte] = field(default_factory=list)

    @property
    def novos(self) -> int:
        return sum(f.novos for f in self.fontes)

    @property
    def falhas(self) -> int:
        return sum(not f.ok for f in self.fontes)


def _processar(
    item: EditalColetado,
    banco: Banco,
    filtro: Filtro,
    execucao_id: int,
    resultado: ResultadoFonte,
) -> None:
    if item.tipo == ALTERACAO:
        if banco.aplicar_alteracao(item) is not None:
            resultado.atualizados += 1
        return
    if item.filtrar and not filtro.casar(item.titulo, [c.nome for c in item.cargos], item.texto):
        return
    resultado.encontrados += 1
    novo, _ = banco.salvar(item, execucao_id)
    resultado.novos += novo


def executar_coleta(banco: Banco, filtro: Filtro, fontes: list[Fonte]) -> Resumo:
    execucao_id = banco.iniciar_execucao()
    resumo = Resumo(execucao_id)
    for nome, coletar in fontes:
        resultado = ResultadoFonte(nome)
        try:
            for item in coletar():
                _processar(item, banco, filtro, execucao_id, resultado)
        except Exception as erro:
            log.exception("Falha na fonte %s", nome)
            resultado.ok = False
            resultado.erro = f"{type(erro).__name__}: {erro}"[:500]
        banco.registrar_fonte(
            execucao_id, nome, resultado.ok, resultado.encontrados, resultado.novos, resultado.erro
        )
        log.info(
            "%s: %d de TI, %d novos, %d alterados%s",
            nome,
            resultado.encontrados,
            resultado.novos,
            resultado.atualizados,
            "" if resultado.ok else " (FALHOU)",
        )
        resumo.fontes.append(resultado)
    banco.terminar_execucao(execucao_id)
    return resumo
