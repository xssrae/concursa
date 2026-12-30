import XCTest

/// Percorre cadastro, questões e registro de estudo com dados fictícios (-uiTesting).
final class FluxoPrincipalUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()
    }

    func testCadastrarConcurso() {
        tocar(app.buttons["adicionar-concurso"])
        let orgao = app.textFields["campo-orgao"]
        tocar(orgao)
        orgao.typeText("Orgao Novo")
        tocar(app.buttons["salvar-concurso"])
        let cartao = app.staticTexts["Orgao Novo"]
        rolar(ate: { cartao.exists })
        XCTAssertTrue(cartao.exists)
    }

    func testResponderQuestao() {
        tocar(app.buttons["aba-estudar"])
        let tema = app.descendants(matching: .any).matching(identifier: "campo-tema").firstMatch
        tocar(tema)
        tema.typeText("Crase")
        let gerar = app.buttons["gerar-questoes"]
        rolar(ate: { gerar.isHittable })
        gerar.tap()
        tocar(app.buttons["alternativa-0"])
        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "comentario").firstMatch
                .waitForExistence(timeout: 5))
    }

    func testRegistrarEstudoECalendario() {
        tocar(app.buttons["aba-progresso"])
        let registrar = app.buttons["registrar-estudo"]
        rolar(ate: { registrar.isHittable })
        registrar.tap()
        let materia = app.textFields["campo-materia"]
        tocar(materia)
        materia.typeText("Informatica")
        tocar(app.buttons["salvar-sessao"])
        let item = app.staticTexts["Informatica"]
        rolar(ate: { item.exists })
        XCTAssertTrue(item.exists)

        tocar(app.buttons["aba-calendario"])
        XCTAssertTrue(app.staticTexts["Calendário de provas"].waitForExistence(timeout: 5))
    }

    func testResumoETiraDuvidas() {
        tocar(app.buttons["aba-estudar"])
        let tema = app.descendants(matching: .any).matching(identifier: "campo-tema").firstMatch
        tocar(tema)
        tema.typeText("Crase")
        let resumo = app.buttons["ferramenta-resumo"]
        rolar(ate: { resumo.isHittable })
        resumo.tap()
        let salvar = app.buttons["Salvar resumo"]
        rolar(ate: { salvar.exists })
        tocar(salvar)
        tocar(app.buttons["Fechar"])

        let tutor = app.buttons["ferramenta-tutor"]
        rolar(ate: { tutor.isHittable })
        tutor.tap()
        let duvida = app.descendants(matching: .any)
            .matching(NSPredicate(format: "placeholderValue == %@", "Escreva sua dúvida")).firstMatch
        tocar(duvida)
        duvida.typeText("O que e crase?")
        tocar(app.buttons["Enviar"])
        let resposta = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "Resposta de demonstração")).firstMatch
        XCTAssertTrue(resposta.waitForExistence(timeout: 5))
    }

    private func tocar(_ elemento: XCUIElement) {
        XCTAssertTrue(elemento.waitForExistence(timeout: 15), "não apareceu: \(elemento)")
        elemento.tap()
    }

    private func rolar(ate pronto: () -> Bool) {
        for _ in 0..<6 where !pronto() { app.swipeUp() }
    }
}
