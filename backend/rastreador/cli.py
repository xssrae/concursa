"""Linha de comando: run, serve e export."""

from __future__ import annotations

import argparse
import csv
import logging
import os
import sys
from typing import TextIO

from .banco import Banco, FiltrosEditais
from .config import Config, carregar_dotenv
from .modelos import hoje_no_brasil

log = logging.getLogger("rastreador")

_COLUNAS = (
    "id", "orgao", "numero", "titulo", "cargos", "vagas_total", "salario_min",
    "salario_max", "inscricao_inicio", "inscricao_fim", "status", "link_oficial",
    "fonte", "publicado_em", "coletado_em", "favorito", "visto",
)


def _celula(valor) -> str:
    """Evita que texto vindo de fora seja interpretado como fórmula na planilha."""
    texto = "" if valor is None else str(valor)
    return f"'{texto}" if texto.startswith(("=", "+", "-", "@", "\t", "\r")) else texto


def _reais(centavos: int | None) -> str | None:
    return None if centavos is None else f"{centavos / 100:.2f}"


def exportar_csv(banco: Banco, saida: TextIO) -> int:
    editais, total = banco.listar(FiltrosEditais(), hoje_no_brasil(), por_pagina=None)
    escritor = csv.writer(saida, lineterminator="\n")
    escritor.writerow(_COLUNAS)
    for edital in editais:
        linha = {
            **edital,
            "cargos": "; ".join(c["nome"] for c in edital["cargos"]),
            "salario_min": _reais(edital["salario_min_centavos"]),
            "salario_max": _reais(edital["salario_max_centavos"]),
        }
        escritor.writerow([_celula(linha[coluna]) for coluna in _COLUNAS])
    return total


def _run(config: Config) -> int:
    from .coleta import executar_coleta
    from .coletores import carregar_fontes
    from .coletores.http import ClienteEducado
    from .filtro import Filtro
    from .notificacoes import canais_do_ambiente, notificar

    if not config.contato:
        log.error(
            "Defina RASTREADOR_CONTATO (e-mail ou URL) para identificar o coletor no User-Agent."
        )
        return 2
    banco = Banco(config.banco)
    banco.inicializar()
    filtro = Filtro.de_arquivo(config.config_dir / "keywords.yaml")
    with ClienteEducado(config.contato) as cliente:
        fontes = carregar_fontes(config.config_dir / "sources.yaml", cliente, os.environ)
        if not fontes:
            log.error("Nenhuma fonte ativa em sources.yaml")
            return 2
        resumo = executar_coleta(banco, filtro, fontes)
    notificar(banco, canais_do_ambiente(banco, os.environ), hoje_no_brasil())
    log.info("Coleta concluída: %d novos, %d fontes com falha", resumo.novos, resumo.falhas)
    return 1 if resumo.falhas == len(resumo.fontes) else 0


def _serve(config: Config, host: str, porta: int) -> int:
    import uvicorn

    from .api import criar_app

    try:
        app = criar_app(Banco(config.banco), config.api_token)
    except ValueError as erro:
        log.error("%s", erro)
        return 2
    uvicorn.run(app, host=host, port=porta)
    return 0


def _export(config: Config, caminho: str | None) -> int:
    banco = Banco(config.banco)
    banco.inicializar()
    if caminho:
        # utf-8-sig: o Excel reconhece os acentos.
        with open(caminho, "w", encoding="utf-8-sig", newline="") as arquivo:
            total = exportar_csv(banco, arquivo)
        log.info("%d editais exportados para %s", total, caminho)
    else:
        if hasattr(sys.stdout, "reconfigure"):
            sys.stdout.reconfigure(encoding="utf-8")
        exportar_csv(banco, sys.stdout)
    return 0


def main(argumentos: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="rastreador", description=__doc__)
    comandos = parser.add_subparsers(dest="comando", required=True)
    comandos.add_parser("run", help="coleta completa e notificações")
    servir = comandos.add_parser("serve", help="sobe a API")
    servir.add_argument("--host", default="127.0.0.1")
    servir.add_argument("--port", type=int, default=8000)
    exportar = comandos.add_parser("export", help="exporta os editais")
    exportar.add_argument("--format", choices=["csv"], default="csv")
    exportar.add_argument("--saida", help="arquivo de destino (padrão: saída padrão)")
    args = parser.parse_args(argumentos)

    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    logging.getLogger("httpx").setLevel(logging.WARNING)
    carregar_dotenv()
    config = Config.do_ambiente()

    if args.comando == "run":
        return _run(config)
    if args.comando == "serve":
        return _serve(config, args.host, args.port)
    return _export(config, args.saida)
