import SwiftUI

enum Aba: String, CaseIterable, Identifiable {
    case inicio, estudar, calendario, progresso

    var id: String { rawValue }

    var nome: String {
        switch self {
        case .inicio: "Início"
        case .estudar: "Estudar"
        case .calendario: "Agenda"
        case .progresso: "Progresso"
        }
    }

    var icone: String {
        switch self {
        case .inicio: "house.fill"
        case .estudar: "sparkles"
        case .calendario: "calendar"
        case .progresso: "chart.bar.fill"
        }
    }
}

struct RaizView: View {
    @State private var aba = Aba.inicio

    var body: some View {
        Group {
            switch aba {
            case .inicio: InicioView(irPara: { aba = $0 })
            case .estudar: EstudarView()
            case .calendario: CalendarioView()
            case .progresso: ProgressoView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) { BarraDeAbas(aba: $aba) }
        .background { Tema.fundo.ignoresSafeArea() }
        .tint(Tema.roxo)
    }
}

/// A aba atual vira uma cápsula roxa com o nome; as outras ficam como círculos.
private struct BarraDeAbas: View {
    @Binding var aba: Aba

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Aba.allCases) { opcao in
                let atual = opcao == aba
                Button {
                    withAnimation(.snappy) { aba = opcao }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: opcao.icone)
                            .font(.title3)
                            .foregroundStyle(atual ? Color(rgb: 0x5A22BE) : Tema.tintaSuave)
                            .frame(width: 48, height: 48)
                            .background(atual ? Color.white : Tema.cinza, in: Circle())
                        if atual {
                            Text(opcao.nome)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .padding(.trailing, 16)
                        }
                    }
                    .padding(atual ? 6 : 0)
                    .background {
                        if atual { Capsule().fill(Tema.degrade) }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(opcao.nome)
                .accessibilityIdentifier("aba-\(opcao.rawValue)")
                .accessibilityAddTraits(atual ? .isSelected : [])
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background { Tema.superficie.ignoresSafeArea() }
        .overlay(alignment: .top) { Divider() }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}
