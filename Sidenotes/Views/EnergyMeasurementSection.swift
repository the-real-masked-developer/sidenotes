import SwiftUI

/// Réglages › Pages : mesure d'énergie intégrée (comparaison des moteurs Normal et Metal).
struct EnergyMeasurementSection: View {
    @AppStorage("energy.measure.minutes") private var minutes = 15
    private var recorder: EnergyRecorder { .shared }

    var body: some View {
        Section {
            if recorder.isRunning {
                // Rafraîchi toutes les 5 s, seulement tant que les réglages sont affichés.
                TimelineView(.periodic(from: .now, by: 5)) { _ in
                    let total = Double(recorder.plannedMinutes * 60)
                    let elapsed = min(recorder.elapsed, total)
                    ProgressView(value: elapsed, total: total) {
                        Text("Mesure en cours · \(EnergyRecorder.engineName)")
                    } currentValueLabel: {
                        Text("Reste environ \(max(1, Int(((total - elapsed) / 60).rounded(.up)))) min · tu peux écrire normalement")
                    }
                    .accessibilityIdentifier("energy.progress")
                }
                Button(role: .destructive) {
                    recorder.stop()
                } label: {
                    Label("Arrêter et créer le rapport", systemImage: "stop.circle")
                }
                .accessibilityIdentifier("energy.stop")
            } else {
                Picker("Durée", selection: $minutes) {
                    ForEach(EnergyTraceReport.durations, id: \.self) { Text("\($0) min").tag($0) }
                }
                .accessibilityIdentifier("energy.duration")
                Button {
                    recorder.start(minutes: minutes)
                } label: {
                    Label("Lancer la mesure", systemImage: "bolt.badge.clock")
                }
                .accessibilityIdentifier("energy.start")
            }
            if let report = recorder.lastReport {
                ShareLink(item: report.url) {
                    Label("Partager le dernier rapport", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("energy.share")
                Text(report.headline)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("energy.headline")
            }
            if let error = recorder.lastError {
                Text(error).font(.footnote).foregroundStyle(.orange)
            }
        } header: {
            Text("Mesure d'énergie")
        } footer: {
            Text("Lance la mesure, puis écris comme d'habitude : l'app note toutes les 10 s la batterie, son processeur, sa mémoire, la température et l'activité graphique. À la fin, un rapport est créé (Fichiers › Sur mon iPad › Sidenotes › Mesures d'énergie). Pour comparer, fais une mesure en Normal puis une en Metal : même page, même luminosité, iPad débranché.")
        }
    }
}

/// Bandeau discret affiché quand une mesure se termine d'elle-même.
struct EnergyFinishedBanner: View {
    private var recorder: EnergyRecorder { .shared }

    var body: some View {
        if recorder.finishedNotice {
            Button {
                recorder.finishedNotice = false
            } label: {
                Label("Mesure d'énergie terminée · rapport dans Réglages › Pages", systemImage: "bolt.badge.checkmark")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityIdentifier("energy.finished")
            .task {
                try? await Task.sleep(for: .seconds(8))
                recorder.finishedNotice = false
            }
        }
    }
}
