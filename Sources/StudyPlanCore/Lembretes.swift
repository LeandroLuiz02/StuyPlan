import Foundation

struct PedidoLembrete: Equatable {
    let dia: DiaCivil
    let hora, minuto: Int
    let total: Int
    let titulos: [String]
    var id: String { "StudyPlan.dia.\(dia.valor)" }
}
enum PlanejadorLembretes {
    static func plano(itens: [ItemFila], preferencia: PreferenciaLembrete, agora: Date,
                      fuso: TimeZone = .current) -> [PedidoLembrete] {
        guard preferencia.ativo else { return [] }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = fuso
        let hoje = DiaCivil(agora, fuso: fuso)
        return (0..<30).compactMap { distancia in
            let dia = hoje.avancar(distancia)
            guard let inicio = cal.date(from: dia.componentes),
                  let data = cal.date(bySettingHour: preferencia.hora, minute: preferencia.minuto,
                                      second: 0, of: inicio, matchingPolicy: .nextTime,
                                      repeatedTimePolicy: .first, direction: .forward),
                  data > agora,
                  DiaCivil(data, fuso: fuso) == dia else { return nil }
            var vistos = Set<UUID>()
            let nomes = itens.filter { $0.prevista <= dia && vistos.insert($0.topico.id).inserted }
                .map { $0.topico.titulo }.sorted()
            guard !nomes.isEmpty else { return nil }
            return PedidoLembrete(dia: dia, hora: cal.component(.hour, from: data),
                                  minuto: cal.component(.minute, from: data),
                                  total: nomes.count, titulos: Array(nomes.prefix(4)))
        }
    }
}

#if canImport(UserNotifications)
import UserNotifications

@MainActor protocol CentralLembretes {
    func autorizar() async throws
    func aplicar(_ pedidos: [PedidoLembrete], ativo: Bool) async throws
}
@MainActor struct CentralIOS: CentralLembretes {
    private let prefixo = "StudyPlan.dia."
    func autorizar() async throws {
        guard try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        else { throw Falha.permissao }
    }
    func aplicar(_ pedidos: [PedidoLembrete], ativo: Bool) async throws {
        let centro = UNUserNotificationCenter.current()
        let pendentes = await centro.pendingNotificationRequests()
        let ids = Set(pedidos.map(\.id))
        let antigas = pendentes.map(\.identifier).filter { $0.hasPrefix(prefixo) && !ids.contains($0) }
        if !antigas.isEmpty { centro.removePendingNotificationRequests(withIdentifiers: antigas) }
        guard ativo else { return }
        let settings = await centro.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional: break
        #if os(iOS)
        case .ephemeral: break
        #endif
        default: throw Falha.permissao
        }
        for p in pedidos {
            let texto = UNMutableNotificationContent()
            texto.title = p.total == 1 ? "1 tópico para revisar" : "\(p.total) tópicos para revisar"
            let nomes = p.titulos.map { String($0.prefix(70)) }.joined(separator: ", ")
            texto.body = p.total > p.titulos.count ? "\(nomes) e mais \(p.total - p.titulos.count)." : nomes
            texto.sound = .default
            var c = p.dia.componentes
            c.calendar = Calendar(identifier: .gregorian)
            c.hour = p.hora
            c.minute = p.minuto
            let trigger = UNCalendarNotificationTrigger(dateMatching: c, repeats: false)
            try await centro.add(UNNotificationRequest(identifier: p.id, content: texto, trigger: trigger))
        }
    }
}
#endif
