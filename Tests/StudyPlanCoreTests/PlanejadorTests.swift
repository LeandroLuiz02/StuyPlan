import Foundation
import XCTest
@testable import StudyPlanCore

final class PlanejadorTests: XCTestCase {
    func testHorarioPassadoAcumuloEContagemDistinta() throws {
        let fuso = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let agora = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-01T12:00:00Z"))
        let hoje = DiaCivil(agora, fuso: fuso)
        let materia = MateriaResumo(id: UUID(), nome: "Física", corID: "azul")
        let primeiro = TopicoResumo(id: UUID(), titulo: "Fluxo", materia: materia, dificuldade: .mediano)
        let segundo = TopicoResumo(id: UUID(), titulo: "Campo", materia: materia, dificuldade: .facil)
        let itens = [
            ItemFila(revisaoID: UUID(), topico: primeiro, prevista: hoje.avancar(-1)),
            ItemFila(revisaoID: UUID(), topico: primeiro, prevista: hoje.avancar(1)),
            ItemFila(revisaoID: UUID(), topico: segundo, prevista: hoje.avancar(2))
        ]
        let plano = PlanejadorLembretes.plano(itens: itens, preferencia: .init(ativo: true, hora: 9, minuto: 0),
                                             agora: agora, fuso: fuso)
        XCTAssertEqual(plano.count, 29)
        let inicio = try XCTUnwrap(plano.first)
        XCTAssertEqual(inicio.dia, hoje.avancar(1))
        XCTAssertEqual(inicio.total, 1)
        XCTAssertEqual(inicio.titulos, ["Fluxo"])
        let fim = try XCTUnwrap(plano.last)
        XCTAssertEqual(fim.dia, hoje.avancar(29))
        XCTAssertEqual(fim.total, 2)
        XCTAssertEqual(fim.titulos, ["Campo", "Fluxo"])
        XCTAssertEqual(Set(plano.map(\.id)).count, plano.count)
        let desativado = PlanejadorLembretes.plano(itens: itens, preferencia: .init(ativo: false, hora: 9, minuto: 0),
                                                  agora: agora, fuso: fuso)
        XCTAssertTrue(desativado.isEmpty)
    }
}
