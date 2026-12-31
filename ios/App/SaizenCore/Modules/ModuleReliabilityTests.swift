import Foundation

// From this directory, run
// swiftc Module{Types,FetchSession,Store,LibraryClient,Reliability,ReliabilityTests}.swift -o /tmp/module-tests && /tmp/module-tests
@main
enum ModuleReliabilityTests {
  static func main() {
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
    precondition(ModuleLibraryClient.merge([]).count >= 3)
    precondition(ModuleLibraryClient.merge([[custom]], backups: false).count == 1)

    let registry = """
    {"modules":[
      {"id":"slow","name":"Slow","category":"anime"},{"id":"animegg","name":"AnimeGG","category":"anime"},
      {"id":"gone","name":"Gone","category":"anime"},{"id":"book","name":"Book","category":"mangas"},
      {"id":"peer","name":"Peer","category":"anime"},{"id":"plain","name":"Plain","category":"anime"},
      {"id":"new","name":"New","category":"anime"},{"id":"mix-shirox","name":"Mix","category":"anime"},
      {"id":"mix","name":"Mix","category":"movies/shows/anime"},{"id":"old","name":"Old","category":"anime"}]}
    """
    func manifest(_ id: String, _ type: String = "anime", _ stream: String = "HLS", _ scheme: String = "https", async: Bool = true) -> String {
      "\"\(id)\":{\"sourceName\":\"\(id)\",\"type\":\"\(type)\",\"streamType\":\"\(stream)\",\"language\":\"English\",\"scriptUrl\":\"\(scheme)://example.org/\(id).js\",\"asyncJS\":\(async)}"
    }
    let manifests = "{\"modules\":{" + [
      manifest("slow"), manifest("animegg", "anime", "mp4"), manifest("gone"), manifest("book", "mangas", "mangas"),
      manifest("peer", "anime", "Torrent"), manifest("plain", "anime", "HLS", "http"), manifest("mix-shirox"),
      manifest("mix", "shows/movies"), manifest("old", async: false)
    ].joined(separator: ",") + "}}"
    let checks = #"{"modules":{"slow":{"status":"unknown"},"animegg":{"status":"working"},"gone":{"status":"broken"},"mix":{"status":"working"}}}"#
    func library(_ checks: String) -> [ModuleCatalogEntry] {
      try! ModuleLibraryClient.libraryEntries(registry: Data(registry.utf8), manifests: Data(manifests.utf8), checks: Data(checks.utf8))
    }
    let entries = library(checks)
    precondition(entries.map(\.id) == ["backup-animegg", "mix", "slow"])
    precondition(entries.map(\.health) == ["working", "working", "unchecked"])
    precondition(entries.allSatisfy { $0.type == "anime" && $0.status == "active" && $0.nsfw == false && $0.language == "English" })
    precondition(entries[0].streamType == "MP4" && entries[0].scriptUrl.hasSuffix("/animegg.js"))
    precondition(library("").map(\.id) == ["slow", "backup-animegg", "gone", "mix"])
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
}
