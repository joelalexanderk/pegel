import SwiftUI
import CoreAudio
import ServiceManagement

#if !VORSCHAU
@main
#endif
struct PegelApp: App {
    @StateObject private var modell = Modell.shared

    var body: some Scene {
        MenuBarExtra {
            Panel(modell: modell)
        } label: {
            Image(nsImage: Zeichen.marke)
        }
        .menuBarExtraStyle(.window)
    }
}

enum Zeichen {
    /// Drei Fader wie am Mischpult, Knöpfe auf verschiedenen Höhen.
    static let marke: NSImage = {
        let bild = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { r in
            let u = 16.0 / 100, m = NSPoint(x: r.midX, y: r.midY)
            NSColor.black.set()
            for (i, y) in [18.0, -14, 6].enumerated() {
                let x = -36 + Double(i) * 36
                NSBezierPath(rect: NSRect(x: m.x + (x - 3) * u, y: m.y - 46 * u, width: 6 * u, height: 92 * u)).fill()
                NSBezierPath(rect: NSRect(x: m.x + (x - 11) * u, y: m.y + (y - 8) * u, width: 22 * u, height: 16 * u)).fill()
            }
            return true
        }
        bild.isTemplate = true
        return bild
    }()
}

final class Modell: ObservableObject {
    static let shared = Modell()

    @Published private(set) var anzeigen: [Anzeige] = []
    @Published private(set) var gesucht = false
    @Published private(set) var geraete: [Richtung: [Geraet]] = [:]
    @Published private(set) var gewaehlt: [Richtung: AudioObjectID] = [:]
    @Published private(set) var laut: [Richtung: Double] = [:]
    @Published private(set) var stumm: [Richtung: Bool] = [:]
    @Published private(set) var tastenFrei = false
    /// Der L27h-4A kennt kein DDC-Stumm (0x8D): Pegel stellt die Lautsprecher auf 0 und merkt sich hier den Wert davor.
    /// nil heisst nicht stumm. Getrennt von `anzeigen`, weil das neue Einlesen dort 0 liest.
    private var vorStumm: Double?
    private let tasten = Tasten()

    /// DDC ist langsam: alles auf einer eigenen Schlange, Schreiben zusammengefasst.
    private let schlange = DispatchQueue(label: "pegel.ddc")
    private let sperre = NSLock()
    private var offen: [String: (AnyObject, UInt8, UInt16)] = [:]

    private init() {
        #if !VORSCHAU
        let d = UserDefaults.standard
        if !d.bool(forKey: "eingerichtet"), Bundle.main.bundlePath.hasPrefix("/Applications/") {
            try? SMAppService.mainApp.register()
            d.set(true, forKey: "eingerichtet")
        }
        suchen()
        tonLaden()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                               queue: .main) { [weak self] _ in self?.suchen() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil,
                                                          queue: .main) { [weak self] _ in self?.suchen() }
        Einblendung.vorbereiten()
        tasten.taste = { [weak self] in self?.taste($0) ?? false }
        tastenFrei = tasten.starten(fragen: !d.bool(forKey: "tastenGefragt"))
        d.set(true, forKey: "tastenGefragt")
        // Nach der Freigabe in den Systemeinstellungen greifen die Tasten ohne Neustart.
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
            guard let self else { return t.invalidate() }
            if tasten.starten(fragen: false) { tastenFrei = true; t.invalidate() }
        }
        for s in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultInputDevice] {
            var a = Ton.adresse(s)
            AudioObjectAddPropertyListenerBlock(Ton.system, &a, .main) { [weak self] _, _ in self?.tonLaden() }
        }
        #endif
    }

    #if VORSCHAU
    /// Beispieldaten, damit die Vorschau weder echte Geräte zeigt noch verstellt.
    func beispiel() {
        let schirm = "DELL U2723QE"
        anzeigen = [Anzeige(id: 1, name: "MacBook Pro", weg: .eingebaut, hell: 0.62, ton: nil, dienst: nil, maxHell: 0, maxTon: 0),
                    Anzeige(id: 2, name: schirm, weg: .ddc, hell: 0.45, ton: 0.3, dienst: nil, maxHell: 100, maxTon: 100)]
        geraete = [.ausgabe: [Geraet(id: 1, name: schirm)], .eingabe: [Geraet(id: 2, name: "MacBook Pro-Mikrofon")]]
        (gewaehlt, laut, stumm) = ([.ausgabe: 1, .eingabe: 2], [.ausgabe: 0.3, .eingabe: 0.74], [.ausgabe: false, .eingabe: false])
        (gesucht, tastenFrei) = (true, true)
    }
    #endif

    // MARK: Bildschirme

    func suchen() {
        var namen: [CGDirectDisplayID: String] = [:]
        for s in NSScreen.screens {
            if let n = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID { namen[n] = s.localizedName }
        }
        schlange.async { [self] in
            let neu = Bildschirme.suchen(namen: namen)
            DispatchQueue.main.async { [self] in
                let alt = anzeigen
                anzeigen = neu
                gesucht = true
                // Software-Dimmung überlebt das neue Einlesen.
                for a in neu where a.weg == .software {
                    if let h = alt.first(where: { $0.id == a.id })?.hell { setzeHell(a.id, h) }
                }
                tonLaden()
            }
        }
    }

    func setzeHell(_ id: CGDirectDisplayID, _ w: Double) {
        guard let i = anzeigen.firstIndex(where: { $0.id == id }) else { return }
        anzeigen[i].hell = w
        let a = anzeigen[i]
        switch a.weg {
        case .eingebaut: Eingebaut.setzen(id, w)
        case .software: Bildschirme.software(id, w)
        case .ddc: senden(a.dienst!, DDC.helligkeit, DDC.wert(w, a.maxHell), "\(id)-hell")
        }
    }

    private func senden(_ dienst: AnyObject, _ code: UInt8, _ wert: UInt16, _ schluessel: String) {
        sperre.withLock { offen[schluessel] = (dienst, code, wert) }
        schlange.async { [self] in
            guard let (d, c, w) = sperre.withLock({ offen.removeValue(forKey: schluessel) }) else { return }
            Bildschirme.schreiben(d, DDC.setzen(c, w))
        }
    }

    // MARK: Ton

    /// Ein Bildschirm als Ausgabe hat oft keinen Software-Regler. Dann regelt Pegel seine Lautsprecher über DDC.
    private var lautsprecher: Int? {
        guard let id = gewaehlt[.ausgabe], Ton.lautstaerke(id, .ausgabe) == nil else { return nil }
        let name = Ton.name(id)
        return anzeigen.firstIndex { $0.name == name && $0.ton != nil }
    }

    /// Gerätenamen beim letzten Laden: Pegel greift nur ein, wenn das gewünschte Gerät neu auftaucht,
    /// damit es macOS nicht übersteuert (z. B. wenn AirPods dazukommen).
    private var bekannt: [Richtung: Set<String>] = [:]

    func tonLaden() {
        for r in [Richtung.ausgabe, .eingabe] {
            let liste = Ton.geraete(r)
            if let wunsch = UserDefaults.standard.string(forKey: "wunsch-\(r)"), bekannt[r]?.contains(wunsch) != true,
               let g = liste.first(where: { $0.name == wunsch }), g.id != Ton.standard(r) {
                Ton.setzeStandard(r, g.id)
            }
            bekannt[r] = Set(liste.map(\.name))
            // Deckel zu: das MacBook-Mikrofon nimmt nichts auf. Dann das gewünschte oder das nächste echte Mikrofon.
            if r == .eingabe, Deckel.zu, Ton.transport(Ton.standard(r)) == kAudioDeviceTransportTypeBuiltIn {
                let echte = liste.filter { Ton.echt($0.id) }
                let wunsch = UserDefaults.standard.string(forKey: "wunsch-\(r)")
                if let g = echte.first(where: { $0.name == wunsch }) ?? echte.first { Ton.setzeStandard(r, g.id) }
            }
            let id = Ton.standard(r)
            geraete[r] = liste
            gewaehlt[r] = id
            if r == .ausgabe, let i = lautsprecher {
                laut[r] = vorStumm ?? anzeigen[i].ton
                stumm[r] = vorStumm != nil
            } else {
                laut[r] = Ton.lautstaerke(id, r)
                stumm[r] = Ton.stumm(id, r)
            }
        }
    }

    /// Tasten: Lautstärke und Stumm nur, wenn der Ton über Bildschirm-Lautsprecher läuft; Helligkeit für alle
    /// externen Bildschirme. Bei offenem Deckel regelt macOS den eingebauten weiter selbst.
    private func taste(_ code: Int) -> Bool {
        let schritt = 1.0 / 16
        switch code {
        case Tasten.lauter, Tasten.leiser:
            guard let i = lautsprecher, let t = laut[.ausgabe] ?? anzeigen[i].ton else { return false }
            let m = anzeigen[i].maxTon
            let neu = Double(DDC.schritt(DDC.wert(t, m), lauter: code == Tasten.lauter, m)) / Double(m)
            setzeLaut(.ausgabe, neu)
            Einblendung.zeigen(symbol: neu == 0 ? "speaker" : "speaker.wave.2", titel: "Lautstärke", wert: neu)
            return true
        case Tasten.stumm:
            guard lautsprecher != nil else { return false }
            stummUmschalten(.ausgabe)
            let still = stumm[.ausgabe] == true
            Einblendung.zeigen(symbol: still ? "speaker.slash" : "speaker.wave.2", titel: "Lautstärke",
                               wert: laut[.ausgabe] ?? 0, stumm: still)
            return true
        default:
            let externe = anzeigen.filter { $0.weg != .eingebaut }
            guard !externe.isEmpty else { return false }
            for a in externe { setzeHell(a.id, min(max(a.hell + (code == Tasten.heller ? schritt : -schritt), 0), 1)) }
            if let w = anzeigen.first(where: { $0.weg != .eingebaut })?.hell {
                Einblendung.zeigen(symbol: w < 0.3 ? "sun.min" : "sun.max", titel: "Helligkeit", wert: w)
            }
            return !anzeigen.contains { $0.weg == .eingebaut }
        }
    }

    func tastenFreigeben() {
        tasten.starten(fragen: true)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    func waehle(_ r: Richtung, _ id: AudioObjectID) {
        Ton.setzeStandard(r, id)
        UserDefaults.standard.set(Ton.name(id), forKey: "wunsch-\(r)")
        tonLaden()
    }

    func setzeLaut(_ r: Richtung, _ w: Double) {
        guard let id = gewaehlt[r] else { return }
        laut[r] = w
        if r == .ausgabe, let i = lautsprecher {
            anzeigen[i].ton = w
            vorStumm = nil
            stumm[r] = false
            // Bei MCCS 2.2a heisst 0 «fester Standardpegel», darum unten bei 1 halten.
            senden(anzeigen[i].dienst!, DDC.lautstaerke, max(1, DDC.wert(w, anzeigen[i].maxTon)), "\(anzeigen[i].id)-ton")
        } else {
            Ton.setzeLautstaerke(id, r, w)
        }
    }

    func stummUmschalten(_ r: Richtung) {
        if r == .ausgabe, let i = lautsprecher, let dienst = anzeigen[i].dienst {
            let a = anzeigen[i], schluessel = "\(a.id)-ton"
            if let alt = vorStumm {
                vorStumm = nil
                anzeigen[i].ton = alt
                senden(dienst, DDC.lautstaerke, max(1, DDC.wert(alt, a.maxTon)), schluessel)
            } else {
                vorStumm = a.ton ?? 0.5
                senden(dienst, DDC.lautstaerke, 0, schluessel)
                // Bei MCCS 2.2a heisst 0 «Standardpegel». Springt der Bildschirm dorthin, auf 1 (praktisch still).
                schlange.async {
                    if let w = Bildschirme.lesen(dienst, DDC.lautstaerke), w.ist > 1 {
                        Bildschirme.schreiben(dienst, DDC.setzen(DDC.lautstaerke, 1))
                    }
                }
            }
            stumm[r] = vorStumm != nil
            laut[r] = vorStumm ?? anzeigen[i].ton
            return
        }
        guard let id = gewaehlt[r], let s = stumm[r] else { return }
        Ton.setzeStumm(id, r, !s)
        stumm[r] = Ton.stumm(id, r)
    }
}
