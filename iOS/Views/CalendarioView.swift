import SwiftUI
import StudyPlanCore

@MainActor
struct CalendarioView: View {
    let store: StudyStore
    @State private var selecionado = DiaCivil(Date())
    @State private var agenda: AgendaMensal?
    @State private var erro: String?
    @Environment(\.dynamicTypeSize) private var tamanho

    private var primeiro: DiaCivil { selecionado.avancar(1 - (selecionado.componentes.day ?? 1)) }
    private var primeiroDate: Date { DatasUI.data(primeiro) }
    private var mes: String {
        primeiroDate.formatted(.dateTime.locale(Locale(identifier: "pt_BR")).month(.wide).year()).capitalized
    }
    private var dias: [DiaCivil] {
        let faixa = DatasUI.calendario.range(of: .day, in: .month, for: primeiroDate) ?? 1..<29
        return faixa.map { primeiro.avancar($0 - 1) }
    }
    private var espacos: Int {
        let cal = DatasUI.calendario
        return (cal.component(.weekday, from: primeiroDate) - cal.firstWeekday + 7) % 7
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Button { mover(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                        .accessibilityLabel("Mês anterior")
                    Spacer()
                    Text(mes).font(.headline).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { mover(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                        .accessibilityLabel("Próximo mês")
                }
                .buttonStyle(.borderless)
                if tamanho.isAccessibilitySize {
                    DatePicker("Escolher dia", selection: Binding(get: { DatasUI.data(selecionado) },
                        set: { selecionado = DiaCivil($0) }), displayedComponents: .date)
                    ForEach(dias.filter { temAtividade($0) }, id: \.self) { dia in
                        Button { selecionado = dia } label: { Text(rotulo(dia)) }
                            .accessibilityAddTraits(dia == selecionado ? .isSelected : [])
                    }
                } else {
                    let colunas = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
                    LazyVGrid(columns: colunas, spacing: 3) {
                        let cal = DatasUI.calendario
                        ForEach(0..<7, id: \.self) { i in
                            Text(cal.shortStandaloneWeekdaySymbols[(i + cal.firstWeekday - 1) % 7])
                                .font(.caption2).foregroundStyle(.secondary).accessibilityHidden(true)
                        }
                        ForEach(0..<espacos, id: \.self) { _ in Color.clear.frame(height: 1) }
                        ForEach(dias, id: \.self) { dia in
                            Button { selecionado = dia } label: {
                                VStack(spacing: 3) {
                                    Text(String(dia.componentes.day ?? 1))
                                        .font(.body.monospacedDigit())
                                    HStack(spacing: 3) {
                                        if !(agenda?.dias[dia]?.previstas.isEmpty ?? true) {
                                            Circle().fill(Color.accentColor).frame(width: 6, height: 6)
                                        }
                                        if !(agenda?.dias[dia]?.concluidas.isEmpty ?? true) {
                                            Image(systemName: "checkmark").font(.system(size: 8, weight: .bold))
                                        }
                                    }.frame(height: 8)
                                }.frame(maxWidth: .infinity, minHeight: 44)
                                .background(dia == selecionado ? Color.accentColor.opacity(0.15) : .clear,
                                            in: RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(rotulo(dia))
                            .accessibilityAddTraits(dia == selecionado ? .isSelected : [])
                        }
                    }
                    HStack {
                        Label("Previstas", systemImage: "circle.fill")
                        Label("Concluídas", systemImage: "checkmark")
                    }.font(.caption).foregroundStyle(.secondary)
                }
            }
            Section(DatasUI.texto(selecionado)) {
                if let erro {
                    Text(erro)
                    Button("Tentar novamente") { carregar() }
                } else if let agenda {
                    let info = agenda.dias[selecionado]
                    if selecionado < DiaCivil(Date()) {
                        if let sessoes = info?.concluidas, !sessoes.isEmpty {
                            ForEach(sessoes) { LinhaTopico(topico: $0.topico) }
                        } else { Text("Nenhuma revisão concluída.").foregroundStyle(.secondary) }
                    } else {
                        if let previstas = info?.previstas, !previstas.isEmpty {
                            ForEach(previstas) { item in
                                VStack(alignment: .leading) {
                                    LinhaTopico(topico: item.topico)
                                    if item.prevista < selecionado {
                                        Text("Previsto para \(DatasUI.texto(item.prevista))")
                                            .font(.footnote).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        } else { Text("Nenhuma revisão pendente.").foregroundStyle(.secondary) }
                        if selecionado == DiaCivil(Date()), let sessoes = info?.concluidas, !sessoes.isEmpty {
                            Text("Concluídas hoje").font(.subheadline.bold()).accessibilityAddTraits(.isHeader)
                            ForEach(sessoes) { LinhaTopico(topico: $0.topico) }
                        }
                    }
                } else { ProgressView() }
            }
        }
        .navigationTitle("Calendário")
        .toolbar { Button("Hoje") { selecionado = DiaCivil(Date()) } }
        .onChange(of: primeiro, initial: true) { _, _ in carregar() }
        .onChange(of: store.versao) { _, _ in carregar() }
    }

    private func mover(_ direcao: Int) {
        if let data = DatasUI.calendario.date(byAdding: .month, value: direcao, to: primeiroDate) {
            selecionado = DiaCivil(data)
        }
    }

    private func carregar() {
        do {
            agenda = try store.calendario(mesQueContem: selecionado)
            erro = nil
        } catch {
            agenda = nil
            erro = error.localizedDescription
        }
    }

    private func temAtividade(_ dia: DiaCivil) -> Bool {
        guard let info = agenda?.dias[dia] else { return false }
        return !info.previstas.isEmpty || !info.concluidas.isEmpty
    }

    private func rotulo(_ dia: DiaCivil) -> String {
        let info = agenda?.dias[dia]
        return "\(DatasUI.texto(dia)). Previstas: \(info?.previstas.count ?? 0). Concluídas: \(info?.concluidas.count ?? 0)."
    }
}
