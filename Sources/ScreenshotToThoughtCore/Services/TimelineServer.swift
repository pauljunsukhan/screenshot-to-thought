import Foundation
@preconcurrency import Network

public final class TimelineServer: @unchecked Sendable {
  private let store: FeedStore
  private let port: UInt16
  private let queue = DispatchQueue(label: "com.hapticasensorics.screenshot-to-thought.timeline-server")
  private var listener: NWListener?

  public init(store: FeedStore, port: UInt16 = 4777) {
    self.store = store
    self.port = port
  }

  public var url: URL {
    URL(string: "http://127.0.0.1:\(port)")!
  }

  public func start() throws {
    guard listener == nil else { return }
    guard let endpointPort = NWEndpoint.Port(rawValue: port) else {
      throw ServerError.invalidPort
    }

    let parameters = NWParameters.tcp
    parameters.allowLocalEndpointReuse = true
    if let loopback = IPv4Address("127.0.0.1") {
      parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(loopback), port: endpointPort)
    }

    let listener = try NWListener(using: parameters)
    listener.newConnectionHandler = { [weak self] connection in
      guard let self else { return }
      connection.start(queue: self.queue)
      self.receive(on: connection)
    }
    listener.start(queue: queue)
    self.listener = listener
  }

  public func stop() {
    listener?.cancel()
    listener = nil
  }

  private func receive(on connection: NWConnection) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, error in
      guard let self else { return }
      guard error == nil, let data, let request = String(data: data, encoding: .utf8) else {
        self.send(.plain(status: "400 Bad Request", body: "Bad request"), on: connection)
        return
      }

      Task {
        let response = await self.response(for: request)
        self.send(response, on: connection)
      }
    }
  }

  private func response(for request: String) async -> HTTPResponse {
    let path = requestPath(from: request)
    do {
      if path == "/" || path == "/index.html" {
        let items = try await store.loadItems()
        return .html(HTMLRenderer.renderPage(items: items))
      }
      if path == "/items.json" {
        let items = try await store.loadItems()
        let document = FeedDocument(items: items)
        let data = try jsonEncoder().encode(document)
        return HTTPResponse(status: "200 OK", contentType: "application/json; charset=utf-8", body: data)
      }
      if path.hasPrefix("/thumbs/") {
        return try thumbnailResponse(path: path)
      }
      return .plain(status: "404 Not Found", body: "Not found")
    } catch {
      return .plain(status: "500 Internal Server Error", body: error.localizedDescription)
    }
  }

  private func thumbnailResponse(path: String) throws -> HTTPResponse {
    let rawName = String(path.dropFirst("/thumbs/".count)).removingPercentEncoding ?? ""
    guard rawName.range(of: #"^[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil else {
      return .plain(status: "400 Bad Request", body: "Bad thumbnail path")
    }
    let fileURL = store.thumbnailsDirectory.appendingPathComponent(rawName)
    guard FileManager.default.fileExists(atPath: fileURL.path) else {
      return .plain(status: "404 Not Found", body: "Thumbnail not found")
    }
    let data = try Data(contentsOf: fileURL)
    return HTTPResponse(status: "200 OK", contentType: "image/jpeg", body: data)
  }

  private func send(_ response: HTTPResponse, on connection: NWConnection) {
    connection.send(content: response.data, completion: .contentProcessed { _ in
      connection.cancel()
    })
  }

  private func requestPath(from request: String) -> String {
    guard let firstLine = request.components(separatedBy: "\r\n").first else {
      return "/"
    }
    let pieces = firstLine.split(separator: " ")
    guard pieces.count >= 2 else { return "/" }
    let rawPath = String(pieces[1])
    return URLComponents(string: rawPath)?.path ?? rawPath
  }

  private func jsonEncoder() -> JSONEncoder {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    return encoder
  }

  private enum ServerError: Error {
    case invalidPort
  }
}

private struct HTTPResponse {
  var status: String
  var contentType: String
  var body: Data

  var data: Data {
    var headers = ""
    headers += "HTTP/1.1 \(status)\r\n"
    headers += "Content-Type: \(contentType)\r\n"
    headers += "Content-Length: \(body.count)\r\n"
    headers += "Cache-Control: no-store\r\n"
    headers += "Connection: close\r\n"
    headers += "\r\n"

    var data = Data(headers.utf8)
    data.append(body)
    return data
  }

  static func html(_ body: String) -> HTTPResponse {
    HTTPResponse(status: "200 OK", contentType: "text/html; charset=utf-8", body: Data(body.utf8))
  }

  static func plain(status: String, body: String) -> HTTPResponse {
    HTTPResponse(status: status, contentType: "text/plain; charset=utf-8", body: Data(body.utf8))
  }
}
