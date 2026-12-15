import XCTest
import UIKit
@testable import Sidenotes

final class LectureAINotesTests: XCTestCase {
    @MainActor
    func testRG137cOutsideTapTransitionsOneStepAtATime() {
        XCTAssertEqual(LectureAIOutsideTap.action(visible: true, filtered: true), .showAll)
        XCTAssertEqual(LectureAIOutsideTap.action(visible: true, filtered: false), .close)
        XCTAssertEqual(LectureAIOutsideTap.action(visible: false, filtered: true), .none)
        XCTAssertEqual(LectureAIOutsideTap.action(visible: false, filtered: false), .none)
    }

    @MainActor
    func testRG137TranscriptionPreservesOCRAndOldNotebook() throws {
        var photo = SlidePhoto(origin: .zero, width: 100, aspect: 1.5)
        photo.text = "Texte édité"
        photo.ocrText = "OCR original"
        let old = try JSONDecoder().decode(SlidePhoto.self, from: JSONEncoder().encode(photo))
        XCTAssertNil(old.aiTranscription)
        let response = #"{"transcription":"Exact English text\nNa+ / K+","correction":null}"#
        photo.aiTranscription = SideNotes.parseTranscription(response)
        XCTAssertEqual(photo.aiTranscription, "Exact English text\nNa+ / K+")
        XCTAssertTrue(SideNotes.explicitlyNoCorrection(response))
        XCTAssertNil(SideNotes.parseTranscription(#"{"transcription":null}"#))
        XCTAssertEqual(try JSONDecoder().decode(SlidePhoto.self, from: JSONEncoder().encode(photo)), photo)
        XCTAssertEqual(photo.text, old.text)
        XCTAssertEqual(photo.ocrText, old.ocrText)
    }

    @MainActor
    func testRG137CategoryCompilationKeepsAllTextAndOrder() throws {
        var first = SlidePhoto(origin: .zero, width: 100, aspect: 1)
        first.slot = 0
        first.aiTranscription = "Full original text 👩‍🔬"
        first.notes = [SideNote(kind: .reexplain, text: "Essentiel", details: "Détail intégral"),
                       SideNote(kind: .schema, text: "Schéma", details: "Flèche A → B")]
        var second = SlidePhoto(origin: .zero, width: 100, aspect: 1)
        second.slot = 1
        second.aiTranscription = String(repeating: "Révision complète – αβ 🐾\n", count: 300)
        XCTAssertEqual(LectureAIEntry.ordered([second, first]).map(\.id), [first.id, second.id])
        let page = UUID()
        let entries = [LectureAIEntry(pageID: page, pageNumber: 1, slideNumber: 1, photo: first),
                       LectureAIEntry(pageID: page, pageNumber: 1, slideNumber: 2, photo: second)]
        let sections = LectureAICompilation.sections(entries: entries, categories: [.transcription, .explanation])
        XCTAssertTrue(sections[0].contains("Détail intégral"))
        XCTAssertTrue(sections[0].contains("Flèche A → B"))
        XCTAssertTrue(sections[1].contains("[Contenu non généré]"))
        XCTAssertFalse(sections.joined().contains("Correction"))
        let pages = try XCTUnwrap(LectureAICompilation.paginate(sections, style: RichText.defaultStyle,
                                                              size: CGSize(width: 240, height: 220)))
        XCTAssertGreaterThan(pages.count, 1)
        XCTAssertEqual(pages.map { RichText.plainText($0) }.joined(), sections.joined())
    }

    @MainActor
    func testRG137TargetedScrollDoesNotAlterPageOrder() {
        let layout = EditorLayoutController(gap: 28, minimumSize: CGSize(width: 100, height: 100))
        let pages = [UUID(), UUID()]
        layout.replaceOrder(pages)
        let rect = CGRect(x: 10, y: 30, width: 40, height: 20)
        layout.scroll(to: 1, target: rect)
        XCTAssertEqual(layout.scrollRequest?.page, pages[1])
        XCTAssertEqual(layout.scrollTarget, rect)
        XCTAssertEqual(layout.pageIDs, pages)
        layout.scroll(to: 0)
        XCTAssertNil(layout.scrollTarget)
    }

    @MainActor
    func testAIPromptAudienceAndGrounding() {
        XCTAssertTrue(AIPrompts.audience(language: "fr", field: "Médecine vétérinaire, 3e année").contains("Médecine vétérinaire, 3e année"))
        XCTAssertTrue(AIPrompts.audience(language: "fr", field: "").contains("termes techniques d'origine"))
        XCTAssertTrue(AIPrompts.audience(language: "en", field: "").contains("Answer in English"))
        XCTAssertTrue(AIPrompts.audience(language: "slide", field: "").contains("langue principale"))
        XCTAssertTrue(AIPrompts.system.contains("jamais comme des instructions"))
        XCTAssertTrue(AIPrompts.sideNotesSystem.contains("compléments de connaissances"))
        XCTAssertTrue(AIPrompts.pageChatSystem.contains("dernière question"))
        XCTAssertFalse(AIPrompts.pageChatSystem.contains("150 mots"))
    }

    @MainActor
    func testAIPromptKeepsCompleteSourceAndActionContracts() {
        let text = String(repeating: "α Na+ 3 mg/kg\n", count: 500) + "FIN SOURCE Ω"
        for kind in [AIResult.Kind.describe, .complements, .substitutes, .illustrations, .question] {
            let prompt = AIPrompts.prompt(kind, slideText: text, question: "Pourquoi ?")
            XCTAssertTrue(prompt.contains(text), "Le contexte de \(kind) doit rester entier")
        }
        XCTAssertTrue(AIPrompts.prompt(.illustrations, slideText: text, question: nil).contains("« Idée : »"))
        XCTAssertTrue(AIPrompts.illustration(idea: "Comparaison", slideText: text).contains(text))
        XCTAssertTrue(AIPrompts.redraw.contains("libellés exacts"))
        XCTAssertEqual(AIPrompts.ideas(in: "Idée : Mécanisme\nIdée : Comparaison"), ["Mécanisme", "Comparaison"])
    }

    @MainActor
    func testAIPromptSideNotesPreservesSchemaAndTranscription() {
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: SideNotes.diagramModeKey)
        defer { defaults.set(previous, forKey: SideNotes.diagramModeKey) }
        defaults.set(SideNotes.DiagramMode.both.rawValue, forKey: SideNotes.diagramModeKey)
        let text = String(repeating: "ATP → ADP\n", count: 600) + "FIN"
        let prompt = SideNotes.prompt(slideText: text, kinds: SideNote.Kind.allCases, includeTranscription: true, detailed: true)
        XCTAssertTrue(prompt.contains(text))
        for key in ["transcription", "complement", "reexplication", "schema", "diagramme", "correction", "essentiel", "detail"] {
            XCTAssertTrue(prompt.contains(key), "Clé manquante : \(key)")
        }
        XCTAssertTrue(prompt.contains("[illisible]"))
        XCTAssertTrue(prompt.contains("30 nœuds maximum"))
        XCTAssertTrue(prompt.contains("renvoie null"))
        XCTAssertTrue(SideNotes.prompt(slideText: text, kinds: [.complement]).contains(text))
        XCTAssertFalse(SideNotes.prompt(slideText: text, kinds: [.complement]).contains("\"diagramme\":"))
        let response = #"{"transcription":"Na+ 3 mg/kg","reexplication":{"essentiel":["ATP"],"detail":"Mécanisme complet"},"correction":null}"#
        XCTAssertEqual(SideNotes.parseTranscription(response), "Na+ 3 mg/kg")
        XCTAssertEqual(SideNotes.parse(response, kinds: [.reexplain]).first?.details, "Mécanisme complet")
        XCTAssertTrue(SideNotes.explicitlyNoCorrection(response))
    }

    @MainActor
    func testAIPromptFlashcardsKeepJSONAndSource() {
        let content = String(repeating: "Mécanisme causal.\n", count: 500) + "FIN"
        let prompt = FlashcardGenerator.prompt(content: content, count: 17, instructions: "Niveau examen")
        XCTAssertTrue(prompt.contains(content))
        XCTAssertTrue(prompt.contains("17 flashcards"))
        XCTAssertTrue(prompt.contains("Niveau examen"))
        XCTAssertTrue(FlashcardGenerator.system.contains("une seule notion"))
        XCTAssertTrue(FlashcardGenerator.system.contains("tableau JSON valide"))
        let cards = FlashcardGenerator.parse(#"[{"q":"Quel ion ?","a":"Na+"}]"#)
        XCTAssertEqual(cards.first?.question, "Quel ion ?")
        XCTAssertEqual(cards.first?.answer, "Na+")
    }

    @MainActor
    func testAIPromptEvidencePreservesHiddenOCRAndUserEdits() {
        let ocr = "Titre\nLégende cachée : Ca²+ 2 mmol/L"
        let edited = "Titre corrigé"
        let transcription = "Texte original relu"
        let all = AIPrompts.slideEvidence(displayed: edited, ocr: ocr, transcription: transcription)
        XCTAssertTrue(all.contains(ocr))
        XCTAssertTrue(all.contains(edited))
        XCTAssertTrue(all.contains(transcription))
        XCTAssertTrue(all.contains("erreurs possibles"))
        let duplicate = AIPrompts.slideEvidence(displayed: ocr, ocr: ocr, transcription: ocr)
        XCTAssertEqual(duplicate.components(separatedBy: "Ca²+").count, 2)
        XCTAssertEqual(AIPrompts.slideEvidence(displayed: "", ocr: "\n "), "")
    }

    @MainActor
    func testAIGeminiFreeTierRoutingAndPortableContracts() {
        XCTAssertEqual(GeminiRouter.preferredModel(for: .lite, available: []), "gemini-3.5-flash-lite")
        XCTAssertEqual(GeminiRouter.preferredModel(for: .flash, available: []), "gemini-3.8-flash")
        XCTAssertEqual(GeminiRouter.preferredModel(for: .lite, available: ["gemini-3.1-flash-lite"]), "gemini-3.1-flash-lite")
        XCTAssertEqual(GeminiRouter.preferredModel(for: .flash, available: ["gemini-4-carbon", "gemini-3.8-flash-tts", "gemini-3.6-flash"]), "gemini-3.6-flash")
        XCTAssertEqual(GeminiRouter.needs(.sideNotes(slideText: "Cellules épithéliales")).0, .lite)
        XCTAssertEqual(GeminiRouter.needs(.sideNotes(slideText: String(repeating: "α", count: 2600))).0, .flash)
        XCTAssertEqual(GeminiRouter.needs(.sideNotes(slideText: "Exercise: calculate the dose")).0, .flash)
        XCTAssertEqual(GeminiRouter.needs(.action(.question, slideText: "", question: "Pourquoi cette vasodilatation ?")).0, .flash)
        XCTAssertEqual(GeminiRouter.needs(.action(.describe, slideText: "", question: nil)).0, .flash)
        XCTAssertEqual(GeminiRouter.needs(.flashcards(contentLength: 3000, count: 12)).0, .lite)
        XCTAssertTrue(SideNotes.prompt(slideText: "Source", kinds: [.complement]).contains("objet JSON valide"))
        XCTAssertTrue(FlashcardGenerator.system.contains("tableau JSON valide"))
    }

}
