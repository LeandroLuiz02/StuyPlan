import SwiftUI
import StudyPlanCore

@MainActor
struct RootView: View {
    let store: StudyStore

    var body: some View {
        TabView {
            NavigationStack { HojeView(store: store) }
                .tabItem { Label("Hoje", systemImage: "checklist") }
            NavigationStack { CalendarioView(store: store) }
                .tabItem { Label("Calendário", systemImage: "calendar") }
            NavigationStack { MateriasView(store: store) }
                .tabItem { Label("Matérias", systemImage: "books.vertical") }
        }
        .environment(\.locale, Locale(identifier: "pt_BR"))
        .environment(\.calendar, DatasUI.calendario)
    }
}

enum AparenciaMateria: String, CaseIterable {
    case azul, verde, laranja, roxo, rosa, cinza
    var cor: Color {
        switch self {
        case .azul: return .blue
        case .verde: return .green
        case .laranja: return .orange
        case .roxo: return .purple
        case .rosa: return .pink
        case .cinza: return .gray
        }
    }
    static func cor(_ id: String) -> Color { Self(rawValue: id)?.cor ?? .secondary }
}

enum DatasUI {
    static var calendario: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "pt_BR")
        cal.timeZone = .autoupdatingCurrent
        return cal
    }
    static func data(_ dia: DiaCivil) -> Date {
        var c = dia.componentes
        c.hour = 12
        // Every DiaCivil delivered by the store is a valid Gregorian day.
        return calendario.date(from: c)!
    }
    static func texto(_ dia: DiaCivil) -> String {
        data(dia).formatted(.dateTime.locale(Locale(identifier: "pt_BR")).day().month(.wide).year())
    }
}

struct LinhaTopico: View {
    let topico: TopicoResumo

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(topico.titulo).font(.headline)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Circle().fill(AparenciaMateria.cor(topico.materia.corID))
                    .frame(width: 8, height: 8).accessibilityHidden(true)
                Text("\(topico.materia.nome) · \(topico.dificuldade.rotulo)")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    func erroDeOperacao(_ mensagem: Binding<String?>) -> some View {
        alert("Não foi possível concluir", isPresented: Binding(
            get: { mensagem.wrappedValue != nil },
            set: { if !$0 { mensagem.wrappedValue = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(mensagem.wrappedValue ?? "")
        }
    }
}
