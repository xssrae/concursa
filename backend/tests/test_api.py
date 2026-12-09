"""Autenticação e contrato da API (docs/api.md)."""

from __future__ import annotations

from datetime import date

import pytest
from conftest import HOJE, edital
from fastapi.testclient import TestClient

from rastreador.api import criar_app

TOKEN = "token-de-teste-com-32-caracteres"
AUTH = {"Authorization": f"Bearer {TOKEN}"}


@pytest.fixture
def api(banco) -> TestClient:
    execucao = banco.iniciar_execucao()
    banco.salvar(
        edital(publicado_em=date(2026, 12, 1), inscricao_fim=date(2027, 1, 10)), execucao
    )
    banco.salvar(
        edital(
            orgao="Tribunal Fictício",
            titulo="Edital nº 2/2026",
            numero="2/2026",
            link_oficial="https://exemplo.gov.br/2",
            publicado_em=date(2026, 11, 1),
            inscricao_fim=date(2026, 11, 20),
            cargos=[],
        ),
        execucao,
    )
    banco.terminar_execucao(execucao)
    return TestClient(criar_app(banco, TOKEN, hoje=lambda: HOJE))


ROTAS_PROTEGIDAS = [
    ("GET", "/api/editais"),
    ("GET", "/api/editais/1"),
    ("GET", "/api/editais/novos?desde=2026-01-01T00:00:00Z"),
    ("POST", "/api/editais/1/favorito"),
    ("DELETE", "/api/editais/1/favorito"),
    ("POST", "/api/editais/1/visto"),
    ("DELETE", "/api/editais/1/visto"),
    ("GET", "/api/orgaos"),
    ("PUT", f"/api/dispositivos/{'a' * 64}"),
    ("DELETE", f"/api/dispositivos/{'a' * 64}"),
]


@pytest.mark.parametrize("metodo, rota", ROTAS_PROTEGIDAS)
@pytest.mark.parametrize(
    "cabecalhos",
    [{}, {"Authorization": "Bearer errado"}, {"Authorization": f"Basic {TOKEN}"}],
)
def test_exige_token(api, metodo, rota, cabecalhos):
    resposta = api.request(metodo, rota, headers=cabecalhos)
    assert resposta.status_code == 401
    assert resposta.json()["erro"]["codigo"] == "token_invalido"


def test_nao_sobe_sem_token_forte(banco):
    for token in ("", "curto"):
        with pytest.raises(ValueError):
            criar_app(banco, token)


def test_health_e_documentacao_sao_publicos(api):
    corpo = api.get("/api/health").json()
    assert corpo["status"] == "ok"
    assert set(corpo["ultima_execucao"]) == {"terminada_em", "fontes"}
    assert api.get("/docs").status_code == 200


def test_listagem_tem_os_campos_do_contrato(api):
    corpo = api.get("/api/editais", headers=AUTH).json()
    assert (corpo["pagina"], corpo["por_pagina"], corpo["total"]) == (1, 20, 2)
    assert set(corpo["itens"][0]) == {
        "id", "orgao", "numero", "titulo", "cargos", "vagas_total", "salario_min_centavos",
        "salario_max_centavos", "inscricao_inicio", "inscricao_fim", "status",
        "link_oficial", "fonte", "publicado_em", "coletado_em", "criado_em",
        "atualizado_em", "novo", "favorito", "visto",
    }


@pytest.mark.parametrize(
    "consulta, numeros",
    [
        ("status=aberto", ["1/2026"]),
        ("status=encerrado", ["2/2026"]),
        ("orgao=tribunal ficticio", ["2/2026"]),
        ("q=informacao", ["1/2026"]),
        ("data_de=2026-12-01", ["1/2026"]),
        ("data_campo=inscricao_fim&data_ate=2026-12-31", ["2/2026"]),
        ("por_pagina=1&pagina=2", ["1/2026"]),
    ],
)
def test_filtros_e_paginacao(api, consulta, numeros):
    corpo = api.get(f"/api/editais?{consulta}", headers=AUTH).json()
    assert [e["numero"] for e in corpo["itens"]] == numeros


@pytest.mark.parametrize(
    "consulta", ["status=outro", "por_pagina=101", "pagina=0", "data_de=ontem", "data_campo=id"]
)
def test_parametro_invalido(api, consulta):
    resposta = api.get(f"/api/editais?{consulta}", headers=AUTH)
    assert resposta.status_code == 422
    assert resposta.json()["erro"]["codigo"] == "parametro_invalido"


def test_favorito_e_visto_sao_idempotentes(api):
    for _ in range(2):
        assert api.post("/api/editais/1/favorito", headers=AUTH).json()["favorito"] is True
    assert api.post("/api/editais/1/visto", headers=AUTH).json()["visto"] is True
    assert api.delete("/api/editais/1/favorito", headers=AUTH).json()["favorito"] is False
    filtrados = api.get("/api/editais?visto=true", headers=AUTH).json()
    assert [e["id"] for e in filtrados["itens"]] == [1]


@pytest.mark.parametrize("rota", ["/api/editais/999", "/api/nada"])
def test_nao_encontrado(api, rota):
    resposta = api.get(rota, headers=AUTH)
    assert resposta.status_code == 404
    assert resposta.json()["erro"]["codigo"] == "nao_encontrado"


def test_novos_desde(api):
    corpo = api.get("/api/editais/novos?desde=2000-01-01T00:00:00Z", headers=AUTH).json()
    assert corpo["total"] == 2 and corpo["consultado_em"].endswith("Z")
    futuro = api.get("/api/editais/novos?desde=2100-01-01T00:00:00Z", headers=AUTH).json()
    assert futuro["total"] == 0


def test_orgaos_e_dispositivos(api, banco):
    assert api.get("/api/orgaos", headers=AUTH).json()["itens"] == [
        "Órgão de Exemplo",
        "Tribunal Fictício",
    ]
    token = "AB" * 32
    resposta = api.put(f"/api/dispositivos/{token}", json={"ambiente": "sandbox"}, headers=AUTH)
    assert resposta.status_code == 204
    assert banco.dispositivos() == [(token.lower(), "sandbox")]
    assert api.delete(f"/api/dispositivos/{token}", headers=AUTH).status_code == 204
    assert banco.dispositivos() == []
    ruim = api.put("/api/dispositivos/xyz", json={"ambiente": "sandbox"}, headers=AUTH)
    assert ruim.status_code == 422
