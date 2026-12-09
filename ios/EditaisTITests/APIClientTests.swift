import XCTest
@testable import EditaisTI

final class APIClientTests: XCTestCase {
    override func tearDown() {
        MockURLProtocol.reiniciar()
        super.tearDown()
    }

    private func cliente(endereco: String? = "https://servidor.test") -> APIClient {
        let configuracao = endereco.flatMap { URL(string: $0) }.map {
            ConfiguracaoAPI(baseURL: $0, token: "token-de-teste")
        }
        return APIClient(sessao: MockURLProtocol.sessao(), configuracao: { configuracao })
    }

    private func responder(_ status: Int, _ corpo: String) {
        MockURLProtocol.responder = { _ in (status, Data(corpo.utf8)) }
    }

    private func esperarErro(
        _ esperado: APIError,
        _ operacao: () async throws -> Void,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        do {
            try await operacao()
            XCTFail("era esperado um erro", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? APIError, esperado, file: file, line: line)
        }
    }

    func testListarEnviaTokenEFiltros() async throws {
        responder(200, "{\"itens\": [\(editalDoContrato)], \"pagina\": 2, \"por_pagina\": 10, \"total\": 11}")
        var filtros = FiltrosEditais()
        filtros.status = .aberto
        filtros.texto = "C++"

        let pagina = try await cliente().listar(filtros, pagina: 2, porPagina: 10)

        XCTAssertEqual(pagina.itens.first?.id, 42)
        XCTAssertEqual(pagina.total, 11)
        let pedido = try XCTUnwrap(MockURLProtocol.pedidos.first)
        XCTAssertEqual(pedido.value(forHTTPHeaderField: "Authorization"), "Bearer token-de-teste")
        let url = try XCTUnwrap(pedido.url?.absoluteString)
        XCTAssertTrue(url.hasPrefix("https://servidor.test/api/editais?"), url)
        XCTAssertTrue(url.contains("status=aberto"), url)
        XCTAssertTrue(url.contains("q=C%2B%2B"), url)
        XCTAssertTrue(url.contains("pagina=2&por_pagina=10"), url)
    }

    func testSaudeNaoEnviaOToken() async throws {
        responder(200, """
            {"status": "degradado",
             "ultima_execucao": {"terminada_em": "2026-12-08T09:03:00Z",
                                 "fontes": [{"fonte": "dou", "ok": true}, {"fonte": "camara", "ok": false}]}}
            """)

        let saude = try await cliente().saude()

        XCTAssertEqual(saude.status, "degradado")
        XCTAssertEqual(saude.ultimaExecucao?.fontes.filter(\.ok).count, 1)
        let pedido = try XCTUnwrap(MockURLProtocol.pedidos.first)
        XCTAssertNil(pedido.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(pedido.url?.path, "/api/health")
    }

    func testFavoritoUsaPostEDelete() async throws {
        responder(200, editalDoContrato)

        _ = try await cliente().marcarFavorito(id: 42, true)
        _ = try await cliente().marcarFavorito(id: 42, false)

        XCTAssertEqual(MockURLProtocol.pedidos.map(\.httpMethod), ["POST", "DELETE"])
        XCTAssertEqual(MockURLProtocol.pedidos.first?.url?.path(), "/api/editais/42/favorito")
    }

    func testRegistraDispositivo() async throws {
        responder(204, "")

        try await cliente().registrarDispositivo(token: "abc123", ambiente: .sandbox)

        let pedido = try XCTUnwrap(MockURLProtocol.pedidos.first)
        XCTAssertEqual(pedido.httpMethod, "PUT")
        XCTAssertEqual(pedido.url?.path(), "/api/dispositivos/abc123")
        XCTAssertEqual(String(data: pedido.corpo, encoding: .utf8), "{\"ambiente\":\"sandbox\"}")
    }

    func testErrosHTTP() async {
        let casos: [(Int, APIError)] = [
            (401, .tokenInvalido), (404, .naoEncontrado),
            (500, .servidorIndisponivel), (503, .servidorIndisponivel),
        ]
        for (status, esperado) in casos {
            responder(status, "{}")
            await esperarErro(esperado) { _ = try await cliente().obter(id: 1) }
        }
    }

    func testMensagemDoServidorEmParametroInvalido() async {
        responder(422, "{\"erro\": {\"codigo\": \"parametro_invalido\", \"mensagem\": \"Ruim.\"}}")
        await esperarErro(.requisicaoRecusada("Ruim.")) { _ = try await cliente().obter(id: 1) }
    }

    func testSemConexaoEServidorForaDoAr() async {
        MockURLProtocol.responder = { _ in throw URLError(.notConnectedToInternet) }
        await esperarErro(.semConexao) { _ = try await cliente().orgaos() }

        MockURLProtocol.responder = { _ in throw URLError(.cannotConnectToHost) }
        await esperarErro(.servidorIndisponivel) { _ = try await cliente().orgaos() }
    }

    func testRespostaIlegivel() async {
        responder(200, "<html></html>")
        await esperarErro(.respostaInvalida) { _ = try await cliente().orgaos() }
    }

    func testNuncaEnviaSemHTTPSNemSemConfiguracao() async {
        await esperarErro(.enderecoInseguro) {
            _ = try await cliente(endereco: "http://servidor.test").orgaos()
        }
        await esperarErro(.naoConfigurado) { _ = try await cliente(endereco: nil).orgaos() }
        XCTAssertTrue(MockURLProtocol.pedidos.isEmpty)
    }

    func testTesteDeConexaoNaoMandaTokenAoHealth() async throws {
        MockURLProtocol.responder = { pedido in
            if pedido.url?.path() == "/api/health" {
                return (200, Data("{\"status\": \"ok\", \"ultima_execucao\": null}".utf8))
            }
            return (200, Data("{\"itens\": [], \"pagina\": 1, \"por_pagina\": 1, \"total\": 0}".utf8))
        }

        try await cliente().testarConexao()

        XCTAssertNil(MockURLProtocol.pedidos.first?.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(MockURLProtocol.pedidos.count, 2)
    }
}
