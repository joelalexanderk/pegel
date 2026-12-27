import SwiftUI

/// Rendert Panel, Einblendung und Menüleisten-Zeichen mit Beispieldaten hell und dunkel als PNG, ohne Bildschirmaufnahme.
///   ./build.sh vorschau <ordner>
@main
enum Vorschau {
    @MainActor static func main() {
        let ordner = CommandLine.arguments[1]
        for schnitt in ["Regular", "Medium"] {
            CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: "Ressourcen/Schrift/SpaceGrotesk-\(schnitt).ttf") as CFURL, .process, nil)
        }
        _ = NSApplication.shared
        let modell = Modell.shared
        modell.beispiel()
        for (name, erscheinung) in [("hell", NSAppearance.Name.aqua), ("dunkel", .darkAqua)] {
            speichern(Panel(modell: modell), erscheinung, "\(ordner)/panel-\(name).png")
            Einblendung.inhalt.symbol = "sun.max"; Einblendung.inhalt.titel = "Helligkeit"; Einblendung.inhalt.wert = 0.6875
            speichern(EinblendungAnsicht(inhalt: Einblendung.inhalt), erscheinung, "\(ordner)/einblendung-\(name).png")
            speichern(Image(nsImage: Zeichen.marke).padding(8).background(Stil.papier), erscheinung, "\(ordner)/zeichen-\(name).png")
        }
        exit(0)
    }

    @MainActor static func speichern(_ ansicht: some View, _ erscheinung: NSAppearance.Name, _ pfad: String) {
        let wirt = NSHostingView(rootView: ansicht.environment(\.displayScale, 2))
        wirt.frame.size = wirt.fittingSize
        let fenster = NSWindow(contentRect: wirt.frame, styleMask: .borderless, backing: .buffered, defer: false)
        fenster.appearance = NSAppearance(named: erscheinung)
        fenster.contentView = wirt
        wirt.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date() + 0.5)
        // Immer doppelt aufgelöst, egal an welchem Bildschirm.
        guard let bild = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(wirt.bounds.width * 2), pixelsHigh: Int(wirt.bounds.height * 2),
                                          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                          bytesPerRow: 0, bitsPerPixel: 0) else { return }
        bild.size = wirt.bounds.size
        wirt.cacheDisplay(in: wirt.bounds, to: bild)
        try? bild.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: pfad))
    }
}
