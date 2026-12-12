import Foundation

// Exercise URLSession's streaming path entirely in memory.
private final class FeedFixture: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        let path = url.lastPathComponent
        let limit = SplitFlapMessageFeedLoader.byteLimit
        let headers = path == "large" ? ["Content-Length": "\(limit + 1)"] : [:]
        let response = HTTPURLResponse(
            url: url, statusCode: path == "error" ? 503 : 200,
            httpVersion: "HTTP/1.1", headerFields: headers
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        switch path {
        case "chunked":
            client?.urlProtocol(self, didLoad: Data(repeating: 32, count: limit))
            client?.urlProtocol(self, didLoad: Data([32]))
        case "malformed":
            client?.urlProtocol(self, didLoad: Data("invalid JSON".utf8))
        case "empty":
            client?.urlProtocol(self, didLoad: Data(#"{"messages":["  "]}"#.utf8))
        default:
            client?.urlProtocol(self, didLoad: Data(#"[{"q":"Hello","a":"World"}]"#.utf8))
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@main
private enum ContentTests {
    static func main() async throws {
        testLayout()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FeedFixture.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        try await testFeeds(session: session)
        await testFallbackAndCancellation(session: session)
    }

    private static func testLayout() {
        let mixed = SplitFlapRandomAlphabet.mixedWorld.characters
        precondition(Set(mixed).count == mixed.count)
        for alphabet in SplitFlapRandomAlphabet.allCases {
            precondition(Set(alphabet.characters).isSubset(of: Set(mixed)))
            let board = SplitFlapContentProvider(configuration: .init(displayMode: .random, randomAlphabet: alphabet))
            let targets = board.nextTargets(rows: 24, cols: 68)
            precondition(targets.count == 24 && targets.allSatisfy { $0.count == 68 })
            precondition(Set(targets.joined()).isSubset(of: Set(alphabet.characters)))
        }
        for character in ["A", "Ç", "Ж", "Ω", "ش"] {
            precondition(mixed.contains(SplitFlapCharacter(character)))
        }

        let provider = SplitFlapContentProvider(configuration: .init(messageText: "abc👩🏾‍🚀dé\ngh"))
        func page() -> String {
            provider.nextTargets(rows: 3, cols: 5).joined()
                .filter { $0 != .space }.map(\.displayString).joined()
        }
        precondition(page() == "ABC")
        precondition(page() == "👩🏾‍🚀Dé")
        precondition(page() == "GH")

        var settings = SplitFlapConfiguration(messageSource: .customURL, messageText: "manual")
        settings.fetchedMessageText = "old messages"
        settings.customMessageURL = "https://example.invalid/new"
        precondition(settings.messages == ["manual"])
        settings.fetchedMessageText = "new messages"
        settings.messageSource = .quoteFeed
        precondition(settings.messages == ["manual"])
        settings.messageSource = .customURL
        settings.customMessageURL = "file:///tmp/private"
        precondition(SplitFlapMessageFeedLoader.feedURL(for: settings) == nil)
    }

    private static func testFeeds(session: URLSession) async throws {
        typealias Feed = SplitFlapMessageFeedLoader
        let base = URL(string: "https://example.invalid/")!
        let failures: [String: Feed.FeedError] = [
            "large": .oversized, "chunked": .oversized, "error": .server(503),
            "empty": .malformed, "malformed": .malformed
        ]
        for (path, expected) in failures {
            do {
                _ = try await Feed.fetch(base.appendingPathComponent(path), session: session)
                preconditionFailure("Accepted invalid feed \(path)")
            } catch let error as Feed.FeedError {
                precondition(error == expected)
            }
        }
        let messages = try await Feed.fetch(base.appendingPathComponent("valid"), session: session)
        precondition(messages == ["Hello - World"])
    }

    @MainActor
    private static func testFallbackAndCancellation(session: URLSession) async {
        var displayed: [[String]] = []
        var writes: [URL] = []
        var status = ""
        let loader = SplitFlapMessageFeedLoader(
            session: session,
            readCache: { $0.lastPathComponent == "error" ? "cached" : "" },
            writeCache: { _, url in writes.append(url) }
        )
        func load(_ path: String) -> Task<Void, Never> {
            let settings = SplitFlapConfiguration(
                messageSource: .customURL, customMessageURL: "https://example.invalid/\(path)"
            )
            return loader.load(configuration: settings, status: { status = $0 }, completion: { displayed.append($0) })!
        }

        let obsolete = load("obsolete")
        let failed = load("error")
        precondition(displayed == [["cached"]])
        await obsolete.value
        await failed.value
        precondition(status.contains("503") && status.contains("cached"))
        precondition(displayed == [["cached"]] && writes.isEmpty)
        await load("valid").value
        precondition(writes.map(\.lastPathComponent) == ["valid"])
        precondition(displayed.count == 2 && displayed.last == ["Hello - World"])
    }
}
