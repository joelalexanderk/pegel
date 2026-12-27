import Foundation

/// DDC/CI-Pakete nach VESA MCCS. Reine Logik, geprüft in Tests/Pruefung.swift.
enum DDC {
    static let helligkeit: UInt8 = 0x10
    static let lautstaerke: UInt8 = 0x62

    static func setzen(_ code: UInt8, _ wert: UInt16) -> [UInt8] {
        let p: [UInt8] = [0x84, 0x03, code, UInt8(wert >> 8), UInt8(wert & 0xFF)]
        return p + [p.reduce(0x6E ^ 0x51, ^)]
    }

    static func fragen(_ code: UInt8) -> [UInt8] {
        let p: [UInt8] = [0x82, 0x01, code]
        return p + [p.reduce(0x6E ^ 0x51, ^)]
    }

    /// Antwort: 6E 88 02 00 code typ maxH maxL istH istL prüfsumme
    static func antwort(_ a: [UInt8], _ code: UInt8) -> (ist: UInt16, max: UInt16)? {
        guard a.count >= 11, a[0] == 0x6E, a[1] == 0x88, a[2] == 0x02, a[3] == 0x00, a[4] == code, a[0..<10].reduce(0x50, ^) == a[10] else { return nil }
        let max = UInt16(a[6]) << 8 | UInt16(a[7])
        guard max > 0 else { return nil }
        return (min(UInt16(a[8]) << 8 | UInt16(a[9]), max), max)
    }

    static func wert(_ anteil: Double, _ hoechst: UInt16) -> UInt16 {
        UInt16((min(max(anteil, 0), 1) * Double(hoechst)).rounded())
    }

    /// Lautstärketaste: unter 20 eine Stufe pro Druck, darüber etwa ein Zehntel. Das Ohr hört Verhältnisse.
    static func schritt(_ ist: UInt16, lauter: Bool, _ hoechst: UInt16) -> UInt16 {
        let n = max(1, ist / 10)
        return lauter ? min(ist + n, hoechst) : ist - min(n, ist)
    }
}
