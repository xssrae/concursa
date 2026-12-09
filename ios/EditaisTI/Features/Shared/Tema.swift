import SwiftUI
import UIKit

/// Cores do app. As que mudam no modo escuro usam `adaptavel`.
enum Tema {
    static let fundo = adaptavel(0xF1EFEA, 0x141311)
    static let superficie = adaptavel(0xFFFFFF, 0x211F1C)
    static let tinta = adaptavel(0x1B1B1B, 0xF4F2EE)
    static let tintaSuave = adaptavel(0x5E5B55, 0xB9B5AD)
    static let amareloClaro = adaptavel(0xFFF0C7, 0x4A3B12)
    static let numeracao = adaptavel(0xB57A00, 0xFFBE2E)
    static let lilas = adaptavel(0xE2DAFD, 0x2B2449)
    static let pessego = adaptavel(0xFCE6DA, 0x4A2A1B)

    // Iguais nos dois modos. Sobre elas o texto é sempre `sobreAmarelo`.
    static let amarelo = Color(rgb: 0xFFBE2E)
    static let amareloDestaque = Color(rgb: 0xFFCB57)
    static let areia = Color(rgb: 0xD3C6B8)
    static let laranja = Color(rgb: 0xFF8A1F)
    static let sobreAmarelo = Color(rgb: 0x1B1B1B)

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

/// Botão principal: cápsula amarela.
struct BotaoAmarelo: ButtonStyle {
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
                .foregroundStyle(Tema.sobreAmarelo)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Tema.amarelo, in: Capsule())
                .opacity(!ativo ? 0.4 : configuration.isPressed ? 0.7 : 1)
        }
    }
}

extension View {
    /// Bloco arredondado usado em painéis e seções.
    func bloco(_ cor: Color = Tema.superficie, raio: CGFloat = 22) -> some View {
        background(cor, in: RoundedRectangle(cornerRadius: raio, style: .continuous))
    }
}
