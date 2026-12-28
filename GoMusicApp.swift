import SwiftUI
import UIKit

@main
struct GoMusicApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct APIResponse: Decodable {
    struct Playlist: Decodable {
        let name: String?
        let songs: [String]?
        let songsCount: Int?
        enum CodingKeys: String, CodingKey {
            case name, songs
            case songsCount = "songs_count"
        }
    }
    let msg: String?
    let data: Playlist?

    enum CodingKeys: String, CodingKey { case msg, data }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        msg = try? c.decode(String.self, forKey: .msg)
        data = try? c.decode(Playlist.self, forKey: .data)
    }
}

struct APIError: LocalizedError {
    let errorDescription: String?
}

func fetchPlaylist(server: String, link: String, format: String) async throws -> APIResponse.Playlist {
    let base = server.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
    guard var parts = URLComponents(string: base + "/songlist") else {
        throw APIError(errorDescription: "آدرس سرور درست نیست.")
    }
    parts.queryItems = [URLQueryItem(name: "format", value: format)]
    guard let url = parts.url else {
        throw APIError(errorDescription: "آدرس سرور درست نیست.")
    }

    var allowed = CharacterSet.alphanumerics
    allowed.insert(charactersIn: "-._~")
    let encoded = link.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""

    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.timeoutInterval = 60
    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    request.httpBody = Data("url=\(encoded)".utf8)

    let (data, response) = try await URLSession.shared.data(for: request)
    let result = try? JSONDecoder().decode(APIResponse.self, from: data)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0

    guard status == 200, let playlist = result?.data, playlist.songs?.isEmpty == false else {
        throw APIError(errorDescription: result?.msg ?? "دریافت پلی‌لیست ناموفق بود (\(status)).")
    }
    return playlist
}

struct ContentView: View {
    @AppStorage("server") private var server = "https://music.unmeta.cn"
    @State private var link = ""
    @State private var format = "song-singer"
    @State private var text = ""
    @State private var title = ""
    @State private var message = ""
    @State private var loading = false

    var body: some View {
        NavigationStack {
            Form {
                Section("لینک پلی‌لیست") {
                    TextField("https://...", text: $link)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Picker("قالب", selection: $format) {
                        Text("آهنگ - خواننده").tag("song-singer")
                        Text("خواننده - آهنگ").tag("singer-song")
                        Text("فقط آهنگ").tag("song")
                    }
                    Button(loading ? "در حال دریافت..." : "دریافت آهنگ‌ها") {
                        Task { await load() }
                    }
                    .disabled(loading || link.isEmpty)
                }

                if !message.isEmpty {
                    Text(message).foregroundStyle(.secondary)
                }

                if !text.isEmpty {
                    Section(title) {
                        TextEditor(text: $text).frame(minHeight: 240)
                        Button("کپی") { UIPasteboard.general.string = text }
                        ShareLink("اشتراک‌گذاری", item: text)
                        Link("باز کردن TuneMyMusic",
                             destination: URL(string: "https://www.tunemymusic.com/transfer")!)
                    }
                }

                Section("سرور") {
                    TextField("آدرس سرور", text: $server)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle("GoMusic")
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    @MainActor
    private func load() async {
        loading = true
        message = ""
        text = ""
        defer { loading = false }
        do {
            let playlist = try await fetchPlaylist(server: server, link: link, format: format)
            let songs = playlist.songs ?? []
            title = playlist.name ?? "نتیجه"
            text = songs.joined(separator: "\n")
            if let total = playlist.songsCount, total > songs.count {
                message = "فقط \(songs.count) از \(total) آهنگ دریافت شد."
            } else {
                message = "\(songs.count) آهنگ دریافت شد."
            }
        } catch {
            message = error.localizedDescription
        }
    }
}
