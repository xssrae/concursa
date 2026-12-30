import Foundation

enum ErroDeIA: LocalizedError, Equatable {
    case semChave
    case chaveInvalida
    case limiteAtingido
    case recusado
    case respostaCortada
    case respostaInvalida
    case arquivoGrande
    case servidor(String)

    var errorDescription: String? {
        switch self {
        case .semChave: "Informe sua chave da API da Anthropic nos Ajustes."
        case .chaveInvalida: "A chave da API foi recusada. Confira nos Ajustes."
        case .limiteAtingido: "Limite de uso atingido. Tente de novo em alguns minutos."
        case .recusado: "A IA não respondeu a este pedido. Reformule o tema."
        case .respostaCortada: "A resposta ficou incompleta. Peça um tema mais específico."
        case .respostaInvalida: "A IA devolveu uma resposta inesperada. Tente de novo."
        case .arquivoGrande: "O PDF passa de 20 MB. Use um arquivo menor."
        case .servidor(let mensagem): "Falha na IA: \(mensagem)"
        }
    }
}

struct Mensagem: Equatable, Sendable, Identifiable {
    enum Autor: String, Sendable { case user, assistant }
    let id = UUID()
    let autor: Autor
    var texto: String
}

struct PedidoDeIA {
    var sistema: String
    var mensagens: [[String: Any]]
    var esquema: [String: Any]?
}

/// Messages API da Anthropic por HTTP com streaming (não há SDK oficial para Swift).
struct ClienteClaude: Sendable {
    static let modelo = "claude-opus-5-6"
    private static let endereco = URL(string: "https://api.anthropic.com/v1/messages")!

    var sessao: URLSession = .shared
    let chave: @Sendable () async -> String?

    static func requisicao(_ pedido: PedidoDeIA, chave: String) throws -> URLRequest {
        var saida: [String: Any] = ["effort": "medium"]
        if let esquema = pedido.esquema {
            saida["format"] = ["type": "json_schema", "schema": esquema]
        }
        let corpo: [String: Any] = [
            "model": modelo,
            "max_tokens": 32000,
            "stream": true,
            "system": pedido.sistema,
            "messages": pedido.mensagens,
            "output_config": saida,
            // Se o modelo recusar, a própria API tenta um substituto.
            "fallbacks": "default",
        ]
        var requisicao = URLRequest(url: endereco)
        requisicao.httpMethod = "POST"
        requisicao.timeoutInterval = 300
        requisicao.setValue(chave, forHTTPHeaderField: "x-api-key")
        requisicao.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        requisicao.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        requisicao.setValue("application/json", forHTTPHeaderField: "content-type")
        requisicao.httpBody = try JSONSerialization.data(withJSONObject: corpo)
        return requisicao
    }

    /// Pedaços de texto na ordem em que chegam.
    func transmitir(_ pedido: PedidoDeIA) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuacao in
            let tarefa = Task {
                do {
                    guard let chave = await chave(), !chave.isEmpty else { throw ErroDeIA.semChave }
                    let requisicao = try Self.requisicao(pedido, chave: chave)
                    let (bytes, resposta) = try await sessao.bytes(for: requisicao)
                    let status = (resposta as? HTTPURLResponse)?.statusCode ?? 0
                    guard status == 200 else {
                        var corpo = Data()
                        for try await byte in bytes.prefix(8_000) { corpo.append(byte) }
                        throw Self.erro(status: status, corpo: corpo)
                    }
                    var leitor = LeitorDeEventos()
                    for try await linha in bytes.lines {
                        if let texto = try leitor.consumir(linha) { continuacao.yield(texto) }
                    }
                    try leitor.concluir()
                    continuacao.finish()
                } catch {
                    continuacao.finish(throwing: error)
                }
            }
            continuacao.onTermination = { _ in tarefa.cancel() }
        }
    }

    func completar(_ pedido: PedidoDeIA) async throws -> String {
        var texto = ""
        for try await pedaco in transmitir(pedido) { texto += pedaco }
        return texto
    }

    static func erro(status: Int, corpo: Data) -> ErroDeIA {
        switch status {
        case 401, 403: return .chaveInvalida
        case 429: return .limiteAtingido
        default:
            let objeto = try? JSONSerialization.jsonObject(with: corpo) as? [String: Any]
            let mensagem = (objeto?["error"] as? [String: Any])?["message"] as? String
            return .servidor(mensagem ?? "HTTP \(status)")
        }
    }
}

/// Interpreta as linhas "data:" do SSE e confere como a resposta terminou.
struct LeitorDeEventos {
    private var motivoDeParada: String?

    mutating func consumir(_ linha: String) throws -> String? {
        guard linha.hasPrefix("data:"),
              let dados = linha.dropFirst(5).data(using: .utf8),
              let evento = try? JSONSerialization.jsonObject(with: dados) as? [String: Any]
        else { return nil }
        let delta = evento["delta"] as? [String: Any]
        switch evento["type"] as? String {
        case "content_block_delta":
            return delta?["type"] as? String == "text_delta" ? delta?["text"] as? String : nil
        case "message_delta":
            motivoDeParada = delta?["stop_reason"] as? String ?? motivoDeParada
        case "error":
            let mensagem = (evento["error"] as? [String: Any])?["message"] as? String
            throw ErroDeIA.servidor(mensagem ?? "erro na transmissão")
        default:
            break
        }
        return nil
    }

    func concluir() throws {
        switch motivoDeParada {
        case "end_turn", "stop_sequence": return
        case "refusal": throw ErroDeIA.recusado
        case "max_tokens", "model_context_window_exceeded": throw ErroDeIA.respostaCortada
        default: throw ErroDeIA.respostaInvalida
        }
    }
}
