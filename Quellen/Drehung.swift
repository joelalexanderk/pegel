import Foundation

/// Winkel und Werte des Drehknopfs. Reine Logik, geprüft in Tests/Pruefung.swift. 0° ist oben, im Uhrzeigersinn positiv.
enum Drehung {
    static let bereich = 270.0
    static let rillen = 48, bilder = 10          // gleich wie in Modell3D/knopf.py

    static func winkel(_ wert: Double) -> Double { (min(max(wert, 0), 1) - 0.5) * bereich }

    /// Klick auf die Skala. In der Lücke unten gilt das nähere Ende.
    static func wert(_ winkel: Double) -> Double { min(max(winkel / bereich + 0.5, 0), 1) }

    /// Winkel eines Punkts um die Mitte. Ganz nah an der Mitte springt er, darum dort keiner.
    static func winkel(x: Double, y: Double) -> Double? {
        hypot(x, y) < 6 ? nil : atan2(x, -y) * 180 / .pi
    }

    /// Kürzester Weg von a nach b, auch über die Unterseite.
    static func weg(von a: Double, nach b: Double) -> Double { (b - a).remainder(dividingBy: 360) }

    /// Der Körper wiederholt sich nach jeder Rille: Welches Bild zeigt diese Stellung?
    static func bild(_ winkel: Double) -> Int {
        let rille = 360 / Double(rillen), rest = winkel - (winkel / rille).rounded(.down) * rille
        return Int((rest / rille * Double(bilder)).rounded()) % bilder
    }
}
