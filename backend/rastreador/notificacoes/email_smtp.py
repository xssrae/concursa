"""Aviso por e-mail via SMTP com TLS."""

from __future__ import annotations

import smtplib
import ssl
from collections.abc import Callable, Mapping
from email.message import EmailMessage

from . import Canal


def _linha(edital: dict) -> str:
    prazo = edital["inscricao_fim"] or "não informado"
    return (
        f"{edital['orgao']}\n"
        f"  {edital['titulo']}\n"
        f"  Inscrições até: {prazo}\n"
        f"  {edital['link_oficial']}"
    )


class CanalEmail(Canal):
    nome = "email"

    def __init__(
        self,
        host: str,
        porta: int,
        remetente: str,
        destinatario: str,
        usuario: str | None = None,
        senha: str | None = None,
        seguranca: str = "starttls",
        abrir: Callable | None = None,
    ) -> None:
        if seguranca not in ("starttls", "ssl"):
            raise ValueError("SMTP_SEGURANCA deve ser 'starttls' ou 'ssl'")
        self.host, self.porta = host, porta
        self.remetente, self.destinatario = remetente, destinatario
        self.usuario, self.senha = usuario, senha
        self.seguranca = seguranca
        self._abrir = abrir

    @classmethod
    def do_ambiente(cls, banco, ambiente: Mapping[str, str]) -> CanalEmail | None:
        host = ambiente.get("SMTP_HOST")
        destinatario = ambiente.get("SMTP_DESTINATARIO")
        if not host or not destinatario:
            return None
        usuario = ambiente.get("SMTP_USUARIO") or None
        seguranca = ambiente.get("SMTP_SEGURANCA") or "starttls"
        return cls(
            host=host,
            porta=int(ambiente.get("SMTP_PORTA") or (465 if seguranca == "ssl" else 587)),
            remetente=ambiente.get("SMTP_REMETENTE") or usuario or destinatario,
            destinatario=destinatario,
            usuario=usuario,
            senha=ambiente.get("SMTP_SENHA") or None,
            seguranca=seguranca,
        )

    def montar(self, editais: list[dict]) -> EmailMessage:
        mensagem = EmailMessage()
        total = len(editais)
        mensagem["Subject"] = (
            "1 novo edital de TI" if total == 1 else f"{total} novos editais de TI"
        )
        mensagem["From"] = self.remetente
        mensagem["To"] = self.destinatario
        mensagem.set_content("\n\n".join(_linha(e) for e in editais))
        return mensagem

    def enviar(self, editais: list[dict]) -> bool:
        contexto = ssl.create_default_context()
        if self._abrir:
            servidor = self._abrir(self.host, self.porta)
        elif self.seguranca == "ssl":
            servidor = smtplib.SMTP_SSL(self.host, self.porta, timeout=30, context=contexto)
        else:
            servidor = smtplib.SMTP(self.host, self.porta, timeout=30)
        with servidor as smtp:
            if self.seguranca == "starttls":
                smtp.starttls(context=contexto)
            if self.usuario and self.senha:
                smtp.login(self.usuario, self.senha)
            smtp.send_message(self.montar(editais))
        return True
