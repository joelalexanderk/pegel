import SwiftUI

/// Kurze Anzeige bei Tastendruck, wie die von macOS: oben rechts unter der Menüleiste, 16 Stufen,
/// verschwindet nach 1,5 s. Nur die Deckkraft ändert sich, nichts gleitet.
enum Einblendung {
    final class Inhalt: ObservableObject {
        @Published var symbol = "sun.max"
        @Published var titel = ""
        @Published var wert = 0.0
        @Published var stumm = false
    }

    static let inhalt = Inhalt()
    private static var fenster: NSPanel?
    private static var runde = 0

    /// Fenster beim Start bauen: im Tasten-Abgriff darf nichts dauern, sonst schaltet macOS ihn ab.
    static func vorbereiten() { _ = fenster ?? bauen() }

    static func zeigen(symbol: String, titel: String, wert: Double, stumm: Bool = false) {
        DispatchQueue.main.async { anzeigen(symbol: symbol, titel: titel, wert: wert, stumm: stumm) }
    }

    private static func anzeigen(symbol: String, titel: String, wert: Double, stumm: Bool) {
        inhalt.symbol = symbol
        inhalt.titel = titel
        inhalt.wert = wert
        inhalt.stumm = stumm
        let f = fenster ?? bauen()
        if let s = NSScreen.main?.visibleFrame { f.setFrameTopLeftPoint(NSPoint(x: s.maxX - f.frame.width - 12, y: s.maxY - 10)) }
        f.alphaValue = 1
        f.orderFrontRegardless()
        runde += 1
        let diese = runde
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            guard diese == runde else { return }          // ein neuer Tastendruck hält sie offen
            NSAnimationContext.runAnimationGroup { $0.duration = 0.25; f.animator().alphaValue = 0 } completionHandler: {
                if diese == runde { f.orderOut(nil) }
            }
        }
    }

    private static func bauen() -> NSPanel {
        let wirt = NSHostingView(rootView: EinblendungAnsicht(inhalt: inhalt))
        wirt.frame.size = wirt.fittingSize
        let f = NSPanel(contentRect: wirt.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        f.contentView = wirt
        f.level = .statusBar
        f.isOpaque = false
        f.backgroundColor = .clear
        f.hasShadow = true
        f.ignoresMouseEvents = true
        f.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        fenster = f
        return f
    }
}

struct EinblendungAnsicht: View {
    @ObservedObject var inhalt: Einblendung.Inhalt

    var body: some View {
        let stufen = inhalt.stumm ? 0 : Int((inhalt.wert * 16).rounded())
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: inhalt.symbol).font(.system(size: 13, weight: .medium)).frame(width: 18)
                Text(inhalt.titel).font(Stil.schrift(13, true)).lineLimit(1)
                Spacer()
                Text(inhalt.stumm ? "Stumm" : prozent(inhalt.wert)).font(Stil.schrift(13)).monospacedDigit().foregroundStyle(Stil.grau)
            }
            .foregroundStyle(Stil.tinte)
            HStack(spacing: 2) {
                ForEach(0..<16, id: \.self) { i in
                    Rectangle().fill(i < stufen ? Stil.tinte : Stil.linie).frame(height: 6)
                }
            }
        }
        .padding(14)
        .frame(width: 260)
        .background(Stil.papier)
        .overlay(Rectangle().strokeBorder(Stil.linie))
        .accessibilityElement(children: .combine)
    }
}
