#if canImport(SwiftData) && canImport(UserNotifications)
import Foundation
import SwiftData
import XCTest
@testable import StudyPlanCore

@MainActor private final class CentralTeste: CentralLembretes {
    private(set) var autorizacoes = 0
    private(set) var pedidos: [PedidoLembrete] = []
    func autorizar() async throws { autorizacoes += 1 }
    func aplicar(_ pedidos: [PedidoLembrete], ativo: Bool) async throws {
        self.pedidos = pedidos
    }
}

final class StudyStoreTests: XCTestCase {
    // Noon in the local zone keeps these assertions independent of the simulator zone.
    private func instante(_ dia: Int) throws -> Date {
        let calendario = Calendar(identifier: .gregorian)
        return try XCTUnwrap(calendario.date(from: DateComponents(
            year: 2026, month: 12, day: dia, hour: 12
        )))
    }

    @MainActor
    func testAtivarEDesativarLembretes() async throws {
        let instanteAtual = try instante(7)
        let suite = "StudyStoreTests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let centro = CentralTeste()
        let store = try StudyStore(container: StudyDatabase.container(emMemoria: true),
                                   agora: { instanteAtual }, defaults: defaults, centro: centro)
        let materia = try store.criarMateria(nome: "Física", corID: "azul")
        _ = try store.criarTopico(materiaID: materia, titulo: "Fluxo", estudoInicial: DiaCivil(try instante(1)),
                                  dificuldade: .dificil)
        try await store.configurarLembrete(.init(ativo: true, hora: 14, minuto: 30))
        XCTAssertEqual(centro.autorizacoes, 1)
        XCTAssertEqual(centro.pedidos.count, 30)
        XCTAssertEqual(centro.pedidos.first?.titulos, ["Fluxo"])
        try await store.configurarLembrete(.init(ativo: false, hora: 14, minuto: 30))
        XCTAssertTrue(centro.pedidos.isEmpty)
    }

    @MainActor
    func testReciboDeSessaoAnteriorNaoAlteraOPlanoAtual() throws {
        let primeiroDia = try instante(3)
        let segundoDia = try instante(4)
        let suite = "StudyStoreTests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let container = try StudyDatabase.container(emMemoria: true)
        let primeiro = try StudyStore(container: container, agora: { primeiroDia }, defaults: defaults, centro: CentralTeste())
        let materia = try primeiro.criarMateria(nome: "Física", corID: "azul")
        let topico = try primeiro.criarTopico(materiaID: materia, titulo: "Interferência",
                                             estudoInicial: DiaCivil(try instante(1)), dificuldade: .dificil)
        let id = try XCTUnwrap(primeiro.filaDeHoje.first).revisaoID
        let antigo = try primeiro.concluir(revisaoID: id)
        let segundo = try StudyStore(container: container, agora: { segundoDia }, defaults: defaults, centro: CentralTeste())
        let outraID = try XCTUnwrap(segundo.filaDeHoje.first).revisaoID
        _ = try segundo.concluir(revisaoID: outraID)
        XCTAssertThrowsError(try segundo.ajustarDificuldade(.facil, recibo: antigo))
        let detalhe = try segundo.detalhe(do: topico)
        XCTAssertEqual(detalhe.historico.count, 2)
        XCTAssertEqual(detalhe.pendencias.map { $0.prevista.valor }, [20261206, 20261208])
    }

    @MainActor
    func testAtrasoRepeticaoEReclassificacao() throws {
        let agora = try instante(7)
        let hoje = DiaCivil(agora)
        let inicio = DiaCivil(try instante(1))
        let suite = "StudyStoreTests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let container = try StudyDatabase.container(emMemoria: true)
        let store = try StudyStore(container: container, agora: { agora }, defaults: defaults, centro: CentralTeste())
        let materia = try store.criarMateria(nome: "Física", corID: "azul")
        let topico = try store.criarTopico(materiaID: materia, titulo: "Lei de Gauss",
                                          estudoInicial: inicio, dificuldade: .dificil)
        let inicial = try store.detalhe(do: topico)
        XCTAssertEqual(inicial.pendencias.map(\.prevista), store.previa(estudoInicial: inicio, dificuldade: .dificil))

        XCTAssertEqual(store.filaDeHoje.count, 1)
        let ocorrencia = try XCTUnwrap(store.filaDeHoje.first).revisaoID
        let antesDeConcluir = try store.calendario(mesQueContem: hoje)
        XCTAssertEqual(antesDeConcluir.dias[hoje]?.previstas.map(\.revisaoID), [ocorrencia])
        let recibo = try store.concluir(revisaoID: ocorrencia)
        _ = try store.concluir(revisaoID: ocorrencia)
        XCTAssertTrue(store.filaDeHoje.isEmpty)

        let antes = try store.calendario(mesQueContem: hoje).dias
        XCTAssertEqual(antes[hoje]?.concluidas.count, 1)
        XCTAssertEqual(antes[DiaCivil(try instante(8))]?.previstas.count, 1)
        XCTAssertEqual(antes.values.reduce(0) { $0 + $1.concluidas.count }, 1)
        XCTAssertEqual(antes.values.reduce(0) { $0 + $1.previstas.count }, 1)

        try store.ajustarDificuldade(.mediano, recibo: recibo)
        try store.ajustarDificuldade(.mediano, recibo: recibo)
        try store.editarMateria(id: materia, nome: "Eletromagnetismo", corID: "azul")
        try store.editarTopico(id: topico, titulo: "Fluxo elétrico", materiaID: materia)
        let reaberto = try StudyStore(container: container, agora: { agora }, defaults: defaults, centro: CentralTeste())
        let depois = try reaberto.calendario(mesQueContem: hoje).dias
        XCTAssertEqual(depois[hoje]?.concluidas.count, 1)
        let sessao = try XCTUnwrap(depois[hoje]?.concluidas.first)
        XCTAssertEqual(sessao.topico.titulo, "Lei de Gauss")
        XCTAssertEqual(sessao.topico.materia.nome, "Física")
        XCTAssertEqual(sessao.topico.dificuldade, .dificil)
        XCTAssertEqual(depois.values.reduce(0) { $0 + $1.previstas.count }, 4)
        for dia in [8, 11, 17, 28] {
            XCTAssertEqual(depois[DiaCivil(try instante(dia))]?.previstas.count, 1)
        }
        XCTAssertThrowsError(try reaberto.corrigirEstudoInicial(id: topico, dia: inicio,
                                                                dificuldade: .facil))
        try reaberto.excluirMateria(id: materia)
        let aposExclusao = try reaberto.calendario(mesQueContem: hoje).dias
        XCTAssertTrue(aposExclusao.values.allSatisfy { $0.previstas.isEmpty && $0.concluidas.isEmpty })
    }
}
#endif
