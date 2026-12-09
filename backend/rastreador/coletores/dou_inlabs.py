"""Diário Oficial da União via INLABS (canal oficial de download em XML).

Fluxo de acordo com o script oficial: https://github.com/Imprensa-Nacional/inlabs
"""

from __future__ import annotations

import io
import logging
import re
import xml.etree.ElementTree as ET
import zipfile
from collections.abc import Iterator
from dataclasses import dataclass
from datetime import date, datetime, timedelta

from bs4 import BeautifulSoup

from ..extracao import (
    extrair_cargos,
    extrair_numeros_de_edital,
    extrair_periodo_inscricao,
    extrair_salarios,
    extrair_vagas,
)
from ..modelos import ABERTURA, ALTERACAO, EditalColetado, hoje_no_brasil
from ..texto import normalizar
from .base import Coletor
from .http import ErroDeColeta

log = logging.getLogger(__name__)

URL_LOGIN = "https://inlabs.in.gov.br/logar.php"
URL_DOWNLOAD = "https://inlabs.in.gov.br/index.php?p={data}&dl={data}-{secao}.zip"
COOKIE_DE_SESSAO = "inlabs_session_cookie"
_CABECALHO_DE_SCRIPT = {"origem": "736372697074"}  # como no script oficial

_MAX_POR_ARQUIVO = 20 * 1024 * 1024
_MAX_DESCOMPACTADO = 1024 * 1024 * 1024


@dataclass
class Ato:
    id: str
    categoria: str
    publicado_em: date | None
    link: str
    identifica: str
    cabecalho: str  # identifica, ementa, título e subtítulo
    texto: str


def _texto_de_html(html: str) -> str:
    sopa = BeautifulSoup(html or "", "html.parser")
    for bloco in sopa.find_all(["p", "br", "tr", "td", "th", "li", "div", "h1", "h2", "h3"]):
        bloco.append("\n")
    linhas = (" ".join(linha.split()) for linha in sopa.get_text().splitlines())
    return "\n".join(linha for linha in linhas if linha)


def _ordem_natural(nome: str) -> list:
    return [int(p) if p.isdigit() else p for p in re.split(r"(\d+)", nome)]


def _ler_artigo(conteudo: bytes) -> Ato | None:
    raiz = ET.fromstring(conteudo)
    artigo = raiz if raiz.tag.lower() == "article" else raiz.find(".//article")
    if artigo is None:
        return None
    # Nomes comparados sem caixa: o formato não tem documentação oficial.
    atributos = {k.lower(): v for k, v in artigo.attrib.items()}
    corpo: dict[str, str] = {}
    for filho in artigo:
        if filho.tag.lower() == "body":
            corpo = {c.tag.lower(): "".join(c.itertext()).strip() for c in filho}
    try:
        publicado = datetime.strptime(atributos.get("pubdate", ""), "%d/%m/%Y").date()
    except ValueError:
        publicado = None
    identifica = _texto_de_html(corpo.get("identifica", "")).replace("\n", " ")
    partes = [identifica] + [
        _texto_de_html(corpo.get(campo, "")) for campo in ("ementa", "titulo", "subtitulo")
    ]
    return Ato(
        id=atributos.get("idmateria") or atributos.get("id", ""),
        categoria=atributos.get("artcategory", ""),
        publicado_em=publicado,
        link=atributos.get("pdfpage", ""),
        identifica=identifica,
        cabecalho=" ".join(p for p in partes if p),
        texto=_texto_de_html(corpo.get("texto", "")),
    )


def ler_zip(conteudo: bytes) -> list[Ato]:
    """Lê os atos de um zip do INLABS, juntando as partes de um mesmo ato."""
    atos: dict[str, Ato] = {}
    with zipfile.ZipFile(io.BytesIO(conteudo)) as pacote:
        entradas = [i for i in pacote.infolist() if i.filename.lower().endswith(".xml")]
        if sum(i.file_size for i in entradas) > _MAX_DESCOMPACTADO:
            raise ErroDeColeta("zip do DOU grande demais; download descartado")
        for entrada in sorted(entradas, key=lambda i: _ordem_natural(i.filename)):
            if entrada.file_size > _MAX_POR_ARQUIVO:
                log.warning("Ignorando %s: grande demais", entrada.filename)
                continue
            try:
                ato = _ler_artigo(pacote.read(entrada))
            except ET.ParseError:
                log.warning("XML inválido: %s", entrada.filename)
                continue
            if ato is None or not ato.id:
                continue
            if anterior := atos.get(ato.id):
                anterior.texto = f"{anterior.texto}\n{ato.texto}"
                anterior.identifica = anterior.identifica or ato.identifica
                anterior.cabecalho = anterior.cabecalho or ato.cabecalho
            else:
                atos[ato.id] = ato
    return list(atos.values())


_UNIDADE_PRINCIPAL = re.compile(
    r"universidade|instituto|tribunal|camara|senado|agencia|empresa|fundacao|conselho|"
    r"procuradoria|defensoria|superintendencia|banco|companhia|centro|comando|hospital|"
    r"policia|ministerio|colegio"
)
_UNIDADE_INTERNA = re.compile(
    r"(?:pro-)?reitoria|diretoria|secretaria|coordena|departamento|divisao|gerencia|campus|"
    r"gabinete|subsecretaria|pro-"
)


def orgao_da_categoria(categoria: str, canonicos: list[str]) -> str:
    """Extrai o órgão de "Ministério X/Universidade Y/Pró-Reitoria Z"."""
    norm = normalizar(categoria)
    for nome in canonicos:
        if normalizar(nome) in norm:
            return nome
    segmentos = [s.strip() for s in categoria.split("/") if s.strip()]
    if not segmentos:
        return "Órgão não identificado"
    for segmento in reversed(segmentos):
        n = normalizar(segmento)
        if _UNIDADE_PRINCIPAL.search(n) and not _UNIDADE_INTERNA.match(n):
            return segmento
    return segmentos[-1]


_E_ALTERACAO = re.compile(r"\bretific|\bprorrog|\breabert|\breabre")
_NAO_E_ABERTURA = re.compile(
    r"resultado (?:final|preliminar|provisorio|do|da)|\bconvoca(?:r|cao|m)?\b|homologa|"
    r"\bnomea|gabarito|classificacao final|torna sem efeito|\banula|\brevoga|\bsuspen"
)


def classificar(ato: Ato, termos: list[str]) -> str | None:
    """"abertura", "alteracao" ou None (resultado, convocação ou outro assunto)."""
    completo = normalizar(f"{ato.cabecalho}\n{ato.texto}")
    if not any(normalizar(termo) in completo for termo in termos):
        return None
    inicio = normalizar(f"{ato.cabecalho} {ato.texto[:600]}")
    if _E_ALTERACAO.search(inicio):
        return ALTERACAO
    if _NAO_E_ABERTURA.search(inicio):
        return None
    if "inscric" in completo and re.search(r"\bvagas?\b", completo):
        return ABERTURA
    return None


def periodo_alterado(texto: str) -> tuple[date | None, date | None]:
    """Novo período de inscrição de uma retificação ou prorrogação, se houver."""
    norm = normalizar(texto)
    if "leia-se" in norm:
        for m in re.finditer("leia-se", norm):
            if "inscri" in norm[max(0, m.start() - 300) : m.end() + 80]:
                return extrair_periodo_inscricao(f"inscrições {norm[m.end():]}")
        return None, None
    if re.search(r"prorrog|reabr|reabert", norm):
        return extrair_periodo_inscricao(texto)
    return None, None


class ColetorDouInlabs(Coletor):
    def __init__(self, *args, hoje: date | None = None, **kwargs) -> None:
        super().__init__(*args, **kwargs)
        self.hoje = hoje or hoje_no_brasil()
        self.secoes = list(self.opcoes.get("secoes") or ["DO3"])
        self.dias = int(self.opcoes.get("dias") or 5)
        self.termos = list(self.opcoes.get("termos") or ["concurso público"])

    def _entrar(self) -> None:
        email = self.ambiente.get("INLABS_EMAIL")
        senha = self.ambiente.get("INLABS_SENHA")
        if not email or not senha:
            raise ErroDeColeta("defina INLABS_EMAIL e INLABS_SENHA")
        self.cliente.request(
            "POST",
            URL_LOGIN,
            data={"email": email, "password": senha},
            permitir_sem_robots=True,
        )
        if not self.cliente.cookies.get(COOKIE_DE_SESSAO):
            raise ErroDeColeta("o INLABS recusou o login; confira e-mail e senha")

    def coletar(self) -> Iterator[EditalColetado]:
        self._entrar()
        baixados = 0
        # Do mais antigo ao mais novo, para retificações virem depois da abertura.
        for atraso in range(self.dias - 1, -1, -1):
            dia = self.hoje - timedelta(days=atraso)
            for secao in self.secoes:
                url = URL_DOWNLOAD.format(data=dia.isoformat(), secao=secao)
                resposta = self.cliente.get(
                    url, headers=_CABECALHO_DE_SCRIPT, permitir_sem_robots=True
                )
                if resposta.status_code == 404:
                    continue  # sem edição (fim de semana, feriado ou ainda não publicada)
                if resposta.status_code != 200 or not resposta.content.startswith(b"PK"):
                    log.warning(
                        "%s %s: resposta inesperada (HTTP %d)", dia, secao, resposta.status_code
                    )
                    continue
                baixados += 1
                for ato in ler_zip(resposta.content):
                    if item := self._converter(ato, dia, secao):
                        yield item
        if not baixados:
            raise ErroDeColeta(f"nenhuma edição baixada nos últimos {self.dias} dias")

    def _converter(self, ato: Ato, dia: date, secao: str) -> EditalColetado | None:
        tipo = classificar(ato, self.termos)
        if tipo is None:
            return None
        publicado = ato.publicado_em or dia
        proprios = extrair_numeros_de_edital(ato.identifica, publicado.year)
        link = ato.link or (
            "https://www.in.gov.br/leiturajornal?"
            f"data={publicado:%d-%m-%Y}&secao={secao.lower()}"
        )
        item = EditalColetado(
            orgao=orgao_da_categoria(ato.categoria, self.orgaos),
            titulo=ato.identifica or "Edital de concurso público",
            link_oficial=link,
            fonte=self.nome,
            texto=ato.texto,
            numero=proprios[0] if proprios else None,
            id_na_fonte=ato.id,
            link_exclusivo=False,  # o link é da página do jornal, com vários atos
            imutavel=True,
            publicado_em=publicado,
            tipo=tipo,
        )
        if tipo == ALTERACAO:
            citados = extrair_numeros_de_edital(ato.texto, publicado.year)
            outros = [n for n in citados if n not in proprios]
            item.numeros_referidos = outros or proprios
            item.inscricao_inicio, item.inscricao_fim = periodo_alterado(ato.texto)
            return item
        item.inscricao_inicio, item.inscricao_fim = extrair_periodo_inscricao(ato.texto)
        item.salario_min_centavos, item.salario_max_centavos = extrair_salarios(ato.texto)
        item.vagas_total = extrair_vagas(ato.texto)
        item.cargos = extrair_cargos(ato.texto)
        return item
