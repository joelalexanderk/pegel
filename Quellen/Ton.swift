import CoreAudio

struct Geraet: Identifiable, Hashable {
    let id: AudioObjectID
    let name: String
}

enum Richtung {
    case ausgabe, eingabe

    var bereich: AudioObjectPropertyScope { self == .ausgabe ? kAudioObjectPropertyScopeOutput : kAudioObjectPropertyScopeInput }
    var standard: AudioObjectPropertySelector {
        self == .ausgabe ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice
    }
}

/// Aus- und Eingabegeräte über CoreAudio.
enum Ton {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func adresse(_ s: AudioObjectPropertySelector, _ b: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                        _ e: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: b, mElement: e)
    }

    private static func lesen<T: BitwiseCopyable>(_ objekt: AudioObjectID, _ a: AudioObjectPropertyAddress, _ start: T) -> T? {
        var a = a, w = start, g = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(objekt, &a, 0, nil, &g, &w) == noErr ? w : nil
    }

    @discardableResult
    private static func schreiben<T: BitwiseCopyable>(_ objekt: AudioObjectID, _ a: AudioObjectPropertyAddress, _ wert: T) -> Bool {
        var a = a, w = wert
        return AudioObjectSetPropertyData(objekt, &a, 0, nil, UInt32(MemoryLayout<T>.size), &w) == noErr
    }

    private static func einstellbar(_ objekt: AudioObjectID, _ a: AudioObjectPropertyAddress) -> Bool {
        var a = a, ja: DarwinBoolean = false
        return AudioObjectHasProperty(objekt, &a) && AudioObjectIsPropertySettable(objekt, &a, &ja) == noErr && ja.boolValue
    }

    static func geraete(_ r: Richtung) -> [Geraet] {
        var a = adresse(kAudioHardwarePropertyDevices), g: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &g) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(g) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &g, &ids) == noErr else { return [] }
        return ids.filter { id in
            var s = adresse(kAudioDevicePropertyStreams, r.bereich), groesse: UInt32 = 0
            return AudioObjectGetPropertyDataSize(id, &s, 0, nil, &groesse) == noErr && groesse > 0
        }.map { Geraet(id: $0, name: name($0)) }
    }

    static func name(_ id: AudioObjectID) -> String {
        var a = adresse(kAudioObjectPropertyName), n: Unmanaged<CFString>?, g = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &g, &n) == noErr, let n else { return "Gerät" }
        return n.takeRetainedValue() as String
    }

    static func standard(_ r: Richtung) -> AudioObjectID { lesen(system, adresse(r.standard), AudioObjectID(0)) ?? 0 }
    static func setzeStandard(_ r: Richtung, _ id: AudioObjectID) { schreiben(system, adresse(r.standard), id) }

    /// Manche Geräte haben einen Hauptregler, andere nur Kanäle (1 und 2).
    private static func regler(_ id: AudioObjectID, _ r: Richtung) -> [AudioObjectPropertyAddress] {
        let haupt = adresse(kAudioDevicePropertyVolumeScalar, r.bereich)
        if einstellbar(id, haupt) { return [haupt] }
        return [1, 2].map { adresse(kAudioDevicePropertyVolumeScalar, r.bereich, $0) }.filter { einstellbar(id, $0) }
    }

    /// nil: das Gerät lässt sich nicht per Software regeln (z. B. Bildschirm über DisplayPort).
    static func lautstaerke(_ id: AudioObjectID, _ r: Richtung) -> Double? {
        let werte = regler(id, r).compactMap { lesen(id, $0, Float32(0)) }
        return werte.isEmpty ? nil : Double(werte.reduce(0, +)) / Double(werte.count)
    }

    static func setzeLautstaerke(_ id: AudioObjectID, _ r: Richtung, _ anteil: Double) {
        for a in regler(id, r) { schreiben(id, a, Float32(min(max(anteil, 0), 1))) }
    }

    static func transport(_ id: AudioObjectID) -> UInt32 {
        lesen(id, adresse(kAudioDevicePropertyTransportType), UInt32(0)) ?? 0
    }

    /// Ein Mikrofon für den Ersatz bei geschlossenem Deckel: nicht eingebaut, nicht virtuell, kein Verbund,
    /// und kein iPhone über Continuity: Das Handy soll nicht ungefragt zum Mikrofon werden.
    static func echt(_ id: AudioObjectID) -> Bool {
        ![kAudioDeviceTransportTypeBuiltIn, kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAggregate,
          kAudioDeviceTransportTypeContinuityCaptureWired, kAudioDeviceTransportTypeContinuityCaptureWireless].contains(transport(id))
    }

    static func stumm(_ id: AudioObjectID, _ r: Richtung) -> Bool? {
        lesen(id, adresse(kAudioDevicePropertyMute, r.bereich), UInt32(0)).map { $0 != 0 }
    }

    static func setzeStumm(_ id: AudioObjectID, _ r: Richtung, _ an: Bool) {
        schreiben(id, adresse(kAudioDevicePropertyMute, r.bereich), UInt32(an ? 1 : 0))
    }
}
