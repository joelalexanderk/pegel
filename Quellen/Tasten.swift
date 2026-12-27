import AppKit
import ApplicationServices

/// Lautstärke-, Stumm- und Helligkeitstasten für Bildschirme, die macOS nicht selbst regelt.
/// Braucht die Freigabe «Bedienungshilfen». Eine feste Signatur hält sie über Builds hinweg (build.sh).
final class Tasten {
    static let lauter = 0, leiser = 1, heller = 2, dunkler = 3, stumm = 7

    /// true: Pegel übernimmt die Taste, macOS sieht sie nicht.
    var taste: (Int) -> Bool = { _ in false }
    private(set) var tap: CFMachPort?
    private var uebernommen: Set<Int> = []

    /// Legt den Abgriff an, sobald die Freigabe da ist. `fragen` zeigt den Dialog von macOS.
    @discardableResult
    func starten(fragen: Bool) -> Bool {
        if tap != nil { return true }
        let optionen = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): fragen] as CFDictionary
        guard AXIsProcessTrustedWithOptions(optionen),
              let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: CGEventMask(1 << 14 | 1 << 10 | 1 << 11),   // Medientasten, F14/F15
                                        callback: { _, typ, ereignis, zeiger in
                                            Unmanaged<Tasten>.fromOpaque(zeiger!).takeUnretainedValue().verarbeiten(typ, ereignis)
                                        },
                                        userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, t, 0), .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        tap = t
        return true
    }

    private func verarbeiten(_ typ: CGEventType, _ e: CGEvent) -> Unmanaged<CGEvent>? {
        let weiter = Unmanaged.passUnretained(e)
        if typ == .tapDisabledByTimeout || typ == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            uebernommen.removeAll()
            return weiter
        }
        // Die Logitech-Tastatur (Bolt, Logi Options+) sendet Helligkeit als F14 (dunkler) und F15 (heller).
        // Alle anderen Tasten und Kürzel mit Sondertasten gehen unberührt weiter.
        if typ == .keyDown || typ == .keyUp {
            let k = e.getIntegerValueField(.keyboardEventKeycode)
            guard k == 107 || k == 113, e.flags.isDisjoint(with: [.maskCommand, .maskAlternate, .maskControl, .maskShift])
            else { return weiter }
            return entscheiden(k == 113 ? Tasten.heller : Tasten.dunkler, gedrueckt: typ == .keyDown,
                               wiederholung: e.getIntegerValueField(.keyboardEventAutorepeat) == 1) ? nil : weiter
        }
        guard let ns = NSEvent(cgEvent: e), ns.subtype.rawValue == 8 else { return weiter }
        let code = (ns.data1 & 0xFFFF0000) >> 16
        guard [Tasten.lauter, Tasten.leiser, Tasten.heller, Tasten.dunkler, Tasten.stumm].contains(code) else { return weiter }
        return entscheiden(code, gedrueckt: (ns.data1 & 0xFF00) >> 8 == 0x0A, wiederholung: ns.data1 & 0x1 == 1) ? nil : weiter
    }

    /// true: Pegel schluckt die Taste. Loslassen gehört zum Drücken; beim Halten entscheidet der erste Druck.
    private func entscheiden(_ code: Int, gedrueckt: Bool, wiederholung: Bool) -> Bool {
        guard gedrueckt else { return uebernommen.remove(code) != nil }
        if wiederholung {
            guard uebernommen.contains(code) else { return false }
            _ = taste(code)
            return true
        }
        if taste(code) { uebernommen.insert(code); return true }
        uebernommen.remove(code)
        return false
    }
}
