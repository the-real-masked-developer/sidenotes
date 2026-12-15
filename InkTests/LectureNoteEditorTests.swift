import XCTest
import SwiftUI
import UIKit
@testable import Sidenotes

/// RG-178 : zones clavier du mode diapo (blocs en L autour de chaque diapo).
final class LectureNoteEditorTests: XCTestCase {
    /// Une ligne plus longue que le bloc élargissait l'éditeur (taille « naturelle » d'un UITextView
    /// sans défilement), centré par SwiftUI : le texte glissait vers la gauche, sur la diapo.
    @MainActor
    func testRG178LongTextStaysInItsKeyboardZoneBesideTheSlide() throws {
        var template = LectureTemplate()
        template.count = 4
        template.keyboardNotes = true
        let page = template.pageSize
        let region = try XCTUnwrap(template.noteRegions.first)
        let layout = LectureNoteLayout(index: 0, region: region)
        let cutout = try XCTUnwrap(layout.cutout, "Bloc en L : la diapo occupe le coin haut gauche")

        // Premier paragraphe bien plus long que le bloc sur une seule ligne (comme sur la capture).
        let long = String(repeating: "ef ed edc\"dc\"dczeczd ze eccze ", count: 8) + "\nEd ed ed ddd"
        var box = TextBox(text: long, center: CGPoint(x: layout.bounds.midX, y: layout.bounds.midY), colorHex: "#000000")
        box.lectureNoteLayout = layout
        box.width = layout.innerSize.width

        let root = TextBoxesLayer(boxes: .constant([box]), selectedID: .constant(nil), focusID: .constant(nil),
                                  interactive: true, onAdd: { _ in }, onFinish: { _ in }, onDelete: { _ in },
                                  onCommit: {}, pageWidth: page.width, pageHeight: page.height)
            .frame(width: page.width, height: page.height, alignment: .topLeading)
            .ignoresSafeArea()
        let host = UIHostingController(rootView: root)
        host.safeAreaRegions = []
        let parent = UIViewController()
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: CGRect(origin: .zero, size: page))
        }
        window.rootViewController = parent
        window.isHidden = false
        defer {
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
            window.isHidden = true
            window.rootViewController = nil
        }
        parent.addChild(host)
        parent.view.addSubview(host.view)
        host.didMove(toParent: parent)
        host.view.frame = CGRect(origin: .zero, size: page)

        func find(_ view: UIView) -> UITextView? {
            if let text = view as? UITextView, text.accessibilityLabel == "Notes de la diapo 1" { return text }
            for child in view.subviews { if let found = find(child) { return found } }
            return nil
        }
        var editor: UITextView?
        let deadline = Date().addingTimeInterval(3)
        repeat {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            editor = find(host.view)
            if editor != nil { break }
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        } while Date() < deadline
        let text = try XCTUnwrap(editor, "Éditeur de la zone clavier absent")
        text.layoutIfNeeded()

        // L'éditeur garde exactement la taille du bloc, malgré le texte long.
        XCTAssertEqual(text.bounds.width, layout.bounds.width, accuracy: 1)
        XCTAssertEqual(text.bounds.height, layout.bounds.height, accuracy: 1)
        let frame = text.convert(text.bounds, to: host.view)
        XCTAssertEqual(frame.minX, layout.bounds.minX, accuracy: 1, "Le bloc ne glisse pas vers la gauche")
        XCTAssertEqual(frame.minY, layout.bounds.minY, accuracy: 1)

        // Les premières lignes commencent à droite de la diapo, jamais dessus.
        let manager = text.layoutManager
        manager.ensureLayout(for: text.textContainer)
        XCTAssertGreaterThan(manager.numberOfGlyphs, 0)
        let firstLine = manager.lineFragmentUsedRect(forGlyphAt: 0, effectiveRange: nil)
        XCTAssertGreaterThanOrEqual(text.textContainerInset.left + firstLine.minX, cutout.width - 1,
                                    "Texte écrit sur la diapo au lieu de la zone de notes")
        XCTAssertGreaterThanOrEqual(frame.minX + text.textContainerInset.left + firstLine.minX,
                                    layout.bounds.minX + cutout.width - 1)
    }
}
