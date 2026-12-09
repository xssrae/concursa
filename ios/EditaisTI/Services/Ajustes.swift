import Foundation
import Observation

/// Endereço do servidor e nome (UserDefaults) e token (Keychain).
@MainActor
@Observable
final class Ajustes {
    private static let chaveDoEndereco = "enderecoDoServidor"
    private static let chaveDoNome = "nomeDaPessoa"

    private(set) var endereco: String
    private(set) var token: String
    /// Usado só na saudação; não vai para o servidor.
    private(set) var nome: String

    private let padroes: UserDefaults
    private let cofre: any ArmazenamentoDeToken

    init(padroes: UserDefaults = .standard, cofre: any ArmazenamentoDeToken) {
        self.padroes = padroes
        self.cofre = cofre
        endereco = padroes.string(forKey: Self.chaveDoEndereco) ?? ""
        token = cofre.ler() ?? ""
        nome = padroes.string(forKey: Self.chaveDoNome) ?? ""
    }

    var configuracao: ConfiguracaoAPI? {
        guard let url = Self.validar(endereco), !token.isEmpty else { return nil }
        return ConfiguracaoAPI(baseURL: url, token: token)
    }

    /// Só HTTPS com um host é aceito.
    static func validar(_ texto: String) -> URL? {
        let limpo = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: limpo), url.scheme?.lowercased() == "https",
              let host = url.host(), !host.isEmpty
        else { return nil }
        return url
    }

    func salvarNome(_ novoNome: String) {
        nome = novoNome.trimmingCharacters(in: .whitespacesAndNewlines)
        padroes.set(nome, forKey: Self.chaveDoNome)
    }

    func salvar(endereco novoEndereco: String, token novoToken: String) throws {
        let enderecoLimpo = novoEndereco.trimmingCharacters(in: .whitespacesAndNewlines)
        let tokenLimpo = novoToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if tokenLimpo.isEmpty {
            try cofre.apagar()
        } else {
            try cofre.salvar(tokenLimpo)
        }
        padroes.set(enderecoLimpo, forKey: Self.chaveDoEndereco)
        endereco = enderecoLimpo
        token = tokenLimpo
    }
}
