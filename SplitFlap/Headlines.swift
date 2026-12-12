import Foundation

enum Headlines {
    static let refreshInterval: TimeInterval = 15 * 60
    private static let byteLimit = 256 * 1024

    static func url(for address: String) -> URL? {
        let value = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.union(.controlCharacters)) == nil,
              !value.contains("\\"),
              let parts = URLComponents(string: value), parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty,
              host.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.union(.controlCharacters)) == nil,
              parts.user == nil, parts.password == nil,
              parts.fragment == nil, (1...65535).contains(parts.port ?? 443) else { return nil }
        return parts.url
    }

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    static func load(_ address: String) async throws -> [String] {
        try Task.checkCancellation()
        guard let url = url(for: address) else { throw URLError(.badURL) }
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 10
        let session = URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              response.expectedContentLength <= byteLimit else { throw URLError(.badServerResponse) }
        var data = Data()
        for try await byte in bytes {
            guard data.count < byteLimit else { throw URLError(.dataLengthExceedsMaximum) }
            if data.count.isMultiple(of: 4096) { try Task.checkCancellation() }
            data.append(byte)
        }
        try Task.checkCancellation()
        guard let result = titles(from: data) else { throw URLError(.cannotParseResponse) }
        try Task.checkCancellation()
        return result
    }

    static func titles(from data: Data) -> [String]? {
        // Reject DTDs before parsing, including internal entities. Restrict input to UTF-8.
        guard data.count <= byteLimit, !data.contains(0), let xml = String(data: data, encoding: .utf8),
              data.range(of: Data("<!DOCTYPE".utf8)) == nil,
              xml.range(of: #"^\x{FEFF}?<\?xml\s[^?>]*\bencoding\s*=\s*['"](?!utf-?8['"])"#,
                        options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        let parser = XMLParser(data: data)
        let reader = TitleReader()
        parser.delegate = reader
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        guard parser.parse(), parser.parserError == nil, !reader.titles.isEmpty else { return nil }
        return reader.titles
    }
}

private final class TitleReader: NSObject, XMLParserDelegate {
    var titles = [String]()
    private var path = [String]()
    private var titleDepth: Int?
    private var text = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String]) {
        guard path.count < 32 else { parser.abortParsing(); return }
        path.append(elementName)
        guard elementName == "title", titles.count < 50,
              ["", "http://www.w3.org/2005/Atom", "http://purl.org/rss/1.0/"].contains(namespaceURI ?? "")
        else { return }
        if path == ["rss", "channel", "item", "title"]
            || path == ["feed", "entry", "title"] || path == ["RDF", "item", "title"] {
            titleDepth = path.count
            text = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if titleDepth != nil { text += string }
    }

    func parser(_ parser: XMLParser, foundCDATA block: Data) {
        if titleDepth != nil { text += String(decoding: block, as: UTF8.self) }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?) {
        defer { path.removeLast() }
        guard titleDepth == path.count else { return }
        titleDepth = nil
        let title = text.replacingOccurrences(of: "</?[A-Za-z][^<>]*>", with: " ", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if !title.isEmpty { titles.append(String(title.prefix(256))) }
    }
}
