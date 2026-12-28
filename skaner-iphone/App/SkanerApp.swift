import SwiftUI
import AVFoundation
import Network

@main
struct SkanerApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @AppStorage("host") private var host = ""
    @AppStorage("pin") private var pin = ""
    @State private var status = "Nakieruj kamerę na kod kreskowy"
    @State private var showSettings = false
    @State private var lastCode = ""
    @State private var lastSeen = Date.distantPast
    @State private var player: AVAudioPlayer?

    var body: some View {
        ZStack {
            Scanner(onCode: handle).ignoresSafeArea()
            VStack {
                HStack {
                    Text(status).foregroundColor(.white)
                    Spacer()
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape.fill").font(.title).foregroundColor(.green)
                    }
                }
                .padding()
                .background(.black.opacity(0.6))
                Spacer()
            }
        }
        .sheet(isPresented: $showSettings) {
            NavigationStack {
                Form {
                    TextField("IP komputera, np. 192.168.1.20", text: $host)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("PIN z programu na PC", text: $pin)
                        .keyboardType(.numberPad)
                }
                .navigationTitle("Ustawienia")
                .toolbar { Button("Gotowe") { showSettings = false } }
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
            if let url = Bundle.main.url(forResource: "beep", withExtension: "mp3") {
                player = try? AVAudioPlayer(contentsOf: url)
                player?.prepareToPlay()
            }
            if host.isEmpty { showSettings = true }
        }
    }

    // Ten sam kod jest wysyłany ponownie dopiero po zniknięciu z kadru na 1,5 s
    func handle(_ code: String) {
        if showSettings { return }
        let now = Date()
        let repeated = code == lastCode && now.timeIntervalSince(lastSeen) < 1.5
        lastCode = code
        lastSeen = now
        if repeated { return }
        player?.currentTime = 0
        player?.play()
        send(code)
    }

    func send(_ code: String) {
        status = "Wysyłam \(code)…"
        let conn = NWConnection(host: NWEndpoint.Host(host.trimmingCharacters(in: .whitespaces)),
                                port: 8765, using: .tcp)
        var done = false
        func finish(_ text: String) {
            if done { return }
            done = true
            status = text
            conn.cancel()
        }
        conn.stateUpdateHandler = { state in
            switch state {
            case .ready:
                conn.send(content: Data("\(pin)\t\(code)\n".utf8), completion: .contentProcessed { _ in })
                conn.receive(minimumIncompleteLength: 2, maximumLength: 16) { data, _, _, _ in
                    let ok = data.map { String(decoding: $0, as: UTF8.self) } == "OK"
                    finish(ok ? "Wysłano: \(code)" : "BŁĄD: sprawdź PIN (\(code))")
                }
            case .failed:
                finish("BŁĄD połączenia, NIE wysłano: \(code)")
            default: break
            }
        }
        conn.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            finish("Brak odpowiedzi z PC, sprawdź kod: \(code)")
        }
    }
}
