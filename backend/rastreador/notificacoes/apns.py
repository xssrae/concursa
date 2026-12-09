"""Push APNs com autenticação por token (chave .p8)."""

from __future__ import annotations

import logging
import time
from collections.abc import Mapping
from pathlib import Path

import httpx
import jwt

from ..banco import Banco
from . import Canal

log = logging.getLogger(__name__)

_SERVIDORES = {
    "producao": "https://api.push.apple.com",
    "sandbox": "https://api.sandbox.push.apple.com",
}


def montar_payload(editais: list[dict]) -> dict:
    """Formato definido em docs/api.md."""
    if len(editais) == 1:
        alerta = {"title": "Novo edital de TI", "body": editais[0]["orgao"]}
        return {"aps": {"alert": alerta, "sound": "default"}, "edital_id": editais[0]["id"]}
    alerta = {"title": "Novos editais de TI", "body": f"{len(editais)} editais novos"}
    return {"aps": {"alert": alerta, "sound": "default"}}


class CanalAPNs(Canal):
    nome = "apns"

    def __init__(
        self,
        banco: Banco,
        chave_privada: str,
        key_id: str,
        team_id: str,
        bundle_id: str,
        cliente: httpx.Client | None = None,
    ) -> None:
        self.banco = banco
        self.chave_privada = chave_privada
        self.key_id, self.team_id, self.bundle_id = key_id, team_id, bundle_id
        self._cliente = cliente

    @classmethod
    def do_ambiente(cls, banco: Banco, ambiente: Mapping[str, str]) -> CanalAPNs | None:
        nomes = ("APNS_ARQUIVO_CHAVE", "APNS_KEY_ID", "APNS_TEAM_ID", "APNS_BUNDLE_ID")
        valores = [ambiente.get(n) for n in nomes]
        if not all(valores):
            return None
        arquivo, key_id, team_id, bundle_id = valores
        chave = Path(arquivo).read_text(encoding="utf-8")
        return cls(banco, chave, key_id, team_id, bundle_id)

    def _jwt(self) -> str:
        return jwt.encode(
            {"iss": self.team_id, "iat": int(time.time())},
            self.chave_privada,
            algorithm="ES256",
            headers={"kid": self.key_id},
        )

    def enviar(self, editais: list[dict]) -> bool:
        dispositivos = self.banco.dispositivos()
        if not dispositivos:
            return False
        payload = montar_payload(editais)
        cabecalhos = {
            "authorization": f"bearer {self._jwt()}",
            "apns-topic": self.bundle_id,
            "apns-push-type": "alert",
            "apns-priority": "10",
        }
        cliente = self._cliente or httpx.Client(http2=True, timeout=30)
        entregues, falhas = 0, []
        try:
            for token, ambiente in dispositivos:
                try:
                    resposta = cliente.post(
                        f"{_SERVIDORES[ambiente]}/3/device/{token}",
                        json=payload,
                        headers=cabecalhos,
                    )
                except httpx.HTTPError as erro:
                    falhas.append(type(erro).__name__)
                    continue
                if resposta.status_code == 200:
                    entregues += 1
                    continue
                motivo = _motivo(resposta)
                if resposta.status_code == 410 or motivo == "BadDeviceToken":
                    log.info("Removendo dispositivo inválido (%s)", motivo or "410")
                    self.banco.remover_dispositivo(token)
                else:
                    falhas.append(f"{resposta.status_code} {motivo}")
        finally:
            if self._cliente is None:
                cliente.close()
        if falhas and not entregues:
            raise RuntimeError(f"APNs recusou todos os envios: {', '.join(falhas)}")
        return entregues > 0


def _motivo(resposta: httpx.Response) -> str:
    try:
        return resposta.json().get("reason", "")
    except ValueError:
        return ""
