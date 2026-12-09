import Foundation

struct ConfiguracaoAPI: Equatable, Sendable {
    let baseURL: URL
    let token: String
}

enum AmbienteAPNs: String, Codable, Sendable {
    case sandbox, producao

    /// Builds de depuração usam o APNs de testes; TestFlight e App Store usam o de produção.
    static var atual: AmbienteAPNs {
        #if DEBUG
        .sandbox
        #else
        .producao
        #endif
    }
}

protocol EditaisAPI: Sendable {
    func listar(_ filtros: FiltrosEditais, pagina: Int, porPagina: Int) async throws -> PaginaDeEditais
    func obter(id: Int) async throws -> Edital
    func marcarFavorito(id: Int, _ valor: Bool) async throws -> Edital
    func marcarVisto(id: Int, _ valor: Bool) async throws -> Edital
    func orgaos() async throws -> [String]
    func registrarDispositivo(token: String, ambiente: AmbienteAPNs) async throws
    func testarConexao() async throws
    func saude() async throws -> Saude
}

struct APIClient: EditaisAPI {
    private let sessao: URLSession
    private let configuracao: @Sendable () async -> ConfiguracaoAPI?

    init(
        sessao: URLSession = APIClient.sessaoPadrao,
        configuracao: @escaping @Sendable () async -> ConfiguracaoAPI?
    ) {
        self.sessao = sessao
        self.configuracao = configuracao
    }

    static let sessaoPadrao: URLSession = {
        let opcoes = URLSessionConfiguration.ephemeral
        opcoes.timeoutIntervalForRequest = 20
        opcoes.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: opcoes)
    }()

    func listar(_ filtros: FiltrosEditais, pagina: Int, porPagina: Int) async throws -> PaginaDeEditais {
        let parametros = filtros.parametros + [
            URLQueryItem(name: "pagina", value: String(pagina)),
            URLQueryItem(name: "por_pagina", value: String(porPagina)),
        ]
        return try decodificar(await enviar("GET", "api/editais", parametros: parametros))
    }

    func obter(id: Int) async throws -> Edital {
        try decodificar(await enviar("GET", "api/editais/\(id)"))
    }

    func marcarFavorito(id: Int, _ valor: Bool) async throws -> Edital {
        try decodificar(await enviar(valor ? "POST" : "DELETE", "api/editais/\(id)/favorito"))
    }

    func marcarVisto(id: Int, _ valor: Bool) async throws -> Edital {
        try decodificar(await enviar(valor ? "POST" : "DELETE", "api/editais/\(id)/visto"))
    }

    func orgaos() async throws -> [String] {
        let lista: ListaDeOrgaos = try decodificar(await enviar("GET", "api/orgaos"))
        return lista.itens
    }

    func registrarDispositivo(token: String, ambiente: AmbienteAPNs) async throws {
        let corpo = try JSONEncoder.contrato.encode(["ambiente": ambiente.rawValue])
        _ = try await enviar("PUT", "api/dispositivos/\(token)", corpo: corpo)
    }

    func saude() async throws -> Saude {
        try decodificar(await enviar("GET", "api/health", autenticado: false))
    }

    /// Primeiro verifica se o servidor responde; depois, se o token é aceito.
    func testarConexao() async throws {
        _ = try await saude()
        _ = try await listar(FiltrosEditais(), pagina: 1, porPagina: 1)
    }

    private func decodificar<T: Decodable>(_ dados: Data) throws -> T {
        do {
            return try JSONDecoder.contrato.decode(T.self, from: dados)
        } catch {
            throw APIError.respostaInvalida
        }
    }

    private func enviar(
        _ metodo: String,
        _ caminho: String,
        parametros: [URLQueryItem] = [],
        corpo: Data? = nil,
        autenticado: Bool = true
    ) async throws -> Data {
        guard let atual = await configuracao() else { throw APIError.naoConfigurado }
        guard atual.baseURL.scheme?.lowercased() == "https" else { throw APIError.enderecoInseguro }

        guard var componentes = URLComponents(
            url: atual.baseURL.appending(path: caminho), resolvingAgainstBaseURL: false)
        else { throw APIError.respostaInvalida }
        if !parametros.isEmpty {
            componentes.queryItems = parametros
            // URLComponents deixa "+" literal, que o servidor leria como espaço.
            componentes.percentEncodedQuery = componentes.percentEncodedQuery?
                .replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = componentes.url else { throw APIError.respostaInvalida }

        var pedido = URLRequest(url: url)
        pedido.httpMethod = metodo
        pedido.setValue("application/json", forHTTPHeaderField: "Accept")
        if autenticado {
            pedido.setValue("Bearer \(atual.token)", forHTTPHeaderField: "Authorization")
        }
        if let corpo {
            pedido.httpBody = corpo
            pedido.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let dados: Data
        let resposta: URLResponse
        do {
            (dados, resposta) = try await sessao.data(for: pedido)
        } catch let erro as URLError {
            switch erro.code {
            case .cancelled:
                throw CancellationError()
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
                 .internationalRoamingOff:
                throw APIError.semConexao
            default:
                throw APIError.servidorIndisponivel
            }
        }

        guard let http = resposta as? HTTPURLResponse else { throw APIError.respostaInvalida }
        switch http.statusCode {
        case 200..<300:
            return dados
        case 401:
            throw APIError.tokenInvalido
        case 404:
            throw APIError.naoEncontrado
        case 500...:
            throw APIError.servidorIndisponivel
        default:
            if let recusa = try? JSONDecoder.contrato.decode(RespostaDeErro.self, from: dados) {
                throw APIError.requisicaoRecusada(recusa.erro.mensagem)
            }
            throw APIError.respostaInvalida
        }
    }
}
