import Foundation
import Security

protocol ArmazenamentoDeToken {
    func ler() -> String?
    func salvar(_ token: String) throws
    func apagar() throws
}

struct ErroDeKeychain: LocalizedError {
    let status: OSStatus

    var errorDescription: String? {
        String(localized: "Não foi possível acessar o Keychain (código \(Int(status))).")
    }
}

struct KeychainStore: ArmazenamentoDeToken {
    let servico: String

    private var consulta: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servico,
            kSecAttrAccount as String: "chave-da-anthropic",
        ]
    }

    func ler() -> String? {
        var busca = consulta
        busca[kSecReturnData as String] = true
        busca[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(busca as CFDictionary, &item) == errSecSuccess,
              let dados = item as? Data
        else { return nil }
        return String(data: dados, encoding: .utf8)
    }

    func salvar(_ token: String) throws {
        let atributos: [String: Any] = [
            kSecValueData as String: Data(token.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        var status = SecItemUpdate(consulta as CFDictionary, atributos as CFDictionary)
        if status == errSecItemNotFound {
            let novo = consulta.merging(atributos) { _, valor in valor }
            status = SecItemAdd(novo as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw ErroDeKeychain(status: status) }
    }

    func apagar() throws {
        let status = SecItemDelete(consulta as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw ErroDeKeychain(status: status)
        }
    }
}

#if DEBUG
/// Usado em testes e na demonstração: nada é gravado no aparelho.
final class CofreEmMemoria: ArmazenamentoDeToken {
    private var token: String?

    init(_ token: String? = nil) {
        self.token = token
    }

    func ler() -> String? { token }
    func salvar(_ token: String) throws { self.token = token }
    func apagar() throws { token = nil }
}
#endif
