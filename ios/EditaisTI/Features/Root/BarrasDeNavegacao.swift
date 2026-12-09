import SwiftUI

/// Menu da tela ampla (iPad na horizontal).
struct TrilhoLateral: View {
    @Binding var secao: Secao
    let abrirAjustes: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.text")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Tema.sobreAmarelo)
                .frame(width: 48, height: 48)
                .background(Tema.amarelo, in: Circle())
                .accessibilityLabel("Editais TI")
                .padding(.bottom, 32)

            ForEach(Secao.allCases) { opcao in
                ItemDeNavegacao(
                    titulo: opcao.nomeCurto, icone: opcao.icone, selecionado: secao == opcao
                ) { secao = opcao }
                .accessibilityIdentifier("filtro-secao-\(opcao.rawValue)")
            }

            Spacer()

            ItemDeNavegacao(
                titulo: "Ajustes", icone: "slider.horizontal.3", selecionado: false,
                acao: abrirAjustes)
        }
        .padding(.vertical, 20)
        .frame(width: 96)
        .background { Tema.superficie.ignoresSafeArea() }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// Menu da tela estreita (iPad na vertical e janelas divididas), com a busca no centro.
struct BarraInferior: View {
    @Binding var secao: Secao
    let buscar: () -> Void
    let abrirAjustes: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            item(.todos)
            item(.favoritos)
            Button(action: buscar) {
                Image(systemName: "magnifyingglass")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Tema.sobreAmarelo)
                    .frame(width: 60, height: 60)
                    .background(Tema.amarelo, in: Circle())
            }
            .accessibilityLabel("Buscar")
            .frame(maxWidth: .infinity)
            item(.naoLidos)
            ItemDeNavegacao(
                titulo: "Ajustes", icone: "slider.horizontal.3", selecionado: false,
                acao: abrirAjustes)
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background { Tema.superficie.ignoresSafeArea() }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func item(_ opcao: Secao) -> some View {
        ItemDeNavegacao(
            titulo: opcao.nomeCurto, icone: opcao.icone, selecionado: secao == opcao
        ) { secao = opcao }
        .accessibilityIdentifier("filtro-secao-\(opcao.rawValue)")
        .frame(maxWidth: .infinity)
    }
}

private struct ItemDeNavegacao: View {
    let titulo: LocalizedStringKey
    let icone: String
    let selecionado: Bool
    let acao: () -> Void

    var body: some View {
        Button(action: acao) {
            VStack(spacing: 6) {
                Image(systemName: icone)
                    .font(.title3)
                    .symbolVariant(selecionado ? .fill : .none)
                Text(titulo)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(selecionado ? Tema.tinta : Tema.tintaSuave)
            .frame(maxWidth: 80, minHeight: 60)
            .background(
                selecionado ? Tema.amareloClaro : Color.clear,
                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selecionado ? .isSelected : [])
    }
}
