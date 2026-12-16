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
                .disabled(EnergyBenchRunner.shared.isRunning || RenderSelfTestRunner.shared.isRunning)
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

/// Réglages › Pages : mesure automatique. L'app écrit elle-même la même page avec les deux moteurs.
struct EnergyBenchSection: View {
    @AppStorage("energy.bench.minutes") private var minutes = 10
    @Environment(\.dismiss) private var dismiss
    private var bench: EnergyBenchRunner { .shared }

    var body: some View {
        Section {
            Picker("Durée par moteur", selection: $minutes) {
                ForEach(EnergyBenchPlan.minutesChoices, id: \.self) { Text("\($0) min").tag($0) }
            }
            .accessibilityIdentifier("bench.duration")
            Button {
                bench.request(minutesPerEngine: minutes)
                dismiss()
            } label: {
                Label("Lancer la mesure automatique", systemImage: "wand.and.sparkles")
            }
            .disabled(bench.blocked)
            .accessibilityIdentifier("bench.start")
            if let report = bench.lastReport {
                ShareLink(item: report.url) {
                    Label("Partager la mesure automatique", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("bench.share")
                Text(report.headline)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("bench.headline")
            }
            if let error = bench.lastError {
                Text(error).font(.footnote).foregroundStyle(.orange)
            }
        } header: {
            Text("Mesure automatique (Normal et Metal)")
        } footer: {
            Text("Tu ne touches à rien : l'app crée un carnet de test et y écrit elle-même la même page, d'abord avec le moteur Normal, puis Metal, puis Metal, puis Normal (la chauffe pèse autant sur les deux). Elle relève l'énergie toutes les 10 s, supprime le carnet de test, remet ton moteur et crée un rapport comparatif. Durée totale : un peu plus de deux fois la durée choisie. Débranche l'iPad, fixe la luminosité, mode Avion conseillé ; l'écran reste allumé pendant la mesure.")
        }
    }
}

/// Pendant la mesure automatique : bandeau d'avancement et bouton Arrêter ; le reste de l'écran
/// ignore les touchers (un trait ajouté à la main fausserait la comparaison).
struct EnergyBenchOverlay: View {
    private var bench: EnergyBenchRunner { .shared }

    var body: some View {
        if bench.isRunning {
            ZStack(alignment: .top) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {}
                    .accessibilityHidden(true)
                TimelineView(.periodic(from: .now, by: 5)) { context in
                    HStack(spacing: 12) {
                        Image(systemName: "wand.and.sparkles")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Mesure automatique · \(bench.phaseIndex + 1)/\(bench.phaseCount) · \(bench.phaseEngine.title)")
                                .font(.footnote.weight(.semibold))
                            Text(detail(now: context.date))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Button("Arrêter", role: .destructive) { bench.stop() }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("bench.stop")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("bench.banner")
                }
                .padding(.top, 8)
            }
        } else if bench.finishedNotice {
            VStack {
                Button {
                    bench.finishedNotice = false
                } label: {
                    Label("Mesure automatique terminée · rapport dans Réglages › Pages", systemImage: "bolt.badge.checkmark")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
                .accessibilityIdentifier("bench.finished")
                .task {
                    try? await Task.sleep(for: .seconds(8))
                    bench.finishedNotice = false
                }
                Spacer()
            }
        }
    }

    private func detail(now: Date) -> String {
        guard let end = bench.phaseEnd else { return bench.status + " · ne touche à rien" }
        let left = max(0, Int(end.timeIntervalSince(now).rounded()))
        return "\(left / 60) min \(String(format: "%02d", left % 60)) s restantes · ne touche à rien"
    }
}
