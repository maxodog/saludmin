import Foundation
import Network

/// Servidor HTTP mínimo: página, video MJPEG y cuadro suelto (modo compatible).
final class Server {
    private let queue = DispatchQueue(label: "proyector.server")
    private var listener: NWListener?
    private var viewers: [ObjectIdentifier: (conn: NWConnection, busy: Bool)] = [:]
    private var last: Data?
    private var timer: DispatchSourceTimer?

    func start() throws {
        let l = try NWListener(using: .tcp, on: 8080)
        l.newConnectionHandler = { [weak self] c in self?.accept(c) }
        l.start(queue: queue)
        listener = l
        // Reenvía el último cuadro cuando la pantalla está quieta.
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 1, repeating: 1)
        t.setEventHandler { [weak self] in
            guard let self, let f = self.last else { return }
            self.broadcast(f)
        }
        t.resume()
        timer = t
    }

    func stop() {
        queue.sync {
            timer?.cancel()
            listener?.cancel()
            viewers.values.forEach { $0.conn.cancel() }
            viewers.removeAll()
        }
    }

    func publish(_ jpeg: Data) {
        queue.async {
            self.last = jpeg
            self.broadcast(jpeg)
        }
    }

    private func broadcast(_ jpeg: Data) {
        var part = Data("--f\r\nContent-Type: image/jpeg\r\nContent-Length: \(jpeg.count)\r\n\r\n".utf8)
        part.append(jpeg)
        part.append(Data("\r\n".utf8))
        // Si la tele va atrasada, se salta el cuadro para no acumular memoria.
        for (id, v) in viewers where !v.busy {
            viewers[id]?.busy = true
            v.conn.send(content: part, completion: .contentProcessed { [weak self] error in
                if error != nil {
                    v.conn.cancel()
                    self?.viewers[id] = nil
                } else {
                    self?.viewers[id]?.busy = false
                }
            })
        }
    }

    private func accept(_ c: NWConnection) {
        c.start(queue: queue)
        c.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, _, _ in
            guard let self, let data, let req = String(data: data, encoding: .utf8) else { c.cancel(); return }
            let path = req.split(separator: " ").dropFirst().first.map(String.init) ?? "/"
            if path.hasPrefix("/video") {
                let head = "HTTP/1.1 200 OK\r\nContent-Type: multipart/x-mixed-replace; boundary=f\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
                c.send(content: Data(head.utf8), completion: .contentProcessed { _ in })
                self.viewers[ObjectIdentifier(c)] = (c, false)
                if let f = self.last { self.broadcast(f) }
            } else if path.hasPrefix("/cuadro") {
                if let f = self.last { self.reply(c, "200 OK", "image/jpeg", f) }
                else { self.reply(c, "503 Service Unavailable", "text/plain", Data()) }
            } else if path.hasPrefix("/compatible") {
                self.reply(c, "200 OK", "text/html; charset=utf-8", Data(Self.page(compatible: true).utf8))
            } else {
                self.reply(c, "200 OK", "text/html; charset=utf-8", Data(Self.page(compatible: false).utf8))
            }
        }
    }

    private func reply(_ c: NWConnection, _ status: String, _ type: String, _ body: Data) {
        var out = Data("HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n".utf8)
        out.append(body)
        c.send(content: out, completion: .contentProcessed { _ in c.cancel() })
    }

    private static func page(compatible: Bool) -> String {
        let style = "<meta charset=utf-8><style>body{margin:0;background:#000}img{width:100vw;height:100vh;object-fit:contain}a{position:fixed;bottom:8px;right:8px;color:#888;font:18px sans-serif}</style>"
        if !compatible {
            return style + "<img src=/video><a href=/compatible>¿No se ve? Modo compatible</a>"
        }
        return style + """
        <img id=i><script>
        var i=document.getElementById('i');
        function next(){var n=new Image();
        n.onload=function(){i.src=n.src;setTimeout(next,30)};
        n.onerror=function(){setTimeout(next,500)};
        n.src='/cuadro?'+new Date().getTime()}
        next();
        </script>
        """
    }
}
