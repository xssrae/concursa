"""Extração de datas, salários, vagas, número e cargos de texto livre.

As regras são conservadoras: na dúvida, o campo fica vazio.
"""

from __future__ import annotations

import re
from datetime import date

from .modelos import Cargo
from .texto import normalizar

_MESES = {
    nome: numero
    for numero, nome in enumerate(
        (
            "janeiro", "fevereiro", "marco", "abril", "maio", "junho",
            "julho", "agosto", "setembro", "outubro", "novembro", "dezembro",
        ),
        start=1,
    )
}
_NOMES_MESES = "|".join(_MESES)

_DATA = re.compile(
    r"(?<![\d/.-])(?:"
    r"(?P<iso_a>\d{4})-(?P<iso_m>\d{2})-(?P<iso_d>\d{2})"
    r"|(?P<n_d>\d{1,2})(?P<sep>[/.-])(?P<n_m>\d{1,2})(?:(?P=sep)(?P<n_a>\d{4}|\d{2}))?"
    rf"|(?P<e_d>\d{{1,2}})\s?[o°]? de (?P<e_m>{_NOMES_MESES})(?: de (?P<e_a>\d{{4}}))?"
    r")(?![\d/-])"
)
# "de 10 a 20 de janeiro de 2027"
_DIAS_NO_MESMO_MES = re.compile(
    rf"\b(\d{{1,2}})\s?[o°]? (?:a|e|ate) (\d{{1,2}})\s?[o°]? de ({_NOMES_MESES}) de (\d{{4}})"
)


def _criar_data(ano: int, mes: int, dia: int) -> date | None:
    try:
        return date(ano, mes, dia)
    except ValueError:
        return None


def _partes(m: re.Match[str]) -> tuple[int | None, int, int]:
    """(ano ou None, mês, dia) de uma correspondência de _DATA."""
    if m["iso_a"]:
        return int(m["iso_a"]), int(m["iso_m"]), int(m["iso_d"])
    if m["n_d"]:
        ano = int(m["n_a"]) if m["n_a"] else None
        if ano is not None and ano < 100:
            ano += 2000
        return ano, int(m["n_m"]), int(m["n_d"])
    ano = int(m["e_a"]) if m["e_a"] else None
    return ano, _MESES[m["e_m"]], int(m["e_d"])


def parse_data(texto: str) -> date | None:
    """Primeira data completa (com ano) encontrada no texto."""
    for m in _DATA.finditer(normalizar(texto)):
        ano, mes, dia = _partes(m)
        if ano is not None and (data := _criar_data(ano, mes, dia)):
            return data
    return None


def _periodo_plausivel(inicio: date, fim: date) -> bool:
    return inicio <= fim and (fim - inicio).days <= 180


def _intervalo_no_trecho(trecho: str) -> tuple[date | None, date | None]:
    curto = _DIAS_NO_MESMO_MES.search(trecho)
    datas = list(_DATA.finditer(trecho))

    if curto and (not datas or curto.start() <= datas[0].start()):
        mes, ano = _MESES[curto[3]], int(curto[4])
        inicio = _criar_data(ano, mes, int(curto[1]))
        fim = _criar_data(ano, mes, int(curto[2]))
        if inicio and fim and _periodo_plausivel(inicio, fim):
            return inicio, fim

    if len(datas) >= 2:
        primeira, segunda = datas[0], datas[1]
        meio = trecho[primeira.end() : segunda.start()]
        ano_fim, mes_fim, dia_fim = _partes(segunda)
        if len(meio) <= 80 and ano_fim and re.search(r"(?:\b(?:a|ate|e|as)\b|-|–)", meio):
            ano_ini, mes_ini, dia_ini = _partes(primeira)
            fim = _criar_data(ano_fim, mes_fim, dia_fim)
            inicio = _criar_data(ano_ini or ano_fim, mes_ini, dia_ini)
            if inicio and fim and ano_ini is None and inicio > fim:
                inicio = _criar_data(ano_fim - 1, mes_ini, dia_ini)
            if inicio and fim and _periodo_plausivel(inicio, fim):
                return inicio, fim

    if datas:
        antes = trecho[max(0, datas[0].start() - 25) : datas[0].start()]
        ano, mes, dia = _partes(datas[0])
        if ano and re.search(r"\bate\b", antes):
            return None, _criar_data(ano, mes, dia)
    return None, None


def extrair_periodo_inscricao(texto: str) -> tuple[date | None, date | None]:
    """Início e fim das inscrições, ignorando prazos de isenção de taxa."""
    norm = normalizar(texto)
    somente_fim: date | None = None
    for m in re.finditer(r"\binscri(?:cao|coes)\b", norm):
        antes = norm[max(0, m.start() - 60) : m.start()]
        depois = norm[m.end() : m.end() + 260]
        if "isenc" in antes or "isenc" in depois[:50]:
            continue
        inicio, fim = _intervalo_no_trecho(depois)
        if inicio and fim:
            return inicio, fim
        somente_fim = somente_fim or fim
    return None, somente_fim


_DINHEIRO = re.compile(r"r\$\s?(\d{1,3}(?:\.\d{3})+|\d+)(?:,(\d{1,2}))?(\s?mil\b)?")


def _centavos(m: re.Match[str]) -> int:
    reais = int(m[1].replace(".", ""))
    centavos = int((m[2] or "0").ljust(2, "0"))
    valor = reais * 100 + centavos
    return valor * 1000 if m[3] else valor


def parse_salario(texto: str) -> int | None:
    """Primeiro valor em reais do texto, em centavos."""
    m = _DINHEIRO.search(normalizar(texto))
    return _centavos(m) if m else None


_PALAVRA_DE_SALARIO = re.compile(r"remunera|vencimento|salario|subsidio")
_PALAVRA_DE_OUTRO_VALOR = re.compile(r"\btaxa\b|inscri|auxilio|multa|diaria|beneficio")


def extrair_salarios(texto: str) -> tuple[int | None, int | None]:
    """Menor e maior remuneração citadas. Taxas e auxílios são ignorados."""
    norm = normalizar(texto)
    valores: list[int] = []
    anterior_era_salario = False
    fim_anterior = 0
    for m in _DINHEIRO.finditer(norm):
        antes = norm[max(fim_anterior, m.start() - 150) : m.start()]
        salario = max((x.end() for x in _PALAVRA_DE_SALARIO.finditer(antes)), default=-1)
        outro = max((x.end() for x in _PALAVRA_DE_OUTRO_VALOR.finditer(antes)), default=-1)
        if salario == -1 and outro == -1:
            # "remuneração de R$ 5.000,00 a R$ 9.000,00": o segundo valor herda o contexto.
            eh_salario = anterior_era_salario and len(antes) <= 40
        else:
            eh_salario = salario > outro
        anterior_era_salario = eh_salario
        fim_anterior = m.end()
        valor = _centavos(m)
        if eh_salario and valor >= 100_000:  # descarta valores abaixo de R$ 1.000
            valores.append(valor)
    return (min(valores), max(valores)) if valores else (None, None)


_EXTENSO = r"(?:\s?\([^)]{0,40}\))?"
_TOTAL_DE_VAGAS = re.compile(rf"total de (\d{{1,5}}){_EXTENSO} vagas?\b")
_N_VAGAS = re.compile(rf"(?<![\d.,/])(\d{{1,5}}){_EXTENSO} vagas?\b")


def extrair_vagas(texto: str) -> int | None:
    """Total de vagas, apenas quando o texto não deixa dúvida."""
    norm = normalizar(texto)
    if total := _TOTAL_DE_VAGAS.search(norm):
        return int(total[1])
    citadas = {int(m[1]) for m in _N_VAGAS.finditer(norm)}
    return citadas.pop() if len(citadas) == 1 else None


_NUMERO_DE_EDITAL = re.compile(
    r"\bedital\b[^.;:\n]{0,40}?\bn(?:o|°|\.o?|um\.)?\s?(\d{1,5})\b"
    r"(?:\s?/\s?(\d{4})"
    rf"|[^;:\n]{{0,60}}?\bde \d{{1,2}}\s?[o°]? de (?:{_NOMES_MESES}) de (\d{{4}}))?"
)


def extrair_numeros_de_edital(texto: str, ano_padrao: int | None = None) -> list[str]:
    """Todos os números de edital citados, no formato "numero/ano", sem repetição."""
    numeros: list[str] = []
    for m in _NUMERO_DE_EDITAL.finditer(normalizar(texto)):
        ano = m[2] or m[3] or (str(ano_padrao) if ano_padrao else None)
        if ano:
            numero = f"{int(m[1])}/{ano}"
            if numero not in numeros:
                numeros.append(numero)
    return numeros


_CARGO_NA_FRASE = re.compile(
    r"\b(?:cargo|emprego)s?(?: público)?s? de\s+"
    r"([A-ZÀ-Ú][\wÀ-ÿ]+(?:[ \-–/]+(?:(?:de|da|do|em|e)\s+)?[A-ZÀ-Ú][\wÀ-ÿ]*){0,8})"
)
_INICIO_DE_CARGO = re.compile(
    r"^(?:analista|tecnico|programador|desenvolvedor|professor|engenheiro|especialista|"
    r"cientista|administrador|assistente|auditor|perito|consultor)\b"
)


def extrair_cargos(texto: str) -> list[Cargo]:
    """Nomes de cargo citados em frases ("cargo de X") ou em linhas curtas (tabelas)."""
    nomes: dict[str, str] = {}

    def registrar(nome: str) -> None:
        nome = " ".join(nome.split()).strip(" -–/:;.,")
        if 5 <= len(nome) <= 120:
            nomes.setdefault(normalizar(nome), nome)

    for m in _CARGO_NA_FRASE.finditer(texto):
        registrar(m[1])
    for linha in texto.splitlines():
        linha = linha.strip()
        if len(linha) <= 100 and _INICIO_DE_CARGO.match(normalizar(linha)):
            registrar(linha)
    return [Cargo(nome) for nome in list(nomes.values())[:40]]
