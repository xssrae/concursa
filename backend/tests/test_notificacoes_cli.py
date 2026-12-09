"""Canais de aviso e linha de comando."""

from __future__ import annotations

import csv
import io

import httpx
import jwt
import pytest
from conftest import HOJE, edital
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec

from rastreador.cli import exportar_csv, main
from rastreador.notificacoes import Canal, notificar
from rastreador.notificacoes.apns import CanalAPNs
from rastreador.notificacoes.email_smtp import CanalEmail


class CanalFalso(Canal):
    def __init__(self, nome="falso", falhar=False):
        self.nome, self.falhar, self.enviados = nome, falhar, []

    def enviar(self, editais):
        if self.falhar:
            raise RuntimeError("indisponível")
        self.enviados.append([e["id"] for e in editais])
        return True


def test_avisa_cada_edital_uma_vez_e_tenta_de_novo_apos_falha(banco):
    banco.salvar(edital(), banco.iniciar_execucao())
    bom, ruim = CanalFalso("bom"), CanalFalso("ruim", falhar=True)
    notificar(banco, [ruim, bom], HOJE)
    notificar(banco, [ruim, bom], HOJE)
    assert bom.enviados == [[1]]
    ruim.falhar = False
    notificar(banco, [ruim], HOJE)
    assert ruim.enviados == [[1]]


def test_email_usa_tls_e_lista_o_link(banco):
    chamadas = []

    class Servidor:
        def __enter__(self):
            return self

        def __exit__(self, *_):
            return False

        def starttls(self, context):
            chamadas.append("starttls")

        def login(self, usuario, senha):
            chamadas.append("login")

        def send_message(self, mensagem):
            chamadas.append(mensagem)

    banco.salvar(edital(), banco.iniciar_execucao())
    canal = CanalEmail(
        "smtp.exemplo.com", 587, "de@exemplo.com", "para@exemplo.com", "u", "s",
        abrir=lambda host, porta: Servidor(),
    )
    notificar(banco, [canal], HOJE)
    assert chamadas[:2] == ["starttls", "login"]
    assert chamadas[2]["Subject"] == "1 novo edital de TI"
    assert "https://exemplo.gov.br/editais/1-2026" in chamadas[2].get_content()


def test_canais_incompletos_ficam_desligados(banco):
    assert CanalEmail.do_ambiente(banco, {"SMTP_HOST": "x"}) is None
    assert CanalAPNs.do_ambiente(banco, {"APNS_KEY_ID": "x"}) is None


@pytest.fixture
def chave_p8() -> str:
    return ec.generate_private_key(ec.SECP256R1()).private_bytes(
        serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8,
        serialization.NoEncryption(),
    ).decode()


def test_apns_envia_e_remove_dispositivo_invalido(banco, chave_p8):
    banco.salvar(edital(), banco.iniciar_execucao())
    banco.registrar_dispositivo("a" * 64, "sandbox")
    banco.registrar_dispositivo("b" * 64, "producao")
    pedidos = []

    def responder(pedido):
        pedidos.append(pedido)
        if pedido.url.path.endswith("b" * 64):
            return httpx.Response(410, json={"reason": "Unregistered"})
        return httpx.Response(200)

    canal = CanalAPNs(
        banco, chave_p8, "KEY123", "TEAM123", "br.exemplo.app",
        cliente=httpx.Client(transport=httpx.MockTransport(responder)),
    )
    assert notificar(banco, [canal], HOJE) == {"apns": 1}
    assert banco.dispositivos() == [("a" * 64, "sandbox")]

    primeiro = next(p for p in pedidos if p.url.path.endswith("a" * 64))
    assert primeiro.url.host == "api.sandbox.push.apple.com"
    assert primeiro.headers["apns-topic"] == "br.exemplo.app"
    token = primeiro.headers["authorization"].split()[1]
    assert jwt.get_unverified_header(token) == {"alg": "ES256", "kid": "KEY123", "typ": "JWT"}
    assert b'"edital_id":1' in primeiro.content.replace(b" ", b"")


def test_apns_sem_dispositivo_nao_marca_como_avisado(banco, chave_p8):
    banco.salvar(edital(), banco.iniciar_execucao())
    canal = CanalAPNs(banco, chave_p8, "K", "T", "b")
    assert notificar(banco, [canal], HOJE) == {}
    assert len(banco.pendentes_de_notificacao("apns", HOJE)) == 1


def test_export_csv_neutraliza_formulas(banco):
    banco.salvar(edital(titulo="=HYPERLINK(1)"), banco.iniciar_execucao())
    saida = io.StringIO()
    assert exportar_csv(banco, saida) == 1
    linha = next(csv.DictReader(io.StringIO(saida.getvalue())))
    assert linha["titulo"] == "'=HYPERLINK(1)"
    assert linha["salario_min"] == ""
    assert linha["cargos"] == "Analista de Tecnologia da Informação"


def test_cli_export_e_run_sem_contato(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    monkeypatch.setenv("RASTREADOR_DB", str(tmp_path / "x.db"))
    monkeypatch.delenv("RASTREADOR_CONTATO", raising=False)
    monkeypatch.delenv("RASTREADOR_API_TOKEN", raising=False)
    assert main(["export", "--format", "csv", "--saida", "saida.csv"]) == 0
    assert (tmp_path / "saida.csv").read_text(encoding="utf-8-sig").startswith("id,orgao")
    assert main(["run"]) == 2
    assert main(["serve"]) == 2
