import Foundation

public struct DiaCivil: Hashable, Comparable, Sendable {
    public let valor: Int
    private static var calendario: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }
    public init(_ instante: Date, fuso: TimeZone = .current) {
        var cal = Self.calendario
        cal.timeZone = fuso
        let c = cal.dateComponents([.year, .month, .day], from: instante)
        valor = c.year! * 10000 + c.month! * 100 + c.day!
    }
    internal init(gravado: Int) { valor = gravado }
    public var componentes: DateComponents {
        DateComponents(year: valor / 10000, month: valor / 100 % 100, day: valor % 100)
    }
    public func avancar(_ dias: Int) -> DiaCivil {
        let cal = Self.calendario
        let data = cal.date(from: componentes)!
        return DiaCivil(cal.date(byAdding: .day, value: dias, to: data)!, fuso: cal.timeZone)
    }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.valor < rhs.valor }
}

public enum Dificuldade: String, CaseIterable, Sendable {
    case facil, mediano, dificil
    public var rotulo: String {
        switch self {
        case .facil: return "Fácil"
        case .mediano: return "Mediano"
        case .dificil: return "Difícil"
        }
    }
}
public enum Motor {
    public static func datas(base: DiaCivil, dificuldade: Dificuldade) -> [DiaCivil] {
        let dias: [Int]
        switch dificuldade {
        case .facil: dias = [1, 7, 15, 30]
        case .mediano: dias = [1, 4, 10, 21]
        case .dificil: dias = [2, 3, 5, 7]
        }
        return dias.map { base.avancar($0) }
    }
}

public struct MateriaResumo: Identifiable, Equatable {
    public let id: UUID
    public let nome, corID: String
}
public struct TopicoResumo: Identifiable, Equatable {
    public let id: UUID
    public let titulo: String
    public let materia: MateriaResumo
    public let dificuldade: Dificuldade
}
public struct ItemFila: Identifiable, Equatable {
    public var id: UUID { revisaoID }
    public let revisaoID: UUID
    public let topico: TopicoResumo
    public let prevista: DiaCivil
}
public struct Sessao: Identifiable, Equatable {
    public let id: UUID
    public let topico: TopicoResumo
    public let prevista, diaEfetivo: DiaCivil
    public let concluidaEm: Date
}
public enum StatusHoje { case pendente, concluida, semRevisao }
public struct DetalheTopico {
    public let topico: TopicoResumo
    public let estudoInicial: DiaCivil
    public let status: StatusHoje
    public let historico: [Sessao]
    public let pendencias: [ItemFila]
}
public struct AgendaDia {
    public internal(set) var previstas: [ItemFila] = []
    public internal(set) var concluidas: [Sessao] = []
}
public struct AgendaMensal { public let dias: [DiaCivil: AgendaDia] }
public struct Recibo: Equatable {
    public let topicoID, revisaoID: UUID
}
public struct PreferenciaLembrete: Codable, Equatable {
    public let ativo: Bool
    public let hora, minuto: Int
    public init(ativo: Bool, hora: Int, minuto: Int) {
        self.ativo = ativo
        self.hora = hora
        self.minuto = minuto
    }
}
public enum Falha: String, LocalizedError {
    case campo = "Preencha os campos obrigatórios."
    case referencia = "O registro não está disponível."
    case data = "Confira a data de estudo ou o horário."
    case obsoleto = "A agenda mudou. Atualize a tela."
    case historico = "O tópico já tem revisões concluídas."
    case dados = "Não foi possível interpretar os dados gravados."
    case permissao = "Permita notificações nos Ajustes do aparelho."
    public var errorDescription: String? { rawValue }
}
