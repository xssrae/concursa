from datetime import date

import pytest

from rastreador.extracao import (
    extrair_cargos,
    extrair_numeros_de_edital,
    extrair_periodo_inscricao,
    extrair_salarios,
    extrair_vagas,
    parse_data,
    parse_salario,
)


@pytest.mark.parametrize(
    "texto, esperado",
    [
        ("10/12/2026", date(2026, 12, 10)),
        ("10.12.2026", date(2026, 12, 10)),
        ("2026-12-10", date(2026, 12, 10)),
        ("10 de dezembro de 2026", date(2026, 12, 10)),
        ("1º de março de 2027", date(2027, 3, 1)),
        ("publicado em 5/1/27", date(2027, 1, 5)),
        ("31/02/2026", None),
        ("sem data", None),
    ],
)
def test_parse_data(texto, esperado):
    assert parse_data(texto) == esperado


@pytest.mark.parametrize(
    "texto, inicio, fim",
    [
        (
            "Inscrições de 10/12/2026 a 10/01/2027.",
            date(2026, 12, 10),
            date(2027, 1, 10),
        ),
        (
            "As inscrições poderão ser feitas das 10h do dia 15 de dezembro às 18h do dia "
            "5 de janeiro de 2027.",
            date(2026, 12, 15),
            date(2027, 1, 5),
        ),
        ("Inscrições: de 4 a 20 de janeiro de 2027.", date(2027, 1, 4), date(2027, 1, 20)),
        ("Inscrições abertas até o dia 30/01/2027.", None, date(2027, 1, 30)),
        ("A isenção da taxa de inscrição vai de 1/12/2026 a 3/12/2026.", None, None),
        ("As provas serão em 10/03/2027.", None, None),
    ],
)
def test_periodo_de_inscricao(texto, inicio, fim):
    assert extrair_periodo_inscricao(texto) == (inicio, fim)


@pytest.mark.parametrize(
    "texto, centavos",
    [
        ("R$ 12.500,00", 1_250_000),
        ("R$12.500", 1_250_000),
        ("R$ 4.556,9", 455_690),
        ("R$ 12,5 mil", 1_250_000),
        ("a combinar", None),
    ],
)
def test_parse_salario(texto, centavos):
    assert parse_salario(texto) == centavos


def test_salarios_ignoram_taxa_e_auxilio():
    texto = (
        "Remuneração: R$ 5.000,00 a R$ 9.000,00. Auxílio-alimentação de R$ 1.800,00. "
        "Taxa de inscrição: R$ 120,00."
    )
    assert extrair_salarios(texto) == (500_000, 900_000)
    assert extrair_salarios("Taxa de inscrição: R$ 1.200,00") == (None, None)


def test_vagas_somente_sem_ambiguidade():
    assert extrair_vagas("provimento de 5 (cinco) vagas") == 5
    assert extrair_vagas("total de 40 vagas, sendo 8 vagas reservadas") == 40
    assert extrair_vagas("2 vagas para A e 3 vagas para B") is None


@pytest.mark.parametrize(
    "texto, numero",
    [
        ("EDITAL Nº 1/2026", "1/2026"),
        ("EDITAL N° 025/2026-PROGEP", "25/2026"),
        ("EDITAL Nº 1, DE 7 DE DEZEMBRO DE 2026", "1/2026"),
        ("EDITAL Nº 3 - TJDFT, DE 10 DE MARÇO DE 2027", "3/2027"),
    ],
)
def test_numero_do_edital(texto, numero):
    assert extrair_numeros_de_edital(texto) == [numero]


def test_numero_sem_ano_usa_o_padrao():
    assert extrair_numeros_de_edital("Edital nº 7", ano_padrao=2026) == ["7/2026"]


def test_cargos_de_frase_e_de_tabela():
    texto = "Vagas para o cargo de Analista de Sistemas.\nTécnico de Laboratório\n3"
    nomes = [c.nome for c in extrair_cargos(texto)]
    assert nomes == ["Analista de Sistemas", "Técnico de Laboratório"]
