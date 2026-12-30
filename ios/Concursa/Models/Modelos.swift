import Foundation
import SwiftData

@Model
final class Concurso {
    var id: UUID
    var orgao: String
    var banca: Banca
    var cargo: String
    var materias: [String]
    var dataDaProva: Date?
    var fimDasInscricoes: Date?
    var link: String
    var emFoco: Bool
    var criadoEm: Date

    init(
        orgao: String, banca: Banca, cargo: String = "", materias: [String] = [],
        dataDaProva: Date? = nil, fimDasInscricoes: Date? = nil, link: String = "",
        emFoco: Bool = true
    ) {
        id = UUID()
        self.orgao = orgao
        self.banca = banca
        self.cargo = cargo
        self.materias = materias
        self.dataDaProva = dataDaProva
        self.fimDasInscricoes = fimDasInscricoes
        self.link = link
        self.emFoco = emFoco
        criadoEm = .now
    }

    var nome: String { "\(orgao) · \(banca.nome)" }
}

@Model
final class SessaoDeEstudo {
    var inicio: Date
    var minutos: Int
    var materia: String
    var concursoID: UUID?

    init(inicio: Date, minutos: Int, materia: String, concursoID: UUID? = nil) {
        self.inicio = inicio
        self.minutos = minutos
        self.materia = materia
        self.concursoID = concursoID
    }
}

@Model
final class Material {
    var titulo: String
    var texto: String
    var concursoID: UUID?
    var criadoEm: Date

    init(titulo: String, texto: String, concursoID: UUID? = nil) {
        self.titulo = titulo
        self.texto = texto
        self.concursoID = concursoID
        criadoEm = .now
    }
}

@Model
final class RespostaDeQuestao {
    var materia: String
    var concursoID: UUID?
    var acertou: Bool
    var respondidaEm: Date

    init(materia: String, concursoID: UUID?, acertou: Bool) {
        self.materia = materia
        self.concursoID = concursoID
        self.acertou = acertou
        respondidaEm = .now
    }
}

enum Esquema {
    static func criarContainer(emMemoria: Bool) throws -> ModelContainer {
        try ModelContainer(
            for: Concurso.self, SessaoDeEstudo.self, Material.self, RespostaDeQuestao.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: emMemoria))
    }
}
