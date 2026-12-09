"""Canais de notificação plugáveis.

Um canal novo implementa `Canal` e é incluído em `canais_do_ambiente`.
"""

from __future__ import annotations

import logging
from abc import ABC, abstractmethod
from collections.abc import Mapping
from datetime import date

from ..banco import Banco

log = logging.getLogger(__name__)


class Canal(ABC):
    nome: str

    @abstractmethod
    def enviar(self, editais: list[dict]) -> bool:
        """Envia o aviso. Devolve False se não havia destinatário; falha levanta exceção."""


def notificar(banco: Banco, canais: list[Canal], hoje: date) -> dict[str, int]:
    """Avisa os editais ainda não notificados. Um canal que falha não afeta os outros."""
    enviados: dict[str, int] = {}
    for canal in canais:
        pendentes = banco.pendentes_de_notificacao(canal.nome, hoje)
        if not pendentes:
            continue
        try:
            if canal.enviar(pendentes):
                banco.marcar_notificados(canal.nome, [e["id"] for e in pendentes])
                enviados[canal.nome] = len(pendentes)
        except Exception:  # será tentado de novo na próxima execução
            log.exception("Falha ao notificar pelo canal %s", canal.nome)
    return enviados


def canais_do_ambiente(banco: Banco, ambiente: Mapping[str, str]) -> list[Canal]:
    """Monta os canais cujas variáveis de ambiente estão completas."""
    from .apns import CanalAPNs
    from .email_smtp import CanalEmail

    canais: list[Canal] = []
    for classe in (CanalEmail, CanalAPNs):
        try:
            canal = classe.do_ambiente(banco, ambiente)
        except Exception:
            log.exception("Configuração inválida do canal %s", classe.nome)
            continue
        if canal:
            canais.append(canal)
    return canais
