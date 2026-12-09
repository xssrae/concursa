"""Coletor genérico de listagens HTML, configurado só pelo sources.yaml."""

from __future__ import annotations

import logging
import re
from collections.abc import Iterator
from urllib.parse import urldefrag, urljoin

from bs4 import BeautifulSoup, Tag

from ..extracao import (
    extrair_cargos,
    extrair_periodo_inscricao,
    extrair_salarios,
    extrair_vagas,
)
from ..modelos import EditalColetado, hoje_no_brasil
from ..texto import normalizar
from .base import Coletor
from .http import ErroDeColeta

log = logging.getLogger(__name__)

_DOCUMENTOS = (".pdf", ".doc", ".docx", ".odt", ".zip", ".xls", ".xlsx")


def _texto(elemento: Tag) -> str:
    return " ".join(elemento.get_text(" ").split())


class ColetorListaHtml(Coletor):
    def coletar(self) -> Iterator[EditalColetado]:
        url = self.opcoes.get("url")
        orgao = self.opcoes.get("orgao")
        seletores = self.opcoes.get("seletores") or {}
        if not url or not orgao or not seletores.get("item"):
            raise ErroDeColeta("a fonte precisa de 'url', 'orgao' e 'seletores.item'")

        resposta = self.cliente.get(url)
        if resposta.status_code != 200:
            raise ErroDeColeta(f"{url}: HTTP {resposta.status_code}")
        sopa = BeautifulSoup(resposta.text, "html.parser")
        elementos = sopa.select(seletores["item"])
        if not elementos:
            raise ErroDeColeta("o seletor 'item' não encontrou nada; a página mudou?")

        vistos: set[str] = set()
        for elemento in elementos:
            item = self._converter(elemento, url, orgao, seletores)
            if item and item.link_oficial not in vistos:
                vistos.add(item.link_oficial)
                yield item

    def _converter(
        self, elemento: Tag, base: str, orgao: str, seletores: dict
    ) -> EditalColetado | None:
        ancora = (
            elemento
            if elemento.name == "a"
            else elemento.select_one(seletores.get("link") or "a[href]")
        )
        if ancora is None or not ancora.get("href"):
            return None
        link = urldefrag(urljoin(base, ancora["href"].strip()))[0]
        if not link.startswith(("https://", "http://")):
            return None
        if (incluir := self.opcoes.get("url_incluir")) and not re.search(incluir, link):
            return None

        alvo = elemento.select_one(seletores["titulo"]) if seletores.get("titulo") else elemento
        titulo = _texto(alvo).strip(" -–;:") if alvo else ""
        if not titulo:
            return None
        if (ignorar := self.opcoes.get("ignorar_titulos")) and re.search(
            ignorar, normalizar(titulo)
        ):
            return None

        numero, ano = self._numero(titulo)
        idade_maxima = self.opcoes.get("max_idade_anos")
        if idade_maxima is not None and ano and ano < hoje_no_brasil().year - int(idade_maxima):
            return None

        texto = _texto(elemento)
        if self.opcoes.get("seguir_detalhe"):
            detalhe = self._detalhe(link, seletores.get("detalhe"))
            texto = f"{texto}\n{detalhe}"

        item = EditalColetado(
            orgao=orgao,
            titulo=titulo,
            link_oficial=link,
            fonte=self.nome,
            texto=texto,
            numero=numero,
            filtrar=bool(self.opcoes.get("filtrar_ti", True)),
        )
        item.inscricao_inicio, item.inscricao_fim = extrair_periodo_inscricao(texto)
        item.salario_min_centavos, item.salario_max_centavos = extrair_salarios(texto)
        item.vagas_total = extrair_vagas(texto)
        item.cargos = extrair_cargos(texto) if self.opcoes.get("seguir_detalhe") else []
        return item

    def _numero(self, titulo: str) -> tuple[str | None, int | None]:
        """Usa a regex 'numero' (grupos `numero` e, opcionalmente, `serie`)."""
        padrao = self.opcoes.get("numero")
        m = re.search(padrao, titulo, re.IGNORECASE) if padrao else None
        if not m:
            return None, None
        parte, _, ano = m["numero"].partition("/")
        numero = f"{int(parte)}/{ano}"
        serie = m.groupdict().get("serie")
        return (f"{serie.upper()}-{numero}" if serie else numero), int(ano)

    def _detalhe(self, link: str, seletor: str | None) -> str:
        """Texto da página de detalhe. Documentos (PDF, DOC) não são baixados."""
        if link.lower().split("?")[0].endswith(_DOCUMENTOS):
            return ""
        try:
            resposta = self.cliente.get(link)
        except ErroDeColeta as erro:
            log.warning("Detalhe ignorado: %s", erro)
            return ""
        tipo = resposta.headers.get("content-type", "")
        if resposta.status_code != 200 or "html" not in tipo:
            return ""
        sopa = BeautifulSoup(resposta.text, "html.parser")
        corpo = sopa.select_one(seletor) if seletor else sopa.find("main") or sopa.body
        return corpo.get_text("\n", strip=True) if corpo else ""
