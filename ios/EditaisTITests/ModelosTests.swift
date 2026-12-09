import XCTest
@testable import EditaisTI

/// O JSON abaixo é o exemplo de docs/api.md.
let editalDoContrato = """
{
  "id": 42,
  "orgao": "Órgão de Exemplo",
  "numero": "1/2026",
  "titulo": "Edital nº 1/2026 - Abertura",
  "cargos": [
    { "nome": "Analista de Tecnologia da Informação", "vagas": 3, "salario_centavos": 1250000 }
  ],
  "vagas_total": 3,
  "salario_min_centavos": 1250000,
  "salario_max_centavos": 1250000,
  "inscricao_inicio": "2026-12-10",
  "inscricao_fim": "2027-01-10",
  "status": "desconhecido",
  "link_oficial": "https://exemplo.gov.br/editais/1-2026",
  "fonte": "dou",
  "publicado_em": "2026-12-08",
  "coletado_em": "2026-12-08T09:00:00Z",
  "criado_em": "2026-12-08T09:00:00Z",
  "atualizado_em": "2026-12-08T09:00:00Z",
  "novo": true,
  "favorito": false,
  "visto": false
}
"""

final class ModelosTests: XCTestCase {
    func testDecodificaOExemploDoContrato() throws {
        let edital = try JSONDecoder.contrato.decode(Edital.self, from: Data(editalDoContrato.utf8))

        XCTAssertEqual(edital.id, 42)
        XCTAssertEqual(edital.cargos.first?.salarioCentavos, 1_250_000)
        XCTAssertEqual(edital.salarioMinCentavos, 1_250_000)
        XCTAssertEqual(edital.inscricaoFim, Dia(ano: 2027, mes: 1, dia: 10))
        XCTAssertEqual(edital.status, .desconhecido)
        XCTAssertEqual(edital.url?.host(), "exemplo.gov.br")
        XCTAssertTrue(edital.novo)
    }

    func testAceitaCamposNulos() throws {
        let json = editalDoContrato
            .replacingOccurrences(of: "\"numero\": \"1/2026\"", with: "\"numero\": null")
            .replacingOccurrences(of: "\"inscricao_fim\": \"2027-01-10\"", with: "\"inscricao_fim\": null")
            .replacingOccurrences(of: "\"vagas_total\": 3", with: "\"vagas_total\": null")

        let edital = try JSONDecoder.contrato.decode(Edital.self, from: Data(json.utf8))

        XCTAssertNil(edital.numero)
        XCTAssertNil(edital.inscricaoFim)
        XCTAssertNil(edital.vagasTotal)
    }

    func testIdaEVoltaPeloCache() throws {
        let original = try JSONDecoder.contrato.decode(Edital.self, from: Data(editalDoContrato.utf8))
        let dados = try JSONEncoder.contrato.encode(original)
        XCTAssertEqual(try JSONDecoder.contrato.decode(Edital.self, from: dados), original)
    }

    func testDataInvalidaFalha() {
        XCTAssertNil(Dia(iso: "10/12/2026"))
        XCTAssertNil(Dia(iso: "2026-13-01"))
        XCTAssertEqual(Dia(iso: "2026-12-10")?.formatado, "10/12/2026")
    }

    func testStatusSegueARegraDoServidor() {
        let hoje = Dia(ano: 2026, mes: 12, dia: 8)
        let ontem = Dia(ano: 2026, mes: 12, dia: 7)
        let amanha = Dia(ano: 2026, mes: 12, dia: 9)

        XCTAssertEqual(Edital.exemplo().statusEm(hoje), .desconhecido)
        XCTAssertEqual(Edital.exemplo(fim: ontem).statusEm(hoje), .encerrado)
        XCTAssertEqual(Edital.exemplo(fim: hoje).statusEm(hoje), .aberto)
        XCTAssertEqual(Edital.exemplo(inicio: amanha, fim: amanha).statusEm(hoje), .desconhecido)
    }

    func testFiltrosViramParametrosDaAPI() {
        var filtros = FiltrosEditais()
        XCTAssertTrue(filtros.parametros.isEmpty)

        filtros.secao = .naoLidos
        filtros.status = .aberto
        filtros.texto = "  redes "
        filtros.campoDeData = .inscricaoFim
        filtros.dataAte = Dia(ano: 2027, mes: 1, dia: 31)

        let pares = filtros.parametros.map { "\($0.name)=\($0.value ?? "")" }
        XCTAssertEqual(
            pares,
            ["visto=false", "status=aberto", "q=redes", "data_campo=inscricao_fim", "data_ate=2027-01-31"])
    }

    func testSemanaVaiDeSegundaADomingo() {
        // 9/12/2026 é uma quarta-feira.
        let semana = Semana.dias(contendo: Dia(ano: 2026, mes: 12, dia: 9))
        XCTAssertEqual(semana.first, Dia(ano: 2026, mes: 12, dia: 7))
        XCTAssertEqual(semana.last, Dia(ano: 2026, mes: 12, dia: 13))
        XCTAssertEqual(semana.count, 7)

        // Domingo fecha a semana; segunda abre a seguinte.
        XCTAssertEqual(Semana.dias(contendo: Dia(ano: 2026, mes: 12, dia: 13)).first?.dia, 7)
        XCTAssertEqual(Semana.dias(contendo: Dia(ano: 2026, mes: 12, dia: 14)).first?.dia, 14)
    }

    func testSemanaAtravessaOMesEOAno() {
        let semana = Semana.dias(contendo: Dia(ano: 2027, mes: 1, dia: 1))
        XCTAssertEqual(semana.first, Dia(ano: 2026, mes: 12, dia: 28))
        XCTAssertEqual(semana.last, Dia(ano: 2027, mes: 1, dia: 3))
    }

    func testDiasAte() {
        let hoje = Dia(ano: 2026, mes: 12, dia: 28)
        XCTAssertEqual(hoje.dias(ate: Dia(ano: 2027, mes: 1, dia: 2)), 5)
        XCTAssertEqual(hoje.dias(ate: hoje), 0)
        XCTAssertEqual(hoje.dias(ate: Dia(ano: 2026, mes: 12, dia: 27)), -1)
    }

    func testEscolherDiaNaFaixaFiltraPeloFimDaInscricao() {
        let dia = Dia(ano: 2026, mes: 12, dia: 10)
        var filtros = FiltrosEditais()

        filtros.alternarPrazo(em: dia)
        XCTAssertEqual(filtros.diaDePrazo, dia)
        XCTAssertEqual(
            filtros.parametros.map { "\($0.name)=\($0.value ?? "")" },
            ["data_campo=inscricao_fim", "data_de=2026-12-10", "data_ate=2026-12-10"])

        filtros.alternarPrazo(em: dia)  // tocar de novo desfaz
        XCTAssertNil(filtros.diaDePrazo)
        XCTAssertEqual(filtros, FiltrosEditais())
    }

    func testIntervaloDeDatasNaoViraDiaDePrazo() {
        var filtros = FiltrosEditais()
        filtros.campoDeData = .inscricaoFim
        filtros.dataDe = Dia(ano: 2026, mes: 12, dia: 1)
        filtros.dataAte = Dia(ano: 2026, mes: 12, dia: 10)
        XCTAssertNil(filtros.diaDePrazo)
    }

    func testAreaDoCargoPeloNome() {
        XCTAssertEqual(AreaDoCargo(texto: "Analista de Segurança da Informação"), .seguranca)
        XCTAssertEqual(AreaDoCargo(texto: "Administrador de Banco de Dados"), .dados)
        XCTAssertEqual(AreaDoCargo(texto: "Analista de Redes"), .redes)
        XCTAssertEqual(AreaDoCargo(texto: "Desenvolvedor de Software"), .desenvolvimento)
        XCTAssertEqual(AreaDoCargo(texto: "Analista de Tecnologia da Informação"), .infraestrutura)
        XCTAssertEqual(AreaDoCargo(edital: .exemplo(cargo: "Cientista de Dados")), .dados)
    }

    func testSituacaoDaColeta() {
        let agora = Date(timeIntervalSince1970: 1_790_000_000)
        func saude(_ status: String, horasAtras: Double?) -> Saude {
            Saude(
                status: status,
                ultimaExecucao: horasAtras.map {
                    Saude.Execucao(terminadaEm: agora.addingTimeInterval(-$0 * 3600), fontes: [])
                })
        }

        XCTAssertEqual(saude("ok", horasAtras: nil).situacao(agora: agora), .semColeta)
        XCTAssertEqual(saude("ok", horasAtras: 5).situacao(agora: agora), .emDia)
        XCTAssertEqual(saude("ok", horasAtras: 40).situacao(agora: agora), .atrasada)
        XCTAssertEqual(saude("degradado", horasAtras: 5).situacao(agora: agora), .comFalha)
    }

    func testFiltroLocalIgnoraAcentos() {
        var filtros = FiltrosEditais()
        filtros.texto = "informacao orgao"
        XCTAssertTrue(filtros.aceita(.exemplo()))
        filtros.orgao = "ORGAO DE EXEMPLO"
        XCTAssertTrue(filtros.aceita(.exemplo()))
        filtros.secao = .favoritos
        XCTAssertFalse(filtros.aceita(.exemplo()))
    }
}
