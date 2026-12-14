import SwiftUI

/// Mode photo indépendant de la bibliothèque de l'iPhone.
/// Le dernier carnet authentifié peut être repris même hors connexion.
struct DirectPhotoView: View {
    let onFinish: () -> Void
    @State private var service = DirectCaptureService.shared
    @State private var cameraOpen = false
    @State private var queueToDiscard: DirectCaptureService.PendingQueue?

    var body: some View {
        Group {
            if cameraOpen, service.destination != nil {
                LectureCameraView(model: nil, onFinish: onFinish, direct: service)
            } else {
                NavigationStack {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            VStack(alignment: .leading, spacing: 6) {
                                Label("Caméra déportée", systemImage: "camera.fill").font(.title2.bold())
                                Text("Sur l'iPad, ouvre ton carnet et choisis « J'écris, les diapos arrivent » dans Diapos et notes.")
                                    .font(.subheadline).foregroundStyle(.secondary)
                                Text(service.status).font(.footnote.weight(.medium))
                                Button("Reconnecter", systemImage: "arrow.clockwise") { service.reconnectNow() }
                                    .buttonStyle(.bordered)
                            }
                            if let target = service.destination {
                                VStack(alignment: .leading, spacing: 10) {
                                    Label(target.title, systemImage: "book.closed.fill").font(.headline)
                                    Text("\(service.pendingCount) photo(s) en attente").font(.caption)
                                    Button {
                                        cameraOpen = true
                                    } label: {
                                        Label(service.connected ? "Ouvrir la caméra" : "Photographier hors connexion", systemImage: "camera")
                                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                                            .foregroundStyle(Color.white)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(Theme.ink)
                                    .accessibilityIdentifier("directCapture.openCamera")
                                }
                                .padding(14).background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
                            }
                            if service.hasUnsavedCapture {
                                Button("Réessayer l'enregistrement de la dernière photo") { service.retryUnsavedCapture() }
                                    .buttonStyle(.borderedProminent)
                            }
                            if !service.otherQueues.isEmpty { otherQueues }
                            if service.exporting {
                                HStack { ProgressView(); Text("Enregistrement dans Fichiers…").font(.caption) }
                            }
                            if let notice = service.exportNotice {
                                Text(notice).font(.caption).foregroundStyle(.green)
                            }
                            Text("Appareils à proximité").font(.headline)
                            if service.peers.isEmpty {
                                HStack { ProgressView(); Text("Recherche en cours…").font(.subheadline) }
                                Text("Active le Wi-Fi et autorise le réseau local dans les réglages iOS. Aucun réseau commun ni Internet nécessaire.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            ForEach(service.peers) { peer in
                                HStack {
                                    Button { service.select(peer) } label: {
                                        HStack {
                                            Image(systemName: "ipad").font(.title2)
                                            VStack(alignment: .leading) {
                                                Text(peer.label).font(.subheadline.weight(.semibold))
                                                if service.connected && service.destination?.device == peer.id {
                                                    Text("Connecté").font(.caption).foregroundStyle(.green)
                                                } else if service.pairedDevices.contains(peer.id) {
                                                    Text("Jumelé").font(.caption).foregroundStyle(.secondary)
                                                }
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                        }
                                        .padding(12)
                                    }.buttonStyle(PressStyle())
                                    Menu {
                                        Button("Oublier le jumelage", role: .destructive) { service.forget(peer) }
                                    } label: { Image(systemName: "ellipsis.circle").padding(10) }
                                }
                                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                            }
                            let offline = service.pairedDevices.filter { id in !service.peers.contains(where: { $0.id == id }) }
                            if !offline.isEmpty {
                                Text("Appareils jumelés hors ligne").font(.headline)
                                ForEach(offline, id: \.self) { id in
                                    Button { service.selectDevice(id) } label: {
                                        HStack {
                                            Label(service.deviceLabel(id), systemImage: "ipad")
                                            Spacer()
                                            Text("Reconnecter").font(.caption)
                                        }
                                        .padding(12)
                                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                                    }
                                    .buttonStyle(PressStyle())
                                    .disabled(service.hasUnsavedCapture)
                                }
                            }
                            if let error = service.captureError {
                                Text(error).font(.footnote).foregroundStyle(.red)
                            }
                        }
                        .padding(20).frame(maxWidth: 560).frame(maxWidth: .infinity)
                    }
                    .navigationTitle("Caméra déportée")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Fermer", action: onFinish).disabled(service.hasUnsavedCapture)
                        }
                    }
                }
                .foregroundStyle(Theme.ink)
                .background(Theme.panel.ignoresSafeArea())
                .environment(\.colorScheme, .light)
            }
        }
        .tint(.primary)
        .interactiveDismissDisabled()
        .confirmationDialog("Supprimer ces photos de l'iPhone ?", isPresented: Binding(
            get: { queueToDiscard != nil }, set: { if !$0 { queueToDiscard = nil } }
        ), titleVisibility: .visible, presenting: queueToDiscard) { queue in
            Button("Supprimer \(queue.count) photo(s)", role: .destructive) { service.discardQueue(queue); queueToDiscard = nil }
            Button("Garder", role: .cancel) { queueToDiscard = nil }
        } message: { queue in
            Text("Elles n'ont pas encore rejoint « \(queue.target.title) ». Cette action est définitive : pour les conserver, choisis plutôt « Garder dans Fichiers ».")
        }
        .onAppear {
            #if DEBUG
            // Le simulateur UI utilise des diapos d'exemple ; la connexion
            // physique est vérifiée séparément, sans faux état connecté.
            if ProcessInfo.processInfo.arguments.contains("-SidenotesSampleSlides") { return }
            #endif
            service.startBrowsing()
        }
        .onDisappear { service.stop() }
        .onChange(of: service.connected) { _, value in
            if value && service.destination != nil { cameraOpen = true }
        }
        .alert("Comparer le code de jumelage", isPresented: Binding(
            get: { service.pairing != nil }, set: { if !$0 && service.pairing != nil { service.answerPairing(false) } }
        )) {
            Button("Les codes sont identiques") { service.answerPairing(true) }
            Button("Refuser", role: .cancel) { service.answerPairing(false) }
        } message: {
            Text("Vérifie que ce code est aussi affiché sur ton iPad :\n\n\(service.pairing?.code ?? "")")
        }
        .sheet(isPresented: Binding(
            get: { service.offeredDestination != nil }, set: { if !$0 && service.offeredDestination != nil { service.answerDestination(false) } }
        )) {
            VStack(alignment: .leading, spacing: 20) {
                Label("Carnet de destination", systemImage: "book.closed").font(.title2.bold())
                Text(service.offeredDestination?.title ?? "").font(.headline)
                let previousGone = service.destinationState != .present
                if let previous = service.destination, service.pendingCount > 0 {
                    // RG-158 : les photos de l'ancien carnet ne bloquent plus le changement.
                    // RG-169 : s'il a été supprimé sur l'iPad, le dire et proposer d'abord de les envoyer ici.
                    Text(previousGone
                         ? "« \(previous.title) » a été supprimé sur l'iPad\(service.destinationState == .trashed ? " (il est dans sa corbeille)" : ""). Ses \(service.pendingCount) photo(s) sont conservées sur l'iPhone : envoie-les dans ce carnet, ou plus tard dans Fichiers."
                         : "\(service.pendingCount) photo(s) attendent encore « \(previous.title) ». Elles restent sur l'iPhone et partiront quand ce carnet sera rouvert sur l'iPad.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                let offersQueue = service.destination != nil && service.pendingCount > 0
                if offersQueue && previousGone {
                    Button("Envoyer ce carnet et les \(service.pendingCount) photo(s) en attente") {
                        service.answerDestination(true, moveQueued: true)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.indigo)
                    .accessibilityIdentifier("directCapture.acceptDestinationWithQueue")
                }
                if offersQueue && previousGone {
                    Button("Envoyer vers ce carnet seulement") { service.answerDestination(true) }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("directCapture.acceptDestination")
                } else {
                    Button("Envoyer vers ce carnet") { service.answerDestination(true) }
                        .buttonStyle(.borderedProminent)
                        .tint(.indigo)
                        .accessibilityIdentifier("directCapture.acceptDestination")
                }
                if offersQueue && !previousGone {
                    Button("Envoyer aussi les \(service.pendingCount) photo(s) en attente dans ce carnet") {
                        service.answerDestination(true, moveQueued: true)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("directCapture.acceptDestinationWithQueue")
                }
                Button("Annuler", role: .cancel) { service.answerDestination(false) }
                    .buttonStyle(.bordered)
            }
            .foregroundStyle(.primary)
            .tint(.primary)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Color(uiColor: .systemBackground).ignoresSafeArea())
            .presentationBackground(Color(uiColor: .systemBackground))
            .presentationDetents([.medium, .large])
        }
    }
}

extension DirectPhotoView {
    /// RG-158 : photos restées pour un autre carnet ; rien n'est déplacé ni supprimé sans choix explicite.
    fileprivate var otherQueues: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Photos en attente pour d'autres carnets").font(.headline)
            Text("Elles partiront automatiquement quand leur carnet sera rouvert en réception sur l'iPad. Rien n'est supprimé sans ton accord.")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(service.otherQueues) { queue in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Label(queue.target.title, systemImage: queue.state == .present ? "tray.full" : "exclamationmark.triangle")
                            .font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(Self.stateText(queue.state))
                            .font(.caption).foregroundStyle(queue.state == .present ? Color.secondary : Color.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Text("\(queue.count)").font(.caption.monospacedDigit())
                    Menu {
                        if let current = service.destination {
                            Button("Envoyer dans « \(current.title) »", systemImage: "arrow.right.doc.on.clipboard") {
                                service.moveQueue(queue)
                            }
                            .disabled(service.hasUnsavedCapture)
                        }
                        // RG-169 : conserver sans carnet (carnet supprimé, iPad perdu…).
                        Button("Garder dans Fichiers", systemImage: "folder") {
                            Task { await service.exportQueue(queue) }
                        }
                        .disabled(service.exporting)
                        Section {
                            Button("Supprimer ces photos…", systemImage: "trash", role: .destructive) { queueToDiscard = queue }
                        }
                    } label: { Image(systemName: "ellipsis.circle").padding(8) }
                    .menuOrder(.fixed)
                    .accessibilityLabel("Options des photos en attente")
                }
                .padding(12)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    /// RG-169 : où en est le carnet de ces photos.
    static func stateText(_ state: DirectCaptureNotebookState) -> String {
        switch state {
        case .present: return "Partiront à la réouverture de ce carnet sur l'iPad."
        case .trashed: return "Carnet dans la corbeille de l'iPad : restaure-le, envoie-les ailleurs ou garde-les dans Fichiers."
        case .missing: return "Carnet supprimé sur l'iPad : envoie-les dans un autre carnet ou garde-les dans Fichiers."
        }
    }
}

struct DirectCaptureCameraStatus: View {
    let service: DirectCaptureService
    let canSwitch: Bool
    let onSelect: (UUID) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle().fill(service.connected ? Color.green : Color.orange).frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(service.connected ? "Connecté directement" : "Hors connexion · photos conservées")
                        .font(.caption.weight(.semibold))
                    Text(service.destination?.title ?? "Aucun carnet").font(.subheadline).lineLimit(1)
                }
                Spacer()
                Text("\(service.pendingCount) en attente").font(.caption.monospacedDigit())
                Menu {
                    Button("Reconnecter", systemImage: "arrow.clockwise") { service.reconnectNow() }
                    ForEach(service.peers) { peer in
                        Button { onSelect(peer.id) } label: {
                            Label(peer.label, systemImage: service.destination?.device == peer.id ? "checkmark.circle.fill" : "ipad")
                        }
                        .disabled(!canSwitch || service.hasUnsavedCapture)
                    }
                    ForEach(service.pairedDevices.filter { id in !service.peers.contains(where: { $0.id == id }) }, id: \.self) { id in
                        Button { onSelect(id) } label: {
                            Label(service.deviceLabel(id) + " · hors ligne", systemImage: "arrow.clockwise")
                        }
                        .disabled(!canSwitch || service.hasUnsavedCapture)
                    }
                } label: {
                    Image(systemName: "iphone.radiowaves.left.and.right").font(.title3).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Appareils et connexion")
            }
            if service.hasUnsavedCapture {
                Text(service.captureError ?? "Enregistrement impossible").font(.caption).foregroundStyle(.orange)
                Button("Réessayer l'enregistrement") { service.retryUnsavedCapture() }
                    .buttonStyle(.borderedProminent)
            } else if !service.connected || service.status != "Connecté directement" {
                Text(service.status).font(.caption).foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(.white)
        .padding(12)
        .glass(RoundedRectangle(cornerRadius: 16))
    }
}

/// Réception active dans le carnet ouvert, statut accessible sans couvrir les notes.
struct DirectCaptureReceiverStatus: View {
    let model: NotebookEditorModel
    private var service: DirectCaptureService { .shared }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle().fill(service.connected ? Color.green : Color.orange).frame(width: 8, height: 8)
                Text(service.status).font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(service.deliveredCount) reçues").font(.caption.monospacedDigit())
            }
            Text(service.receiverLabel).font(.caption)
            Text("Ouvre Caméra déportée sur l'iPhone et choisis cet appareil. Les photos vont dans ce carnet.")
                .font(.caption).foregroundStyle(.secondary)
            if let error = service.captureError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            HStack {
                Button("Reconnecter", systemImage: "arrow.clockwise") { service.reconnectNow() }.font(.caption)
                Button("Oublier l'iPhone") { service.forgetReceiverPairing() }
                    .font(.caption)
                Spacer()
                Button("Arrêter la réception", role: .destructive) { service.stopReceiving(notebook: model.docID) }
                    .font(.caption)
            }
        }
        .padding(14).background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct DirectCaptureReceiverPrompt: ViewModifier {
    let model: NotebookEditorModel
    private var service: DirectCaptureService { .shared }
    func body(content: Content) -> some View {
        content.alert("Jumeler l'iPhone", isPresented: Binding(
            get: { service.receiverDoc == model.docID && service.pairing != nil },
            set: { if !$0 && service.receiverDoc == model.docID && service.pairing != nil { service.answerPairing(false) } }
        )) {
            Button("Les codes sont identiques") { service.answerPairing(true) }
            Button("Refuser", role: .cancel) { service.answerPairing(false) }
        } message: {
            Text("Vérifie que ce code est aussi affiché sur l'iPhone :\n\n\(service.pairing?.code ?? "")")
        }
    }
}
