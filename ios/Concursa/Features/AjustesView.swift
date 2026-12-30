import SwiftUI

struct AjustesView: View {
    @Environment(Ajustes.self) private var ajustes
    @Environment(\.dismiss) private var fechar
    @State private var nome = ""
    @State private var chave = ""
    @State private var erro: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Você") {
                    TextField("Seu nome (opcional)", text: $nome)
                }
                Section {
                    SecureField("Chave da API (sk-ant-…)", text: $chave)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Link(
                        "Criar uma chave no Console da Anthropic",
                        destination: URL(string: "https://platform.claude.com/settings/keys")!)
                } header: {
                    Text("Inteligência artificial")
                } footer: {
                    Text(
                        "A chave fica no Keychain deste aparelho. Cada resumo, questão ou dúvida é "
                            + "cobrado na sua conta da Anthropic. Os temas, as conversas e os PDFs "
                            + "importados são enviados à Anthropic.")
                }
                if let erro { Text(erro).foregroundStyle(Tema.vermelho) }
            }
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { fechar() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        do {
                            try ajustes.salvar(nome: nome, chave: chave)
                            fechar()
                        } catch {
                            erro = error.localizedDescription
                        }
                    }
                }
            }
            .onAppear {
                nome = ajustes.nome
                chave = ajustes.chaveDaAPI
            }
        }
        .tint(Tema.roxo)
    }
}
