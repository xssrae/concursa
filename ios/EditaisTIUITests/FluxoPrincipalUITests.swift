import XCTest

/// Abre a lista, filtra e abre o detalhe, com dados fictícios (-uiTesting).
final class FluxoPrincipalUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft  // menu lateral e painel do edital visíveis
    }

    func testAbrirListaFiltrarEAbrirDetalhe() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()

        let aberto = app.descendants(matching: .any).matching(identifier: "cartao-1").firstMatch
        let encerrado = app.descendants(matching: .any).matching(identifier: "cartao-2").firstMatch
        XCTAssertTrue(aberto.waitForExistence(timeout: 20), "a lista não apareceu")
        XCTAssertTrue(encerrado.exists)

        // Os filtros ficam em um popover aberto pelo botão "Filtros".
        let abrirFiltros = app.buttons["abrir-filtros"]
        XCTAssertTrue(abrirFiltros.waitForExistence(timeout: 5), "o botão de filtros não apareceu")
        abrirFiltros.tap()

        let filtro = app.buttons["filtro-status-aberto"]
        XCTAssertTrue(filtro.waitForExistence(timeout: 5), "o filtro de status não apareceu")
        filtro.tap()
        app.buttons["fechar-filtros"].tap()

        let sumiu = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: encerrado)
        XCTAssertEqual(XCTWaiter().wait(for: [sumiu], timeout: 10), .completed)

        // Tocar no cartão mostra o resumo no painel; "Ver edital completo" abre o detalhe.
        aberto.tap()
        let verCompleto = app.buttons["ver-edital-completo"]
        XCTAssertTrue(verCompleto.waitForExistence(timeout: 5), "o painel do edital não abriu")
        verCompleto.tap()

        let titulo = app.staticTexts["detalhe-titulo"]
        XCTAssertTrue(titulo.waitForExistence(timeout: 5), "o detalhe não abriu")
        XCTAssertTrue(app.buttons["abrir-edital"].exists)
    }
}
