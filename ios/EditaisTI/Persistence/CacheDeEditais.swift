import Foundation
import SwiftData

@Model
final class EditalCacheado {
    @Attribute(.unique) var editalID: Int
    var criadoEm: Date
    var dados: Data

    init(editalID: Int, criadoEm: Date, dados: Data) {
        self.editalID = editalID
        self.criadoEm = criadoEm
        self.dados = dados
    }
}

/// Última lista recebida, para consulta sem conexão.
@MainActor
protocol CacheDeEditais: AnyObject {
    func guardar(_ editais: [Edital]) throws
    func carregar() throws -> [Edital]
    func limpar() throws
}

@MainActor
final class CacheSwiftData: CacheDeEditais {
    private let container: ModelContainer
    private let contexto: ModelContext

    init(container: ModelContainer) {
        self.container = container
        contexto = ModelContext(container)
    }

    static func criarContainer(emMemoria: Bool) throws -> ModelContainer {
        try ModelContainer(
            for: EditalCacheado.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: emMemoria))
    }

    func guardar(_ editais: [Edital]) throws {
        for edital in editais {
            let dados = try JSONEncoder.contrato.encode(edital)
            let identificador = edital.id
            var busca = FetchDescriptor<EditalCacheado>(
                predicate: #Predicate { $0.editalID == identificador })
            busca.fetchLimit = 1
            if let existente = try contexto.fetch(busca).first {
                existente.dados = dados
                existente.criadoEm = edital.criadoEm
            } else {
                contexto.insert(
                    EditalCacheado(editalID: identificador, criadoEm: edital.criadoEm, dados: dados))
            }
        }
        try contexto.save()
    }

    func carregar() throws -> [Edital] {
        let busca = FetchDescriptor<EditalCacheado>(
            sortBy: [
                SortDescriptor(\.criadoEm, order: .reverse),
                SortDescriptor(\.editalID, order: .reverse),
            ])
        let hoje = Dia.hojeNoBrasil()
        return try contexto.fetch(busca).compactMap { item in
            guard var edital = try? JSONDecoder.contrato.decode(Edital.self, from: item.dados)
            else { return nil }
            edital.status = edital.statusEm(hoje)
            return edital
        }
    }

    func limpar() throws {
        for item in try contexto.fetch(FetchDescriptor<EditalCacheado>()) {
            contexto.delete(item)
        }
        try contexto.save()
    }
}
