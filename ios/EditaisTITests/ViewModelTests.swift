import XCTest
@testable import EditaisTI

@MainActor
final class ListaViewModelTests: XCTestCase {
    private func editais(_ quantidade: Int) -> [Edital] {
        (1...quantidade).map { Edital.exemplo(id: $0, numero: "\($0)/2026") }
    }

    func testCarregaEGuardaNoCache() async {
        let cache = CacheFalso()
        let modelo = ListaViewModel(api: APIFalsa(editais(2)), cache: cache)

        await modelo.carregar()

        XCTAssertEqual(modelo.editais.map(\.id), [1, 2])
        XCTAssertEqual(cache.salvos.count, 2)
        XCTAssertNil(modelo.erro)
        XCTAssertFalse(modelo.semConexao)
        XCTAssertFalse(modelo.carregando)
    }

    func testSemConexaoMostraOCacheFiltrado() async throws {
        let cache = CacheFalso()
        try cache.guardar([.exemplo(id: 1, favorito: true), .exemplo(id: 2)])
        let api = APIFalsa()
        api.erro = .semConexao
        let modelo = ListaViewModel(api: api, cache: cache)
        modelo.filtros.secao = .favoritos

        await modelo.carregar()

        XCTAssertEqual(modelo.editais.map(\.id), [1])
        XCTAssertTrue(modelo.semConexao)
        XCTAssertEqual(modelo.erro, .semConexao)
        XCTAssertFalse(modelo.temMais)
    }

    func testTokenInvalidoApareceComoErro() async {
        let api = APIFalsa()
        api.erro = .tokenInvalido
        let modelo = ListaViewModel(api: api, cache: CacheFalso())

        await modelo.carregar()

        XCTAssertEqual(modelo.erro, .tokenInvalido)
    }

    func testPagina() async {
        let api = APIFalsa(editais(5))
        let modelo = ListaViewModel(api: api, cache: CacheFalso(), porPagina: 2)

        await modelo.carregar()
        await modelo.carregarMais()
        await modelo.carregarMais()
        await modelo.carregarMais()  // já não há mais nada

        XCTAssertEqual(modelo.editais.map(\.id), [1, 2, 3, 4, 5])
        XCTAssertEqual(api.paginasPedidas, [1, 2, 3])
    }

    func testFavoritarAtualizaListaECache() async {
        let cache = CacheFalso()
        let modelo = ListaViewModel(api: APIFalsa(editais(1)), cache: cache)
        await modelo.carregar()

        await modelo.alternarFavorito(1)

        XCTAssertEqual(modelo.editais.first?.favorito, true)
        XCTAssertEqual(cache.salvos[1]?.favorito, true)
    }

    func testDesfazMarcacaoQuandoOServidorFalha() async {
        let api = APIFalsa(editais(1))
        let modelo = ListaViewModel(api: api, cache: CacheFalso())
        await modelo.carregar()
        api.erroAoMarcar = .servidorIndisponivel

        await modelo.definirVisto(1, true)

        XCTAssertEqual(modelo.edital(1)?.visto, false)
        XCTAssertEqual(modelo.erro, .servidorIndisponivel)
    }

    func testAbrirPelaNotificacaoBuscaOEdital() async {
        let modelo = ListaViewModel(api: APIFalsa(editais(3)), cache: CacheFalso())

        await modelo.abrir(3)

        XCTAssertEqual(modelo.selecionadoID, 3)
        XCTAssertNotNil(modelo.edital(3))
    }

    func testAbrirEditalInexistenteNaoSeleciona() async {
        let modelo = ListaViewModel(api: APIFalsa(), cache: CacheFalso())

        await modelo.abrir(99)

        XCTAssertNil(modelo.selecionadoID)
        XCTAssertEqual(modelo.erro, .naoEncontrado)
    }

    func testResumoSeparaNovosEPrazosDaSemana() async {
        // Quarta-feira, 9/12/2026: a semana vai de 7 a 13.
        let hoje = Dia(ano: 2026, mes: 12, dia: 9)
        let api = APIFalsa([
            .exemplo(id: 1, fim: Dia(ano: 2026, mes: 12, dia: 11)),  // novo e termina na sexta
            .exemplo(id: 2, fim: Dia(ano: 2026, mes: 12, dia: 8)),  // terminou ontem
            .exemplo(id: 3, fim: Dia(ano: 2026, mes: 12, dia: 10)),  // termina amanhã
            .exemplo(id: 4, fim: Dia(ano: 2026, mes: 12, dia: 20)),  // fora da semana
        ])
        let modelo = ListaViewModel(api: api, cache: CacheFalso())

        await modelo.carregarResumo(hoje: hoje)

        XCTAssertEqual(modelo.prazos(desde: hoje).map(\.id), [3, 1])  // do mais próximo ao mais distante
        XCTAssertEqual(modelo.novos.map(\.id), [1])
        XCTAssertNotNil(modelo.coleta)
        XCTAssertNotNil(modelo.edital(4), "o resumo também deixa o edital disponível para o detalhe")
    }

    func testNovoDeixaDeContarQuandoFoiLido() async {
        let api = APIFalsa([.exemplo(id: 1)])
        let modelo = ListaViewModel(api: api, cache: CacheFalso())
        await modelo.carregarResumo(hoje: Dia(ano: 2026, mes: 12, dia: 9))
        XCTAssertEqual(modelo.novos.count, 1)

        await modelo.definirVisto(1, true)

        XCTAssertTrue(modelo.novos.isEmpty)
    }

    func testResumoSemConexaoUsaOCache() async throws {
        let cache = CacheFalso()
        try cache.guardar([.exemplo(id: 1, fim: Dia(ano: 2026, mes: 12, dia: 11))])
        let api = APIFalsa()
        api.erro = .semConexao
        let modelo = ListaViewModel(api: api, cache: cache)

        await modelo.carregarResumo(hoje: Dia(ano: 2026, mes: 12, dia: 9))

        XCTAssertEqual(modelo.prazos(desde: Dia(ano: 2026, mes: 12, dia: 9)).map(\.id), [1])
        XCTAssertNil(modelo.coleta)
        XCTAssertNil(modelo.erro, "o aviso de erro é da lista, não do resumo")
    }

    func testResumoNaoAlteraAsPaginasDaLista() async {
        let api = APIFalsa((1...3).map { Edital.exemplo(id: $0, numero: "\($0)/2026") })
        let modelo = ListaViewModel(api: api, cache: CacheFalso(), porPagina: 2)

        await modelo.carregar()
        await modelo.carregarResumo(hoje: Dia(ano: 2026, mes: 12, dia: 9))

        XCTAssertEqual(modelo.editais.map(\.id), [1, 2])
        XCTAssertTrue(modelo.temMais)
    }

    func testCacheSwiftData() throws {
        let cache = CacheSwiftData(container: try CacheSwiftData.criarContainer(emMemoria: true))

        try cache.guardar([.exemplo(id: 1), .exemplo(id: 2)])
        try cache.guardar([.exemplo(id: 1, favorito: true)])

        let salvos = try cache.carregar()
        XCTAssertEqual(salvos.map(\.id), [1, 2])
        XCTAssertEqual(salvos.first?.favorito, true)
        try cache.limpar()
        XCTAssertTrue(try cache.carregar().isEmpty)
    }
}

@MainActor
final class ConfiguracoesViewModelTests: XCTestCase {
    private var nomeDosPadroes = ""

    private func criarAjustes() throws -> Ajustes {
        nomeDosPadroes = "testes-\(UUID().uuidString)"
        let padroes = try XCTUnwrap(UserDefaults(suiteName: nomeDosPadroes))
        return Ajustes(padroes: padroes, cofre: CofreEmMemoria())
    }

    override func tearDown() async throws {
        UserDefaults.standard.removePersistentDomain(forName: nomeDosPadroes)
    }

    func testSoAceitaHTTPS() {
        XCTAssertNotNil(Ajustes.validar(" https://editais.exemplo.com.br "))
        XCTAssertNil(Ajustes.validar("http://editais.exemplo.com.br"))
        XCTAssertNil(Ajustes.validar("editais.exemplo.com.br"))
        XCTAssertNil(Ajustes.validar("https://"))
    }

    func testSalvarGuardaConfiguracao() throws {
        let ajustes = try criarAjustes()
        let modelo = ConfiguracoesViewModel(ajustes: ajustes)
        modelo.endereco = "https://servidor.test"
        modelo.token = " segredo "

        XCTAssertTrue(modelo.salvar())

        XCTAssertEqual(ajustes.configuracao?.token, "segredo")
        XCTAssertEqual(ajustes.configuracao?.baseURL.absoluteString, "https://servidor.test")
    }

    func testSalvarGuardaONomeSemEspacos() throws {
        let ajustes = try criarAjustes()
        let modelo = ConfiguracoesViewModel(ajustes: ajustes)
        modelo.endereco = "https://servidor.test"
        modelo.token = "t"
        modelo.nome = "  Ana "

        XCTAssertTrue(modelo.salvar())

        XCTAssertEqual(ajustes.nome, "Ana")
        XCTAssertEqual(ConfiguracoesViewModel(ajustes: ajustes).nome, "Ana")
    }

    func testTrocarDeServidorAvisaParaLimparOCache() throws {
        let ajustes = try criarAjustes()
        try ajustes.salvar(endereco: "https://antigo.test", token: "t")
        var limpezas = 0
        let modelo = ConfiguracoesViewModel(ajustes: ajustes, aoTrocarDeServidor: { limpezas += 1 })
        modelo.endereco = "https://novo.test"

        XCTAssertTrue(modelo.salvar())

        XCTAssertEqual(limpezas, 1)
    }

    func testTesteDeConexao() async throws {
        let api = APIFalsa()
        let modelo = ConfiguracoesViewModel(ajustes: try criarAjustes(), criarAPI: { _ in api })

        modelo.endereco = "http://inseguro.test"
        await modelo.testar()
        XCTAssertEqual(modelo.teste, .falha(APIError.enderecoInseguro.mensagem))
        XCTAssertEqual(api.testes, 0)

        modelo.endereco = "https://servidor.test"
        modelo.token = "t"
        await modelo.testar()
        XCTAssertEqual(modelo.teste, .sucesso)

        api.erro = .tokenInvalido
        await modelo.testar()
        XCTAssertEqual(modelo.teste, .falha(APIError.tokenInvalido.mensagem))
    }
}
