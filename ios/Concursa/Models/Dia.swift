import Foundation

/// Data sem hora (AAAA-MM-DD), como no contrato da API.
struct Dia: Hashable, Comparable, Codable, Sendable {
    let ano: Int
    let mes: Int
    let dia: Int

    init(ano: Int, mes: Int, dia: Int) {
        self.ano = ano
        self.mes = mes
        self.dia = dia
    }

    init?(iso: String) {
        let partes = iso.split(separator: "-", omittingEmptySubsequences: false)
        guard partes.count == 3, partes[0].count == 4,
              let ano = Int(partes[0]), let mes = Int(partes[1]), let dia = Int(partes[2]),
              (1...12).contains(mes), (1...31).contains(dia)
        else { return nil }
        self.init(ano: ano, mes: mes, dia: dia)
    }

    init(data: Date, calendario: Calendar = .gregorianoLocal) {
        let partes = calendario.dateComponents([.year, .month, .day], from: data)
        self.init(ano: partes.year ?? 1970, mes: partes.month ?? 1, dia: partes.day ?? 1)
    }

    static func hojeNoBrasil(agora: Date = .now) -> Dia {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(identifier: "America/Sao_Paulo") ?? .gmt
        return Dia(data: agora, calendario: calendario)
    }

    var iso: String {
        String(format: "%04d-%02d-%02d", ano, mes, dia)
    }

    func data(calendario: Calendar = .gregorianoLocal) -> Date {
        calendario.date(from: DateComponents(year: ano, month: mes, day: dia)) ?? .distantPast
    }

    /// Formato brasileiro, sem risco de mudar de dia por causa do fuso.
    var formatado: String {
        var estilo = Date.FormatStyle(date: .numeric, time: .omitted)
        estilo.locale = Locale(identifier: "pt_BR")
        estilo.timeZone = .gmt
        return data(calendario: .gregorianoUTC).formatted(estilo)
    }

    static func < (a: Dia, b: Dia) -> Bool {
        (a.ano, a.mes, a.dia) < (b.ano, b.mes, b.dia)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let texto = try container.decode(String.self)
        guard let valor = Dia(iso: texto) else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Data inválida: \(texto)")
        }
        self = valor
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(iso)
    }
}

extension Calendar {
    static var gregorianoLocal: Calendar {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = .current
        return calendario
    }

    static var gregorianoUTC: Calendar {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = .gmt
        return calendario
    }
}
