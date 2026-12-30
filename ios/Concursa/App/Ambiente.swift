import SwiftData
import SwiftUI

/// Monta os serviços compartilhados entre as janelas.
@MainActor
final class Ambiente {
    let ajustes: Ajustes
    let ia: any ServicoDeIA
    let container: ModelContainer

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTesting") {
            // Dados fictícios, sem rede, Keychain nem disco.
            let padroes = UserDefaults(suiteName: "uiTesting") ?? .standard
            padroes.removePersistentDomain(forName: "uiTesting")
            ajustes = Ajustes(padroes: padroes, cofre: CofreEmMemoria())
            ia = IADeDemonstracao()
            container = Self.criar(emMemoria: true)
            Demonstracao.preencher(container.mainContext)
            return
        }
        #endif
        let cofre = KeychainStore(servico: Bundle.main.bundleIdentifier ?? "Concursa")
        let ajustesDoAparelho = Ajustes(cofre: cofre)
        ajustes = ajustesDoAparelho
        ia = ServicoClaude(
            cliente: ClienteClaude(chave: { await ajustesDoAparelho.chaveDaAPI }))
        container = Self.criar(emMemoria: false)
    }

    private static func criar(emMemoria: Bool) -> ModelContainer {
        do {
            return try Esquema.criarContainer(emMemoria: emMemoria)
        } catch {
            // Sem apagar nada: os dados ficam no disco para uma versão corrigida.
            fatalError("Não foi possível abrir os dados de estudo: \(error)")
        }
    }
}

extension EnvironmentValues {
    @Entry var ia: any ServicoDeIA = ServicoClaude(cliente: ClienteClaude(chave: { nil }))
}
