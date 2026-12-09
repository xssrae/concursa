import Foundation

// Espelha docs/api.md. Qualquer mudança aqui começa lá.

enum StatusEdital: String, Codable, CaseIterable, Identifiable, Sendable {
    case aberto, encerrado, desconhecido
    var id: String { rawValue }
}

struct Cargo: Codable, Hashable, Sendable {
    let nome: String
    let vagas: Int?
    let salarioCentavos: Int?
}

struct Edital: Codable, Identifiable, Hashable, Sendable {
    let id: Int
    let orgao: String
    let numero: String?
    let titulo: String
    let cargos: [Cargo]
    let vagasTotal: Int?
    let salarioMinCentavos: Int?
    let salarioMaxCentavos: Int?
    let inscricaoInicio: Dia?
    let inscricaoFim: Dia?
    var status: StatusEdital
    let linkOficial: String
    let fonte: String
    let publicadoEm: Dia?
    let coletadoEm: Date
    let criadoEm: Date
    let atualizadoEm: Date
    let novo: Bool
    var favorito: Bool
    var visto: Bool

    var url: URL? {
        guard let url = URL(string: linkOficial),
              let esquema = url.scheme?.lowercased(), esquema == "https" || esquema == "http"
        else { return nil }
        return url
    }

    /// Mesma regra do servidor, para o cache não mostrar um status velho.
    func statusEm(_ hoje: Dia) -> StatusEdital {
        guard let fim = inscricaoFim else { return .desconhecido }
        if fim < hoje { return .encerrado }
        if let inicio = inscricaoInicio, inicio > hoje { return .desconhecido }
        return .aberto
    }
}

struct PaginaDeEditais: Codable, Sendable {
    let itens: [Edital]
    let pagina: Int
    let porPagina: Int
    let total: Int
}

struct ListaDeOrgaos: Codable, Sendable {
    let itens: [String]
}

struct Saude: Codable, Sendable {
    struct Fonte: Codable, Sendable {
        let fonte: String
        let ok: Bool
    }

    struct Execucao: Codable, Sendable {
        let terminadaEm: Date
        let fontes: [Fonte]
    }

    let status: String
    let ultimaExecucao: Execucao?

    enum Situacao: Equatable {
        case emDia, atrasada, comFalha, semColeta
    }

    /// A coleta é diária: depois de 36 horas sem terminar outra, conta como atrasada.
    func situacao(agora: Date = .now) -> Situacao {
        guard let ultima = ultimaExecucao else { return .semColeta }
        if status != "ok" { return .comFalha }
        return agora.timeIntervalSince(ultima.terminadaEm) > 36 * 60 * 60 ? .atrasada : .emDia
    }
}

struct RespostaDeErro: Codable, Sendable {
    struct Detalhe: Codable, Sendable {
        let codigo: String
        let mensagem: String
    }

    let erro: Detalhe
}

extension JSONDecoder {
    static var contrato: JSONDecoder {
        let decodificador = JSONDecoder()
        decodificador.keyDecodingStrategy = .convertFromSnakeCase
        decodificador.dateDecodingStrategy = .iso8601
        return decodificador
    }
}

extension JSONEncoder {
    static var contrato: JSONEncoder {
        let codificador = JSONEncoder()
        codificador.keyEncodingStrategy = .convertToSnakeCase
        codificador.dateEncodingStrategy = .iso8601
        return codificador
    }
}
