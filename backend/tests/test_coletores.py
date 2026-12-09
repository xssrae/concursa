"""Coletores, cliente HTTP e tolerância a fonte indisponível, sempre com HTTP simulado."""

from __future__ import annotations

from datetime import date

import httpx
import pytest
from conftest import FIXTURES, HOJE, edital, zip_do_dou

from rastreador.banco import FiltrosEditais
from rastreador.coleta import executar_coleta
from rastreador.coletores import carregar_fontes
from rastreador.coletores.dou_inlabs import ColetorDouInlabs, orgao_da_categoria
from rastreador.coletores.http import ClienteEducado, ErroDeColeta, RobotsBloqueado
from rastreador.coletores.lista_html import ColetorListaHtml

CREDENCIAIS = {"INLABS_EMAIL": "teste@exemplo.com", "INLABS_SENHA": "senha-de-teste"}


def cliente_com(responder, **opcoes) -> tuple[ClienteEducado, list[float]]:
    pausas: list[float] = []
    cliente = ClienteEducado(
        "contato@exemplo.com",
        transporte=httpx.MockTransport(responder),
        dormir=pausas.append,
        sortear=lambda a, b: a,
        relogio=lambda: 0.0,
        **opcoes,
    )
    return cliente, pausas


def site(paginas: dict[str, httpx.Response], robots: httpx.Response | None = None):
    def responder(pedido: httpx.Request) -> httpx.Response:
        if pedido.url.path == "/robots.txt":
            return robots or httpx.Response(404)
        return paginas.get(pedido.url.path, httpx.Response(404))

    return responder


# ---------- cliente HTTP ----------


def test_respeita_robots_com_curinga():
    robots = httpx.Response(200, text="User-agent: *\nDisallow: /*.pdf\n")
    cliente, _ = cliente_com(site({}, robots))
    with pytest.raises(RobotsBloqueado):
        cliente.get("https://exemplo.gov.br/arquivos/edital.pdf")


@pytest.mark.parametrize(
    "robots", [httpx.Response(403), httpx.Response(200, text="<html>Request Rejected</html>")]
)
def test_robots_ilegivel_bloqueia_salvo_canal_oficial(robots):
    cliente, _ = cliente_com(site({"/a": httpx.Response(200, text="ok")}, robots))
    with pytest.raises(RobotsBloqueado):
        cliente.get("https://exemplo.gov.br/a")
    assert cliente.get("https://exemplo.gov.br/a", permitir_sem_robots=True).text == "ok"


def test_robots_com_erro_5xx_bloqueia_ate_canal_oficial():
    cliente, _ = cliente_com(site({}, httpx.Response(503)))
    with pytest.raises(ErroDeColeta):
        cliente.get("https://exemplo.gov.br/a", permitir_sem_robots=True)


def test_redirecionamento_tambem_passa_pelo_robots():
    robots = httpx.Response(200, text="User-agent: *\nDisallow: /privado\n")
    paginas = {"/a": httpx.Response(302, headers={"location": "/privado"})}
    cliente, _ = cliente_com(site(paginas, robots))
    with pytest.raises(RobotsBloqueado):
        cliente.get("https://exemplo.gov.br/a")


def test_retry_com_backoff_exponencial_e_user_agent():
    respostas = [httpx.Response(500), httpx.Response(503), httpx.Response(200, text="ok")]
    agentes: set[str] = set()

    def responder(pedido):
        agentes.add(pedido.headers["User-Agent"])
        if pedido.url.path == "/robots.txt":
            return httpx.Response(404)
        return respostas.pop(0)

    cliente, pausas = cliente_com(responder)
    assert cliente.get("https://exemplo.gov.br/a").text == "ok"
    assert 2.0 in pausas and 4.0 in pausas  # backoff
    assert agentes == {"RastreadorEditaisTI/0.1 (+contato@exemplo.com)"}


def test_pausa_entre_requisicoes():
    cliente, pausas = cliente_com(site({"/a": httpx.Response(200)}))
    cliente.get("https://exemplo.gov.br/a")
    assert pausas == [2.0]  # entre o robots.txt e a página


def test_desiste_depois_das_tentativas():
    def responder(pedido):
        raise httpx.ConnectTimeout("sem resposta", request=pedido)

    cliente, _ = cliente_com(responder, tentativas=3)
    with pytest.raises(ErroDeColeta, match="3 tentativas"):
        cliente.get("https://exemplo.gov.br/a")


# ---------- DOU ----------


def inlabs(pacote: bytes, dia: date = HOJE, login_ok: bool = True):
    def responder(pedido: httpx.Request) -> httpx.Response:
        if pedido.url.path == "/robots.txt":
            return httpx.Response(200, text="<html>Request Rejected</html>")
        if pedido.url.path == "/logar.php":
            cookie = {"set-cookie": "inlabs_session_cookie=abc; Path=/"} if login_ok else {}
            return httpx.Response(200, headers=cookie)
        if pedido.url.params.get("dl") == f"{dia.isoformat()}-DO3.zip":
            assert "inlabs_session_cookie=abc" in pedido.headers["cookie"]
            return httpx.Response(200, content=pacote)
        return httpx.Response(404)

    return responder


def coletor_dou(responder, ambiente=CREDENCIAIS) -> ColetorDouInlabs:
    cliente, _ = cliente_com(responder)
    return ColetorDouInlabs("dou", {}, cliente, ambiente, hoje=HOJE)


TODOS = ("530_20261208_1001.xml", "530_20261208_1002.xml", "530_20261208_1003.xml")


def test_dou_extrai_abertura_e_descarta_resultado():
    itens = list(coletor_dou(inlabs(zip_do_dou(*TODOS))).coletar())
    assert [i.tipo for i in itens] == ["abertura", "alteracao"]
    abertura = itens[0]
    assert abertura.orgao == "Universidade Federal de Exemplo"
    assert abertura.numero == "1/2026"
    assert abertura.publicado_em == date(2026, 12, 8)
    assert abertura.inscricao_inicio == date(2026, 12, 14)
    assert abertura.inscricao_fim == date(2027, 1, 12)
    assert abertura.salario_min_centavos == 455_692
    assert abertura.salario_max_centavos == 1_250_000
    assert abertura.vagas_total == 5
    assert "Analista de Tecnologia da Informação" in [c.nome for c in abertura.cargos]
    assert not abertura.link_exclusivo and abertura.imutavel
    assert itens[1].numeros_referidos == ["1/2026"]
    assert itens[1].inscricao_fim == date(2027, 1, 22)


def test_dou_ponta_a_ponta_aplica_a_retificacao_e_nao_repete(banco, filtro):
    fonte = [("dou", lambda: coletor_dou(inlabs(zip_do_dou(*TODOS))).coletar())]
    primeira = executar_coleta(banco, filtro, fonte)
    segunda = executar_coleta(banco, filtro, fonte)
    itens, total = banco.listar(FiltrosEditais(), HOJE)
    assert (primeira.novos, segunda.novos, total) == (1, 0, 1)
    assert itens[0]["inscricao_fim"] == "2027-01-22"


@pytest.mark.parametrize(
    "responder, ambiente, mensagem",
    [
        (inlabs(b"", login_ok=False), CREDENCIAIS, "recusou o login"),
        (inlabs(b""), {}, "INLABS_EMAIL"),
        (inlabs(b"", dia=date(2000, 1, 1)), CREDENCIAIS, "nenhuma edição"),
    ],
)
def test_dou_falhas_viram_erro_de_coleta(responder, ambiente, mensagem):
    with pytest.raises(ErroDeColeta, match=mensagem):
        list(coletor_dou(responder, ambiente).coletar())


def test_orgao_a_partir_da_categoria():
    canonicos = ["Câmara dos Deputados"]
    assert orgao_da_categoria("Poder Legislativo/Câmara dos Deputados/Diretoria", canonicos) == (
        "Câmara dos Deputados"
    )
    assert orgao_da_categoria("Ministério da Saúde/Secretaria Executiva", []) == (
        "Ministério da Saúde"
    )
    assert orgao_da_categoria("", []) == "Órgão não identificado"


# ---------- listagem HTML ----------

OPCOES_HTML = {
    "url": "https://exemplo.gov.br/concursos",
    "orgao": "Câmara dos Deputados",
    "seletores": {"item": "#content-core li a"},
    "numero": r"Edital\s+CD(?:/(?P<serie>\w+))?\s+(?P<numero>\d+/\d{4})",
    "ignorar_titulos": "resultado|retifica",
    "max_idade_anos": 1,
}


def coletor_html(opcoes=OPCOES_HTML, html: str | None = None) -> ColetorListaHtml:
    html = html or (FIXTURES / "listagem.html").read_text(encoding="utf-8")
    cliente, _ = cliente_com(site({"/concursos": httpx.Response(200, text=html)}))
    return ColetorListaHtml("camara", opcoes, cliente, {})


def test_lista_html_aplica_seletores_e_exclusoes():
    itens = list(coletor_html().coletar())
    assert [i.numero for i in itens] == ["1/2026", "PLF-1/2026"]
    assert itens[0].link_oficial == "https://exemplo.gov.br/editais/cd-1-2026"


def test_lista_html_seletor_quebrado_e_erro():
    with pytest.raises(ErroDeColeta, match="a página mudou"):
        list(coletor_html(html="<html><body>nada</body></html>").coletar())


# ---------- tolerância a falhas ----------


def test_fonte_indisponivel_nao_interrompe_as_demais(banco, filtro):
    def quebrada():
        raise ErroDeColeta("fora do ar")

    def quebra_no_meio():
        yield edital(numero="7/2026", link_oficial="https://exemplo.gov.br/7")
        raise RuntimeError("conexão caiu")

    fontes = [("a", quebrada), ("b", quebra_no_meio), ("c", lambda: [edital()])]
    resumo = executar_coleta(banco, filtro, fontes)

    assert [f.ok for f in resumo.fontes] == [False, False, True]
    assert banco.listar(FiltrosEditais(), HOJE)[1] == 2
    assert banco.ultima_execucao()["fontes"][0] == {"fonte": "a", "ok": False}


def test_filtro_de_ti_na_coleta(banco, filtro):
    sem_ti = edital(titulo="Edital", cargos=[], texto="Cargo de motorista")
    resumo = executar_coleta(banco, filtro, [("a", lambda: [sem_ti])])
    assert resumo.novos == 0


def test_sources_yaml_com_tipo_desconhecido_vira_falha_da_fonte(tmp_path, banco, filtro):
    arquivo = tmp_path / "sources.yaml"
    arquivo.write_text(
        "fontes:\n  - {nome: x, tipo: inexistente}\n  - {nome: y, ativa: false}\n",
        encoding="utf-8",
    )
    cliente, _ = cliente_com(site({}))
    fontes = carregar_fontes(arquivo, cliente, {})
    resumo = executar_coleta(banco, filtro, fontes)
    assert [(f.fonte, f.ok) for f in resumo.fontes] == [("x", False)]
