"""Modelos de domínio compartilhados por coletores, banco e API."""

from __future__ import annotations

from dataclasses import dataclass, field
from datetime import date, datetime, timezone
from zoneinfo import ZoneInfo

FUSO_BRASIL = ZoneInfo("America/Sao_Paulo")

ABERTO = "aberto"
ENCERRADO = "encerrado"
DESCONHECIDO = "desconhecido"

ABERTURA = "abertura"
ALTERACAO = "alteracao"


@dataclass
class Cargo:
    nome: str
    vagas: int | None = None
    salario_centavos: int | None = None


@dataclass
class EditalColetado:
    """Um edital como saiu de um coletor, antes do filtro e da deduplicação."""

    orgao: str
    titulo: str
    link_oficial: str
    fonte: str
    texto: str = ""  # usado só pelo filtro; não é gravado
    filtrar: bool = True  # False quando a fonte inteira deve entrar sem o filtro de TI
    numero: str | None = None  # "1/2026"
    id_na_fonte: str | None = None
    link_exclusivo: bool = True  # False quando o link aponta para uma página com vários atos
    imutavel: bool = False  # True para atos publicados (DOU): reler não sobrescreve
    publicado_em: date | None = None
    inscricao_inicio: date | None = None
    inscricao_fim: date | None = None
    vagas_total: int | None = None
    salario_min_centavos: int | None = None
    salario_max_centavos: int | None = None
    cargos: list[Cargo] = field(default_factory=list)
    tipo: str = ABERTURA
    numeros_referidos: list[str] = field(default_factory=list)  # só para alterações


def calcular_status(inicio: date | None, fim: date | None, hoje: date) -> str:
    """Regra do contrato (docs/api.md)."""
    if fim is None:
        return DESCONHECIDO
    if fim < hoje:
        return ENCERRADO
    if inicio is None or inicio <= hoje:
        return ABERTO
    return DESCONHECIDO


def hoje_no_brasil() -> date:
    return datetime.now(FUSO_BRASIL).date()


def agora_utc() -> datetime:
    return datetime.now(timezone.utc).replace(microsecond=0)


def formatar_instante(instante: datetime) -> str:
    return instante.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
