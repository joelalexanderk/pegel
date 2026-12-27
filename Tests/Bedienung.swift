import SwiftUI

/// Nur für den Test: Ein selbst gebautes Radereignis kennt seinen Ort im Fenster sonst nicht.
@_silgen_name("CGEventSetWindowLocation") private func ortImFenster(_ e: CGEvent, _ p: CGPoint)

/// Dreht einen Knopf in einem eigenen Fenster mit echten Maus- und Radereignissen. Kein Gerät ist angeschlossen.
///   ./build.sh bedienung
@main
enum Bedienung {
    final class Stand: ObservableObject { @Published var wert = 0.5 }
    struct Probe: View {
        @ObservedObject var stand: Stand
        var body: some View { Knopf(wert: stand.wert, titel: "Probe") { stand.wert = $0 } }
    }

    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        let stand = Stand(), k = Knopf.kante, m = k / 2
        let f = NSWindow(contentRect: NSRect(x: 200, y: 200, width: k, height: k), styleMask: .borderless, backing: .buffered, defer: false)
        f.contentView = NSHostingView(rootView: Probe(stand: stand))
        f.orderFrontRegardless()
        warten(0.4)

        func maus(_ typ: NSEvent.EventType, _ grad: Double, _ r: Double) {
            let w = grad * .pi / 180
            f.sendEvent(NSEvent.mouseEvent(with: typ, location: NSPoint(x: m + r * sin(w), y: m + r * cos(w)), modifierFlags: [],
                                           timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: f.windowNumber, context: nil,
                                           eventNumber: 0, clickCount: 1, pressure: 1)!)
            warten(0.03)
        }
        func ziehen(_ r: Double, _ grade: [Double]) {
            maus(.leftMouseDown, grade[0], r)
            for g in grade.dropFirst() { maus(.leftMouseDragged, g, r) }
            maus(.leftMouseUp, grade.last!, r)
        }

        ziehen(25, [40]);                             pruefe(stand.wert, 0.5, "Klick auf den Knopf ändert nichts")
        ziehen(25, [40, 60, 80, 94]);                 pruefe(stand.wert, 0.7, "54° drehen sind 20 %")
        ziehen(25, [170, -170, -150]);                pruefe(stand.wert, 0.7 + 40 / 270, "über die Unterseite")
        ziehen(25, [0, 60, 120]);                     pruefe(stand.wert, 1, "Anschlag oben")
        ziehen(25, [0, -27]);                         pruefe(stand.wert, 0.9, "zurück ab Anschlag")
        ziehen(45, [-67.5]);                          pruefe(stand.wert, 0.25, "Klick auf die Skala springt")
        ziehen(45, [-135, -108]);                     pruefe(stand.wert, 0.1, "Skala, dann weiterdrehen")

        func rad(_ dy: Int32) {
            let c = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: dy, wheel2: 0, wheel3: 0)!
            let hoch = NSScreen.screens[0].frame.height
            c.location = CGPoint(x: f.frame.midX, y: hoch - f.frame.midY)
            c.setIntegerValueField(CGEventField(rawValue: 51)!, value: Int64(f.windowNumber))
            ortImFenster(c, CGPoint(x: m, y: m))
            let e = NSEvent(cgEvent: c)!
            // Wächter greifen beim Abholen aus der Schlange, nicht bei sendEvent.
            NSApp.postEvent(e, atStart: true)
            while let n = NSApp.nextEvent(matching: .any, until: Date() + 0.1, inMode: .default, dequeue: true) { NSApp.sendEvent(n) }
        }
        rad(40); let hoch = stand.wert
        rad(-40)
        print("Rad: 0.1 → \(hoch) → \(stand.wert)")
        guard abs(hoch - 0.1) > 0.05, abs(stand.wert - 0.1) < 0.001 else { print("FEHLER: Rad"); exit(1) }
        print("Bedienung bestanden.")
        exit(0)
    }

    @MainActor static func warten(_ s: Double) { RunLoop.main.run(until: Date() + s) }
    static func pruefe(_ ist: Double, _ soll: Double, _ was: String) {
        guard abs(ist - soll) < 0.005 else { print("FEHLER: \(was), ist \(ist), soll \(soll)"); exit(1) }
    }
}
