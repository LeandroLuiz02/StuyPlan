import SwiftUI
import StudyPlanCore

private enum EditorMateria: Identifiable {
    case nova, existente(MateriaResumo)
    var id: String {
        switch self { case .nova: return "nova"; case .existente(let m): return m.id.uuidString }
    }
    var materia: MateriaResumo? { if case let .existente(m) = self { return m }; return nil }
}

@MainActor
struct MateriasView: View {
    let store: StudyStore
    @State private var editor: EditorMateria?
    @State private var excluir: MateriaResumo?
    @State private var erro: String?

    var body: some View {
        List(store.materias) { materia in
            NavigationLink {
                TopicosView(store: store, materiaID: materia.id)
            } label: {
                Label { Text(materia.nome) } icon: {
                    Image(systemName: "book.closed.fill").foregroundStyle(AparenciaMateria.cor(materia.corID))
                }
            }
            .swipeActions(allowsFullSwipe: false) {
                Button("Excluir", role: .destructive) { excluir = materia }
                Button("Editar") { editor = .existente(materia) }.tint(.indigo)
            }
            .accessibilityAction(named: "Editar matéria") { editor = .existente(materia) }
            .accessibilityAction(named: "Excluir matéria") { excluir = materia }
        }
        .overlay {
            if store.materias.isEmpty {
                ContentUnavailableView("Nenhuma matéria", systemImage: "books.vertical",
                    description: Text("Adicione uma matéria para organizar seus tópicos."))
            }
        }
        .navigationTitle("Matérias")
        .toolbar {
            Button { editor = .nova } label: { Label("Adicionar matéria", systemImage: "plus") }
                .accessibilityIdentifier("materia.adicionar")
        }
        .sheet(item: $editor) { FormMateria(store: store, materia: $0.materia) }
        .confirmationDialog("Excluir matéria?", isPresented: Binding(get: { excluir != nil },
            set: { if !$0 { excluir = nil } }), titleVisibility: .visible, presenting: excluir) { m in
                Button("Excluir matéria", role: .destructive) {
                    do { try store.excluirMateria(id: m.id) } catch { erro = error.localizedDescription }
                }
                Button("Cancelar", role: .cancel) {}
            } message: { m in Text("Os tópicos, agendamentos e históricos de \(m.nome) serão excluídos.") }
        .erroDeOperacao($erro)
    }
}

@MainActor
private struct FormMateria: View {
    let store: StudyStore
    let materia: MateriaResumo?
    @State private var nome: String
    @State private var cor: String
    @State private var erro: String?
    @Environment(\.dismiss) private var dismiss

    init(store: StudyStore, materia: MateriaResumo?) {
        self.store = store
        self.materia = materia
        _nome = State(initialValue: materia?.nome ?? "")
        _cor = State(initialValue: materia?.corID ?? "azul")
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nome da matéria", text: $nome).accessibilityIdentifier("materia.nome")
                Picker("Cor", selection: $cor) {
                    ForEach(AparenciaMateria.allCases, id: \.rawValue) { opcao in
                        Label { Text(opcao.rawValue.capitalized) } icon: {
                            Image(systemName: "circle.fill").foregroundStyle(opcao.cor)
                        }.tag(opcao.rawValue)
                    }
                }
            }
            .navigationTitle(materia == nil ? "Nova matéria" : "Editar matéria")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        do {
                            if let materia { try store.editarMateria(id: materia.id, nome: nome, corID: cor) }
                            else { _ = try store.criarMateria(nome: nome, corID: cor) }
                            dismiss()
                        } catch { erro = error.localizedDescription }
                    }
                    .disabled(nome.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("formulario.salvar")
                }
            }
            .erroDeOperacao($erro)
        }
    }
}

@MainActor
private struct TopicosView: View {
    let store: StudyStore
    let materiaID: UUID
    @State private var criar = false
    @State private var editarMateria: MateriaResumo?

    var body: some View {
        let topicos = store.topicos(da: materiaID)
        let materia = store.materias.first { $0.id == materiaID }
        List(topicos) { t in
            NavigationLink { DetalheView(store: store, topicoID: t.id) } label: { LinhaTopico(topico: t) }
        }
        .overlay {
            if topicos.isEmpty {
                ContentUnavailableView("Nenhum tópico", systemImage: "text.book.closed",
                                       description: Text("Adicione o primeiro tópico desta matéria."))
            }
        }
        .navigationTitle(materia?.nome ?? "Tópicos")
        .toolbar {
            Button { editarMateria = materia } label: { Label("Editar matéria", systemImage: "pencil") }
            Button { criar = true } label: { Label("Adicionar tópico", systemImage: "plus") }
                .accessibilityIdentifier("topico.adicionar")
        }
        .sheet(isPresented: $criar) { FormTopico(store: store, modo: .criar(materiaID)) }
        .sheet(item: $editarMateria) { FormMateria(store: store, materia: $0) }
    }
}

private enum ModoTopico: Identifiable {
    case criar(UUID), editar(DetalheTopico), corrigir(DetalheTopico)
    var id: String {
        switch self {
        case .criar(let id): return "criar-\(id)"
        case .editar(let d): return "editar-\(d.topico.id)"
        case .corrigir(let d): return "corrigir-\(d.topico.id)"
        }
    }
}

@MainActor
private struct DetalheView: View {
    let store: StudyStore
    let topicoID: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var editor: ModoTopico?
    @State private var excluir = false
    @State private var erro: String?

    var body: some View {
        Group {
            switch Result(catching: { try store.detalhe(do: topicoID) }) {
            case .failure(let falha):
                ContentUnavailableView("Tópico indisponível", systemImage: "exclamationmark.circle",
                                       description: Text(falha.localizedDescription))
            case .success(let d):
                List {
                    Section {
                        LinhaTopico(topico: d.topico)
                        LabeledContent("Estudo inicial", value: DatasUI.texto(d.estudoInicial))
                    }
                    Section("Revisões pendentes") {
                        if d.pendencias.isEmpty { Text("Nenhuma revisão pendente.").foregroundStyle(.secondary) }
                        ForEach(d.pendencias) { Text(DatasUI.texto($0.prevista)) }
                    }
                    Section("Histórico") {
                        if d.historico.isEmpty { Text("Nenhuma revisão concluída.").foregroundStyle(.secondary) }
                        ForEach(d.historico) { sessao in
                            VStack(alignment: .leading) {
                                Text(DatasUI.texto(sessao.diaEfetivo))
                                Text(sessao.topico.dificuldade.rotulo).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Section {
                        Button("Editar tópico") { editor = .editar(d) }
                        if d.historico.isEmpty {
                            Button("Corrigir estudo inicial ou dificuldade") { editor = .corrigir(d) }
                        }
                        Button("Excluir tópico", role: .destructive) { excluir = true }
                    }
                }
            }
        }
        .navigationTitle("Tópico")
        .sheet(item: $editor) { FormTopico(store: store, modo: $0) }
        .confirmationDialog("Excluir tópico e histórico?", isPresented: $excluir, titleVisibility: .visible) {
            Button("Excluir tópico", role: .destructive) {
                do { try store.excluirTopico(id: topicoID); dismiss() } catch { erro = error.localizedDescription }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Todas as revisões concluídas e pendentes deste tópico serão excluídas.") }
        .erroDeOperacao($erro)
    }
}

@MainActor
private struct FormTopico: View {
    let store: StudyStore
    private let modo: ModoTopico
    @State private var materia: UUID
    @State private var titulo: String
    @State private var data: Date
    @State private var nivel: Dificuldade
    @State private var erro: String?
    @Environment(\.dismiss) private var dismiss

    init(store: StudyStore, modo: ModoTopico) {
        self.store = store
        self.modo = modo
        switch modo {
        case .criar(let id):
            _materia = State(initialValue: id)
            _titulo = State(initialValue: "")
            _data = State(initialValue: Date())
            _nivel = State(initialValue: .mediano)
        case .editar(let d), .corrigir(let d):
            _materia = State(initialValue: d.topico.materia.id)
            _titulo = State(initialValue: d.topico.titulo)
            _data = State(initialValue: min(DatasUI.data(d.estudoInicial), Date()))
            _nivel = State(initialValue: d.topico.dificuldade)
        }
    }

    private var agenda: Bool { if case .editar = modo { return false }; return true }
    private var cadastro: Bool { if case .corrigir = modo { return false }; return true }
    private var cabecalho: String {
        switch modo { case .criar: return "Novo tópico"; case .editar: return "Editar tópico"; case .corrigir: return "Estudo inicial" }
    }

    var body: some View {
        NavigationStack {
            Form {
                if cadastro {
                    TextField("Título do tópico", text: $titulo).accessibilityIdentifier("topico.titulo")
                    Picker("Matéria", selection: $materia) {
                        ForEach(store.materias) { m in Text(m.nome).tag(m.id) }
                    }
                }
                if agenda {
                    DatePicker("Estudo inicial", selection: $data, in: ...Date(), displayedComponents: .date)
                    Picker("Dificuldade", selection: $nivel) {
                        ForEach(Dificuldade.allCases, id: \.self) { Text($0.rotulo).tag($0) }
                    }
                    Section("Datas de revisão") {
                        ForEach(store.previa(estudoInicial: DiaCivil(data), dificuldade: nivel), id: \.self) {
                            Text(DatasUI.texto($0))
                        }
                    }
                }
            }
            .navigationTitle(cabecalho)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") { salvar() }
                        .disabled(cadastro && titulo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("formulario.salvar")
                }
            }
            .erroDeOperacao($erro)
        }
    }

    private func salvar() {
        do {
            switch modo {
            case .criar:
                _ = try store.criarTopico(materiaID: materia, titulo: titulo, estudoInicial: DiaCivil(data), dificuldade: nivel)
            case .editar(let d):
                try store.editarTopico(id: d.topico.id, titulo: titulo, materiaID: materia)
            case .corrigir(let d):
                try store.corrigirEstudoInicial(id: d.topico.id, dia: DiaCivil(data), dificuldade: nivel)
            }
            dismiss()
        } catch { erro = error.localizedDescription }
    }
}
