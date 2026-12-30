import Foundation
import Observation

/// Nome (UserDefaults), chave da API (Keychain) e cronômetro em andamento.
@MainActor
@Observable
final class Ajustes {
    private static let chaveDoNome = "nomeDaPessoa"
    private static let chaveDoCronometro = "inicioDoCronometro"

    private(set) var nome: String
    private(set) var chaveDaAPI: String
    /// Guardado para o tempo continuar contando com o app fechado.
    var inicioDoCronometro: Date? {
        didSet { padroes.set(inicioDoCronometro, forKey: Self.chaveDoCronometro) }
    }

    private let padroes: UserDefaults
    private let cofre: any ArmazenamentoDeToken

    init(padroes: UserDefaults = .standard, cofre: any ArmazenamentoDeToken) {
        self.padroes = padroes
        self.cofre = cofre
        nome = padroes.string(forKey: Self.chaveDoNome) ?? ""
        chaveDaAPI = cofre.ler() ?? ""
        inicioDoCronometro = padroes.object(forKey: Self.chaveDoCronometro) as? Date
    }

    func salvar(nome novoNome: String, chave novaChave: String) throws {
        let chaveLimpa = novaChave.trimmingCharacters(in: .whitespacesAndNewlines)
        if chaveLimpa.isEmpty {
            try cofre.apagar()
        } else {
            try cofre.salvar(chaveLimpa)
        }
        chaveDaAPI = chaveLimpa
        nome = novoNome.trimmingCharacters(in: .whitespacesAndNewlines)
        padroes.set(nome, forKey: Self.chaveDoNome)
    }
}
