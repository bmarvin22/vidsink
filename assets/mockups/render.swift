// render.swift — snapshot an HTML file to PNG using WKWebView.
// usage: swift render.swift <input.html> <output.png> [width] [height]
import Cocoa
import WebKit

let args = CommandLine.arguments
guard args.count >= 3 else {
    FileHandle.standardError.write("usage: render.swift <in.html> <out.png> [w] [h]\n".data(using: .utf8)!)
    exit(2)
}
let inputURL = URL(fileURLWithPath: args[1])
let outputURL = URL(fileURLWithPath: args[2])
let width = args.count > 3 ? (Double(args[3]) ?? 1600) : 1600
let height = args.count > 4 ? (Double(args[4]) ?? 1000) : 1000
let scale = 2.0

final class Shooter: NSObject, WKNavigationDelegate {
    let web: WKWebView
    let out: URL
    let size: CGSize

    init(web: WKWebView, out: URL, size: CGSize) {
        self.web = web; self.out = out; self.size = size
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.snap() }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        FileHandle.standardError.write("load failed: \(error)\n".data(using: .utf8)!)
        exit(1)
    }

    func snap() {
        let cfg = WKSnapshotConfiguration()
        cfg.rect = CGRect(origin: .zero, size: size)
        cfg.snapshotWidth = NSNumber(value: size.width * scale)
        cfg.afterScreenUpdates = true
        web.takeSnapshot(with: cfg) { image, error in
            guard let image,
                  let tiff = image.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff),
                  let png = rep.representation(using: .png, properties: [:]) else {
                FileHandle.standardError.write("snapshot failed: \(String(describing: error))\n".data(using: .utf8)!)
                exit(1)
            }
            do {
                try png.write(to: self.out)
                print("wrote \(self.out.path) (\(Int(image.size.width))x\(Int(image.size.height)) @\(Int(scale))x)")
                exit(0)
            } catch {
                FileHandle.standardError.write("write failed: \(error)\n".data(using: .utf8)!)
                exit(1)
            }
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)

let frame = CGRect(x: 0, y: 0, width: width, height: height)
let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
window.alphaValue = 0.0
window.orderFrontRegardless()

let web = WKWebView(frame: frame)
web.setValue(false, forKey: "drawsBackground")
window.contentView = web
window.makeKeyAndOrderFront(nil)

let shooter = Shooter(web: web, out: outputURL, size: CGSize(width: width, height: height))
web.navigationDelegate = shooter
web.loadFileURL(inputURL, allowingReadAccessTo: inputURL.deletingLastPathComponent())

app.run()
