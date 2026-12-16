import SwiftUI

/// Réglages › Pages : autotest du rendu sur la carte graphique de l'appareil (rapport partageable).
struct RenderSelfTestSection: View {
    private var runner: RenderSelfTestRunner { .shared }

    var body: some View {
        Section {
            if runner.isRunning {
                ProgressView(value: Double(runner.completed), total: Double(max(1, runner.total))) {
                    Text("Autotest en cours · \(runner.current)")
                } currentValueLabel: {
                    Text("\(runner.completed) / \(runner.total) · garde l'app ouverte")
                }
                .accessibilityIdentifier("selftest.progress")
            } else {
                Button {
                    runner.start()
                } label: {
                    Label("Lancer l'autotest", systemImage: "checklist")
                }
                .disabled(runner.blockedByEnergyMeasurement)
                .accessibilityIdentifier("selftest.start")
                if runner.blockedByEnergyMeasurement {
                    Text("Arrête d'abord la mesure d'énergie : l'autotest fausserait ses relevés.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if let report = runner.lastReport {
                Text(report.headline)
                    .font(.footnote)
                    .foregroundStyle(report.failed > 0 ? Color.orange : Color.secondary)
                    .accessibilityIdentifier("selftest.headline")
                ShareLink(item: report.url) {
                    Label("Partager le rapport d'autotest", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("selftest.share")
            }
            if let error = runner.lastError {
                Text(error).font(.footnote).foregroundStyle(.orange)
            }
        } header: {
            Text("Autotest du rendu")
        } footer: {
            Text("Vérifie en 30 s environ, sur la carte graphique de cet appareil, ce que les tests automatiques ne peuvent pas vérifier sans Mac : trait en direct, surligneur, gomme, lasso, cache des pages, miniatures. Il dessine uniquement des images de test (tes carnets ne sont pas touchés) et mesure quelques temps. Garde l'app ouverte pendant l'autotest. Le rapport est aussi dans Fichiers › Sur mon iPad › Sidenotes › Autotests du rendu.")
        }
    }
}
