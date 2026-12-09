"""Deduplicação, detecção de novos e status."""

from datetime import date, timedelta

from conftest import HOJE, edital

from rastreador.banco import FiltrosEditais
from rastreador.modelos import calcular_status


def _listar(banco, **filtros):
    return banco.listar(FiltrosEditais(**filtros), HOJE)


def test_deduplica_pelo_link(banco):
    execucao = banco.iniciar_execucao()
    novo, primeiro = banco.salvar(edital(numero=None), execucao)
    repetido, segundo = banco.salvar(edital(numero=None, orgao="Outro nome"), execucao)
    assert (novo, repetido, primeiro) == (True, False, segundo)


def test_deduplica_por_orgao_e_numero_sem_acento(banco):
    execucao = banco.iniciar_execucao()
    banco.salvar(edital(), execucao)
    novo, _ = banco.salvar(
        edital(orgao="ORGAO DE EXEMPLO", link_oficial="https://outro.gov.br/x", fonte="outra"),
        execucao,
    )
    assert not novo
    assert _listar(banco)[1] == 1


def test_link_de_pagina_compartilhada_nao_deduplica(banco):
    execucao = banco.iniciar_execucao()
    comum = {"link_oficial": "https://in.gov.br/pagina/42", "link_exclusivo": False}
    banco.salvar(edital(numero="1/2026", id_na_fonte="a", **comum), execucao)
    novo, _ = banco.salvar(edital(numero="2/2026", id_na_fonte="b", **comum), execucao)
    assert novo


def test_novo_vale_so_para_a_ultima_execucao_concluida(banco):
    primeira = banco.iniciar_execucao()
    banco.salvar(edital(), primeira)
    banco.terminar_execucao(primeira)
    assert _listar(banco)[0][0]["novo"]

    segunda = banco.iniciar_execucao()
    banco.salvar(edital(), segunda)
    banco.salvar(edital(numero="2/2026", link_oficial="https://exemplo.gov.br/2"), segunda)
    banco.terminar_execucao(segunda)

    por_numero = {e["numero"]: e["novo"] for e in _listar(banco)[0]}
    assert por_numero == {"1/2026": False, "2/2026": True}


def test_ato_imutavel_so_preenche_lacunas(banco):
    execucao = banco.iniciar_execucao()
    _, ident = banco.salvar(edital(imutavel=True, inscricao_fim=date(2027, 1, 12)), execucao)
    alteracao = edital(numeros_referidos=["1/2026"], inscricao_fim=date(2027, 1, 22))
    assert banco.aplicar_alteracao(alteracao) == ident
    banco.salvar(edital(imutavel=True, inscricao_fim=date(2027, 1, 12), vagas_total=5), execucao)

    atual = banco.obter(ident, HOJE)
    assert atual["inscricao_fim"] == "2027-01-22"  # a releitura não desfaz a retificação
    assert atual["vagas_total"] == 5


def test_pagina_mutavel_atualiza_o_prazo(banco):
    execucao = banco.iniciar_execucao()
    _, ident = banco.salvar(edital(inscricao_fim=date(2027, 1, 12)), execucao)
    banco.salvar(edital(inscricao_fim=date(2027, 1, 30)), execucao)
    assert banco.obter(ident, HOJE)["inscricao_fim"] == "2027-01-30"


def test_alteracao_sem_original_e_descartada(banco):
    assert banco.aplicar_alteracao(edital(numeros_referidos=["9/2026"])) is None
    assert _listar(banco)[1] == 0


def test_marcacoes_sobrevivem_a_nova_coleta(banco):
    execucao = banco.iniciar_execucao()
    _, ident = banco.salvar(edital(), execucao)
    banco.marcar(ident, "favorito", True)
    banco.salvar(edital(vagas_total=9), execucao)
    assert banco.obter(ident, HOJE)["favorito"]


def test_calculo_do_status():
    ontem, amanha = HOJE - timedelta(days=1), HOJE + timedelta(days=1)
    assert calcular_status(None, None, HOJE) == "desconhecido"
    assert calcular_status(None, ontem, HOJE) == "encerrado"
    assert calcular_status(None, HOJE, HOJE) == "aberto"
    assert calcular_status(ontem, amanha, HOJE) == "aberto"
    assert calcular_status(amanha, amanha, HOJE) == "desconhecido"


def test_filtro_por_status_concorda_com_o_calculo(banco):
    execucao = banco.iniciar_execucao()
    ontem, amanha = HOJE - timedelta(days=1), HOJE + timedelta(days=1)
    casos = [(None, None), (None, ontem), (None, HOJE), (ontem, amanha), (amanha, amanha)]
    for n, (inicio, fim) in enumerate(casos):
        banco.salvar(
            edital(
                numero=f"{n}/2026",
                link_oficial=f"https://exemplo.gov.br/{n}",
                inscricao_inicio=inicio,
                inscricao_fim=fim,
            ),
            execucao,
        )
    for status in ("aberto", "encerrado", "desconhecido"):
        itens, total = _listar(banco, status=status)
        assert total == len(itens) > 0
        assert {e["status"] for e in itens} == {status}


def test_busca_trata_curingas_como_texto(banco):
    banco.salvar(edital(), banco.iniciar_execucao())
    assert _listar(banco, q="%")[1] == 0
    assert _listar(banco, q="informacao orgao")[1] == 1
