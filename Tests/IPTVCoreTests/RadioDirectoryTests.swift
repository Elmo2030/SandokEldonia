import Foundation
import Testing
@testable import IPTVCore

@Test func radioDirectoryQueryEscapesArabicAndFilters() throws {
    let url = try #require(RadioDirectory.searchURL(host: "de1.api.radio-browser.info", name: "إذاعة & قرآن", country: "LY", tag: "news", offset: 80))
    let q = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
    #expect(q.first(where: { $0.name == "name" })?.value == "إذاعة & قرآن")
    #expect(q.first(where: { $0.name == "countrycode" })?.value == "LY")
    #expect(q.first(where: { $0.name == "offset" })?.value == "80")
    #expect(url.scheme == "https")
}
@Test func radioDirectoryFiltersBrokenUnsafeAndDuplicateStations() throws {
    let data = Data("""
    [
      {"stationuuid":"a","name":"Station A","url":"https://example.com/a","url_resolved":"https://cdn.example.com/a","lastcheckok":1},
      {"stationuuid":"a","name":"duplicate","url":"https://example.com/a"},
      {"stationuuid":"b","name":"broken","url":"https://example.com/b","lastcheckok":0},
      {"stationuuid":"c","name":"local","url":"http://127.0.0.1/a"},
      {"stationuuid":"d","name":"file","url":"file:///tmp/a"},
      {"stationuuid":"e","name":"credential","url":"https://user:pass@example.com/r"},
      {"stationuuid":"g","name":"valid fallback","url":"http://radio.example.com/g","url_resolved":""}
    ]
    """.utf8)
    let stations = try RadioDirectory.decode(data)
    #expect(stations.map(\.id) == ["a", "g"])
    #expect(stations[0].streamURL?.host == "cdn.example.com")
}

@Test func cairoQuranIsIndependentHTTPSHLSStation() throws {
    let station = RadioDirectory.cairoQuran
    #expect(station.id == "sandok.cairo-quran")
    #expect(station.name == "إذاعة القرآن الكريم من القاهرة")
    let url = try #require(station.streamURL)
    #expect(url.scheme == "https")
    #expect(url.host == "service.webvideocore.net")
    #expect(url.pathExtension == "m3u8")
    #expect(url.user == nil && url.password == nil)
}
