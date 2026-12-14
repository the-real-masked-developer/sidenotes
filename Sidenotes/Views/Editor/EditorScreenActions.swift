import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

extension EditorScreen {
    // MARK: Bas de l'écran

    @ViewBuilder
    var bottomOverlay: some View {
        if model.tool == .text, let box = model.selectedBoxBinding {
            TextBoxStyleBar(box: box, onCommit: { model.commit() }, onDelete: { model.deleteSelectedBox() },
                            shownSize: model.editedBoxShownFontSize,
                            onStep: { model.stepEditedBoxFont(up: $0) })
                .padding(.bottom, 12)
        } else if !model.pageIDs.isEmpty {
            Button { withAnimation(Motion.snappy) { showPages = true } } label: {
                Text("\(model.currentPage + 1) / \(model.pageIDs.count)")
                    .contentTransition(.numericText())
                    .animation(Motion.snappy, value: model.currentPage)
                    .font(.footnote.weight(.semibold)).monospacedDigit()
                    .padding(.horizontal, 14).padding(.vertical, 8)
            }
            .foregroundStyle(.primary)
            .glassCapsule(interactive: true)
            .padding(.bottom, 10)
        } else {
            VStack(spacing: 10) {
                Text("Carnet vide").font(.headline)
                HStack {
                    Button("Page vierge") { model.addBlankPage(.defaultStyle) }.buttonStyle(.bordered)
                    Button("Scanner une diapo") { if Platform.isMac { showRemoteCapture = true } else { showCapture = true } }.buttonStyle(.borderedProminent)
                }
            }
            .padding(20)
            .glass(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.bottom, 200)
        }
    }

    // MARK: Actions

    // MARK: Photo de diapo : rogner / texte / IA

    func handlePhotoRequest() {
        guard let req = model.photoRequest else { return }
        model.photoRequest = nil
        switch req {
        case .editText(let id):
            photoText = id
        case .crop(let id), .ai(let id):
            guard let p = model.photo(id) else { return }
            let paths = store.paths
            let isCrop: Bool = { if case .crop = req { return true } else { return false } }()
            Task {
                guard let review = await ReviewModel.fromPhoto(p, originalURL: paths.photoOriginal(model.docID, p.mediaID),
                                                               croppedURL: paths.photoCropped(model.docID, p.mediaID)) else { return }
                let edit = PhotoEdit(photoID: id, mediaID: p.mediaID, review: review)
                if isCrop { lastEdit = edit; photoEdit = edit } else { lastAI = edit; photoAI = edit }
            }
        }
    }

    /// L'éditeur ferme uniquement après réussite du rendu ; pas de polling ni de délai arbitraire.
    func finishCrop() {
        guard let edit = lastEdit else { return }
        lastEdit = nil
        guard let current = model.photo(edit.photoID), current.mediaID == edit.mediaID else {
            model.toast = "La photo a été améliorée entre-temps. Rouvre le recadrage."
            return
        }
        let original = current.quad
        if edit.review.cropConfirmed, edit.review.quad != original, !edit.review.isProcessing {
            model.applyRecrop(edit.photoID, from: edit.review)
        }
    }

    func finishAI() {
        guard let edit = lastAI else { return }
        lastAI = nil
        model.addAIBlocks(edit.review, below: edit.photoID)
    }

    func openCurrentPage(showAI: Bool) {
        guard let id = model.currentPageID, let slide = model.slide(id) else { return }
        model.saveNow()
        Task {
            let m = await ReviewModel.fromSlide(slide, store: store, docID: model.docID)
            editing = EditSession(model: m, isNew: false, showAI: showAI)
        }
    }

    /// 🖼 : la galerie dans Sidenotes si l'accès est donné (ou pas encore demandé : on le propose),
    /// sinon le sélecteur d'iOS.
    func openGallery(asSlides: Bool) {
        let preferSystem = UserDefaults.standard.bool(forKey: GalleryAccess.systemPickerKey)
        if preferSystem || GalleryAccess.state == .denied {
            photoAsImage = !asSlides
            showPhotoPicker = true
        } else {
            gallery = GallerySheet(asSlides: asSlides)
        }
    }

    /// Photos choisies dans la galerie : diapos (rognage + texte), ou images posées en cascade.
    func insertPicked(_ datas: [Data], asSlides: Bool) {
        for (i, data) in datas.enumerated() {
            if asSlides {
                model.insertCapturedPhoto(data)
            } else if let img = UIImage(data: data) {
                model.insertImage(img, offset: CGFloat(i) * 24)
            }
        }
    }

    func importPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        let asImage = photoAsImage
        Task {
            defer { photoItem = nil }
            guard let data = try? await item.loadTransferable(type: Data.self) else { return }
            if asImage {
                if let img = UIImage(data: data) { model.insertImage(img) }
            } else {
                model.insertCapturedPhoto(data)          // même traitement qu'une photo prise : rognage + texte
            }
        }
    }

    func export(_ format: ExportFormat, pages: [UUID]? = nil) {
        guard !exporting else { return }
        model.saveNow()
        exporting = true
        Task {
            do {
                let urls = try await store.export(model.docID, as: format, pages: pages)
                shareItems = ShareItems(urls: urls, previewPDF: format == .pdf)
            } catch {
                exportError = error.localizedDescription
            }
            exporting = false
        }
    }
}
