import pytest


@pytest.mark.parametrize(
    "titulo",
    [
        "Analista de TECNOLOGIA DA INFORMACAO",
        "Técnico de Tecnologia da Informação",
        "Analista de TI",
        "Analista de T.I.",
        "Programadora de computadores",
        "Programador(a)",
        "Engenheiro(a) de Software",
        "Desenvolvedores de sistemas",
        "DBA Pleno",
        "Segurança da Informação",
        "Analista - Redes",
        "Infraestrutura de TI",
    ],
)
def test_reconhece_cargos_de_ti(filtro, titulo):
    assert filtro.casar(titulo)


@pytest.mark.parametrize(
    "titulo",
    [
        "Professor da rede de ensino",
        "Assistente de redes sociais",
        "Analista Administrativo",
        "Motorista",
        "Tia Maria Antiga",  # "ti" só como palavra inteira
        "Engenheiro do Ministério da Infraestrutura",
    ],
)
def test_ignora_o_que_nao_e_ti(filtro, titulo):
    assert filtro.casar(titulo) == []


def test_palavra_ambigua_no_corpo_exige_contexto_de_cargo(filtro):
    assert filtro.casar("Edital 1", texto="A prova avalia a infraestrutura urbana.") == []
    assert filtro.casar("Edital 1", texto="Cargo: Analista, área Infraestrutura e Redes")


def test_palavra_forte_vale_em_qualquer_parte_do_texto(filtro):
    assert filtro.casar("Edital 1", texto="Há vagas em segurança da informação.")
