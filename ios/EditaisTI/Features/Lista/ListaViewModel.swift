import Foundation
import Observation

@MainActor
@Observable
final class ListaViewModel {
    private(set) var editais: [Edital] = []
    private(set) var total = 0
    private(set) var carregando = false
    private(set) var semConexao = false  // a lista exibida veio do cache
    private(set) var orgaos: [String] = []
    var erro: APIError?
    var filtros = FiltrosEditais()
    var selecionadoID: Int?
    private(set) var coleta: Saude?

    /// Base do destaque e da faixa da semana, independente dos filtros da lista.
    private var recentes: [Edital] = []
    private var terminamNaSemana: [Edital] = []
    private var geracaoDoResumo = 0

    /// Editais já vistos nesta sessão; o detalhe continua disponível se a lista mudar.
    private var conhecidos: [Int: Edital] = [:]
    private var consultaAtual = FiltrosEditais()
    private var pagina = 1
    private var geracao = 0
    private var carregandoMais = false

    private let api: any EditaisAPI
    private let cache: any CacheDeEditais
    private let porPagina: Int

    init(api: any EditaisAPI, cache: any CacheDeEditais, porPagina: Int = 50) {
        self.api = api
        self.cache = cache
        self.porPagina = porPagina
    }

    var temMais: Bool { !semConexao && editais.count < total }

    func edital(_ id: Int) -> Edital? { conhecidos[id] }

    /// Editais da última coleta que ainda não foram lidos.
    var novos: [Edital] {
        recentes.map { conhecidos[$0.id] ?? $0 }.filter { $0.novo && !$0.visto }
    }

    /// Inscrições que terminam de hoje até domingo, do prazo mais próximo ao mais distante.
    func prazos(desde hoje: Dia) -> [Edital] {
        terminamNaSemana
            .map { conhecidos[$0.id] ?? $0 }
            .filter { edital in edital.inscricaoFim.map { $0 >= hoje } ?? false }
            .sorted { ($0.inscricaoFim ?? hoje, $0.id) < ($1.inscricaoFim ?? hoje, $1.id) }
    }

    func carregarResumo(hoje: Dia = .hojeNoBrasil()) async {
        geracaoDoResumo += 1
        let minha = geracaoDoResumo
        let semana = Semana.dias(contendo: hoje)
        var daSemana = FiltrosEditais()
        daSemana.campoDeData = .inscricaoFim
        daSemana.dataDe = semana.first
        daSemana.dataAte = semana.last

        do {
            let ultimos = try await api.listar(FiltrosEditais(), pagina: 1, porPagina: 100).itens
            let terminando = try await api.listar(daSemana, pagina: 1, porPagina: 100).itens
            guard minha == geracaoDoResumo else { return }
            recentes = ultimos
            terminamNaSemana = terminando
            lembrar(ultimos + terminando)
        } catch is CancellationError {
            return
        } catch {
            guard minha == geracaoDoResumo else { return }
            // O erro já aparece na faixa da lista; aqui basta usar o que está salvo.
            let salvos = (try? cache.carregar()) ?? []
            recentes = salvos
            terminamNaSemana = salvos.filter(daSemana.aceita)
            for edital in salvos where conhecidos[edital.id] == nil {
                conhecidos[edital.id] = edital
            }
        }

        let saude = try? await api.saude()
        if minha == geracaoDoResumo { coleta = saude }
    }

    func carregar() async {
        geracao += 1
        let minha = geracao
        let consulta = filtros
        carregando = true
        defer { if minha == geracao { carregando = false } }

        do {
            let resposta = try await api.listar(consulta, pagina: 1, porPagina: porPagina)
            guard minha == geracao else { return }  // chegou uma consulta mais nova
            consultaAtual = consulta
            editais = resposta.itens
            total = resposta.total
            pagina = 1
            semConexao = false
            erro = nil
            lembrar(resposta.itens)
            if let lista = try? await api.orgaos(), minha == geracao {
                orgaos = lista
            }
        } catch is CancellationError {
            return
        } catch {
            guard minha == geracao else { return }
            mostrarCache(consulta, motivo: APIError(error))
        }
    }

    func carregarMais() async {
        guard temMais, !carregando, !carregandoMais else { return }
        carregandoMais = true
        defer { carregandoMais = false }
        let minha = geracao

        do {
            let resposta = try await api.listar(consultaAtual, pagina: pagina + 1, porPagina: porPagina)
            guard minha == geracao else { return }
            pagina += 1
            let presentes = Set(editais.map(\.id))
            editais += resposta.itens.filter { !presentes.contains($0.id) }
            total = resposta.itens.isEmpty ? editais.count : resposta.total
            lembrar(resposta.itens)
        } catch is CancellationError {
            return
        } catch {
            if minha == geracao { erro = APIError(error) }
        }
    }

    /// Usado ao tocar em uma notificação.
    func abrir(_ id: Int) async {
        if conhecidos[id] == nil {
            do {
                lembrar([try await api.obter(id: id)])
            } catch {
                guard let salvo = (try? cache.carregar())?.first(where: { $0.id == id }) else {
                    erro = APIError(error)
                    return
                }
                conhecidos[id] = salvo
            }
        }
        selecionadoID = id
    }

    func alternarFavorito(_ id: Int) async {
        guard let atual = conhecidos[id] else { return }
        let api = api
        await marcar(id, \.favorito, !atual.favorito) { try await api.marcarFavorito(id: id, $0) }
    }

    func definirVisto(_ id: Int, _ visto: Bool) async {
        let api = api
        await marcar(id, \.visto, visto) { try await api.marcarVisto(id: id, $0) }
    }

    /// Atualiza a tela na hora e desfaz se o servidor não confirmar.
    private func marcar(
        _ id: Int,
        _ campo: WritableKeyPath<Edital, Bool>,
        _ valor: Bool,
        envio: (Bool) async throws -> Edital
    ) async {
        guard var edital = conhecidos[id], edital[keyPath: campo] != valor else { return }
        edital[keyPath: campo] = valor
        substituir(edital)
        do {
            let confirmado = try await envio(valor)
            substituir(confirmado)
            try? cache.guardar([confirmado])
        } catch {
            if var desfeito = conhecidos[id] {
                desfeito[keyPath: campo] = !valor
                substituir(desfeito)
            }
            if !(error is CancellationError) { erro = APIError(error) }
        }
    }

    private func substituir(_ edital: Edital) {
        conhecidos[edital.id] = edital
        if let posicao = editais.firstIndex(where: { $0.id == edital.id }) {
            editais[posicao] = edital
        }
    }

    private func lembrar(_ novos: [Edital]) {
        for edital in novos {
            conhecidos[edital.id] = edital
        }
        try? cache.guardar(novos)  // o cache é conveniência; falhar não impede o uso
    }

    private func mostrarCache(_ consulta: FiltrosEditais, motivo: APIError) {
        let salvos = (try? cache.carregar()) ?? []
        consultaAtual = consulta
        editais = salvos.filter(consulta.aceita)
        total = editais.count
        semConexao = true
        erro = motivo
        orgaos = Set(salvos.map(\.orgao)).sorted()
        for edital in salvos {
            conhecidos[edital.id] = edital
        }
    }
}
