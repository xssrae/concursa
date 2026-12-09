"""Cliente HTTP "educado": robots.txt, pausa entre requisições, timeout e retry."""

from __future__ import annotations

import logging
import random
import time
from collections.abc import Callable
from urllib.parse import urljoin, urlsplit

import httpx
from protego import Protego

log = logging.getLogger(__name__)

AGENTE = "RastreadorEditaisTI"
_MAX_REDIRECIONAMENTOS = 5
_ESPERA_MAXIMA = 60.0


class ErroDeColeta(Exception):
    """Falha esperada ao coletar de uma fonte."""


class RobotsBloqueado(ErroDeColeta):
    """O robots.txt proíbe o endereço, ou não pôde ser lido."""


_LIVRE = "livre"
_ILEGIVEL = "ilegivel"


class ClienteEducado:
    def __init__(
        self,
        contato: str,
        *,
        intervalo: tuple[float, float] = (2.0, 5.0),
        timeout: float = 30.0,
        tentativas: int = 4,
        transporte: httpx.BaseTransport | None = None,
        dormir: Callable[[float], None] = time.sleep,
        sortear: Callable[[float, float], float] = random.uniform,
        relogio: Callable[[], float] = time.monotonic,
    ) -> None:
        contato = contato.encode("ascii", "ignore").decode().strip()
        if not contato:
            raise ValueError("Informe um contato para o User-Agent")
        self.user_agent = f"{AGENTE}/0.1 (+{contato})"
        self.intervalo = intervalo
        self.tentativas = tentativas
        self._dormir, self._sortear, self._relogio = dormir, sortear, relogio
        self._http = httpx.Client(
            headers={"User-Agent": self.user_agent},
            timeout=timeout,
            follow_redirects=False,  # cada salto precisa passar pelo robots.txt
            transport=transporte,
        )
        self._robots: dict[str, Protego | str] = {}
        self._ultima: float | None = None

    def __enter__(self) -> ClienteEducado:
        return self

    def __exit__(self, *_: object) -> None:
        self._http.close()

    @property
    def cookies(self) -> httpx.Cookies:
        return self._http.cookies

    def _pausar(self, minimo: float) -> None:
        if self._ultima is not None:
            alvo = max(self._sortear(*self.intervalo), minimo)
            restante = alvo - (self._relogio() - self._ultima)
            if restante > 0:
                self._dormir(restante)

    def _enviar(self, metodo: str, url: str, *, atraso: float = 0.0, **opcoes) -> httpx.Response:
        """Uma requisição com retry e backoff exponencial para falhas temporárias."""
        motivo = ""
        for tentativa in range(1, self.tentativas + 1):
            self._pausar(atraso)
            espera = float(2**tentativa)
            try:
                resposta = self._http.request(metodo, url, **opcoes)
            except httpx.TransportError as erro:
                motivo = type(erro).__name__
            else:
                if resposta.status_code != 429 and resposta.status_code < 500:
                    return resposta
                motivo = f"HTTP {resposta.status_code}"
                pedido = resposta.headers.get("Retry-After", "")
                if pedido.isdigit():
                    espera = max(espera, float(pedido))
            finally:
                self._ultima = self._relogio()
            if tentativa < self.tentativas:
                log.warning("%s em %s; nova tentativa %d", motivo, url, tentativa + 1)
                self._dormir(min(espera, _ESPERA_MAXIMA))
        raise ErroDeColeta(f"{url}: {motivo} após {self.tentativas} tentativas")

    def _ler_robots(self, origem: str) -> Protego | str:
        url = f"{origem}/robots.txt"
        for _ in range(_MAX_REDIRECIONAMENTOS):
            resposta = self._enviar("GET", url)
            if not resposta.is_redirect:
                break
            url = urljoin(url, resposta.headers.get("location", ""))
        if resposta.status_code in (404, 410):
            return _LIVRE
        # Uma página HTML no lugar do robots.txt costuma ser bloqueio de firewall.
        if resposta.status_code == 200 and not resposta.text.lstrip().startswith("<"):
            return Protego.parse(resposta.text)
        return _ILEGIVEL

    def _conferir_robots(self, url: str, permitir_sem_robots: bool) -> float:
        """Levanta RobotsBloqueado ou devolve o Crawl-delay declarado."""
        partes = urlsplit(url)
        if partes.scheme not in ("http", "https") or not partes.netloc:
            raise ErroDeColeta(f"endereço inválido: {url}")
        origem = f"{partes.scheme}://{partes.netloc}"
        if origem not in self._robots:
            # Erro 5xx ou de rede propaga: sem robots.txt por falha, nada é coletado.
            self._robots[origem] = self._ler_robots(origem)
        regras = self._robots[origem]
        if regras == _LIVRE:
            return 0.0
        if regras == _ILEGIVEL:
            if permitir_sem_robots:
                return 0.0
            raise RobotsBloqueado(f"não foi possível ler {origem}/robots.txt")
        if not regras.can_fetch(url, AGENTE):
            raise RobotsBloqueado(f"robots.txt proíbe {url}")
        return float(regras.crawl_delay(AGENTE) or 0.0)

    def request(
        self, metodo: str, url: str, *, permitir_sem_robots: bool = False, **opcoes
    ) -> httpx.Response:
        """Requisição que respeita o robots.txt, inclusive em redirecionamentos.

        `permitir_sem_robots` vale só para canais oficiais de download: um robots.txt
        indisponível (4xx) é tratado como na RFC 9309. Um Disallow nunca é ignorado.
        """
        for _ in range(_MAX_REDIRECIONAMENTOS):
            atraso = self._conferir_robots(url, permitir_sem_robots)
            resposta = self._enviar(metodo, url, atraso=min(atraso, _ESPERA_MAXIMA), **opcoes)
            if not resposta.is_redirect:
                return resposta
            destino = urljoin(url, resposta.headers.get("location", ""))
            mesmo_host = urlsplit(destino).netloc == urlsplit(url).netloc
            if resposta.status_code in (301, 302, 303) or not mesmo_host:
                metodo = "GET"
                opcoes.pop("data", None)  # não reenvia credenciais a outro destino
            url = destino
        raise ErroDeColeta(f"redirecionamentos demais: {url}")

    def get(self, url: str, **opcoes) -> httpx.Response:
        return self.request("GET", url, **opcoes)
