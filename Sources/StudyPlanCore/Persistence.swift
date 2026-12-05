#if canImport(SwiftData)
import Foundation
import SwiftData

@Model final class Materia {
    @Attribute(.unique) var id: UUID
    var nome: String
    var corID: String
    @Relationship(deleteRule: .cascade, inverse: \Topico.materia)
    var topicos: [Topico] = []
    init(nome: String, corID: String) {
        id = UUID()
        self.nome = nome
        self.corID = corID
    }
    var resumo: MateriaResumo { MateriaResumo(id: id, nome: nome, corID: corID) }
}
@Model final class Topico {
    @Attribute(.unique) var id: UUID
    var titulo: String
    var materia: Materia
    var criadoEm: Date
    var estudoInicial: Int
    var dificuldadeRaw: String
    var ultimaConclusao: UUID?
    @Relationship(deleteRule: .cascade, inverse: \Revisao.topico)
    var revisoes: [Revisao] = []
    init(titulo: String, materia: Materia, criado: Date, base: DiaCivil, dificuldade: Dificuldade) {
        id = UUID()
        self.titulo = titulo
        self.materia = materia
        criadoEm = criado
        estudoInicial = base.valor
        dificuldadeRaw = dificuldade.rawValue
    }
    func resumo() throws -> TopicoResumo {
        guard let nivel = Dificuldade(rawValue: dificuldadeRaw) else { throw Falha.dados }
        return TopicoResumo(id: id, titulo: titulo, materia: materia.resumo, dificuldade: nivel)
    }
}
@Model final class Revisao {
    @Attribute(.unique) var id: UUID
    var topico: Topico
    var prevista: Int
    var concluidaEm: Date?
    var diaEfetivo: Int?
    var tituloAnterior: String?
    var materiaAnterior: UUID?
    var nomeAnterior: String?
    var corAnterior: String?
    var nivelAnterior: String?
    var ajuste: String?
    init(topico: Topico, dia: DiaCivil) {
        id = UUID()
        self.topico = topico
        prevista = dia.valor
    }
    func item() throws -> ItemFila {
        try ItemFila(revisaoID: id, topico: topico.resumo(), prevista: DiaCivil(gravado: prevista))
    }
    func sessao() throws -> Sessao {
        guard let instante = concluidaEm, let dia = diaEfetivo, let titulo = tituloAnterior,
              let materia = materiaAnterior, let nome = nomeAnterior, let cor = corAnterior,
              let raw = nivelAnterior, let nivel = Dificuldade(rawValue: raw) else { throw Falha.dados }
        let resumo = TopicoResumo(id: topico.id, titulo: titulo,
            materia: MateriaResumo(id: materia, nome: nome, corID: cor), dificuldade: nivel)
        return Sessao(id: id, topico: resumo, prevista: DiaCivil(gravado: prevista),
            diaEfetivo: DiaCivil(gravado: dia), concluidaEm: instante)
    }
}

enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [Materia.self, Topico.self, Revisao.self] }
}
public enum StudyDatabase {
    public static func container(emMemoria: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: emMemoria, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [config])
    }
}
#endif
