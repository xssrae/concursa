import Foundation

/// Bancas com perfil próprio. O perfil orienta a IA no formato e no estilo.
enum Banca: String, Codable, CaseIterable, Identifiable, Sendable {
    case fgv, cebraspe, fcc, vunesp, cesgranrio, quadrix, iades, ibfc, idecan, aocp, outra

    var id: String { rawValue }

    var nome: String {
        switch self {
        case .fgv: "FGV"
        case .cebraspe: "Cebraspe"
        case .fcc: "FCC"
        case .vunesp: "Vunesp"
        case .cesgranrio: "Cesgranrio"
        case .quadrix: "Quadrix"
        case .iades: "IADES"
        case .ibfc: "IBFC"
        case .idecan: "Idecan"
        case .aocp: "Instituto AOCP"
        case .outra: "Outra banca"
        }
    }

    var formatoPadrao: FormatoDeQuestao {
        switch self {
        case .cebraspe, .quadrix: .certoErrado
        default: .multiplaEscolha
        }
    }

    var perfil: String {
        switch self {
        case .fgv:
            "Enunciados longos, com situação hipotética ou caso concreto; exige interpretação atenta "
                + "e aplicação do conceito. Alternativas plausíveis e muito próximas entre si."
        case .cebraspe:
            "Itens para julgar como Certo ou Errado, muitas vezes a partir de um texto ou situação. "
                + "O erro costuma estar em um detalhe: generalização, troca de termo ou exceção omitida. "
                + "Em muitas provas, item errado desconta ponto."
        case .fcc:
            "Questões diretas, fiéis à letra da lei e à doutrina consolidada, com casos curtos."
        case .vunesp:
            "Enunciados claros e objetivos, cobrança textual de normas e conceitos."
        case .cesgranrio:
            "Questões objetivas voltadas à aplicação prática do conteúdo."
        case .quadrix:
            "Frequente em conselhos profissionais; itens diretos, muitos no formato Certo ou Errado, "
                + "com cobrança da legislação da entidade."
        case .iades, .ibfc, .idecan, .aocp:
            "Múltipla escolha objetiva, com foco em conceitos e na literalidade das normas."
        case .outra:
            "Questões objetivas no padrão de concursos públicos brasileiros."
        }
    }
}

enum FormatoDeQuestao: String, CaseIterable, Identifiable, Sendable {
    case multiplaEscolha, certoErrado

    var id: String { rawValue }

    var nome: String {
        switch self {
        case .multiplaEscolha: "Múltipla escolha"
        case .certoErrado: "Certo ou Errado"
        }
    }
}
