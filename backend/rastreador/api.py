"""API HTTP. O contrato está em docs/api.md."""

from __future__ import annotations

import hmac
import logging
from collections.abc import Callable
from datetime import date, datetime, timezone
from typing import Literal

from fastapi import APIRouter, Depends, FastAPI, HTTPException, Path, Query, Request, Response
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel
from starlette.exceptions import HTTPException as StarletteHTTPException

from .banco import Banco, FiltrosEditais
from .modelos import agora_utc, formatar_instante, hoje_no_brasil

log = logging.getLogger(__name__)

TAMANHO_MINIMO_DO_TOKEN = 16
_LIMITE_DE_PAGINA = 1_000_000  # evita estourar o inteiro do SQLite no OFFSET

Status = Literal["aberto", "encerrado", "desconhecido"]
CampoDeData = Literal["publicado_em", "inscricao_inicio", "inscricao_fim", "coletado_em"]


class CargoSaida(BaseModel):
    nome: str
    vagas: int | None
    salario_centavos: int | None


class EditalSaida(BaseModel):
    id: int
    orgao: str
    numero: str | None
    titulo: str
    cargos: list[CargoSaida]
    vagas_total: int | None
    salario_min_centavos: int | None
    salario_max_centavos: int | None
    inscricao_inicio: str | None
    inscricao_fim: str | None
    status: Status
    link_oficial: str
    fonte: str
    publicado_em: str | None
    coletado_em: str
    criado_em: str
    atualizado_em: str
    novo: bool
    favorito: bool
    visto: bool


class Pagina(BaseModel):
    itens: list[EditalSaida]
    pagina: int
    por_pagina: int
    total: int


class PaginaDeNovos(Pagina):
    consultado_em: str


class Orgaos(BaseModel):
    itens: list[str]


class Dispositivo(BaseModel):
    ambiente: Literal["sandbox", "producao"]


class SaudeDaFonte(BaseModel):
    fonte: str
    ok: bool


class UltimaExecucao(BaseModel):
    terminada_em: str
    fontes: list[SaudeDaFonte]


class Saude(BaseModel):
    status: Literal["ok", "degradado"]
    ultima_execucao: UltimaExecucao | None


_CODIGOS = {
    401: ("token_invalido", "Token ausente ou inválido."),
    404: ("nao_encontrado", "Recurso não encontrado."),
    405: ("metodo_nao_permitido", "Método não permitido."),
    422: ("parametro_invalido", "Parâmetro inválido."),
    500: ("erro_interno", "Erro interno do servidor."),
}


def _erro(status: int, mensagem: str | None = None, cabecalhos=None) -> JSONResponse:
    codigo, padrao = _CODIGOS.get(status, ("erro", "Requisição não atendida."))
    return JSONResponse(
        {"erro": {"codigo": codigo, "mensagem": mensagem or padrao}},
        status_code=status,
        headers=cabecalhos,
    )


def criar_app(
    banco: Banco, token: str, hoje: Callable[[], date] = hoje_no_brasil
) -> FastAPI:
    if len(token) < TAMANHO_MINIMO_DO_TOKEN:
        raise ValueError(
            f"RASTREADOR_API_TOKEN precisa ter ao menos {TAMANHO_MINIMO_DO_TOKEN} caracteres"
        )
    banco.inicializar()
    app = FastAPI(title="Rastreador de editais de TI", version="1")
    esquema = HTTPBearer(auto_error=False)

    def autenticar(
        credenciais: HTTPAuthorizationCredentials | None = Depends(esquema),
    ) -> None:
        recebido = credenciais.credentials if credenciais else ""
        if not hmac.compare_digest(recebido.encode(), token.encode()):
            raise HTTPException(401, headers={"WWW-Authenticate": "Bearer"})

    @app.exception_handler(StarletteHTTPException)
    async def tratar_http(_: Request, erro: StarletteHTTPException) -> JSONResponse:
        return _erro(erro.status_code, cabecalhos=erro.headers)

    @app.exception_handler(RequestValidationError)
    async def tratar_validacao(_: Request, erro: RequestValidationError) -> JSONResponse:
        campos = sorted({str(e["loc"][-1]) for e in erro.errors() if e.get("loc")})
        return _erro(422, f"Parâmetro inválido: {', '.join(campos)}.")

    @app.exception_handler(Exception)
    async def tratar_geral(_: Request, erro: Exception) -> JSONResponse:
        log.error("Erro não tratado", exc_info=erro)
        return _erro(500)

    @app.get("/api/health", response_model=Saude)
    def saude():
        ultima = banco.ultima_execucao()
        degradado = bool(ultima) and not all(f["ok"] for f in ultima["fontes"])
        return {"status": "degradado" if degradado else "ok", "ultima_execucao": ultima}

    protegido = APIRouter(prefix="/api", dependencies=[Depends(autenticar)])

    def pagina_de(filtros: FiltrosEditais, pagina: int, por_pagina: int) -> dict:
        itens, total = banco.listar(filtros, hoje(), pagina, por_pagina)
        return {"itens": itens, "pagina": pagina, "por_pagina": por_pagina, "total": total}

    @protegido.get("/editais", response_model=Pagina)
    def listar(
        status: Status | None = None,
        orgao: str | None = Query(None, max_length=200),
        q: str | None = Query(None, max_length=200),
        data_campo: CampoDeData = "publicado_em",
        data_de: date | None = None,
        data_ate: date | None = None,
        favorito: bool | None = None,
        visto: bool | None = None,
        pagina: int = Query(1, ge=1, le=_LIMITE_DE_PAGINA),
        por_pagina: int = Query(20, ge=1, le=100),
    ):
        filtros = FiltrosEditais(
            status, orgao, q, data_campo, data_de, data_ate, favorito, visto
        )
        return pagina_de(filtros, pagina, por_pagina)

    # Precisa vir antes de /editais/{edital_id}.
    @protegido.get("/editais/novos", response_model=PaginaDeNovos)
    def novos(
        desde: datetime,
        pagina: int = Query(1, ge=1, le=_LIMITE_DE_PAGINA),
        por_pagina: int = Query(20, ge=1, le=100),
    ):
        if desde.tzinfo is None:
            desde = desde.replace(tzinfo=timezone.utc)
        consultado_em = formatar_instante(agora_utc())
        filtros = FiltrosEditais(criado_desde=formatar_instante(desde))
        return {**pagina_de(filtros, pagina, por_pagina), "consultado_em": consultado_em}

    def obter_ou_404(edital_id: int) -> dict:
        edital = banco.obter(edital_id, hoje())
        if edital is None:
            raise HTTPException(404)
        return edital

    id_valido = Path(ge=1, le=2**62)

    @protegido.get("/editais/{edital_id}", response_model=EditalSaida)
    def detalhe(edital_id: int = id_valido):
        return obter_ou_404(edital_id)

    def marcar(edital_id: int, campo: str, valor: bool) -> dict:
        if not banco.marcar(edital_id, campo, valor):
            raise HTTPException(404)
        return obter_ou_404(edital_id)

    @protegido.post("/editais/{edital_id}/favorito", response_model=EditalSaida)
    def favoritar(edital_id: int = id_valido):
        return marcar(edital_id, "favorito", True)

    @protegido.delete("/editais/{edital_id}/favorito", response_model=EditalSaida)
    def desfavoritar(edital_id: int = id_valido):
        return marcar(edital_id, "favorito", False)

    @protegido.post("/editais/{edital_id}/visto", response_model=EditalSaida)
    def marcar_visto(edital_id: int = id_valido):
        return marcar(edital_id, "visto", True)

    @protegido.delete("/editais/{edital_id}/visto", response_model=EditalSaida)
    def desmarcar_visto(edital_id: int = id_valido):
        return marcar(edital_id, "visto", False)

    @protegido.get("/orgaos", response_model=Orgaos)
    def orgaos():
        return {"itens": banco.orgaos()}

    token_apns = Path(pattern=r"^[0-9a-fA-F]{32,200}$")

    @protegido.put("/dispositivos/{token_dispositivo}", status_code=204)
    def registrar(dispositivo: Dispositivo, token_dispositivo: str = token_apns):
        banco.registrar_dispositivo(token_dispositivo, dispositivo.ambiente)
        return Response(status_code=204)

    @protegido.delete("/dispositivos/{token_dispositivo}", status_code=204)
    def remover(token_dispositivo: str = token_apns):
        banco.remover_dispositivo(token_dispositivo)
        return Response(status_code=204)

    app.include_router(protegido)
    return app
