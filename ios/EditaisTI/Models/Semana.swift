import Foundation

enum Semana {
    /// Os sete dias, de segunda a domingo, da semana que contém `hoje`.
    static func dias(contendo hoje: Dia) -> [Dia] {
        let calendario = Calendar.gregorianoUTC
        let data = hoje.data(calendario: calendario)
        // No calendário gregoriano, 1 é domingo e 2 é segunda.
        let desdeSegunda = (calendario.component(.weekday, from: data) + 5) % 7
        return (0..<7).compactMap { posicao in
            calendario.date(byAdding: .day, value: posicao - desdeSegunda, to: data)
                .map { Dia(data: $0, calendario: calendario) }
        }
    }
}

extension Dia {
    /// Quantos dias faltam até `outro`; negativo se ele já passou.
    func dias(ate outro: Dia) -> Int {
        let calendario = Calendar.gregorianoUTC
        let partes = calendario.dateComponents(
            [.day], from: data(calendario: calendario), to: outro.data(calendario: calendario))
        return partes.day ?? 0
    }
}
