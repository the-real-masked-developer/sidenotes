import SwiftUI
import PencilKit
import Observation

struct EditorCompanionNudge: Equatable { var photo: UUID; var message: String; var token: Int }

/// Propriétaire de l'état des traitements photo/OCR/IA. Les opérations de
/// placement et de persistance sont des commandes explicites du coordinateur.
@MainActor @Observable
final class EditorCaptureController {
    @ObservationIgnored private let ocrMembership = LibraryObservedMembership()
    @ObservationIgnored private let notesMembership = LibraryObservedMembership()
    var pendingOCR: Set<UUID> = [] { didSet { ocrMembership.replace(pendingOCR) } }
    private(set) var pendingNotes: Set<UUID> = [] { didSet { notesMembership.replace(pendingNotes) } }

    func isRecognizing(_ id: UUID) -> Bool { ocrMembership.contains(id) }
    func isWritingNotes(_ id: UUID) -> Bool { notesMembership.contains(id) }
    func retainPhotoObservers(_ ids: Set<UUID>) {
        ocrMembership.retainObservers(ids)
        notesMembership.retainObservers(ids)
    }
    var pendingCaptureRequest: CaptureRequest?
    var waitingCapture: CaptureRequest?
    var receivedCaptureToken = 0
    @ObservationIgnored private var handledRequests: Set<UUID> = []
    var newSlideBanner: Int?
    @ObservationIgnored private(set) var reservedSlots: [UUID: Set<Int>] = [:]
    private(set) var chatBusy: Set<UUID> = []
    var companionNudge: EditorCompanionNudge?
    var companionPhoto: UUID?
    @ObservationIgnored private var lastNudge: Date = .distantPast
    @ObservationIgnored private var nudgeCount = 0

    func reserve(page: UUID, slot: Int) { reservedSlots[page, default: []].insert(slot) }

    func release(page: UUID, slot: Int) {
        reservedSlots[page]?.remove(slot)
        if reservedSlots[page]?.isEmpty == true { reservedSlots[page] = nil }
    }

    /// Décodage, détection et rognage hors thread principal ; un seul pipeline
    /// partagé par les captures libres, le cours et les demandes distantes.
    static func prepare(data: Data, chosen: Quad? = nil, autoCrop: Bool = true,
                        enhance: Bool, thorough: Bool = false) async -> (Quad, UIImage)? {
        await Task.detached(priority: .userInitiated) { () -> (Quad, UIImage)? in
            guard let cg = ImageProcessor.uprightImage(from: data) else { return nil }
            let quad = chosen ?? (autoCrop ? (QuadDetector.detect(in: cg, thorough: thorough) ?? .full) : .full)
            guard let crop = ImageProcessor.crop(cg, quad: quad, enhance: enhance) else { return nil }
            return (quad, crop)
        }.value
    }

    /// Une demande IA en cours n'est pas réémise pour la même page.
    func beginChat(page: UUID) -> Bool { chatBusy.insert(page).inserted }
    func finishChat(page: UUID) { chatBusy.remove(page) }
    func receive(current: CaptureRequest?, device: String, now: Date) -> CaptureRequest? {
        var received: CaptureRequest?
        if let w = waitingCapture, current?.id != w.id {
            waitingCapture = nil
            receivedCaptureToken += 1
            received = w
        }
        if let r = current, CaptureRequestRules.shouldAnswer(requestDevice: r.device, myDevice: device, requestDate: r.date,
                                                               now: now, alreadyHandled: handledRequests.contains(r.id)) {
            if pendingCaptureRequest?.id != r.id { pendingCaptureRequest = r }
        } else if pendingCaptureRequest != nil {
            pendingCaptureRequest = nil
        }
        return received
    }

    func markHandled(_ id: UUID) {
        handledRequests.insert(id)
        pendingCaptureRequest = nil
    }

    func declinePending() {
        if let request = pendingCaptureRequest { markHandled(request.id) }
    }

    func nudge(for id: UUID, photo: SlidePhoto?, enabled: Bool, automaticNotes: Bool, cooldown: TimeInterval, now: Date) {
        companionPhoto = id
        guard enabled, let p = photo,
              now.timeIntervalSince(lastNudge) > cooldown else { return }
        let describe = ["Tu veux décrire cette diapo ? :)", "Je t'explique cette diapo ? :)", "Des notes sur celle-ci ? :)"]
        var message: String?
        if p.notes.isEmpty, !pendingNotes.contains(id), !automaticNotes {
            message = describe[nudgeCount % describe.count]
        } else if !p.showText, !p.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            message = "J'ai lu le texte de la diapo. Je l'affiche ? :)"
        }
        guard let message else { return }
        lastNudge = now
        nudgeCount += 1
        companionNudge = EditorCompanionNudge(photo: id, message: message, token: nudgeCount)
    }


    func answerChat(page: UUID, question: String, context: String,
                    messages: [AIChatMessage], image: UIImage?, system: String) async -> AIChatMessage {
        defer { finishChat(page: page) }
        let history = messages.suffix(9).dropLast().map { ($0.role == .user ? "Étudiant : " : "Assistant : ") + $0.text }
            .joined(separator: "\n")
        let prompt = AIPrompts.sourceContext(context.isEmpty ? "(pas de texte reconnu)" : context, label: "Contenu de la page")
            + (history.isEmpty ? "" : AIPrompts.sourceContext(history, label: "Conversation précédente"))
            + "Dernière question de l'étudiant : \(question)"
        do {
            let result = try await AIText.complete(system: system, prompt: prompt, image: image,
                                                   job: .action(.question, slideText: context, question: question))
            return AIChatMessage(role: .ai, text: result.text.trimmingCharacters(in: .whitespacesAndNewlines))
        } catch {
            return AIChatMessage(role: .ai, text: "⚠️ " + error.localizedDescription)
        }
    }

    func recognize(photo id: UUID, image: UIImage) async -> String? {
        defer { pendingOCR.remove(id) }
        guard let cg = image.cgImage else { return nil }
        return await TextRecognizer.recognize(cg)
    }

    func beginNotes(photo id: UUID) -> Bool { pendingNotes.insert(id).inserted }
    func finishNotes(photo id: UUID) { pendingNotes.remove(id) }

}
