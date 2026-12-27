import SwiftUI

/// Drehknopf aus Blender (Modell3D/knopf.py): hell in Tinte, dunkel in Papier. Drehen, scrollen oder auf die Skala klicken.
/// Der Körper ist ein Bild, Strich und Skala zeichnet SwiftUI. Orange nur beim Drehen.
struct Knopf: View {
    let wert: Double
    let titel: String
    var leise = false
    let setzen: (Double) -> Void
    @Environment(\.colorScheme) private var schema
    @State private var zieht = false
    @State private var letzter: Double?

    static let kante = 100.0, radius = 34.0
    private static let striche = 20

    var body: some View {
        let winkel = Drehung.winkel(wert)
        ZStack {
            if let bild = KnopfBilder.bild(dunkel: schema == .dark, Drehung.bild(winkel)) {
                Image(decorative: bild, scale: 2).interpolation(.high)
            }
            ForEach(0...Self.striche, id: \.self) { i in
                let anteil = Double(i) / Double(Self.striche)
                Rectangle()
                    .fill(anteil > wert + 0.001 ? Stil.spur : leise ? Stil.grau : Stil.tinte)
                    .frame(width: 1.5, height: i % 10 == 0 ? 8 : 5)
                    .offset(y: i % 10 == 0 ? -45 : -43.5)
                    .rotationEffect(.degrees(Drehung.winkel(anteil)))
            }
            Rectangle()
                .fill(zieht ? Stil.orange : leise ? Stil.grau : Stil.papier)
                .frame(width: 2.5, height: 13)
                .offset(y: -16)
                .rotationEffect(.degrees(winkel))
        }
        .frame(width: Self.kante, height: Self.kante)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0).onChanged(drehen).onEnded { _ in zieht = false; letzter = nil })
        .background(Rad { setzen(min(max(wert + $0, 0), 1)) })
        .accessibilityElement()
        .accessibilityLabel(titel)
        .accessibilityValue(prozent(wert))
        .accessibilityAdjustableAction { r in setzen(min(max(wert + (r == .increment ? 0.05 : -0.05), 0), 1)) }
    }

    private func drehen(_ g: DragGesture.Value) {
        let m = Self.kante / 2, x = g.location.x - m, y = g.location.y - m
        guard let jetzt = Drehung.winkel(x: x, y: y) else { letzter = nil; zieht = true; return }
        if !zieht, hypot(x, y) > Self.radius + 3 {
            setzen(Drehung.wert(jetzt))                     // neben dem Knopf: an diese Stelle der Skala
        } else if let letzter {
            setzen(min(max(wert + Drehung.weg(von: letzter, nach: jetzt) / Drehung.bereich, 0), 1))
        }
        zieht = true
        letzter = jetzt
    }
}

enum KnopfBilder {
    private static let tinte = laden("knopf-tinte"), papier = laden("knopf-papier")

    static func bild(dunkel: Bool, _ i: Int) -> CGImage? {
        let satz = dunkel ? papier : tinte
        return satz.indices.contains(i) ? satz[i] : nil
    }

    private static func laden(_ name: String) -> [CGImage] {
        let url = Bundle.main.url(forResource: name, withExtension: "png") ?? URL(fileURLWithPath: "Ressourcen/\(name).png")
        guard let quelle = CGImageSourceCreateWithURL(url as CFURL, nil),
              let streifen = CGImageSourceCreateImageAtIndex(quelle, 0, nil) else { return [] }
        let k = streifen.height
        return (0..<Drehung.bilder).compactMap { streifen.cropping(to: CGRect(x: $0 * k, y: 0, width: k, height: k)) }
    }
}

/// Mausrad und Trackpad über dem Knopf: nach oben ist mehr. SwiftUI kennt dafür keine eigene Geste.
private struct Rad: NSViewRepresentable {
    let drehen: (Double) -> Void

    func makeNSView(context: Context) -> Flaeche { Flaeche() }
    func updateNSView(_ v: Flaeche, context: Context) { v.drehen = drehen }

    final class Flaeche: NSView {
        var drehen: ((Double) -> Void)?
        private var waechter: Any?

        override func viewDidMoveToWindow() {
            if let waechter { NSEvent.removeMonitor(waechter) }
            waechter = window == nil ? nil : NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
                guard let self, e.window === window, bounds.contains(convert(e.locationInWindow, from: nil)) else { return e }
                // Ohne Nachlauf: Der Wert steht, sobald die Finger stehen.
                if e.momentumPhase.isEmpty, e.scrollingDeltaY != 0 {
                    let ganz: Double = e.hasPreciseScrollingDeltas ? 400 : 50
                    drehen?((e.isDirectionInvertedFromDevice ? -1 : 1) * Double(e.scrollingDeltaY) / ganz)
                }
                return nil
            }
        }
    }
}
