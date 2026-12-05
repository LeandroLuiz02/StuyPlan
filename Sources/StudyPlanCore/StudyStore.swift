#if canImport(SwiftData) && canImport(UserNotifications)
import Foundation
import SwiftData
import Observation

@Observable @MainActor public final class StudyStore {
    private let contexto: ModelContext
    private let agora: () -> Date
    private let defaults: UserDefaults
    private let centro: any CentralLembretes
    private var indice: [UUID: [TopicoResumo]] = [:]
    public private(set) var materias: [MateriaResumo] = []
    public private(set) var filaDeHoje: [ItemFila] = []
    public private(set) var versao = 0
    public private(set) var lembrete: PreferenciaLembrete
    public private(set) var erroLembrete: String?
    @ObservationIgnored private var tarefa: Task<Void, Never>?
    @ObservationIgnored private var geracao = 0
    private static let chave = "StudyPlan.lembrete.v1"

    public convenience init(container: ModelContainer, agora: @escaping () -> Date = Date.init,
                            defaults: UserDefaults = .standard) throws {
        try self.init(container: container, agora: agora, defaults: defaults, centro: CentralIOS())
    }
    init(container: ModelContainer, agora: @escaping () -> Date, defaults: UserDefaults,
         centro: any CentralLembretes) throws {
        let contextoLocal = ModelContext(container)
        contextoLocal.autosaveEnabled = false
        contexto = contextoLocal
        self.agora = agora
        self.defaults = defaults
        self.centro = centro
        if let data = defaults.data(forKey: Self.chave) {
            lembrete = try JSONDecoder().decode(PreferenciaLembrete.self, from: data)
        } else {
            lembrete = PreferenciaLembrete(ativo: false, hora: 9, minuto: 0)
        }
        try recarregar()
    }
    private var hoje: DiaCivil { DiaCivil(agora()) }
    private func texto(_ entrada: String) throws -> String {
        let valor = entrada.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !valor.isEmpty else { throw Falha.campo }
        return valor
    }
    private func materia(_ id: UUID) throws -> Materia {
        guard let m = try contexto.fetch(FetchDescriptor<Materia>(predicate: #Predicate { $0.id == id })).first
        else { throw Falha.referencia }
        return m
    }
    private func topico(_ id: UUID) throws -> Topico {
        guard let t = try contexto.fetch(FetchDescriptor<Topico>(predicate: #Predicate { $0.id == id })).first
        else { throw Falha.referencia }
        return t
    }
    private func revisao(_ id: UUID) throws -> Revisao {
        guard let r = try contexto.fetch(FetchDescriptor<Revisao>(predicate: #Predicate { $0.id == id })).first
        else { throw Falha.referencia }
        return r
    }
    private func abertas(ate limite: Int) throws -> [Revisao] {
        try contexto.fetch(FetchDescriptor<Revisao>(predicate: #Predicate {
            $0.concluidaEm == nil && $0.prevista <= limite
        }))
    }
    private func ordenar(_ itens: [ItemFila]) -> [ItemFila] {
        itens.sorted {
            ($0.prevista.valor, $0.topico.titulo, $0.id.uuidString) <
            ($1.prevista.valor, $1.topico.titulo, $1.id.uuidString)
        }
    }
    private func fila(_ abertas: [Revisao]) throws -> [ItemFila] {
        var vistos = Set<UUID>()
        return try ordenar(abertas.map { try $0.item() }).filter { vistos.insert($0.topico.id).inserted }
    }
    private func recarregar(gravar: Bool = false) throws {
        if gravar { contexto.processPendingChanges() }
        let ms = try contexto.fetch(FetchDescriptor<Materia>(sortBy: [SortDescriptor(\.nome)])).map(\.resumo)
        let ts = try contexto.fetch(FetchDescriptor<Topico>(sortBy: [SortDescriptor(\.titulo)])).map { try $0.resumo() }
        let itens = try fila(abertas(ate: hoje.valor))
        if gravar { try contexto.save() }
        materias = ms
        indice = Dictionary(grouping: ts, by: { $0.materia.id })
        filaDeHoje = itens
        versao += 1
    }
    private func escrever<T>(_ corpo: () throws -> T) throws -> T {
        do {
            let resultado = try corpo()
            try recarregar(gravar: true)
            sincronizar()
            return resultado
        } catch {
            contexto.rollback()
            throw error
        }
    }
    public func topicos(da materiaID: UUID) -> [TopicoResumo] { indice[materiaID] ?? [] }
    public func previa(estudoInicial: DiaCivil, dificuldade: Dificuldade) -> [DiaCivil] {
        Motor.datas(base: estudoInicial, dificuldade: dificuldade)
    }
    private func programar(_ t: Topico, base: DiaCivil, nivel: Dificuldade) {
        for dia in previa(estudoInicial: base, dificuldade: nivel) {
            contexto.insert(Revisao(topico: t, dia: dia))
        }
    }
    public func criarMateria(nome: String, corID: String) throws -> UUID {
        try escrever {
            let m = try Materia(nome: texto(nome), corID: texto(corID))
            contexto.insert(m)
            return m.id
        }
    }
    public func editarMateria(id: UUID, nome: String, corID: String) throws {
        try escrever {
            let m = try materia(id)
            m.nome = try texto(nome)
            m.corID = try texto(corID)
        }
    }
    public func excluirMateria(id: UUID) throws {
        try escrever { contexto.delete(try materia(id)); contexto.processPendingChanges() }
    }
    public func criarTopico(materiaID: UUID, titulo: String, estudoInicial: DiaCivil,
                            dificuldade: Dificuldade) throws -> UUID {
        guard estudoInicial <= hoje else { throw Falha.data }
        return try escrever {
            let t = try Topico(titulo: texto(titulo), materia: materia(materiaID), criado: agora(),
                               base: estudoInicial, dificuldade: dificuldade)
            contexto.insert(t)
            programar(t, base: estudoInicial, nivel: dificuldade)
            return t.id
        }
    }
    public func editarTopico(id: UUID, titulo: String, materiaID: UUID) throws {
        try escrever {
            let t = try topico(id)
            t.titulo = try texto(titulo)
            t.materia = try materia(materiaID)
        }
    }
    public func corrigirEstudoInicial(id: UUID, dia: DiaCivil, dificuldade: Dificuldade) throws {
        guard dia <= hoje else { throw Falha.data }
        try escrever {
            let t = try topico(id)
            guard t.ultimaConclusao == nil else { throw Falha.historico }
            for r in t.revisoes { contexto.delete(r) }
            t.estudoInicial = dia.valor
            t.dificuldadeRaw = dificuldade.rawValue
            programar(t, base: dia, nivel: dificuldade)
        }
    }
    public func excluirTopico(id: UUID) throws {
        try escrever { contexto.delete(try topico(id)); contexto.processPendingChanges() }
    }
    public func concluir(revisaoID: UUID) throws -> Recibo {
        let r = try revisao(revisaoID)
        let t = r.topico
        let recibo = Recibo(topicoID: t.id, revisaoID: r.id)
        if r.concluidaEm != nil { return recibo }
        let instante = agora()
        let dia = DiaCivil(instante)
        let vencidas = t.revisoes.filter { $0.concluidaEm == nil && $0.prevista <= dia.valor }
        guard try fila(vencidas).first?.id == r.id else { throw Falha.obsoleto }
        return try escrever {
            r.concluidaEm = instante
            r.diaEfetivo = dia.valor
            r.tituloAnterior = t.titulo
            r.materiaAnterior = t.materia.id
            r.nomeAnterior = t.materia.nome
            r.corAnterior = t.materia.corID
            r.nivelAnterior = t.dificuldadeRaw
            t.ultimaConclusao = r.id
            for outra in vencidas where outra.id != r.id { contexto.delete(outra) }
            return recibo
        }
    }
    public func ajustarDificuldade(_ dificuldade: Dificuldade, recibo: Recibo) throws {
        let r = try revisao(recibo.revisaoID)
        let t = r.topico
        guard t.id == recibo.topicoID, t.ultimaConclusao == r.id, let dia = r.diaEfetivo
        else { throw Falha.obsoleto }
        if dificuldade.rawValue == t.dificuldadeRaw { return }
        guard r.ajuste == nil else { throw Falha.obsoleto }
        try escrever {
            for aberta in t.revisoes where aberta.concluidaEm == nil { contexto.delete(aberta) }
            t.dificuldadeRaw = dificuldade.rawValue
            r.ajuste = dificuldade.rawValue
            programar(t, base: DiaCivil(gravado: dia), nivel: dificuldade)
        }
    }
    public func detalhe(do topicoID: UUID) throws -> DetalheTopico {
        _ = versao
        let t = try topico(topicoID)
        let sessoes = try t.revisoes.filter { $0.concluidaEm != nil }.map { try $0.sessao() }
            .sorted { $0.concluidaEm > $1.concluidaEm }
        let abertas = try ordenar(t.revisoes.filter { $0.concluidaEm == nil }.map { try $0.item() })
        let status: StatusHoje
        if abertas.contains(where: { $0.prevista <= hoje }) { status = .pendente }
        else if sessoes.contains(where: { $0.diaEfetivo == hoje }) { status = .concluida }
        else { status = .semRevisao }
        return try DetalheTopico(topico: t.resumo(), estudoInicial: DiaCivil(gravado: t.estudoInicial),
                                 status: status, historico: sessoes, pendencias: abertas)
    }
    public func calendario(mesQueContem dia: DiaCivil) throws -> AgendaMensal {
        _ = versao
        let inicio = dia.valor / 100 * 100 + 1
        let fim = inicio + 30
        let atual = hoje
        var dias: [DiaCivil: AgendaDia] = [:]
        let sessoes = try contexto.fetch(FetchDescriptor<Revisao>(predicate: #Predicate {
            ($0.diaEfetivo ?? 0) >= inicio && ($0.diaEfetivo ?? 0) <= fim
        }, sortBy: [SortDescriptor(\.concluidaEm)]))
        for r in sessoes {
            let s = try r.sessao()
            dias[s.diaEfetivo, default: AgendaDia()].concluidas.append(s)
        }
        if fim >= atual.valor {
            let minimo = max(inicio, atual.valor + 1)
            let futuras = try contexto.fetch(FetchDescriptor<Revisao>(predicate: #Predicate {
                $0.concluidaEm == nil && $0.prevista >= minimo && $0.prevista <= fim
            }))
            for item in try ordenar(futuras.map { try $0.item() }) {
                dias[item.prevista, default: AgendaDia()].previstas.append(item)
            }
            if inicio <= atual.valor {
                dias[atual, default: AgendaDia()].previstas = try fila(abertas(ate: atual.valor))
            }
        }
        return AgendaMensal(dias: dias)
    }

    public func configurarLembrete(_ preferencia: PreferenciaLembrete) async throws {
        guard (0..<24).contains(preferencia.hora), (0..<60).contains(preferencia.minuto)
        else { throw Falha.data }
        let data = try JSONEncoder().encode(preferencia)
        defaults.set(data, forKey: Self.chave)
        lembrete = preferencia
        let tarefa = sincronizar(pedirPermissao: preferencia.ativo)
        await tarefa.value
        if let erroLembrete { throw NSError(domain: "StudyPlan.Lembrete", code: 1,
            userInfo: [NSLocalizedDescriptionKey: erroLembrete]) }
    }
    public func atualizarAoAtivarOuMudarDia() async throws {
        try recarregar()
        await sincronizar().value
    }
    @discardableResult private func sincronizar(pedirPermissao: Bool = false) -> Task<Void, Never> {
        geracao += 1
        let numero = geracao
        let anterior = tarefa
        let nova = Task { @MainActor [weak self] in
            await anterior?.value
            guard let self else { return }
            do {
                if pedirPermissao && self.lembrete.ativo { try await self.centro.autorizar() }
                guard numero == self.geracao else { return }
                let instante = self.agora()
                var itens: [ItemFila] = []
                if self.lembrete.ativo {
                    let limite = DiaCivil(instante).avancar(29).valor
                    itens = try self.fila(self.abertas(ate: limite))
                }
                let plano = PlanejadorLembretes.plano(itens: itens, preferencia: self.lembrete, agora: instante)
                try await self.centro.aplicar(plano, ativo: self.lembrete.ativo)
                if numero == self.geracao { self.erroLembrete = nil }
            } catch {
                if numero == self.geracao { self.erroLembrete = error.localizedDescription }
            }
        }
        tarefa = nova
        return nova
    }
}
#endif
