import Foundation
import XCTest
@testable import StudyPlanCore

final class MotorTests: XCTestCase {
    private func dia(_ valorISO: String, fuso: TimeZone) throws -> DiaCivil {
        let instante = try XCTUnwrap(ISO8601DateFormatter().date(from: valorISO))
        return DiaCivil(instante, fuso: fuso)
    }

    func testOffsetsAbsolutosParaCadaDificuldade() throws {
        let utc = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let base = try dia("2026-12-01T12:00:00Z", fuso: utc)
        let casos: [(Dificuldade, [Int])] = [
            (.dificil, [20261203, 20261204, 20261206, 20261208]),
            (.mediano, [20261202, 20261205, 20261211, 20261222]),
            (.facil, [20261202, 20261208, 20261216, 20261231])
        ]
        for (dificuldade, datas) in casos {
            XCTAssertEqual(Motor.datas(base: base, dificuldade: dificuldade).map(\.valor), datas)
        }
    }

    func testAnoBissextoEViradaDoAno() throws {
        let utc = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let fevereiro = try dia("2024-02-28T12:00:00Z", fuso: utc)
        let dezembro = try dia("2026-12-31T12:00:00Z", fuso: utc)
        XCTAssertEqual(Motor.datas(base: fevereiro, dificuldade: .facil).map(\.valor),
                       [20240229, 20240306, 20240314, 20240329])
        XCTAssertEqual(Motor.datas(base: dezembro, dificuldade: .mediano).map(\.valor),
                       [20270101, 20270104, 20270110, 20270121])
    }

    func testDiaLocalAntesDaMudancaParaHorarioDeVerao() throws {
        let fuso = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let base = try dia("2026-03-08T04:30:00Z", fuso: fuso)
        XCTAssertEqual(base.valor, 20260307)
        XCTAssertEqual(Motor.datas(base: base, dificuldade: .dificil).map(\.valor),
                       [20260309, 20260310, 20260312, 20260314])
    }
}
