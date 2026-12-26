import SwiftUI
import ReplayKit

@main
struct ProyectorApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @State private var ip = wifiIP()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(spacing: 24) {
            Text("En el navegador de la tele abre:").font(.headline)
            Text(ip.map { "http://\($0):8080" } ?? "Sin wifi")
                .font(.title2.monospaced())
                .textSelection(.enabled)
            Text("Luego toca el botón y elige «Iniciar transmisión».")
                .multilineTextAlignment(.center)
            BroadcastButton().frame(width: 80, height: 80)
            Text("Para detener, toca el indicador rojo arriba en la pantalla.")
                .font(.footnote).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .onChange(of: phase) { _, _ in ip = wifiIP() }
    }
}

struct BroadcastButton: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let v = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 80, height: 80))
        // El instalador puede cambiar el identificador: se lee del paquete instalado.
        if let dir = Bundle.main.builtInPlugInsURL,
           let ext = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
               .first(where: { $0.pathExtension == "appex" }) {
            v.preferredExtension = Bundle(url: ext)?.bundleIdentifier
        }
        v.showsMicrophoneButton = false
        v.tintColor = .systemRed
        return v
    }
    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}

func wifiIP() -> String? {
    var list: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&list) == 0 else { return nil }
    defer { freeifaddrs(list) }
    var p = list
    while let i = p?.pointee {
        if let a = i.ifa_addr, a.pointee.sa_family == UInt8(AF_INET), String(cString: i.ifa_name) == "en0" {
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            getnameinfo(a, socklen_t(a.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            return String(cString: host)
        }
        p = i.ifa_next
    }
    return nil
}
