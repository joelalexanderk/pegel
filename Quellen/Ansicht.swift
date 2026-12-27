import SwiftUI

/// Papier und Tinte, eckig, Space Grotesk 400/500, Orange nur beim Ziehen.
enum Stil {
    static let papier = farbe(0xFBFBF9, 0x0F0F0F)
    static let linie = farbe(0xE2E1DC, 0x2E2E2C)
    static let tinte = farbe(0x0F0F0F, 0xFBFBF9)
    static let grau = farbe(0x6E6D68, 0xA3A29C)
    static let spur = farbe(0x949490, 0x6B6B68)     // Rand der Pegelbalken, 3:1 gegen Papier
    static let orange = farbe(0xFF4D1F, 0xFF4D1F)

    static func schrift(_ groesse: CGFloat, _ titel: Bool = false) -> Font {
        .custom(titel ? "SpaceGrotesk-Medium" : "SpaceGrotesk-Regular", size: groesse)
    }

    private static func farbe(_ hell: UInt32, _ dunkel: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { e in
            let hex = e.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dunkel : hell
            return NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

func prozent(_ w: Double) -> String { "\(Int((w * 100).rounded()))\u{202F}%" }

struct Panel: View {
    @ObservedObject var modell: Modell

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("PEGEL").font(Stil.schrift(14, true)).tracking(0.8).foregroundStyle(Stil.tinte)

            abschnitt("Bildschirme") {
                if modell.anzeigen.isEmpty {
                    Text(modell.gesucht ? "Kein Bildschirm" : "Suche …").font(Stil.schrift(13)).foregroundStyle(Stil.grau)
                }
                ForEach(modell.anzeigen) { a in
                    VStack(alignment: .leading, spacing: 8) {
                        kopf { Text(a.name).foregroundStyle(Stil.tinte) } wert: { prozent(a.hell) }
                        Balken(wert: a.hell, titel: "Helligkeit \(a.name)") { modell.setzeHell(a.id, $0) }
                    }
                }
            }

            abschnitt("Ton") {
                geraet(.ausgabe, symbol: "speaker.wave.2", stummSymbol: "speaker.slash")
                geraet(.eingabe, symbol: "mic", stummSymbol: "mic.slash")
            }

            if !modell.tastenFrei {
                HStack {
                    Text("Tasten").font(Stil.schrift(13)).foregroundStyle(Stil.tinte)
                    Spacer()
                    Button { modell.tastenFreigeben() } label: {
                        Text("Freigeben")
                            .font(Stil.schrift(13, true))
                            .foregroundStyle(Stil.papier)
                            .padding(.horizontal, 12)
                            .frame(height: 26)
                            .background(Stil.tinte)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Stil.linie.frame(height: 1)
            HStack {
                Spacer()
                Button("Beenden") { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(Stil.schrift(13, true))
                    .foregroundStyle(Stil.grau)
            }
        }
        .padding(18)
        .frame(width: 300)
        .background(Stil.papier)
        #if !VORSCHAU
        .onAppear { modell.tonLaden() }
        #endif
    }

    private func abschnitt<Inhalt: View>(_ titel: String, @ViewBuilder _ inhalt: () -> Inhalt) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(titel.uppercased()).font(Stil.schrift(11, true)).tracking(0.8).foregroundStyle(Stil.grau)
            inhalt()
        }
    }

    private func kopf<Titel: View>(@ViewBuilder _ titel: () -> Titel, wert: () -> String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            titel().lineLimit(1)
            Spacer(minLength: 12)
            Text(wert()).monospacedDigit().foregroundStyle(Stil.grau)
        }
        .font(Stil.schrift(13))
    }

    private func geraet(_ r: Richtung, symbol: String, stummSymbol: String) -> some View {
        let liste = modell.geraete[r] ?? []
        let id = modell.gewaehlt[r]
        let laut = modell.laut[r]
        let stumm = modell.stumm[r]
        return VStack(alignment: .leading, spacing: 8) {
            kopf {
                Menu {
                    ForEach(liste) { g in
                        Button { modell.waehle(r, g.id) } label: {
                            if g.id == id { Label(g.name, systemImage: "checkmark") } else { Text(g.name) }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(liste.first { $0.id == id }?.name ?? "Kein Gerät").lineLimit(1)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .medium))
                    }
                    .foregroundStyle(Stil.tinte)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .accessibilityLabel(r == .ausgabe ? "Ausgabe" : "Eingabe")
            } wert: { laut.map(prozent) ?? "–" }

            HStack(spacing: 8) {
                if let laut {
                    Balken(wert: laut, titel: r == .ausgabe ? "Lautstärke" : "Eingangslautstärke", leise: stumm == true) {
                        modell.setzeLaut(r, $0)
                    }
                } else {
                    Stil.linie.frame(height: 1).frame(maxWidth: .infinity, minHeight: 20)
                }
                if let stumm {
                    Button { modell.stummUmschalten(r) } label: {
                        Image(systemName: stumm ? stummSymbol : symbol)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(stumm ? Stil.papier : Stil.tinte)
                            .frame(width: 20, height: 20)
                            .background(stumm ? Stil.tinte : .clear)
                            .overlay(Rectangle().strokeBorder(stumm ? .clear : Stil.linie))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(stumm ? "Ton an" : "Stumm")
                }
            }
        }
    }
}

/// Pegelbalken statt Schieber: Fläche in Tinte, beim Ziehen Orange, Klick springt an die Stelle.
struct Balken: View {
    let wert: Double
    let titel: String
    var leise = false
    let setzen: (Double) -> Void
    @State private var zieht = false

    var body: some View {
        GeometryReader { geo in
            Rectangle()
                .fill(zieht ? Stil.orange : leise ? Stil.grau : Stil.tinte)
                .frame(width: geo.size.width * min(max(wert, 0), 1))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .overlay(Rectangle().strokeBorder(Stil.spur))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { zieht = true; setzen(min(max($0.location.x / geo.size.width, 0), 1)) }
                    .onEnded { _ in zieht = false })
        }
        .frame(height: 20)
        .accessibilityElement()
        .accessibilityLabel(titel)
        .accessibilityValue(prozent(wert))
        .accessibilityAdjustableAction { r in setzen(min(max(wert + (r == .increment ? 0.05 : -0.05), 0), 1)) }
    }
}
