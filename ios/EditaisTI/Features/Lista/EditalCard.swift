import SwiftUI

struct EditalCard: View {
    let edital: Edital
    var selecionado = false
    let abrir: () -> Void
    let alternarFavorito: () -> Void

    private var forma: RoundedRectangle {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
    }

    var body: some View {
        let area = AreaDoCargo(edital: edital)

        Button(action: abrir) {
            VStack(alignment: .leading, spacing: 4) {
                SeloDeStatus(status: edital.status)
                    .padding(.trailing, 40)  // espaço da estrela
                    .padding(.bottom, 6)

                Text(edital.orgao)
                    .font(.headline)
                    .fontWeight(edital.visto ? .semibold : .heavy)
                    .lineLimit(2)
                cargos
                    .font(.subheadline)
                    .lineLimit(2)

                Spacer(minLength: 8)

                if edital.novo && !edital.visto {
                    Text("Novo")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Tema.fundo)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Tema.tinta, in: Capsule())
                }
                detalhes
                    .font(.caption)
                    .padding(.trailing, 64)  // espaço do desenho
            }
            .foregroundStyle(Tema.tinta)
            .multilineTextAlignment(.leading)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 188, alignment: .topLeading)
            .background(alignment: .bottomTrailing) {
                IlustracaoDaArea(area: area)
                    .offset(x: 6, y: 6)
            }
            .background(area.fundo)
            .clipShape(forma)
            .overlay {
                if selecionado {
                    forma.strokeBorder(Tema.tinta, lineWidth: 2)
                }
            }
            .contentShape(forma)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selecionado ? .isSelected : [])
        .accessibilityIdentifier("cartao-\(edital.id)")
        // Fora do botão do cartão, para os dois toques não se misturarem.
        .overlay(alignment: .topTrailing) { estrela }
    }

    private var estrela: some View {
        Button(action: alternarFavorito) {
            ZStack {
                Image(systemName: "star.fill")
                    .foregroundStyle(edital.favorito ? Tema.amarelo : Color.clear)
                Image(systemName: "star")
                    .foregroundStyle(Tema.tinta)
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 6)
        .padding(.trailing, 6)
        .accessibilityLabel(edital.favorito ? "Remover dos favoritos" : "Favoritar")
        .accessibilityIdentifier("favoritar-\(edital.id)")
    }

    private var cargos: Text {
        edital.cargos.isEmpty
            ? Text(edital.titulo)
            : Text(edital.cargos.map(\.nome).joined(separator: ", "))
    }

    private var detalhes: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let vagas = edital.vagasTotal {
                Text("\(vagas) vagas")
            } else {
                Text("Vagas não informadas")
            }
            Group {
                if let fim = edital.inscricaoFim {
                    Text("Inscrições até \(fim.formatado)")
                } else {
                    Text("Prazo não informado")
                }
            }
            .fontWeight(.semibold)
        }
    }
}

#if DEBUG
#Preview {
    EditalCard(
        edital: .exemplo(fim: Dia(ano: 2099, mes: 1, dia: 31), status: .aberto),
        abrir: {},
        alternarFavorito: {})
    .frame(width: 240)
    .padding()
    .background(Tema.fundo)
}
#endif
