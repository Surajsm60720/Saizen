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
    let catalog = ModuleLibraryClient.privateCatalog
    for file in ["index.json", "hstream.js", "haho.js", "hentaimama.js", "hentaihaven.js"] {
      let url = catalog.deletingLastPathComponent().appendingPathComponent(file)
      let endpoint = ModuleLibraryClient.privateEndpoint(for: url)
      precondition(endpoint?.host == "api.github.com")
      precondition(endpoint?.path == "/repos/Surajsm60720/saizen-modules/contents/\(file)")
    }
    for url in [
      "https://raw.githubusercontent.com/another/saizen-modules/main/hstream.js",
      "https://raw.githubusercontent.com/Surajsm60720/saizen-modules/main/other.js",
      "https://raw.githubusercontent.com/Surajsm60720/saizen-modules/main/hstream.js?ref=other"
    ] {
      precondition(ModuleLibraryClient.privateEndpoint(for: URL(string: url)!) == nil)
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
