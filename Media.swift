import SwiftUI
import AVKit
import PhotosUI
import UniformTypeIdentifiers

// MARK: - Video sending

/// A video picked from Photos, copied to a temporary file so it never has to fit in memory.
struct VideoFile: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { v in SentTransferredFile(v.url) } importing: { received in
            let dst = FileManager.default.temporaryDirectory.appending(path: "pick-" + UUID().uuidString + "." + received.file.pathExtension)
            try? FileManager.default.removeItem(at: dst)
            try FileManager.default.copyItem(at: received.file, to: dst)
            return VideoFile(url: dst)
        }
    }
}

enum Video {
    struct Prepared { let data: Data; let thumb: Data; let width: Int; let height: Int; let durationMs: Int }

    /// Zalo wants an .mp4 with a still thumbnail. With `compress` on the video is re-encoded at 720p.
    static func prepare(_ src: URL, compress: Bool) async -> Prepared? {
        let asset = AVURLAsset(url: src)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let size = try? await track.load(.naturalSize),
              let transform = try? await track.load(.preferredTransform),
              let duration = try? await asset.load(.duration) else { return nil }
        let shown = CGRect(origin: .zero, size: size).applying(transform)

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        guard let frame = try? await generator.image(at: .zero).image,
              let thumb = UIImage(cgImage: frame).jpegData(compressionQuality: 0.7) else { return nil }

        let out = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".mp4")
        let preset = compress ? AVAssetExportPreset1280x720 : AVAssetExportPresetHighestQuality
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { return nil }
        session.outputURL = out
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in session.exportAsynchronously { c.resume() } }
        guard session.status == .completed, let data = try? Data(contentsOf: out, options: .mappedIfSafe) else { return nil }
        try? FileManager.default.removeItem(at: out)
        return Prepared(data: data, thumb: thumb, width: Int(abs(shown.width)), height: Int(abs(shown.height)),
                        durationMs: Int(duration.seconds * 1000))
    }
}

// MARK: - Camera

struct CameraPicker: UIViewControllerRepresentable {
    let picked: (UIImage) -> Void
    @Environment(\.dismiss) var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.picked(img) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

// MARK: - Full-screen viewers

struct Viewable: Identifiable { let url: URL; let isVideo: Bool; var id: String { url.absoluteString } }

struct MediaViewer: View {
    let item: Viewable
    @Environment(\.dismiss) var dismiss
    @State var zoom: CGFloat = 1
    @State var player: AVPlayer?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if item.isVideo {
                VideoPlayer(player: player).ignoresSafeArea()
                    .onAppear { player = AVPlayer(url: item.url); player?.play() }
                    .onDisappear { player?.pause() }
            } else {
                AsyncImage(url: item.url) { $0.resizable().scaledToFit() } placeholder: { ProgressView().tint(.white) }
                    .scaleEffect(zoom)
                    .gesture(MagnifyGesture().onChanged { zoom = max(1, $0.magnification) }.onEnded { _ in withAnimation { zoom = max(1, min(zoom, 4)) } })
                    .onTapGesture(count: 2) { withAnimation { zoom = zoom > 1 ? 1 : 2.5 } }
            }
            HStack(spacing: Theme.Space.panelPair) {
                ShareLink(item: item.url) { GlassCircleLabel(symbol: "square.and.arrow.up") }
                Button { dismiss() } label: { GlassCircleLabel(symbol: "xmark") }.buttonStyle(PressStyle()).accessibilityLabel("Close")
            }
            .padding(Theme.Space.pageList)
        }
    }
}

// MARK: - Pick a chat (forward, new chat)

struct TargetPicker: View {
    let title: String
    var includeFriends = false
    let pick: (Chat) -> Void
    @EnvironmentObject var s: Store
    @ObservedObject var local = Local.shared
    @Environment(\.dismiss) var dismiss
    @State var q = ""

    var options: [Chat] {
        var list = s.chats.filter { $0.id != s.session.ownID }
        if includeFriends {
            let have = Set(list.map(\.id))
            list += s.friends.filter { !have.contains($0.id) }.map {
                Chat(id: $0.id, kind: "user", name: $0.name, last: "", t: Date(timeIntervalSince1970: 0), avatar: $0.avatar)
            }
        }
        guard !q.isEmpty else { return list }
        return list.filter { local.name($0.id, $0.name).localizedStandardContains(q) || $0.name.localizedStandardContains(q) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber().frame(maxWidth: .infinity)
            ScreenTitle(title)
            SearchField(text: $q)
            ScrollView {
                ListPanel {
                    ForEach(options) { c in
                        Button { pick(c); dismiss() } label: {
                            PersonRow(person: Person(id: c.id, name: c.name, avatar: c.avatar), sub: c.isGroup ? "Group" : nil)
                        }
                        .buttonStyle(PressStyle(scale: 1))
                        if c.id != options.last?.id { RowSeparator() }
                    }
                }
                .padding(.bottom, Theme.Space.scrollTail)
            }
        }
        .padding(.horizontal, Theme.Space.pageList)
        .task { if includeFriends && s.friends.isEmpty { await s.loadContacts() } }
    }
}

// MARK: - Image cache

/// Decoded, downsampled pictures kept in memory, so scrolling never waits on the network or a big decode.
final class ImageStore {
    static let shared = ImageStore()
    private let cache = NSCache<NSURL, UIImage>()
    init() { cache.countLimit = 400 }

    func image(_ url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }

    func load(_ url: URL, maxPixel: CGFloat) async -> UIImage? {
        if let hit = image(url) { return hit }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        let img = await Task.detached(priority: .utility) { ImageStore.downsample(data, maxPixel) }.value
        if let img { cache.setObject(img, forKey: url as NSURL) }
        return img
    }

    nonisolated static func downsample(_ data: Data, _ maxPixel: CGFloat) -> UIImage? {
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceShouldCacheImmediately: true,
                                     kCGImageSourceThumbnailMaxPixelSize: maxPixel]
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// A cached picture. Shows nothing until it arrives; put a placeholder behind it.
struct CachedImage: View {
    let url: URL?
    var maxPixel: CGFloat = 600
    var fill = false
    @State private var image: UIImage?

    init(url: URL?, maxPixel: CGFloat = 600, fill: Bool = false) {
        self.url = url; self.maxPixel = maxPixel; self.fill = fill
        _image = State(initialValue: url.flatMap { ImageStore.shared.image($0) })
    }

    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().aspectRatio(contentMode: fill ? .fill : .fit) }
            else { Color.clear }
        }
        .task(id: url) {
            guard let url else { image = nil; return }
            if image == nil { image = await ImageStore.shared.load(url, maxPixel: maxPixel) }
        }
    }
}
