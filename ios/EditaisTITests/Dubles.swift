import Foundation
import XCTest
@testable import EditaisTI

/// Servidor simulado para testar o APIClient sem rede.
final class MockURLProtocol: URLProtocol {
    static var responder: ((URLRequest) throws -> (Int, Data))?
    static var pedidos: [URLRequest] = []

    static func reiniciar() {
        responder = nil
        pedidos = []
    }

    static func sessao() -> URLSession {
        let opcoes = URLSessionConfiguration.ephemeral
        opcoes.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: opcoes)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.pedidos.append(request)
        do {
            guard let responder = Self.responder, let url = request.url else {
                throw URLError(.badServerResponse)
            }
            let (status, dados) = try responder(request)
            guard let resposta = HTTPURLResponse(
                url: url, statusCode: status, httpVersion: nil,
                headerFields: ["Content-Type": "application/json"])
            else { throw URLError(.badServerResponse) }
            client?.urlProtocol(self, didReceive: resposta, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: dados)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

extension URLRequest {
    /// Dentro de um URLProtocol o corpo chega como stream.
    var corpo: Data {
        if let httpBody { return httpBody }
        guard let stream = httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var dados = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let lidos = stream.read(&buffer, maxLength: buffer.count)
            if lidos <= 0 { break }
            dados.append(buffer, count: lidos)
        }
        return dados
    }
}

final class APIFalsa: EditaisAPI, @unchecked Sendable {
    var editais: [Edital]
    var erro: APIError?
    var erroAoMarcar: APIError?
    var saudeAtual = Saude(status: "ok", ultimaExecucao: nil)
    private(set) var paginasPedidas: [Int] = []
    private(set) var testes = 0

    init(_ editais: [Edital] = []) {
        self.editais = editais
    }

    func listar(_ filtros: FiltrosEditais, pagina: Int, porPagina: Int) async throws -> PaginaDeEditais {
        if let erro { throw erro }
        paginasPedidas.append(pagina)
        let filtrados = editais.filter(filtros.aceita)
        let itens = Array(filtrados.dropFirst((pagina - 1) * porPagina).prefix(porPagina))
        return PaginaDeEditais(itens: itens, pagina: pagina, porPagina: porPagina, total: filtrados.count)
    }

    func obter(id: Int) async throws -> Edital {
        if let erro { throw erro }
        guard let edital = editais.first(where: { $0.id == id }) else { throw APIError.naoEncontrado }
        return edital
    }

    func marcarFavorito(id: Int, _ valor: Bool) async throws -> Edital {
        try alterar(id) { $0.favorito = valor }
    }

    func marcarVisto(id: Int, _ valor: Bool) async throws -> Edital {
        try alterar(id) { $0.visto = valor }
    }

    func orgaos() async throws -> [String] { editais.map(\.orgao) }

    func registrarDispositivo(token: String, ambiente: AmbienteAPNs) async throws {}

    func testarConexao() async throws {
        testes += 1
        if let erro { throw erro }
    }

    func saude() async throws -> Saude {
        if let erro { throw erro }
        return saudeAtual
    }

    private func alterar(_ id: Int, _ mudanca: (inout Edital) -> Void) throws -> Edital {
        if let erroAoMarcar { throw erroAoMarcar }
        guard let posicao = editais.firstIndex(where: { $0.id == id }) else {
            throw APIError.naoEncontrado
        }
        mudanca(&editais[posicao])
        return editais[posicao]
    }
}

@MainActor
final class CacheFalso: CacheDeEditais {
    var salvos: [Int: Edital] = [:]

    func guardar(_ editais: [Edital]) throws {
        for edital in editais { salvos[edital.id] = edital }
    }

    func carregar() throws -> [Edital] {
        salvos.values.sorted { $0.id < $1.id }
    }

    func limpar() throws {
        salvos = [:]
    }
}
