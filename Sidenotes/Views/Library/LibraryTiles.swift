import SwiftUI
import PDFKit
import UniformTypeIdentifiers

// MARK: - Tuiles

/// Icône de dossier avec symbole ou emoji au centre. Toutes les formes (y compris le dossier
/// historique) occupent le même cadre 100 × 80 ; sur une couleur claire, l'icône passe en foncé.
struct FolderIcon: View {
    let folder: LibraryFolder
    var body: some View {
        FolderShapeIcon(folder: folder, style: Collection2026.folderStyle(folder.style))
    }
}

struct FolderTile: View {
    let folder: LibraryFolder
    let count: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FolderIcon(folder: folder)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .aspectRatio(3 / 4, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    if folder.favorite == true {
                        FavoriteBadge().padding(4)
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(folder.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("\(count) élément\(count > 1 ? "s" : "")").font(.caption).foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
        }
    }
}

/// Couverture de carnet : couleur, aperçu de la 1re diapo, titre.
struct NotebookCover: View {
    @Environment(LibraryStore.self) private var store
    let doc: ScanDocument

    /// Première diapo du carnet (photo posée sur une page, ou ancienne page-diapo).
    private var coverThumbnail: URL? {
        for s in doc.slides {
            if let p = s.photos.first { return store.paths.photoCropped(doc.id, p.id) }
            if s.hasPhoto { return store.croppedURL(doc.id, s.id) }
        }
        return nil
    }

    var body: some View {
        let color = Color(hex: doc.coverHex ?? FolderContentView.coverColors[0])
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [color, color.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing))
                HStack(spacing: 0) {
                    Rectangle().fill(.black.opacity(0.18)).frame(width: 10)
                    Spacer()
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(spacing: 10) {
                    if let url = coverThumbnail {
                        SlideThumbnail(url: url, key: url.lastPathComponent)
                            .aspectRatio(16 / 10, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                            .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                    }
                    Text(doc.title)
                        .font(doc.coverFont == nil ? .system(size: 13, weight: .semibold) : NoteFonts.font(doc.coverFont, size: 13, bold: true))
                        .foregroundStyle(.black.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .padding(.horizontal, 8).padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        .background(.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 6))
                }
                .padding(.leading, 20).padding(.trailing, 12)
            }
            .aspectRatio(3 / 4, contentMode: .fit)
            .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
            .overlay(alignment: .topLeading) {
                if doc.favorite == true {
                    FavoriteBadge().padding(6)
                        .transition(.scale.combined(with: .opacity))
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(doc.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("\(doc.slides.count) page\(doc.slides.count > 1 ? "s" : "") · \(doc.updatedAt.formatted(.relative(presentation: .named)))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .foregroundStyle(.primary)
        }
    }
}


struct DropFramesKey: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Pastille « favori » : petit cœur rose sur fond blanc dépoli, discret et moderne.
struct FavoriteBadge: View {
    var body: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(LinearGradient(colors: [Color(hex: "#FF6F91"), Color(hex: "#E0457B")], startPoint: .top, endPoint: .bottom))
            .frame(width: 24, height: 24)
            .background(.ultraThinMaterial, in: Circle())
            .overlay(Circle().stroke(.white.opacity(0.7), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
            .accessibilityLabel("Favori")
    }
}

/// Corbeille en deux parties : le couvercle s'ouvre au passage du groupe déplacé.
struct TrashDropIcon: View {
    let open: Bool
    var body: some View {
        ZStack(alignment: .top) {
            Path { p in
                p.move(to: CGPoint(x: 4, y: 8)); p.addLine(to: CGPoint(x: 6, y: 23))
                p.addQuadCurve(to: CGPoint(x: 8, y: 24), control: CGPoint(x: 6, y: 24))
                p.addLine(to: CGPoint(x: 15, y: 24)); p.addQuadCurve(to: CGPoint(x: 17, y: 23), control: CGPoint(x: 17, y: 24))
                p.addLine(to: CGPoint(x: 19, y: 8)); p.closeSubpath()
                p.move(to: CGPoint(x: 9, y: 12)); p.addLine(to: CGPoint(x: 9, y: 20))
                p.move(to: CGPoint(x: 14, y: 12)); p.addLine(to: CGPoint(x: 14, y: 20))
            }.stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            Path { p in
                p.move(to: CGPoint(x: 2, y: 7)); p.addLine(to: CGPoint(x: 21, y: 7))
                p.move(to: CGPoint(x: 8, y: 7)); p.addLine(to: CGPoint(x: 8, y: 3))
                p.addLine(to: CGPoint(x: 15, y: 3)); p.addLine(to: CGPoint(x: 15, y: 7))
            }.stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                .rotationEffect(.degrees(open ? -43 : 0), anchor: .topLeading)
                .offset(y: open ? -4 : 0)
        }.accessibilityHidden(true)
    }
}
