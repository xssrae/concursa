import Foundation

enum Periodo: String, CaseIterable, Identifiable {
    case dia, semana, mes

    var id: String { rawValue }

    var nome: String {
        switch self {
        case .dia: "Dias"
        case .semana: "Semanas"
        case .mes: "Meses"
        }
    }

    var estudados: String {
        switch self {
        case .dia: "dias estudados"
        case .semana: "semanas estudadas"
        case .mes: "meses estudados"
        }
    }

    var componente: Calendar.Component {
        switch self {
        case .dia: .day
        case .semana: .weekOfYear
        case .mes: .month
        }
    }

    /// Quantas barras o gráfico mostra.
    var janela: Int {
        switch self {
        case .dia: 14
        case .semana: 8
        case .mes: 6
        }
    }
}

struct TotalDoPeriodo: Identifiable, Equatable {
    let inicio: Date
    let minutos: Int
    var id: Date { inicio }
}

/// Totais calculados na leitura, a partir das sessões.
struct Estatisticas {
    struct Registro: Equatable {
        let inicio: Date
        let minutos: Int
    }

    let registros: [Registro]
    var calendario: Calendar = .deEstudo

    private func inicioDo(_ periodo: Periodo, contendo data: Date) -> Date {
        calendario.dateInterval(of: periodo.componente, for: data)?.start ?? data
    }

    private func porPeriodo(_ periodo: Periodo) -> [Date: Int] {
        registros.reduce(into: [:]) { totais, registro in
            guard registro.minutos > 0 else { return }
            totais[inicioDo(periodo, contendo: registro.inicio), default: 0] += registro.minutos
        }
    }

    /// Quantos dias, semanas ou meses tiveram algum estudo.
    func estudados(_ periodo: Periodo) -> Int {
        porPeriodo(periodo).count
    }

    func minutos(_ periodo: Periodo, contendo data: Date) -> Int {
        porPeriodo(periodo)[inicioDo(periodo, contendo: data)] ?? 0
    }

    var minutosNoTotal: Int {
        registros.reduce(0) { $0 + max($1.minutos, 0) }
    }

    /// Os últimos períodos, do mais antigo ao atual, inclusive os sem estudo.
    func serie(_ periodo: Periodo, ate hoje: Date) -> [TotalDoPeriodo] {
        let totais = porPeriodo(periodo)
        let atual = inicioDo(periodo, contendo: hoje)
        return (0..<periodo.janela).reversed().compactMap { atras in
            calendario.date(byAdding: periodo.componente, value: -atras, to: atual)
                .map { TotalDoPeriodo(inicio: $0, minutos: totais[$0] ?? 0) }
        }
    }

    /// Dias seguidos de estudo até hoje. Um dia de hoje ainda sem estudo não zera a sequência.
    func sequencia(ate hoje: Date) -> Int {
        let dias = porPeriodo(.dia)
        var dia = inicioDo(.dia, contendo: hoje)
        if dias[dia] == nil {
            dia = calendario.date(byAdding: .day, value: -1, to: dia) ?? dia
        }
        var total = 0
        while dias[dia] != nil {
            total += 1
            guard let anterior = calendario.date(byAdding: .day, value: -1, to: dia) else { break }
            dia = anterior
        }
        return total
    }

    static func duracao(_ minutos: Int) -> String {
        let horas = minutos / 60
        let resto = minutos % 60
        if horas == 0 { return "\(resto) min" }
        return resto == 0 ? "\(horas) h" : "\(horas) h \(resto) min"
    }
}

extension Calendar {
    /// Gregoriano no fuso do aparelho, com a semana começando na segunda.
    static var deEstudo: Calendar {
        var calendario = Calendar.gregorianoLocal
        calendario.locale = Locale(identifier: "pt_BR")
        calendario.firstWeekday = 2
        calendario.minimumDaysInFirstWeek = 4
        return calendario
    }
}
