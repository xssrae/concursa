import SwiftUI

struct ConfiguracoesView: View {
    private static let larguraDoPainel: CGFloat = 290

    @State private var modelo: ConfiguracoesViewModel
    private let aoSalvar: () -> Void
    @Environment(\.dismiss) private var fechar

    init(modelo: ConfiguracoesViewModel, aoSalvar: @escaping () -> Void) {
        _modelo = State(initialValue: modelo)
        self.aoSalvar = aoSalvar
    }

    var body: some View {
        GeometryReader { geometria in
            // Em janela estreita o painel ilustrado sai e fica só o formulário.
            let comPainel = geometria.size.width >= 740

            ScrollView {
                formulario
                    .padding(.leading, comPainel ? Self.larguraDoPainel : 0)
                    .background(alignment: .leading) {
                        if comPainel {
                            painel.frame(width: Self.larguraDoPainel)
                        }
                    }
                    .background(Tema.fundo)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .frame(maxWidth: comPainel ? 780 : 520)
                    .padding(20)
                    .frame(maxWidth: .infinity, minHeight: geometria.size.height)
            }
        }
        .background { Color(rgb: 0x8D8983).ignoresSafeArea() }
    }

    private var painel: some View {
        ZStack(alignment: .topLeading) {
            Tema.amareloDestaque
            PaisagemDoSol(centrado: true, alturaDoSol: 190)
            VStack(alignment: .leading, spacing: 10) {
                Text("Vamos conectar seu iPad")
                    .font(.title.bold())
                Text("Informe o servidor que coleta os editais. Isso é feito uma vez só.")
                    .font(.subheadline)
            }
            .foregroundStyle(Tema.sobreAmarelo)
            .padding(30)
        }
    }

    private var formulario: some View {
        @Bindable var modelo = modelo

        return VStack(alignment: .leading, spacing: 18) {
            HStack {
                Button("Cancelar") { fechar() }
                    .keyboardShortcut(.cancelAction)
                    .frame(minHeight: 44)
                Spacer()
                Button {
                    if modelo.salvar() {
                        aoSalvar()
                        fechar()
                    }
                } label: {
                    Text("Salvar")
                        .foregroundStyle(Tema.fundo)
                        .padding(.horizontal, 22)
                        .frame(minHeight: 44)
                        .background(Tema.tinta, in: Capsule())
                }
            }
            .buttonStyle(.plain)
            .font(.body.weight(.semibold))

            Text("Configurações")
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)

            campo("Seu nome") {
                TextField("Seu nome", text: $modelo.nome, prompt: Text("Como quer ser chamado(a)"))
                    .textContentType(.givenName)
            }
            campo("Endereço do servidor") {
                TextField(
                    "Endereço do servidor",
                    text: $modelo.endereco,
                    prompt: Text(verbatim: "https://editais.exemplo.com.br"))
                    .textContentType(.URL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            campo("Token de acesso") {
                SecureField(
                    "Token de acesso",
                    text: $modelo.token,
                    prompt: Text("Cole o token do servidor"))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            Text("A conexão precisa ser HTTPS. O token fica guardado no Keychain deste iPad.")
                .font(.footnote)
                .foregroundStyle(Tema.tintaSuave)

            if let erro = modelo.erroAoSalvar {
                Text(erro)
                    .foregroundStyle(StatusEdital.encerrado.cor)
            }

            Spacer(minLength: 8)

            resultadoDoTeste

            Button("Testar conexão") {
                Task { await modelo.testar() }
            }
            .buttonStyle(BotaoAmarelo())
            .disabled(modelo.teste == .testando)
        }
        .foregroundStyle(Tema.tinta)
        .padding(.horizontal, 32)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, minHeight: 620, alignment: .topLeading)
    }

    @ViewBuilder
    private var resultadoDoTeste: some View {
        switch modelo.teste {
        case .nenhum:
            EmptyView()
        case .testando:
            ProgressView()
                .frame(maxWidth: .infinity)
        case .sucesso:
            aviso(Text("Conexão e token funcionando."), "checkmark.circle.fill", StatusEdital.aberto.cor)
        case .falha(let mensagem):
            aviso(Text(mensagem), "xmark.octagon.fill", StatusEdital.encerrado.cor)
        }
    }

    private func aviso(_ texto: Text, _ icone: String, _ cor: Color) -> some View {
        Label {
            texto
        } icon: {
            Image(systemName: icone)
        }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(cor)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .bloco(raio: 16)
    }

    private func campo<Entrada: View>(
        _ titulo: LocalizedStringKey, @ViewBuilder entrada: () -> Entrada
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titulo)
                .font(.subheadline.bold())
                .accessibilityHidden(true)  // o próprio campo já tem esse nome
            entrada()
                .padding(.horizontal, 18)
                .frame(minHeight: 52)
                .bloco(raio: 16)
        }
    }
}
