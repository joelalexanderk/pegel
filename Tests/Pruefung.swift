import Foundation

/// `./build.sh pruefen` – bricht beim ersten Fehler ab.
@main
enum Pruefung {
    static func main() {
        pruefe(DDC.setzen(0x10, 50) == [0x84, 0x03, 0x10, 0x00, 0x32, 0x9A], "Helligkeit 50 setzen")
        pruefe(DDC.setzen(0x62, 0x0102)[3...4] == [0x01, 0x02], "Wert über 255")
        pruefe(DDC.fragen(0x10) == [0x82, 0x01, 0x10, 0xAC], "Helligkeit fragen")

        var a: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x32]
        a.append(a.reduce(0x50, ^))
        pruefe(DDC.antwort(a, 0x10).map { $0.ist == 50 && $0.max == 100 } == true, "Antwort lesen")
        pruefe(DDC.antwort(a, 0x62) == nil, "falscher Code")
        var kaputt = a
        kaputt[10] ^= 1
        pruefe(DDC.antwort(kaputt, 0x10) == nil, "falsche Prüfsumme")
        var fehler = a
        fehler[3] = 0x01
        fehler[10] = fehler[0..<10].reduce(0x50, ^)
        pruefe(DDC.antwort(fehler, 0x10) == nil, "Code nicht unterstützt")

        pruefe(DDC.wert(0.5, 100) == 50 && DDC.wert(-1, 100) == 0 && DDC.wert(2, 100) == 100, "Anteil in Wert")
        pruefe(DDC.schritt(0, lauter: true, 100) == 1 && DDC.schritt(19, lauter: true, 100) == 20, "leise: eine Stufe")
        pruefe(DDC.schritt(50, lauter: true, 100) == 55 && DDC.schritt(98, lauter: true, 100) == 100, "laut: ein Zehntel, oben begrenzt")
        pruefe(DDC.schritt(1, lauter: false, 100) == 0 && DDC.schritt(0, lauter: false, 100) == 0, "unten begrenzt")

        pruefe(Drehung.winkel(0) == -135 && Drehung.winkel(0.5) == 0 && Drehung.winkel(2) == 135, "Wert in Winkel")
        pruefe(Drehung.wert(0) == 0.5 && Drehung.wert(170) == 1 && Drehung.wert(-170) == 0, "Skala, Lücke unten")
        pruefe(Drehung.winkel(x: 20, y: 0) == 90 && Drehung.winkel(x: 0, y: -20) == 0 && Drehung.winkel(x: 1, y: 1) == nil, "Punkt in Winkel")
        pruefe(Drehung.weg(von: 170, nach: -170) == 20 && Drehung.weg(von: -170, nach: 170) == -20, "über die Unterseite")
        pruefe(Drehung.bild(0) == 0 && Drehung.bild(0.75) == 1 && Drehung.bild(-0.75) == 9 && Drehung.bild(7.5) == 0, "Bild je Rille")
        print("Prüfung bestanden.")
    }

    static func pruefe(_ ok: Bool, _ name: String) {
        if !ok { print("FEHLER: \(name)"); exit(1) }
    }
}
