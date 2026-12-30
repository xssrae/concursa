import SwiftUI
import UIKit

/// Cores do app. As que mudam no modo escuro usam `adaptavel`.
enum Tema {
    static let fundo = adaptavel(0xFFFFFF, 0x110E18)
    static let superficie = adaptavel(0xFFFFFF, 0x1B1726)
    static let cinza = adaptavel(0xF3F3F5, 0x252131)
    static let borda = adaptavel(0xE9E7EF, 0x312C40)
    static let tinta = adaptavel(0x17131F, 0xF5F3FA)
    static let tintaSuave = adaptavel(0x6F6A7C, 0xB5AFC4)
    static let roxo = adaptavel(0x6D2FD5, 0xB79CFF)
    static let lilas = adaptavel(0xF3EDFF, 0x2A2142)
    static let lilasForte = adaptavel(0xDFD0FB, 0x3D2E63)
    static let verde = adaptavel(0x12705A, 0x6FD9BC)
    static let vermelho = adaptavel(0xA8283C, 0xFF9BA8)

    /// Fundo de botões e destaques. O texto sobre ele é sempre branco.
    static let degrade = LinearGradient(
        colors: [Color(rgb: 0x8B52F0), Color(rgb: 0x5A22BE)], startPoint: .top, endPoint: .bottom)

    static func adaptavel(_ claro: UInt32, _ escuro: UInt32) -> Color {
        Color(uiColor: UIColor { tracos in
            UIColor(Color(rgb: tracos.userInterfaceStyle == .dark ? escuro : claro))
        })
    }
}

extension Color {
    init(rgb: UInt32) {
        self.init(
            .sRGB,
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255)
    }
}

/// Botão principal: cápsula roxa.
struct BotaoRoxo: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Corpo(configuration: configuration)
    }

    /// Uma View própria para ler `isEnabled` do ambiente.
    private struct Corpo: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var ativo

        var body: some View {
            configuration.label
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Tema.degrade, in: Capsule())
                .opacity(!ativo ? 0.4 : configuration.isPressed ? 0.7 : 1)
        }
    }
}

extension View {
    func cartao(_ cor: Color = Tema.superficie, contorno: Bool = true) -> some View {
        padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cor, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                if contorno {
                    RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Tema.borda)
                }
            }
    }

    /// Rolagem com a coluna centralizada, que também serve para o iPad.
    func pagina() -> some View {
        ScrollView {
            self
                .frame(maxWidth: 680)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background { Tema.fundo.ignoresSafeArea() }
        .foregroundStyle(Tema.tinta)
    }
}

struct Pilula: View {
    let texto: String
    var icone: String?
    let selecionada: Bool
    let acao: () -> Void

    var body: some View {
        Button(action: acao) {
            HStack(spacing: 6) {
                if let icone { Image(systemName: icone).accessibilityHidden(true) }
                Text(texto).lineLimit(1)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(selecionada ? Tema.roxo : Tema.tintaSuave)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .background(Tema.superficie, in: Capsule())
            .overlay { Capsule().stroke(selecionada ? Tema.roxo : Tema.borda) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selecionada ? .isSelected : [])
    }
}

/// Fileira de pílulas que rola na horizontal.
struct Fileira<Conteudo: View>: View {
    @ViewBuilder let conteudo: Conteudo

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) { conteudo }.padding(1)
        }
        .scrollIndicators(.hidden)
    }
}

struct Selo: View {
    let texto: String
    var cor = Tema.roxo

    var body: some View {
        Text(texto)
            .font(.caption.weight(.semibold))
            .foregroundStyle(cor)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(cor.opacity(0.12), in: Capsule())
    }
}

struct BotaoRedondo: View {
    let icone: String
    let rotulo: String
    let acao: () -> Void

    var body: some View {
        Button(action: acao) {
            Image(systemName: icone)
                .font(.title3)
                .foregroundStyle(Tema.tinta)
                .frame(width: 48, height: 48)
                .background(Tema.superficie, in: Circle())
                .overlay { Circle().stroke(Tema.borda) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(rotulo)
    }
}

struct TituloDeSecao: View {
    let texto: String
    init(_ texto: String) { self.texto = texto }

    var body: some View {
        Text(texto)
            .font(.title3.weight(.semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Markdown simples (títulos, listas e negrito), como a IA é instruída a responder.
struct TextoFormatado: View {
    let texto: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(texto.components(separatedBy: "\n").enumerated()), id: \.offset) {
                linha(of: $0.element)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func linha(of bruta: String) -> some View {
        let limpa = bruta.trimmingCharacters(in: .whitespaces)
        if limpa.isEmpty {
            EmptyView()
        } else if limpa.hasPrefix("#") {
            Text(inline(String(limpa.drop { $0 == "#" || $0 == " " })))
                .font(.headline)
                .padding(.top, 8)
        } else if limpa.hasPrefix("- ") || limpa.hasPrefix("* ") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•").foregroundStyle(Tema.roxo)
                Text(inline(String(limpa.dropFirst(2))))
            }
        } else {
            Text(inline(limpa))
        }
    }

    private func inline(_ texto: String) -> AttributedString {
        (try? AttributedString(markdown: texto)) ?? AttributedString(texto)
    }
}

enum Formato {
    private static func estilo(_ base: Date.FormatStyle) -> Date.FormatStyle {
        var estilo = base
        estilo.locale = Locale(identifier: "pt_BR")
        return estilo
    }

    static func data(_ data: Date) -> String {
        data.formatted(estilo(.dateTime.day().month(.abbreviated).year()))
    }

    static func diaPorExtenso(_ data: Date) -> String {
        let texto = data.formatted(estilo(.dateTime.weekday(.wide).day().month(.wide)))
        return texto.prefix(1).uppercased() + texto.dropFirst()
    }

    static func mes(_ data: Date) -> String {
        let texto = data.formatted(estilo(.dateTime.month(.wide).year()))
        return texto.prefix(1).uppercased() + texto.dropFirst()
    }

    static func curto(_ data: Date, periodo: Periodo) -> String {
        data.formatted(
            estilo(periodo == .mes ? .dateTime.month(.abbreviated) : .dateTime.day().month(.twoDigits)))
    }

    static func faltam(_ data: Date, agora: Date = .now) -> String {
        let dias = Dia(data: agora).dias(ate: Dia(data: data))
        return switch dias {
        case ..<0: "Já passou"
        case 0: "É hoje"
        case 1: "É amanhã"
        default: "Faltam \(dias) dias"
        }
    }

    static func contar(_ n: Int, _ um: String, _ varios: String) -> String {
        "\(n) \(n == 1 ? um : varios)"
    }
}
