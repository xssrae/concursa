#if DEBUG
import Foundation

// Dados fictícios para testes de interface e pré-visualizações. Não vão na versão publicada.

extension Edital {
    static func exemplo(
        id: Int = 1,
        orgao: String = "Órgão de Exemplo",
        numero: String? = "1/2026",
        cargo: String = "Analista de Tecnologia da Informação",
        inicio: Dia? = nil,
        fim: Dia? = nil,
        status: StatusEdital = .desconhecido,
        favorito: Bool = false,
        visto: Bool = false
    ) -> Edital {
        let instante = Date(timeIntervalSince1970: 1_790_000_000 + Double(1000 - id))
        return Edital(
            id: id,
            orgao: orgao,
            numero: numero,
            titulo: "Edital nº \(numero ?? "s/n")",
            cargos: [Cargo(nome: cargo, vagas: 3, salarioCentavos: 1_250_000)],
            vagasTotal: 3,
            salarioMinCentavos: 1_250_000,
            salarioMaxCentavos: 1_250_000,
            inscricaoInicio: inicio,
            inscricaoFim: fim,
            status: status,
            linkOficial: "https://example.com/edital/\(id)",
            fonte: "demonstracao",
            publicadoEm: Dia(ano: 2026, mes: 12, dia: 1),
            coletadoEm: instante,
            criadoEm: instante,
            atualizadoEm: instante,
            novo: id == 1,
            favorito: favorito,
            visto: visto
        )
    }
}

actor APIDeDemonstracao: EditaisAPI {
    private var editais: [Edital] = [
        .exemplo(id: 1, orgao: "Tribunal Fictício", fim: Dia(ano: 2099, mes: 1, dia: 31), status: .aberto),
        .exemplo(
            id: 2, orgao: "Universidade Imaginária", numero: "2/2026", cargo: "Analista de Redes",
            fim: Dia(ano: 2020, mes: 1, dia: 31), status: .encerrado),
        .exemplo(id: 3, orgao: "Agência Inventada", numero: "3/2026", cargo: "Cientista de Dados"),
    ]

    func listar(_ filtros: FiltrosEditais, pagina: Int, porPagina: Int) async throws -> PaginaDeEditais {
        let filtrados = editais.filter(filtros.aceita)
        let itens = Array(filtrados.dropFirst((pagina - 1) * porPagina).prefix(porPagina))
        return PaginaDeEditais(itens: itens, pagina: pagina, porPagina: porPagina, total: filtrados.count)
    }

    func obter(id: Int) async throws -> Edital {
        guard let edital = editais.first(where: { $0.id == id }) else { throw APIError.naoEncontrado }
        return edital
    }

    func marcarFavorito(id: Int, _ valor: Bool) async throws -> Edital {
        try alterar(id) { $0.favorito = valor }
    }

    func marcarVisto(id: Int, _ valor: Bool) async throws -> Edital {
        try alterar(id) { $0.visto = valor }
    }

    func orgaos() async throws -> [String] {
        editais.map(\.orgao).sorted()
    }

    func registrarDispositivo(token: String, ambiente: AmbienteAPNs) async throws {}

    func testarConexao() async throws {}

    func saude() async throws -> Saude {
        Saude(
            status: "ok",
            ultimaExecucao: Saude.Execucao(
                terminadaEm: .now,
                fontes: [Saude.Fonte(fonte: "demonstracao", ok: true)]))
    }

    private func alterar(_ id: Int, _ mudanca: (inout Edital) -> Void) throws -> Edital {
        guard let posicao = editais.firstIndex(where: { $0.id == id }) else {
            throw APIError.naoEncontrado
        }
        mudanca(&editais[posicao])
        return editais[posicao]
    }
}
#endif
