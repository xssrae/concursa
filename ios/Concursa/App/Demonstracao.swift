#if DEBUG
import Foundation
import SwiftData

// Dados fictícios para testes de interface e demonstração. Não vão na versão publicada.

@MainActor
enum Demonstracao {
    static func preencher(_ contexto: ModelContext, agora: Date = .now) {
        let calendario = Calendar.deEstudo
        func dias(_ n: Int) -> Date { calendario.date(byAdding: .day, value: n, to: agora) ?? agora }

        let primeiro = Concurso(
            orgao: "Órgão de Exemplo", banca: .fgv, cargo: "Analista",
            materias: ["Português", "Direito Administrativo", "Raciocínio Lógico"],
            dataDaProva: dias(45), fimDasInscricoes: dias(3))
        let segundo = Concurso(
            orgao: "Conselho Fictício", banca: .quadrix, cargo: "Técnico",
            materias: ["Legislação", "Informática"], dataDaProva: dias(12))
        contexto.insert(primeiro)
        contexto.insert(segundo)
        for (atras, minutos) in [(1, 90), (2, 45), (3, 60), (6, 30), (9, 120), (15, 50), (40, 75)] {
            contexto.insert(
                SessaoDeEstudo(
                    inicio: dias(-atras), minutos: minutos, materia: "Português",
                    concursoID: primeiro.id))
        }
        for acertou in [true, true, false, true] {
            contexto.insert(
                RespostaDeQuestao(materia: "Português", concursoID: primeiro.id, acertou: acertou))
        }
    }
}

struct IADeDemonstracao: ServicoDeIA {
    private func transmitir(_ texto: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuacao in
            continuacao.yield(texto)
            continuacao.finish()
        }
    }

    func resumo(tema: String, contexto: Contexto) -> AsyncThrowingStream<String, Error> {
        transmitir(
            "## Resumo de demonstração\n\nTema: **\(tema)**.\n\n- Este texto é fictício.\n"
                + "- Informe sua chave nos Ajustes para gerar resumos reais.")
    }

    func conversa(_ mensagens: [Mensagem], contexto: Contexto) -> AsyncThrowingStream<String, Error> {
        transmitir("Resposta de demonstração no estilo \(contexto.banca.nome).")
    }

    func questoes(
        tema: String, quantidade: Int, formato: FormatoDeQuestao, contexto: Contexto
    ) async throws -> [Questao] {
        let alternativas =
            formato == .certoErrado ? ["Certo", "Errado"] : ["Primeira", "Segunda", "Terceira"]
        return (1...quantidade).map {
            Questao(
                enunciado: "Questão de demonstração \($0) sobre \(tema).",
                alternativas: alternativas, correta: 0, comentario: "Comentário fictício.")
        }
    }

    func lerEdital(pdf: Data) async throws -> DadosDoEdital {
        DadosDoEdital(
            orgao: "Órgão Importado", banca: "Fundação Getúlio Vargas", cargo: "Analista",
            data_prova: "2027-05-16", fim_inscricao: "2027-03-10", materias: ["Português"])
    }
}
#endif
