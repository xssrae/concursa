import Foundation

enum APIError: Error, Equatable, Sendable {
    case naoConfigurado
    case enderecoInseguro
    case semConexao
    case tokenInvalido
    case servidorIndisponivel
    case naoEncontrado
    case respostaInvalida
    case requisicaoRecusada(String)

    init(_ erro: Error) {
        self = (erro as? APIError) ?? .respostaInvalida
    }

    var mensagem: String {
        switch self {
        case .naoConfigurado:
            String(localized: "Informe o endereço do servidor e o token em Configurações.")
        case .enderecoInseguro:
            String(localized: "O endereço do servidor precisa começar com https://.")
        case .semConexao:
            String(localized: "Sem conexão com a internet.")
        case .tokenInvalido:
            String(localized: "Token de acesso inválido.")
        case .servidorIndisponivel:
            String(localized: "O servidor não está disponível.")
        case .naoEncontrado:
            String(localized: "Edital não encontrado no servidor.")
        case .respostaInvalida:
            String(localized: "O servidor respondeu em um formato inesperado.")
        case .requisicaoRecusada(let detalhe):
            detalhe
        }
    }
}
