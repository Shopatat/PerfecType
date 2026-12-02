// Vérifie sur le Mac de compilation que l'encodeur AAC d'Apple accepte les réglages du clavier
// (Session.swift, reglagesAAC : AAC 16 kHz mono 32 kbit/s), et que le fichier se relit en entier.
// Lancé par .github/workflows/testflight.yml avant la compilation : `swift outils/verif-aac.swift`.
import AVFoundation
import Foundation

let reglages: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
                               AVEncoderBitRateKey: 32000]
let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
let url = FileManager.default.temporaryDirectory.appendingPathComponent("verif-\(UUID().uuidString).m4a")
let secondes = 20.0
do {
    var f: AVAudioFile? = try AVAudioFile(forWriting: url, settings: reglages, commonFormat: .pcmFormatFloat32, interleaved: false)
    // Un signal qui ressemble à de la voix : sons modulés et petits silences, écrit par paquets comme le micro
    var n = 0, total = Int(16000 * secondes)
    while n < total {
        let k = min(1365, total - n)
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(k))!
        b.frameLength = AVAudioFrameCount(k)
        for i in 0..<k {
            let t = Double(n + i) / 16000
            let env = max(0, sin(2 * .pi * 1.7 * t))
            b.floatChannelData![0][i] = Float(0.3 * env * (sin(2 * .pi * 220 * t) + 0.5 * sin(2 * .pi * 660 * t)) + Double.random(in: -0.02...0.02))
        }
        try f!.write(from: b)
        n += k
    }
    f = nil // ferme et finalise le fichier, comme envoyerMorceau()
    let taille = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
    let relu = try AVAudioFile(forReading: url)
    let duree = Double(relu.length) / relu.fileFormat.sampleRate
    let wav = Int(16000 * 2 * secondes)
    print("AAC : \(taille / 1024) Ko pour \(Int(secondes)) s (WAV : \(wav / 1024) Ko), relu \(String(format: "%.2f", duree)) s à \(Int(relu.fileFormat.sampleRate)) Hz")
    guard abs(duree - secondes) < 0.2, taille > 20_000, taille < wav / 4 else {
        print("::error::Fichier AAC du clavier incorrect"); exit(1)
    }
} catch {
    print("::error::L'encodeur AAC refuse les réglages du clavier : \(error)"); exit(1)
}
