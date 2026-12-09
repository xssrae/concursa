import Observation
import UIKit
import UserNotifications

/// Leva os eventos de push do AppDelegate até as telas.
@MainActor
@Observable
final class RoteadorDePush {
    static let compartilhado = RoteadorDePush()

    var editalPendente: Int?
    var tokenDoDispositivo: String?
    private(set) var avisosRecebidos = 0

    func registrarAviso() {
        avisosRecebidos += 1
    }

    /// Toque em uma notificação. O aviso de resumo não traz `edital_id`.
    func tocar(editalID: Int?) {
        if let editalID {
            editalPendente = editalID
        } else {
            registrarAviso()
        }
    }
}

@MainActor
enum Notificacoes {
    static func solicitar() async {
        let centro = UNUserNotificationCenter.current()
        let permitido = (try? await centro.requestAuthorization(options: [.alert, .sound])) ?? false
        if permitido {
            UIApplication.shared.registerForRemoteNotifications()
        }
    }
}
