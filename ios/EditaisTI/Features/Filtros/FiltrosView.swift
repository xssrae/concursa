import SwiftUI

/// Filtros de status, órgão e período, abertos a partir da lista.
struct FiltrosView: View {
    @Binding var filtros: FiltrosEditais
    let orgaos: [String]
    @Environment(\.dismiss) private var fechar

    init(filtros: Binding<FiltrosEditais>, orgaos: [String]) {
        _filtros = filtros
        self.orgaos = orgaos
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Status") {
                    OpcaoDeFiltro(
                        titulo: "Qualquer status",
                        icone: "circle.grid.2x2",
                        selecionada: filtros.status == nil
                    ) { filtros.status = nil }
                    .accessibilityIdentifier("filtro-status-todos")
                    ForEach(StatusEdital.allCases) { status in
                        OpcaoDeFiltro(
                            titulo: status.nome,
                            icone: status.icone,
                            selecionada: filtros.status == status
                        ) { filtros.status = status }
                        .accessibilityIdentifier("filtro-status-\(status.rawValue)")
                    }
                }

                Section("Órgão") {
                    Picker("Órgão", selection: $filtros.orgao) {
                        Text("Todos").tag(String?.none)
                        ForEach(opcoesDeOrgao, id: \.self) { orgao in
                            Text(orgao).tag(String?.some(orgao))
                        }
                    }
                    .pickerStyle(.menu)
                }

                Section("Período") {
                    Picker("Data", selection: $filtros.campoDeData) {
                        ForEach(CampoDeData.allCases) { campo in
                            Text(campo.nome).tag(campo)
                        }
                    }
                    FiltroDeData(titulo: "A partir de", dia: $filtros.dataDe)
                    FiltroDeData(titulo: "Até", dia: $filtros.dataAte)
                }

                Section {
                    Button("Limpar filtros") { filtros = FiltrosEditais() }
                        .disabled(filtros == FiltrosEditais())
                }
            }
            .navigationTitle("Filtros")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Concluir") { fechar() }
                        .accessibilityIdentifier("fechar-filtros")
                }
            }
        }
        .frame(minWidth: 320, idealWidth: 380, minHeight: 480, idealHeight: 600)
    }

    /// Mantém o órgão escolhido mesmo que ele não venha na lista atual.
    private var opcoesDeOrgao: [String] {
        guard let escolhido = filtros.orgao, !orgaos.contains(escolhido) else { return orgaos }
        return [escolhido] + orgaos
    }
}

private struct OpcaoDeFiltro: View {
    let titulo: LocalizedStringKey
    let icone: String
    let selecionada: Bool
    let acao: () -> Void

    var body: some View {
        Button(action: acao) {
            HStack {
                Label(titulo, systemImage: icone)
                Spacer()
                if selecionada {
                    Image(systemName: "checkmark")
                        .accessibilityHidden(true)
                }
            }
        }
        .foregroundStyle(.primary)
        .accessibilityAddTraits(selecionada ? .isSelected : [])
    }
}

private struct FiltroDeData: View {
    let titulo: LocalizedStringKey
    @Binding var dia: Dia?

    var body: some View {
        Toggle(titulo, isOn: Binding(
            get: { dia != nil },
            set: { ligado in dia = ligado ? Dia(data: .now) : nil }))
        if dia != nil {
            DatePicker(
                titulo,
                selection: Binding(
                    get: { dia?.data() ?? .now },
                    set: { dia = Dia(data: $0) }),
                displayedComponents: .date)
        }
    }
}
