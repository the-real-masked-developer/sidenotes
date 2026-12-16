import SwiftUI

/// RG-180 : réglage de la sensibilité de la capture automatique des diapos, avec une jauge en
/// direct (comme le test d'un micro). La jauge montre à quel point la vue actuelle diffère de la
/// dernière diapo photographiée ; une photo est prise quand elle dépasse le seuil deux fois de suite.
struct CaptureSensitivityPanel: View {
    @ObservedObject var camera: CameraService
    let manual: Bool
    @State private var level = CaptureSensitivity.standardLevel
    @Environment(\.dismiss) private var dismiss

    private var standard: Bool { level == CaptureSensitivity.standardLevel }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    meter
                    slider
                    Button {
                        level = CaptureSensitivity.standardLevel
                        camera.setCaptureLevel(nil)
                    } label: {
                        Label("Réglage d'origine", systemImage: "arrow.counterclockwise")
                    }
                    .disabled(standard)
                    .accessibilityIdentifier("lecture.sensitivity.reset")
                    Text("Laisse la même diapo : la barre doit rester sous le trait, même si quelqu'un passe devant. Quand une nouvelle diapo arrive, elle doit le dépasser. Place le seuil entre les deux. Le prof masqué, les bandes de l'écran et l'écran noir restent ignorés quel que soit le réglage.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("Sensibilité de la capture")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
            }
        }
        .onAppear {
            level = camera.captureLevel
            camera.measuringChange = true
        }
        .onDisappear { camera.measuringChange = false }
    }

    private var meter: some View {
        let value = camera.changeLevel
        let above = value.map { $0 >= level } ?? false
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Changement perçu").font(.headline)
                Spacer()
                Text(value.map { "\(Int($0))" } ?? "–")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(above ? Color.orange : Color.secondary)
                    .accessibilityIdentifier("lecture.sensitivity.value")
            }
            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.18))
                    Capsule()
                        .fill(above ? Color.orange : Color.green)
                        .frame(width: max(0, min(1, (value ?? 0) / 100)) * width)
                        .animation(.easeOut(duration: 0.25), value: value)
                    Rectangle()
                        .fill(Color.primary)
                        .frame(width: 3, height: 26)
                        .offset(x: min(max(0, level / 100 * width - 1.5), width - 3))
                        .accessibilityHidden(true)
                }
            }
            .frame(height: 18)
            Text(status(value: value, above: above))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var slider: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Seuil de capture").font(.headline)
                Spacer()
                Text(standard ? "Réglage d'origine" : "\(Int(level))")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: $level, in: CaptureSensitivity.levelRange, step: 1) {
                Text("Seuil de capture")
            } minimumValueLabel: {
                Text("Très sensible").font(.caption2)
            } maximumValueLabel: {
                Text("Peu sensible").font(.caption2)
            }
            .accessibilityIdentifier("lecture.sensitivity.slider")
            .onChange(of: level) { _, value in camera.setCaptureLevel(value) }
        }
    }

    private func status(value: Double?, above: Bool) -> String {
        if manual { return "Mode « Quand je veux » : aucune photo automatique, la jauge est en pause." }
        if camera.changeHidden { return "Diapo trop cachée pour mesurer : attends qu'elle se dégage." }
        guard let value else { return "En attente : cadre la diapo. La jauge démarre après la première photo." }
        if above { return "Au-dessus du seuil : une photo sera prise si ça dure (2 analyses de suite)." }
        return value < 1 ? "Aucun changement : même diapo." : "Sous le seuil : pas de photo."
    }
}
