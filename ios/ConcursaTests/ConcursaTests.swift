import XCTest

@testable import Concursa

final class EstatisticasTests: XCTestCase {
    private var calendario: Calendar {
        var calendario = Calendar.deEstudo
        calendario.timeZone = .gmt
        return calendario
    }

    private func dia(_ mes: Int, _ dia: Int, ano: Int = 2026) -> Date {
        calendario.date(from: DateComponents(year: ano, month: mes, day: dia, hour: 12))!
    }

    private func estatisticas(_ registros: [(Date, Int)]) -> Estatisticas {
        Estatisticas(
            registros: registros.map { .init(inicio: $0.0, minutos: $0.1) }, calendario: calendario)
    }

    func testContaDiasSemanasEMesesComEstudo() {
        // 30/11 é segunda; 6/12 é o domingo da mesma semana.
        let e = estatisticas([
            (dia(11, 30), 30), (dia(11, 30), 20), (dia(12, 6), 60), (dia(12, 7), 10),
            (dia(12, 8), 0),
        ])
        XCTAssertEqual(e.estudados(.dia), 3)
        XCTAssertEqual(e.estudados(.semana), 2)
        XCTAssertEqual(e.estudados(.mes), 2)
        XCTAssertEqual(e.minutos(.dia, contendo: dia(11, 30)), 50)
        XCTAssertEqual(e.minutos(.semana, contendo: dia(12, 2)), 110)
        XCTAssertEqual(e.minutosNoTotal, 120)
    }

    func testSerieIncluiPeriodosSemEstudo() {
        let serie = estatisticas([(dia(12, 30), 45)]).serie(.mes, ate: dia(12, 30))
        XCTAssertEqual(serie.map(\.minutos), [0, 0, 0, 0, 0, 45])
    }

    func testSequenciaNaoZeraAntesDeEstudarHoje() {
        let e = estatisticas([(dia(12, 28), 30), (dia(12, 29), 30), (dia(12, 26), 30)])
        XCTAssertEqual(e.sequencia(ate: dia(12, 30)), 2)
        XCTAssertEqual(e.sequencia(ate: dia(12, 31)), 0)
    }

    func testDuracao() {
        XCTAssertEqual(Estatisticas.duracao(45), "45 min")
        XCTAssertEqual(Estatisticas.duracao(120), "2 h")
        XCTAssertEqual(Estatisticas.duracao(135), "2 h 15 min")
    }
}

final class IATests: XCTestCase {
    func testRequisicaoLevaChaveNoCabecalhoEEsquemaNoCorpo() throws {
        let pedido = PedidoDeIA(
            sistema: "s", mensagens: [["role": "user", "content": "oi"]],
            esquema: ["type": "object"])
        let requisicao = try ClienteClaude.requisicao(pedido, chave: "chave-de-teste")
        XCTAssertEqual(requisicao.url?.host(), "api.anthropic.com")
        XCTAssertEqual(requisicao.value(forHTTPHeaderField: "x-api-key"), "chave-de-teste")
        let corpo = try XCTUnwrap(
            JSONSerialization.jsonObject(with: XCTUnwrap(requisicao.httpBody)) as? [String: Any])
        XCTAssertEqual(corpo["model"] as? String, ClienteClaude.modelo)
        XCTAssertEqual(corpo["stream"] as? Bool, true)
        let saida = try XCTUnwrap(corpo["output_config"] as? [String: Any])
        XCTAssertNotNil(saida["format"])
    }

    func testLeitorJuntaTextoEAceitaFimNormal() throws {
        var leitor = LeitorDeEventos()
        XCTAssertNil(try leitor.consumir("event: content_block_delta"))
        let texto = try leitor.consumir(
            #"data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"Olá"}}"#)
        XCTAssertEqual(texto, "Olá")
        _ = try leitor.consumir(#"data: {"type":"message_delta","delta":{"stop_reason":"end_turn"}}"#)
        XCTAssertNoThrow(try leitor.concluir())
    }

    func testLeitorRejeitaRecusaCorteEConexaoInterrompida() throws {
        let casos: [(String?, ErroDeIA)] = [
            ("refusal", .recusado), ("max_tokens", .respostaCortada), (nil, .respostaInvalida),
        ]
        for (motivo, esperado) in casos {
            var leitor = LeitorDeEventos()
            if let motivo {
                _ = try leitor.consumir(
                    #"data: {"type":"message_delta","delta":{"stop_reason":"\#(motivo)"}}"#)
            }
            XCTAssertThrowsError(try leitor.concluir()) { XCTAssertEqual($0 as? ErroDeIA, esperado) }
        }
    }

    func testDescartaQuestaoComGabaritoForaDaLista() throws {
        let json = """
            {"questoes":[
              {"enunciado":"a","alternativas":["x","y"],"correta":1,"comentario":""},
              {"enunciado":"b","alternativas":["x","y"],"correta":2,"comentario":""}
            ]}
            """
        XCTAssertEqual(try ServicoClaude.lerQuestoes(json).map(\.enunciado), ["a"])
        XCTAssertThrowsError(try ServicoClaude.lerQuestoes("não é json"))
    }

    func testReconheceBancaPeloNomeCompleto() {
        func banca(_ nome: String) -> Banca {
            DadosDoEdital(
                orgao: "", banca: nome, cargo: "", data_prova: "", fim_inscricao: "", materias: []
            ).bancaReconhecida
        }
        XCTAssertEqual(banca("Fundação Getúlio Vargas"), .fgv)
        XCTAssertEqual(banca("CESPE/CEBRASPE"), .cebraspe)
        XCTAssertEqual(banca("Instituto Quadrix"), .quadrix)
        XCTAssertEqual(banca("Banca Qualquer"), .outra)
    }

    func testBuscaAbreOSiteOuPesquisaDentroDele() {
        XCTAssertEqual(SiteDeConcursos.quadrix.url(termo: " ").host(), "quadrix.org.br")
        let busca = SiteDeConcursos.pci.url(termo: "SEDES DF").absoluteString
        XCTAssertTrue(busca.contains("site:pciconcursos.com.br"), busca)
    }
}
