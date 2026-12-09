import Foundation
import Observation

@MainActor
@Observable
final class ConfiguracoesViewModel {
    enum Teste: Equatable {
        case nenhum, testando, sucesso
        case falha(String)
    }

    var nome: String
    var endereco: String
    var token: String
    private(set) var teste: Teste = .nenhum
    private(set) var erroAoSalvar: String?

    private let ajustes: Ajustes
    private let criarAPI: (ConfiguracaoAPI) -> any EditaisAPI
    private let aoTrocarDeServidor: () -> Void

    init(
        ajustes: Ajustes,
        criarAPI: @escaping (ConfiguracaoAPI) -> any EditaisAPI = { configuracao in
            APIClient(configuracao: { configuracao })
        },
        aoTrocarDeServidor: @escaping () -> Void = {}
    ) {
        self.ajustes = ajustes
        self.criarAPI = criarAPI
        self.aoTrocarDeServidor = aoTrocarDeServidor
        nome = ajustes.nome
        endereco = ajustes.endereco
        token = ajustes.token
    }

    private var tokenLimpo: String {
        token.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Testa o que está digitado, mesmo antes de salvar.
    func testar() async {
        guard let url = Ajustes.validar(endereco) else {
            teste = .falha(APIError.enderecoInseguro.mensagem)
            return
        }
        guard !tokenLimpo.isEmpty else {
            teste = .falha(APIError.tokenInvalido.mensagem)
            return
        }
        teste = .testando
        do {
            try await criarAPI(ConfiguracaoAPI(baseURL: url, token: tokenLimpo)).testarConexao()
            teste = .sucesso
        } catch {
            teste = .falha(APIError(error).mensagem)
        }
    }

    func salvar() -> Bool {
        guard Ajustes.validar(endereco) != nil else {
            erroAoSalvar = APIError.enderecoInseguro.mensagem
            return false
        }
        let anterior = ajustes.endereco
        do {
            try ajustes.salvar(endereco: endereco, token: token)
        } catch {
            erroAoSalvar = error.localizedDescription
            return false
        }
        ajustes.salvarNome(nome)
        if !anterior.isEmpty && anterior != ajustes.endereco {
            aoTrocarDeServidor()
        }
        erroAoSalvar = nil
        return true
    }
}
