"""Plan de partitionnement des XCTest et contrôle strict des résultats."""
import argparse
from collections import Counter
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
# CI-05 : isoler les suites longues (iOS 27.2) après deux échecs AX
# sur des méthodes différentes. Une compilation, cinq petits groupes UI
# et le groupe d'encre séparé ; aucune réduction de la couverture.
GROUPS = json.loads("""{"clavier-collage":["testPasteTextFromOtherApp","testKeyboardFastTypingNoRollback","testKeyboardOverflowKeepsEverything","testPersistenceAfterRelaunch","testNewPageLikePrevious"],"compagnon-couvertures":["testCompanionDance","testCoverLabelChoice","testCompanionMenu","testKeyboardPageTitleStyle","testEnergyMeasurementReport"],"creation-carnets":["testNewNotebookSheetDarkMode","testCreateCourseFromNewNotebook","testCreateExactPortraitLectureNotebook","testCreateExactLandscapeFreeNotebook","testHorizonsCollectionGallery"],"navigation-pages":["testTapOpensNotebook","testLongPressSelects","testItemMenuAndFavorite","testPagesPanelAndSettingsScreens","testRG121ReorderPageWithLastPageActive"],"navigation-outils":["testDrawUndoRedo","testFloatingBarToggle","testHighlighterInFloatingBar","testLectureModeAndAIPanel","testLectureNotebookAtCreation"]}""")
TEST_PATTERN = re.compile(r"^\s*func (test\w+)\s*\(", re.MULTILINE)


def methods(directory):
    return [
        name
        for path in sorted(directory.rglob("*.swift"))
        for name in TEST_PATTERN.findall(path.read_text(encoding="utf-8"))
    ]


def plan(root=ROOT):
    ui = methods(root / "UITests")
    ink = methods(root / "InkTests")
    assigned = [name for names in GROUPS.values() for name in names]
    if not ui or not ink or Counter(ui) != Counter(assigned) or len(set(assigned)) != len(assigned):
        raise ValueError("Partition UI incomplète ou dupliquée : "
                         f"manquants={Counter(ui) - Counter(assigned)}, "
                         f"en trop={Counter(assigned) - Counter(ui)}")
    if len(set(ink)) != len(ink) or set(ink) & set(ui):
        raise ValueError("Noms de tests d'encre dupliqués : préciser les identifiants.")
    shards = [{"group": "encre-rendu", "filters": ["SidenotesInkTests"], "expected": ink}]
    shards.extend(
        {"group": group,
         "filters": [f"SidenotesUITests/SidenotesUITests/{name}" for name in names],
         "expected": names}
        for group, names in GROUPS.items()
    )
    return {"include": shards}


def verify(expected, summary, log):
    # Le résultat de xcodebuild et le décompte xcresult doivent tous deux réussir.
    if not expected or any(summary.get(key) != value for key, value in {
        "totalTestCount": len(expected), "passedTests": len(expected),
        "failedTests": 0, "skippedTests": 0,
    }.items()):
        raise ValueError(f"Résultats incomplets ou non verts : {summary}")
    passed = re.findall(r"Test Case '-\[[^ ]+ (test\w+)\]' passed", log)
    if Counter(passed) != Counter(expected):
        raise ValueError(f"Tests réussis inattendus : {Counter(passed) - Counter(expected)} ; "
                         f"absents : {Counter(expected) - Counter(passed)}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=["plan", "verify"])
    parser.add_argument("--expected")
    parser.add_argument("--summary", type=Path)
    parser.add_argument("--log", type=Path)
    args = parser.parse_args()
    if args.command == "plan":
        print(json.dumps(plan(), separators=(",", ":")))
    else:
        verify(json.loads(args.expected), json.loads(args.summary.read_text()),
               args.log.read_text(errors="replace"))
        print("Tous les tests du groupe ont réussi.")


if __name__ == "__main__":
    main()
