import XCTest

final class StudyPlanUITests: XCTestCase {
    func testCadastroPersisteENavegacaoEntreAbas() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let abas = app.tabBars
        XCTAssertTrue(abas.buttons["Hoje"].waitForExistence(timeout: 15))
        capturar("Hoje")

        abas.buttons["Matérias"].tap()
        app.buttons["materia.adicionar"].tap()
        let nome = "Fisica " + String(UUID().uuidString.prefix(6))
        let campo = app.textFields["materia.nome"]
        XCTAssertTrue(campo.waitForExistence(timeout: 5))
        campo.tap()
        campo.typeText(nome)
        app.buttons["formulario.salvar"].tap()
        let materia = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", nome)
        ).firstMatch
        XCTAssertTrue(materia.waitForExistence(timeout: 5))
        capturar("Matérias")
        materia.tap()
        app.buttons["topico.adicionar"].tap()
        let titulo = app.textFields["topico.titulo"]
        XCTAssertTrue(titulo.waitForExistence(timeout: 5))
        capturar("Prévia de revisões")
        titulo.tap()
        titulo.typeText("Lei de Gauss")
        app.buttons["formulario.salvar"].tap()
        let topico = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Lei de Gauss")).firstMatch
        XCTAssertTrue(topico.waitForExistence(timeout: 5))
        abas.buttons["Calendário"].tap()
        capturar("Calendário")
        app.terminate()
        app.launch()
        abas.buttons["Matérias"].tap()
        XCTAssertTrue(materia.waitForExistence(timeout: 5))
        materia.tap()
        XCTAssertTrue(topico.waitForExistence(timeout: 5))
    }

    private func capturar(_ nome: String) {
        let imagem = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        imagem.name = nome
        imagem.lifetime = .keepAlways
        add(imagem)
    }
}
