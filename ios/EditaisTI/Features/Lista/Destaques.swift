import SwiftUI

/// Segunda a domingo; tocar em um dia mostra os editais cujo prazo termina nele.
struct FaixaDaSemana: View {
    private static let abreviaturas = ["Seg", "Ter", "Qua", "Qui", "Sex", "Sáb", "Dom"]

    let hoje: Dia
    let diasComPrazo: Set<Dia>
    let diaEscolhido: Dia?
    let escolher: (Dia) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(Semana.dias(contendo: hoje).enumerated()), id: \.element) { posicao, dia in
                botao(Self.abreviaturas[posicao], dia)
                    .frame(maxWidth: .infinity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func botao(_ nome: String, _ dia: Dia) -> some View {
        let ehHoje = dia == hoje
        let escolhido = dia == diaEscolhido

        return Button {
            escolher(dia)
        } label: {
            VStack(spacing: 6) {
                Text(verbatim: nome)
                    .font(.footnote.weight(ehHoje ? .bold : .regular))
                    .foregroundStyle(ehHoje ? Tema.tinta : Tema.tintaSuave)
                Text(verbatim: String(dia.dia))
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(escolhido ? Tema.fundo : ehHoje ? Tema.sobreAmarelo : Tema.tinta)
                    .frame(width: 46, height: 46)
                    .background(
                        escolhido ? Tema.tinta : ehHoje ? Tema.amarelo : Tema.superficie,
                        in: Circle())
                Circle()
                    .fill(diasComPrazo.contains(dia) ? Tema.laranja : Color.clear)
                    .frame(width: 6, height: 6)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Prazos que terminam em \(dia.formatado)"))
        .accessibilityAddTraits(escolhido ? .isSelected : [])
        .accessibilityIdentifier("dia-\(dia.iso)")
    }
}

/// Cartão amarelo com a paisagem. O cartão estreito ao lado troca o assunto.
struct CartaoDestaque: View {
    enum Foco {
        case novos, prazos
    }

    @Binding var foco: Foco
    let novos: Int
    let prazos: [Edital]
    let alto: Bool
    let verNaoLidos: () -> Void
    let verPrazo: (Edital) -> Void

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: alto ? .center : .leading, spacing: 6) {
                titulo
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                texto
                    .font(.subheadline)
                botao
                    .padding(.top, 4)
            }
            .multilineTextAlignment(alto ? .center : .leading)
            .frame(maxWidth: alto ? CGFloat.infinity : 300, alignment: alto ? .center : .leading)
            .padding(20)
            .frame(
                maxWidth: .infinity,
                minHeight: alto ? 270 : 156,
                alignment: alto ? .top : .topLeading)
            .background {
                ZStack {
                    Tema.amareloDestaque
                    PaisagemDoSol(centrado: alto)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

            Button {
                foco = foco == .novos ? .prazos : .novos
            } label: {
                Text(foco == .novos ? "Prazos" : "Novos")
                    .font(.headline)
                    .fixedSize()
                    .rotationEffect(.degrees(-90))
                    .frame(width: 72)
                    .frame(maxHeight: .infinity)
                    .bloco(Tema.areia, raio: 24)
            }
            .buttonStyle(.plain)
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(Tema.sobreAmarelo)
    }

    private var titulo: Text {
        switch foco {
        case .novos:
            novos == 0 ? Text("Nenhum edital novo") : Text("\(novos) editais novos")
        case .prazos:
            prazos.isEmpty
                ? Text("Nenhum prazo nesta semana")
                : Text("\(prazos.count) prazos nesta semana")
        }
    }

    private var texto: Text {
        switch foco {
        case .novos:
            return novos == 0
                ? Text("Você já viu o que saiu na última coleta.")
                : Text("Comece pelo que acabou de sair.")
        case .prazos:
            guard let fim = prazos.first?.inscricaoFim else {
                return Text("Nada termina até domingo.")
            }
            return Text("O primeiro termina em \(fim.formatado).")
        }
    }

    @ViewBuilder
    private var botao: some View {
        switch foco {
        case .novos:
            botaoEscuro("Ver não lidos", acao: verNaoLidos)
        case .prazos:
            if let primeiro = prazos.first {
                botaoEscuro("Ver o primeiro") { verPrazo(primeiro) }
            }
        }
    }

    private func botaoEscuro(_ titulo: LocalizedStringKey, acao: @escaping () -> Void) -> some View {
        Button(action: acao) {
            Text(titulo)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .frame(minHeight: 44)
                .background(Tema.sobreAmarelo, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Fileira de prazos próximos, usada na tela estreita.
struct PrazosDaSemana: View {
    let editais: [Edital]
    let hoje: Dia
    let abrir: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Terminam nesta semana")
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(editais) { edital in
                        cartao(edital)
                    }
                }
            }
            .frame(minHeight: 156)
        }
    }

    private func cartao(_ edital: Edital) -> some View {
        Button {
            abrir(edital.id)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(edital.orgao)
                    .font(.headline)
                    .lineLimit(2)
                Text(edital.cargos.first?.nome ?? edital.titulo)
                    .font(.subheadline)
                    .lineLimit(2)
                Spacer(minLength: 4)
                if let fim = edital.inscricaoFim {
                    Text(Formato.faltam(hoje.dias(ate: fim)))
                        .font(.footnote.weight(.bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Tema.superficie, in: Capsule())
                }
            }
            .multilineTextAlignment(.leading)
            .padding(18)
            .frame(width: 236, alignment: .leading)
            .frame(minHeight: 156)
            .bloco(AreaDoCargo(edital: edital).fundo, raio: 24)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("prazo-\(edital.id)")
    }
}
