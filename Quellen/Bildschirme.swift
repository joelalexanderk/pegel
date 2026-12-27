import Foundation
import IOKit
import CoreGraphics

/// Wie Pegel die Helligkeit eines Bildschirms ändert.
enum Weg { case eingebaut, ddc, software }

struct Anzeige: Identifiable {
    let id: CGDirectDisplayID
    let name: String
    let weg: Weg
    var hell: Double
    var ton: Double?            // nil: kein Lautsprecher über DDC
    let dienst: AnyObject?      // IOAVService, nur bei DDC
    let maxHell: UInt16
    let maxTon: UInt16
}

enum Bildschirme {
    /// Langsam (DDC-Antworten), darum nicht auf dem Hauptthread aufrufen.
    static func suchen(namen: [CGDirectDisplayID: String]) -> [Anzeige] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var anzahl: UInt32 = 0
        CGGetActiveDisplayList(16, &ids, &anzahl)
        var freie = dienste()
        return ids.prefix(Int(anzahl)).map { id in
            let name = namen[id] ?? "Bildschirm"
            if CGDisplayIsBuiltin(id) != 0, let h = Eingebaut.lesen(id) {
                return Anzeige(id: id, name: name, weg: .eingebaut, hell: h, ton: nil, dienst: nil, maxHell: 0, maxTon: 0)
            }
            // Zuordnung über Hersteller, Modell und Seriennummer aus dem EDID.
            // Grenze: Zwei gleiche Bildschirme ohne Seriennummer bekommen die Dienste in Registry-Reihenfolge.
            let kennung = [CGDisplayVendorNumber(id), CGDisplayModelNumber(id), CGDisplaySerialNumber(id)]
            while let i = freie.firstIndex(where: { $0.kennung == kennung }) {
                let d = freie.remove(at: i).objekt
                guard let h = lesen(d, DDC.helligkeit) else { continue }
                let t = lesen(d, DDC.lautstaerke)
                return Anzeige(id: id, name: name, weg: .ddc, hell: Double(h.ist) / Double(h.max),
                               ton: t.map { Double($0.ist) / Double($0.max) }, dienst: d, maxHell: h.max, maxTon: t?.max ?? 0)
            }
            software(id, 1)
            return Anzeige(id: id, name: name, weg: .software, hell: 1, ton: nil, dienst: nil, maxHell: 0, maxTon: 0)
        }
    }

    /// Externe Bildausgänge von Apple Silicon. Jeder DDC-Dienst folgt in der Registry auf seinen Framebuffer,
    /// der Hersteller, Modell und Seriennummer des Bildschirms kennt.
    static func dienste() -> [(kennung: [UInt32]?, objekt: AnyObject)] {
        let wurzel = IORegistryGetRootEntry(kIOMainPortDefault)
        defer { IOObjectRelease(wurzel) }
        var iter = io_iterator_t()
        guard IORegistryEntryCreateIterator(wurzel, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &iter) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iter) }
        var liste: [(kennung: [UInt32]?, objekt: AnyObject)] = []
        var kennung: [UInt32]?
        while case let eintrag = IOIteratorNext(iter), eintrag != 0 {
            defer { IOObjectRelease(eintrag) }
            var puffer = [CChar](repeating: 0, count: 128)
            IORegistryEntryGetName(eintrag, &puffer)
            let name = String(cString: puffer)
            if name == "IOMobileFramebufferShim" || name == "AppleCLCD2" {
                let attribute = IORegistryEntryCreateCFProperty(eintrag, "DisplayAttributes" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? [String: Any]
                let p = attribute?["ProductAttributes"] as? [String: Any]
                let werte = ["LegacyManufacturerID", "ProductID", "SerialNumber"].compactMap { (p?[$0] as? NSNumber)?.uint32Value }
                kennung = werte.count == 3 ? werte : nil
            }
            guard name == "DCPAVServiceProxy",
                  IORegistryEntryCreateCFProperty(eintrag, "Location" as CFString, kCFAllocatorDefault, 0)?
                      .takeRetainedValue() as? String == "External",
                  let dienst = IOAVServiceCreateWithService(kCFAllocatorDefault, eintrag)?.takeRetainedValue() else { continue }
            liste.append((kennung, dienst))
        }
        return liste
    }

    /// VESA verlangt 50 ms zwischen zwei Nachrichten; ein zweiter Versuch nur, wenn der erste scheitert.
    @discardableResult
    static func schreiben(_ dienst: AnyObject, _ paket: [UInt8]) -> Bool {
        var p = paket
        for _ in 0..<2 {
            usleep(50_000)
            if IOAVServiceWriteI2C(dienst, 0x37, 0x51, &p, UInt32(p.count)) == kIOReturnSuccess { return true }
        }
        return false
    }

    static func lesen(_ dienst: AnyObject, _ code: UInt8) -> (ist: UInt16, max: UInt16)? {
        for _ in 0..<3 {
            guard schreiben(dienst, DDC.fragen(code)) else { continue }
            usleep(40_000)
            var a = [UInt8](repeating: 0, count: 11)
            if IOAVServiceReadI2C(dienst, 0x37, 0x51, &a, 11) == kIOReturnSuccess, let w = DDC.antwort(a, code) { return w }
        }
        return nil
    }

    /// Dimmt über die Farbtabelle, wenn der Bildschirm kein DDC kann. macOS setzt sie beim Beenden zurück.
    static func software(_ id: CGDirectDisplayID, _ anteil: Double) {
        let f = Float(0.15 + 0.85 * min(max(anteil, 0), 1))
        CGSetDisplayTransferByFormula(id, 0, f, 1, 0, f, 1, 0, f, 1)
    }
}

/// Helligkeit des MacBook-Bildschirms über das private DisplayServices.
enum Eingebaut {
    private typealias Holen = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Setzen = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private static let bibliothek = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)

    static func lesen(_ id: CGDirectDisplayID) -> Double? {
        guard let f = dlsym(bibliothek, "DisplayServicesGetBrightness") else { return nil }
        var w: Float = 0
        return unsafeBitCast(f, to: Holen.self)(id, &w) == 0 ? Double(w) : nil
    }

    static func setzen(_ id: CGDirectDisplayID, _ anteil: Double) {
        guard let f = dlsym(bibliothek, "DisplayServicesSetBrightness") else { return }
        _ = unsafeBitCast(f, to: Setzen.self)(id, Float(min(max(anteil, 0), 1)))
    }
}

enum Deckel {
    /// Bei geschlossenem Deckel trennt die Hardware das eingebaute Mikrofon; das lässt sich nicht umgehen.
    static var zu: Bool {
        let s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        defer { IOObjectRelease(s) }
        return IORegistryEntryCreateCFProperty(s, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Bool ?? false
    }
}
