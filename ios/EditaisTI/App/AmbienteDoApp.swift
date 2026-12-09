import Foundation
import SwiftData

/// Monta os serviços compartilhados entre as janelas.
@MainActor
final class AmbienteDoApp {
    let ajustes: Ajustes
    let api: any EditaisAPI
    let cache: any CacheDeEditais
    let roteador: RoteadorDePush
    let emTesteDeInterface: Bool

    init() {
        roteador = RoteadorDePush.compartilhado
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTesting") {
            // Dados fictícios, sem rede, Keychain nem disco.
            let padroes = UserDefaults(suiteName: "uiTesting") ?? .standard
            ajustes = Ajustes(padroes: padroes, cofre: CofreEmMemoria())
            api = APIDeDemonstracao()
            cache = CacheSwiftData(container: Self.criarContainer(emMemoria: true))
            emTesteDeInterface = true
            return
        }
        #endif
        let servico = Bundle.main.bundleIdentifier ?? "EditaisTI"
        let ajustesDoAparelho = Ajustes(cofre: KeychainStore(servico: servico))
        ajustes = ajustesDoAparelho
        api = APIClient(configuracao: { await ajustesDoAparelho.configuracao })
        cache = CacheSwiftData(container: Self.criarContainer(emMemoria: false))
        emTesteDeInterface = false
    }

    private static func criarContainer(emMemoria: Bool) -> ModelContainer {
        if let container = try? CacheSwiftData.criarContainer(emMemoria: emMemoria) {
            return container
        }
        do {
            return try CacheSwiftData.criarContainer(emMemoria: true)
        } catch {
            fatalError("Não foi possível criar o cache: \(error)")
        }
    }

    func registrarDispositivo() async {
        guard let token = roteador.tokenDoDispositivo, ajustes.configuracao != nil else { return }
        // Falha aqui não interrompe o uso; o registro é refeito na próxima abertura.
        try? await api.registrarDispositivo(token: token, ambiente: .atual)
    }
}
