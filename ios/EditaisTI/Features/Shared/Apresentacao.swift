import SwiftUI

extension StatusEdital {
    var nome: LocalizedStringKey {
        switch self {
        case .aberto: "Aberto"
        case .encerrado: "Encerrado"
        case .desconhecido: "Prazo desconhecido"
        }
    }

    var cor: Color {
        switch self {
        case .aberto: Tema.adaptavel(0x1E6B3A, 0x7FD39B)
        case .encerrado: Tema.adaptavel(0xA32D3A, 0xFF9AA5)
        case .desconhecido: Tema.adaptavel(0x8A4B00, 0xFFC266)
        }
    }

    var icone: String {
        switch self {
        case .aberto: "checkmark.circle.fill"
        case .encerrado: "xmark.circle.fill"
        case .desconhecido: "questionmark.circle.fill"
        }
    }
}

extension Secao {
    var nome: LocalizedStringKey {
        switch self {
        case .todos: "Todos os editais"
        case .favoritos: "Favoritos"
        case .naoLidos: "Não lidos"
        }
    }

    /// Rótulo dos menus, onde cabe pouco texto.
    var nomeCurto: LocalizedStringKey {
        switch self {
        case .todos: "Início"
        case .favoritos: "Favoritos"
        case .naoLidos: "Não lidos"
        }
    }

    var icone: String {
        switch self {
        case .todos: "house"
        case .favoritos: "star"
        case .naoLidos: "envelope"
        }
    }
}

extension CampoDeData {
    var nome: LocalizedStringKey {
        switch self {
        case .publicadoEm: "Publicação"
        case .inscricaoInicio: "Início das inscrições"
        case .inscricaoFim: "Fim das inscrições"
        case .coletadoEm: "Coleta"
        }
    }
}

enum Formato {
    static func reais(_ centavos: Int) -> String {
        (Decimal(centavos) / 100)
            .formatted(.currency(code: "BRL").locale(Locale(identifier: "pt_BR")))
    }

    static func faixaSalarial(_ edital: Edital) -> String? {
        guard let menor = edital.salarioMinCentavos ?? edital.salarioMaxCentavos else { return nil }
        let maior = edital.salarioMaxCentavos ?? menor
        return menor == maior ? reais(menor) : "\(reais(menor)) – \(reais(maior))"
    }

    /// "3 vagas · R$ 12.500,00", com o que houver.
    static func resumo(_ cargo: Cargo) -> String {
        let partes = [
            cargo.vagas.map { String(localized: "\($0) vagas") },
            cargo.salarioCentavos.map { reais($0) },
        ].compactMap { $0 }
        return partes.isEmpty ? String(localized: "Não informado") : partes.joined(separator: " · ")
    }

    /// "Quarta-feira, 9 de dezembro".
    static func diaPorExtenso(_ dia: Dia) -> String {
        var estilo = Date.FormatStyle().weekday(.wide).day().month(.wide)
        estilo.locale = Locale(identifier: "pt_BR")
        estilo.timeZone = .gmt
        let texto = dia.data(calendario: .gregorianoUTC).formatted(estilo)
        return texto.prefix(1).uppercased() + texto.dropFirst()
    }

    static func instante(_ data: Date) -> String {
        data.formatted(
            .dateTime.day().month().year().hour().minute().locale(Locale(identifier: "pt_BR")))
    }

    static func faltam(_ dias: Int) -> String {
        switch dias {
        case 0: String(localized: "Termina hoje")
        case 1: String(localized: "Termina amanhã")
        default: String(localized: "Termina em \(dias) dias")
        }
    }
}

/// O status usa texto e ícone, não apenas cor.
struct SeloDeStatus: View {
    let status: StatusEdital

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: status.icone)
                .accessibilityHidden(true)
            Text(status.nome)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .font(.caption.weight(.bold))
        .foregroundStyle(status.cor)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Tema.superficie, in: Capsule())
    }
}
