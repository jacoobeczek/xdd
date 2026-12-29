import SwiftUI
import AVFoundation
import Network

@main
struct SkanerApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct Item: Codable, Identifiable {
    var id = UUID()
    let code: String
    var date = Date()
    var sent = false
}

struct ContentView: View {
    @AppStorage("history") private var historyData = Data()
    @State private var history: [Item] = []
    @State private var showHistory = false
    @State private var resending = false
    @AppStorage("multi") private var multi = false
    @State private var askQty = false
    @State private var pending = ""
    @State private var qty = ""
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
                    Button { showHistory = true } label: {
                        Image(systemName: "list.bullet").font(.title).foregroundColor(.green)
                    }
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape.fill").font(.title).foregroundColor(.green)
                    }
                }
                .padding()
                .background(.black.opacity(0.6))
                Spacer()
                HStack {
                    Button { multi.toggle() } label: {
                        VStack(spacing: 2) {
                            Image(systemName: "square.stack.3d.up.fill").font(.title)
                            Text(multi ? "Wiele: TAK" : "Wiele: NIE").font(.caption2)
                        }
                        .foregroundColor(multi ? .yellow : .white)
                        .frame(width: 80, height: 70)
                        .background(.black.opacity(0.6))
                        .cornerRadius(16)
                    }
                    Spacer()
                }
                .padding(.leading)
                .padding(.bottom, 30)
            }
        }
        .alert("Ile sztuk?", isPresented: $askQty) {
            TextField("1-99", text: $qty).keyboardType(.numberPad)
            Button("Wyślij") { sendMany() }
            Button("Anuluj", role: .cancel) { status = "Anulowano" }
        } message: {
            Text(pending)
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
        .sheet(isPresented: $showHistory) {
            NavigationStack {
                List {
                    Text(status).font(.footnote)
                    Button("Wyślij wszystkie niewysłane") {
                        resend(history.filter { !$0.sent }.reversed())
                    }
                    .disabled(resending || !history.contains { !$0.sent })
                    ForEach(history) { item in
                        Button { resend([item]) } label: {
                            HStack {
                                Image(systemName: item.sent ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                    .foregroundColor(item.sent ? .green : .red)
                                Text(item.code)
                                Spacer()
                                Text(item.date, style: .time).foregroundColor(.secondary)
                            }
                        }
                        .disabled(resending)
                    }
                }
                .navigationTitle("Historia")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Usuń wysłane") { history.removeAll { $0.sent }; save() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Gotowe") { showHistory = false }
                    }
                }
            }
        }
        .onAppear {
            history = (try? JSONDecoder().decode([Item].self, from: historyData)) ?? []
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
        if showSettings || showHistory || askQty || resending {
            // kod nadal w kadrze: nie pytaj o niego od razu po zamknięciu okna
            if code == lastCode { lastSeen = Date() }
            return
        }
        let now = Date()
        let repeated = code == lastCode && now.timeIntervalSince(lastSeen) < 1.5
        lastCode = code
        lastSeen = now
        if repeated { return }
        player?.currentTime = 0
        player?.play()
        if multi {
            pending = code
            qty = ""
            askQty = true
            return
        }
        let item = Item(code: code)
        history.insert(item, at: 0)
        // Limit 500 wpisów: najpierw usuwane są najstarsze wysłane
        if history.count > 500 {
            history.remove(at: history.lastIndex { $0.sent } ?? history.count - 1)
        }
        save()
        send(item)
    }

    func sendMany() {
        guard let n = Int(qty), (1...99).contains(n) else {
            status = "Podaj liczbę od 1 do 99, zeskanuj ponownie"
            return
        }
        let items = (0..<n).map { _ in Item(code: pending) }
        history.insert(contentsOf: items, at: 0)
        if history.count > 500 { history.removeLast(history.count - 500) }
        save()
        resend(items)
    }

    func save() {
        historyData = (try? JSONEncoder().encode(history)) ?? Data()
    }

    // Po kolei; przerywa przy pierwszym błędzie
    func resend(_ items: [Item]) {
        guard let first = items.first else { resending = false; return }
        resending = true
        send(first) { ok in
            if ok {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { resend(Array(items.dropFirst())) }
            } else {
                resending = false
            }
        }
    }

    func send(_ item: Item, then: @escaping (Bool) -> Void = { _ in }) {
        let code = item.code
        status = "Wysyłam \(code)…"
        let conn = NWConnection(host: NWEndpoint.Host(host.trimmingCharacters(in: .whitespaces)),
                                port: 8765, using: .tcp)
        var done = false
        func finish(_ text: String, ok: Bool = false) {
            if done { return }
            done = true
            if ok, let i = history.firstIndex(where: { $0.id == item.id }) {
                history[i].sent = true
                save()
            }
            defer { then(ok) }
            status = text
            conn.cancel()
        }
        conn.stateUpdateHandler = { state in
            switch state {
            case .ready:
                conn.send(content: Data("\(pin)\t\(code)\n".utf8), completion: .contentProcessed { _ in })
                conn.receive(minimumIncompleteLength: 2, maximumLength: 16) { data, _, _, _ in
                    let ok = data.map { String(decoding: $0, as: UTF8.self) } == "OK"
                    finish(ok ? "Wysłano: \(code)" : "BŁĄD: sprawdź PIN (\(code))", ok: ok)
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
