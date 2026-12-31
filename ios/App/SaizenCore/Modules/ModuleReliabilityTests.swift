import Foundation

// From this directory, run
// swiftc Module{Types,FetchSession,Store,LibraryClient,Reliability,Runtime,WebAPI,SubtitleHarvest,SubtitlePicker,ReliabilityTests}.swift Stream{Probe,Resolver}.swift -o /tmp/module-tests && /tmp/module-tests
@main
enum ModuleReliabilityTests {
  static func main() async throws {
    try await checkRuntime()
    try await checkStreamAnswers()
    checkPlaylists()

    let show = ShowLookup("Rescue Wings", query: "Yomigaeru Sora: Rescue Wings",
                          aliases: ["Rescue Wings", "よみがえる空"], expected: 3, format: "TV", id: 798)
    precondition(show.titles == ["Yomigaeru Sora: Rescue Wings", "Rescue Wings", "Yomigaeru Sora", "よみがえる空"])
    let wrong = [
      ["title": "Rescue Angel", "url": "pilot"],
      ["title": "Rescue Wings Special", "url": "special"],
      ["title": "Rescue Wings", "url": "movie", "format": "MOVIE"],
      ["title": "Rescue Wings", "url": "wrong", "anilistId": "123"]
    ]
    precondition(show.bestURL(wrong) == nil)
    precondition(show.bestURL(wrong + [["title":"Rescue Wings (Dub)", "url":"ok"]]) == "ok")
    precondition(show.bestURL([["title":"よみがえる空", "href":"native"]]) == "native")
    let second = ShowLookup("Example 2nd Season", query: nil, aliases: [], expected: nil, format: nil, id: 1)
    precondition(second.bestURL([["title":"Example", "url":"wrong"], ["title":"Example S02", "url":"ok"]]) == "ok")
    let localized = ShowLookup("The Orphans of Simitra", query: nil, aliases: [], expected: 52, format: "TV", id: 3424)
    let url = "https://animeunity.cv/anime/4570"
    precondition(localized.bestURL([["title":"Il lungo viaggio di Porfi", "url":url,
                                      "image":"https://img.animeunity.cv/anime/3424.jpg"]]) == url)
    precondition(show.incomplete([["number":1],["number":3],["number":3]]))
    precondition(!show.incomplete([["number":"1"],["number":2],["number":3]]))
    let custom = ModuleCatalogEntry(id:"extra", sourceName:"Example", scriptUrl:"https://example.org/a.js")
    let merged = ModuleLibraryClient.merge([[], [custom], [custom]])
    precondition(merged.first?.id == "extra" && merged.filter { $0.id == "extra" }.count == 1)
    precondition(ModuleLibraryClient.merge([]).count == 2)
    precondition(ModuleLibraryClient.merge([[custom]], backups: false).count == 1)

    let registry = """
    {"modules":[
      {"id":"slow","name":"Slow","category":"anime"},{"id":"animegg","name":"AnimeGG","category":"anime"},
      {"id":"gone","name":"Gone","category":"anime"},{"id":"book","name":"Book","category":"mangas"},
      {"id":"peer","name":"Peer","category":"anime"},{"id":"plain","name":"Plain","category":"anime"},
      {"id":"new","name":"New","category":"anime"},{"id":"mix-shirox","name":"Mix","category":"anime"},
      {"id":"mix","name":"Mix","category":"movies/shows/anime"},{"id":"old","name":"Old","category":"anime"},
      {"id":"late","name":"Late","category":"anime/hentai"},{"id":"swarm","name":"Torrent Swarm","category":"anime"}]}
    """
    func manifest(_ id: String, _ type: String = "anime", _ stream: String = "HLS", _ scheme: String = "https", async: Bool = true) -> String {
      "\"\(id)\":{\"sourceName\":\"\(id)\",\"type\":\"\(type)\",\"streamType\":\"\(stream)\",\"language\":\"English\",\"scriptUrl\":\"\(scheme)://example.org/\(id).js\",\"asyncJS\":\(async)}"
    }
    let manifests = "{\"modules\":{" + [
      manifest("slow"), manifest("animegg", "anime", "mp4"), manifest("gone"), manifest("book", "mangas", "mangas"),
      manifest("peer", "anime", "Torrent"), manifest("plain", "anime", "HLS", "http"), manifest("mix-shirox"),
      manifest("mix", "shows/movies"), manifest("old", async: false), manifest("late"), manifest("swarm")
    ].joined(separator: ",") + "}}"
    let checks = #"{"modules":{"slow":{"status":"unknown"},"animegg":{"status":"working"},"gone":{"status":"broken"},"mix":{"status":"working"}}}"#
    func library(_ checks: String) -> [ModuleCatalogEntry] {
      try! ModuleLibraryClient.libraryEntries(registry: Data(registry.utf8), manifests: Data(manifests.utf8), checks: Data(checks.utf8))
    }
    precondition(library(checks).filter(\.isNsfw).map(\.id) == ["late"], "Adult sources stay in Adult")
    let entries = library(checks).filter { !$0.isNsfw }
    precondition(entries.map(\.id) == ["backup-animegg", "mix", "slow"])
    precondition(entries.map(\.health) == ["working", "working", "unchecked"])
    precondition(entries.allSatisfy { $0.type == "anime" && $0.status == "active" && $0.nsfw == false && $0.language == "English" })
    precondition(entries[0].streamType == "MP4" && entries[0].scriptUrl.hasSuffix("/animegg.js"))
    precondition(library("").filter { !$0.isNsfw }.map(\.id) == ["slow", "backup-animegg", "gone", "mix"])
    let legacy = "https://raw.githubusercontent.com/Surajsm60720/saizen-modules/main/"
    for file in ["index.json", "hstream.js", "haho.js", "hentaimama.js", "hentaihaven.js"] {
      let url = URL(string: legacy + file)!
      let migrated = ModuleLibraryClient.publicURL(for: url)
      precondition(migrated.absoluteString == "https://saizen.vercel.app/modules/" + file)
      precondition(ModuleLibraryClient.publicURL(for: migrated) == migrated)
    }
    for raw in [legacy + "other.js", legacy + "hstream.js?ref=other", "https://example.org/hstream.js"] {
      let url = URL(string: raw)!
      precondition(ModuleLibraryClient.publicURL(for: url) == url)
    }
    let name = "saizen.test." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let health = ModuleHealth(defaults: defaults)
    for _ in 0..<22 { health.record("a", "empty") }
    health.record("a", "ready", incomplete: true, height: 720)
    health.record("b", "ready")
    precondition(health.score("b") > health.score("a"))
    let latest = ModuleHealth(defaults: defaults).snapshot("a")
    precondition(latest?["attempts"] as? Int == 20 && latest?["successes"] as? Int == 1)
    precondition(latest?["incomplete"] as? Bool == true && latest?["height"] as? Int == 720)
    health.clear("a")
    precondition(health.snapshot("a") == nil)
    print("Module checks passed")
  }

  /// Scripts get the web basics they expect, and a scan that is stopped ends at once.
  static func checkRuntime() async throws {
    let source = """
    function searchResults(q) {
      if (q === 'hang') return new Promise(function() {});
      var u = new URL('../b?x=1&y=a%20b#z', 'https://Example.org/c/d/e');
      var changed = new URL('https://a.b/?q=1'); changed.searchParams.set('q', '2 3');
      var moved = new URL('https://a.b/?q=1'); moved.search = 'r=2'; moved.pathname = '/c';
      if (moved.href !== 'https://a.b/c?r=2' || moved.searchParams.get('r') !== '2') throw new Error('search ' + moved.href);
      moved.href = 'https://d.e/f'; if (moved.href !== 'https://d.e/f') throw new Error('href ' + moved.href);
      var made = [atob('aGk='), atob('aGk'), btoa('hi'), u.href, u.origin, u.searchParams.get('y'), changed.href,
        new TextDecoder().decode(new TextEncoder().encode('é語')), String(crypto.getRandomValues(new Uint8Array(4)).length),
        new URLSearchParams({ a: '1', b: 'c d' }).toString()];
      return made.map(function(t) { return { title: t, url: 'https://example.org/' }; });
    }
    """
    let session = try ModuleResolveSession(moduleId: "test", scriptSource: source, baseURL: nil)
    let made = try await session.searchResults("web").map { $0["title"] as? String ?? "" }
    precondition(made == ["hi", "hi", "aGk=", "https://example.org/c/b?x=1&y=a%20b#z", "https://example.org", "a b",
                          "https://a.b/?q=2%203", "é語", "4", "a=1&b=c%20d"], "\(made)")
    let start = Date()
    let stuck = Task { try await session.searchResults("hang") }
    try await Task.sleep(for: .milliseconds(100))
    stuck.cancel()
    _ = await stuck.result
    precondition(Date().timeIntervalSince(start) < 2)
  }

  /// Every way library scripts answer with a video.
  static func checkStreamAnswers() async throws {
    let answers: [(String, [String], [String])] = [
      ("'https://a.b/v.m3u8'", ["https://a.b/v.m3u8"], [""]),
      ("JSON.stringify({stream:'https://a.b/v.m3u8',subtitles:null})", ["https://a.b/v.m3u8"], [""]),
      ("JSON.stringify({streams:['1080p','https://a.b/h.mp4','480p','https://a.b/l.mp4']})", ["https://a.b/h.mp4", "https://a.b/l.mp4"], ["1080p", "480p"]),
      ("({streams:[{title:'x',streamUrl:'https://a.b/v.mp4'}]})", ["https://a.b/v.mp4"], ["x"]),
      ("JSON.stringify({streams:[{title:'x',streamUrl:'https://files.catbox.moe/avolvc.mp4'}]})", [], []),
      ("JSON.stringify({streams:[]})", [], [])
    ]
    for (answer, urls, titles) in answers {
      let session = try ModuleResolveSession(moduleId: "t", scriptSource: "async function extractStreamUrl(u) { return \(answer); }", baseURL: nil)
      let found = try await session.extractStreamUrl("e")
      precondition(found.map(\.url.absoluteString) == urls && found.map { $0.title ?? "" } == titles, answer)
    }
    // Scripts leave memory when a scan ends, even one whose promise never settles.
    weak var left: ModuleResolveSession?
    do {
      let session = try ModuleResolveSession(moduleId: "t", scriptSource: "function searchResults() { return new Promise(function() {}); }", baseURL: nil)
      left = session
      let stuck = Task { try await session.searchResults("q") }
      try await Task.sleep(for: .milliseconds(50))
      stuck.cancel()
      _ = await stuck.result
    }
    try await Task.sleep(for: .milliseconds(100))
    precondition(left == nil)
  }

  static func checkPlaylists() {
    let base = URL(string: "https://example.org/show/master.m3u8?token=1")!
    let master = StreamProbe.parse("#EXTM3U\r\n#EXT-X-STREAM-INF:BANDWIDTH=1,RESOLUTION=1280x720,CODECS=\"a\"\r\nlow.m3u8\r\n#EXT-X-STREAM-INF:RESOLUTION=1920x1080\r\nhttps://cdn.example/high.m3u8\r\n", base: base)
    precondition(master?.height == 1080 && master?.firstSegment == nil)
    precondition(master?.variants.map(\.absoluteString) == ["https://example.org/show/low.m3u8", "https://cdn.example/high.m3u8"])
    let media = StreamProbe.parse("#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI=\"k\"\n#EXTINF:4,\n#EXT-X-BYTERANGE:10@0\n/seg-1.ts\n#EXTINF:4,\nseg-2.ts", base: base)
    precondition(media?.firstSegment?.absoluteString == "https://example.org/seg-1.ts" && media?.variants.isEmpty == true)
    precondition(StreamProbe.parse("#EXTM3U\n#EXT-X-ENDLIST", base: base) == nil)
    precondition(StreamProbe.parse("<html>", base: base) == nil)
    precondition(StreamProbe.looksLikeVideo(Data([0, 0, 0, 32]) + Data("ftypisom0000".utf8)))
    precondition(!StreamProbe.looksLikeVideo(Data("<!doctype html><html>".utf8)))
    precondition(!StreamProbe.looksLikeVideo(Data("{\"error\":\"expired\"}".utf8)))
    precondition(!StreamProbe.looksLikeVideo(Data()))
  }
}
