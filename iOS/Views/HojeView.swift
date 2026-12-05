import SwiftUI
import StudyPlanCore
import UIKit

@MainActor
struct HojeView: View {
    let store: StudyStore
    @State private var ultima: (recibo: Recibo, topico: TopicoResumo)?
    @State private var preferencias = false
    @State private var erro: String?
    @Environment(\.accessibilityReduceMotion) private var reduzirMovimento

    var body: some View {
        Group {
            if store.filaDeHoje.isEmpty {
                ContentUnavailableView("Tudo em dia", systemImage: "checkmark.circle",
                                       description: Text("Nenhum tópico aguarda revisão hoje."))
            } else {
                List(store.filaDeHoje) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        LinhaTopico(topico: item.topico)
                        if item.prevista < DiaCivil(Date()) {
                            Text("Atrasado desde \(DatasUI.texto(item.prevista))")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Button {
                            do {
                                let recibo = try store.concluir(revisaoID: item.id)
                                ultima = (recibo, item.topico)
                                UIAccessibility.post(notification: .announcement, argument: "\(item.topico.titulo) revisado")
                            } catch { erro = error.localizedDescription }
                        } label: {
                            Label("Revisado", systemImage: "checkmark")
                                .frame(minHeight: 36)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Marcar \(item.topico.titulo) como revisado")
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .animation(reduzirMovimento ? nil : .easeOut(duration: 0.2), value: store.filaDeHoje)
        .navigationTitle("Hoje")
        .toolbar {
            Button { preferencias = true } label: { Label("Lembretes", systemImage: "bell") }
        }
        .safeAreaInset(edge: .bottom) {
            if let ultima {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Revisado: \(ultima.topico.titulo)").font(.subheadline.bold())
                    HStack {
                        Menu("Dificuldade: \(ultima.topico.dificuldade.rotulo)") {
                            ForEach(Dificuldade.allCases, id: \.self) { nivel in
                                Button(nivel.rotulo) {
                                    do {
                                        try store.ajustarDificuldade(nivel, recibo: ultima.recibo)
                                        self.ultima = nil
                                    } catch { erro = error.localizedDescription }
                                }
                            }
                        }
                        Spacer()
                        Button { self.ultima = nil } label: {
                            Image(systemName: "xmark.circle").frame(width: 44, height: 44)
                        }.accessibilityLabel("Fechar confirmação")
                    }
                }
                .padding(.horizontal).padding(.top, 8).background(.regularMaterial)
            }
        }
        .sheet(isPresented: $preferencias) { LembretesView(store: store) }
        .erroDeOperacao($erro)
    }
}

@MainActor
private struct LembretesView: View {
    let store: StudyStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var ativo: Bool
    @State private var horario: Date
    @State private var salvando = false
    @State private var erro: String?

    init(store: StudyStore) {
        self.store = store
        let p = store.lembrete
        _ativo = State(initialValue: p.ativo)
        _horario = State(initialValue: DatasUI.calendario.date(bySettingHour: p.hora, minute: p.minuto,
                                                               second: 0, of: Date()) ?? Date())
    }

    var body: some View {
        NavigationStack {
            Form {
                Toggle("Lembrete diário", isOn: $ativo)
                if ativo {
                    DatePicker("Horário", selection: $horario, displayedComponents: .hourAndMinute)
                }
                if let aviso = store.erroLembrete {
                    Section {
                        Text(aviso)
                        Button("Abrir Ajustes do iPhone") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                }
            }
            .navigationTitle("Lembretes")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        salvando = true
                        Task { @MainActor in
                            defer { salvando = false }
                            let c = DatasUI.calendario.dateComponents([.hour, .minute], from: horario)
                            do {
                                try await store.configurarLembrete(.init(ativo: ativo, hora: c.hour!, minuto: c.minute!))
                                dismiss()
                            } catch { erro = error.localizedDescription }
                        }
                    }
                }
            }
            .disabled(salvando)
            .interactiveDismissDisabled(salvando)
            .erroDeOperacao($erro)
        }
    }
}
