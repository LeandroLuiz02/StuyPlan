import SwiftUI
import StudyPlanCore
import UIKit

@main
struct StudyPlanApp: App {
    var body: some Scene {
        WindowGroup { InicializacaoView() }
    }
}

@MainActor
private struct InicializacaoView: View {
    @Environment(\.scenePhase) private var fase
    @State private var store: StudyStore?
    @State private var erro: String?
    @State private var erroAtualizacao: String?

    var body: some View {
        Group {
            if let store {
                RootView(store: store)
            } else if let erro {
                ContentUnavailableView {
                    Label("Não foi possível abrir os estudos", systemImage: "externaldrive")
                } description: {
                    Text(erro)
                } actions: {
                    Button("Tentar novamente") { carregar() }
                }
            } else {
                ProgressView("Abrindo estudos…")
            }
        }
        .task {
            if store == nil { carregar() }
        }
        .task(id: fase) {
            guard fase == .active, store != nil else { return }
            await atualizar()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            Task { await atualizar() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            Task { await atualizar() }
        }
        .alert("Não foi possível atualizar", isPresented: Binding(
            get: { erroAtualizacao != nil }, set: { if !$0 { erroAtualizacao = nil } }
        )) {
            Button("Tentar novamente") { Task { await atualizar() } }
            Button("Fechar", role: .cancel) {}
        } message: { Text(erroAtualizacao ?? "") }
    }

    private func carregar() {
        do {
            let container = try StudyDatabase.container()
            store = try StudyStore(container: container)
            erro = nil
            Task { await atualizar() }
        } catch {
            erro = error.localizedDescription
        }
    }

    private func atualizar() async {
        do { try await store?.atualizarAoAtivarOuMudarDia() }
        catch { erroAtualizacao = error.localizedDescription }
    }
}
