import Foundation

enum Secao: String, CaseIterable, Identifiable, Sendable {
    case todos, favoritos, naoLidos
    var id: String { rawValue }
}

enum CampoDeData: String, CaseIterable, Identifiable, Sendable {
    case publicadoEm = "publicado_em"
    case inscricaoInicio = "inscricao_inicio"
    case inscricaoFim = "inscricao_fim"
    case coletadoEm = "coletado_em"
    var id: String { rawValue }
}

struct FiltrosEditais: Equatable, Sendable {
    var secao: Secao = .todos
    var status: StatusEdital?
    var orgao: String?
    var texto = ""
    var campoDeData: CampoDeData = .publicadoEm
    var dataDe: Dia?
    var dataAte: Dia?

    /// Dia escolhido na faixa da semana: inscrições que terminam exatamente nele.
    var diaDePrazo: Dia? {
        guard campoDeData == .inscricaoFim, let dataDe, dataDe == dataAte else { return nil }
        return dataDe
    }

    /// Escolhe um dia na faixa da semana, ou desfaz a escolha se ele já estava marcado.
    mutating func alternarPrazo(em dia: Dia) {
        let desmarcar = diaDePrazo == dia
        campoDeData = desmarcar ? .publicadoEm : .inscricaoFim
        dataDe = desmarcar ? nil : dia
        dataAte = desmarcar ? nil : dia
    }

    /// Parâmetros de GET /api/editais, sem a paginação.
    var parametros: [URLQueryItem] {
        var itens: [URLQueryItem] = []
        func incluir(_ nome: String, _ valor: String?) {
            if let valor, !valor.isEmpty {
                itens.append(URLQueryItem(name: nome, value: valor))
            }
        }
        incluir("favorito", secao == .favoritos ? "true" : nil)
        incluir("visto", secao == .naoLidos ? "false" : nil)
        incluir("status", status?.rawValue)
        incluir("orgao", orgao)
        incluir("q", String(texto.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200)))
        if dataDe != nil || dataAte != nil {
            incluir("data_campo", campoDeData.rawValue)
            incluir("data_de", dataDe?.iso)
            incluir("data_ate", dataAte?.iso)
        }
        return itens
    }

    /// Reproduz os filtros do servidor para consultar o cache sem conexão.
    func aceita(_ edital: Edital) -> Bool {
        if secao == .favoritos && !edital.favorito { return false }
        if secao == .naoLidos && edital.visto { return false }
        if let status, edital.status != status { return false }
        if let orgao, Self.normalizar(edital.orgao) != Self.normalizar(orgao) { return false }

        let alvo = Self.normalizar(
            ([edital.orgao, edital.titulo, edital.numero ?? ""] + edital.cargos.map(\.nome))
                .joined(separator: " "))
        for termo in Self.normalizar(texto).split(whereSeparator: \.isWhitespace) {
            if !alvo.contains(termo) { return false }
        }

        if dataDe != nil || dataAte != nil {
            let valor: Dia? = switch campoDeData {
            case .publicadoEm: edital.publicadoEm
            case .inscricaoInicio: edital.inscricaoInicio
            case .inscricaoFim: edital.inscricaoFim
            case .coletadoEm: Dia(data: edital.coletadoEm, calendario: .gregorianoUTC)
            }
            guard let valor else { return false }
            if let dataDe, valor < dataDe { return false }
            if let dataAte, valor > dataAte { return false }
        }
        return true
    }

    private static func normalizar(_ texto: String) -> String {
        texto.folding(
            options: [.diacriticInsensitive, .caseInsensitive],
            locale: Locale(identifier: "pt_BR"))
    }
}
