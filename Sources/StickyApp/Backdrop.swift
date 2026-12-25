import AppKit
import StickyCore
import UniformTypeIdentifiers

/// The picture under a note's paper (F-28), decoded, with what the veil over it has to know.
struct BackdropImage: Sendable {
    let image: CGImage
    /// Lowest and highest value of each channel in the whole picture, so that resizing the note changes nothing.
    let darkest, lightest: RGB

    /// `size` in points is what it has to fill. `nil` when the file is missing or no image.
    static func load(_ url: URL, filling size: CGSize, scale: CGFloat) -> BackdropImage? {
        guard let natural = ImageFile.size(of: url), let image = ImageFile.thumbnail(of: url, side: side(natural, filling: size) * scale),
              // What shines through the picture may be anything between black and white.
              let onBlack = pixels(of: image, over: 0), let onWhite = pixels(of: image, over: 1),
              let part = middle(of: image, like: size) else { return nil }
        func channel(_ pixels: [UInt8], _ offset: Int, _ pick: (UInt8, UInt8) -> UInt8) -> Double {
            Double(stride(from: offset + 4, to: pixels.count, by: 4).reduce(pixels[offset]) { pick($0, pixels[$1]) }) / 255
        }
        return BackdropImage(
            image: part,
            darkest: RGB(red: channel(onBlack, 0, min), green: channel(onBlack, 1, min), blue: channel(onBlack, 2, min)),
            lightest: RGB(red: channel(onWhite, 0, max), green: channel(onWhite, 1, max), blue: channel(onWhite, 2, max)))
    }

    /// What can be seen of the picture, as a copy of its own in the format of the screen: a note keeps no pixel it does not
    /// show, and Core Animation needs no second copy (N-02).
    private static func middle(of image: CGImage, like size: CGSize) -> CGImage? {
        let (width, height) = (CGFloat(image.width), CGFloat(image.height))
        let scale = min(width / size.width, height / size.height)
        let part = CGSize(width: max(1, (size.width * scale).rounded()), height: max(1, (size.height * scale).rounded()))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(part.width), height: Int(part.height), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.draw(image, in: CGRect(x: ((part.width - width) / 2).rounded(), y: ((part.height - height) / 2).rounded(), width: width, height: height))
        return context.makeImage()
    }

    /// The longer side of a picture that covers `size` completely.
    private static func side(_ natural: CGSize, filling size: CGSize) -> CGFloat {
        let scale = max(size.width / natural.width, size.height / natural.height)
        return min(max(natural.width, natural.height) * scale, CGFloat(Metrics.maximumImageSide))
    }

    /// Small, because single dark dots do not make a letter unreadable; an area does.
    private static func pixels(of image: CGImage, over gray: CGFloat) -> [UInt8]? {
        let side = 32
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let all = CGRect(x: 0, y: 0, width: side, height: side)
        context.setFillColor(red: gray, green: gray, blue: gray, alpha: 1)
        context.fill(all)
        context.interpolationQuality = .medium
        context.draw(image, in: all)
        return context.data.map { Array(UnsafeRawBufferPointer(start: $0, count: side * side * 4)) }
    }
}

extension Paper.Tone {
    @MainActor func veil(over picture: BackdropImage) -> CGFloat {
        veil(darkest: picture.darkest, lightest: picture.lightest,
             contrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 7 : 4.5)
    }
}

/// Decodes one picture after the other, off the main thread: a decoder needs far more memory than the picture it makes, and
/// the heap keeps what several of them needed at once (N-02).
private actor Decoder {
    static let shared = Decoder()
    func load(_ url: URL, filling size: CGSize, scale: CGFloat) -> BackdropImage? {
        guard !Task.isCancelled else { return nil }
        return autoreleasepool { BackdropImage.load(url, filling: size, scale: scale) }
    }
}

/// Lies below the paper of a note, which is then the veil. Fills the note, cutting off what does not fit.
final class BackdropView: NSView {
    /// The picture is there, or is gone.
    var onChange: (() -> Void)?
    /// Pictures and tests cannot wait.
    var loadsAtOnce = false
    private(set) var picture: BackdropImage? {
        didSet {
            layer?.contents = picture?.image
            onChange?()
        }
    }
    private var url: URL?
    /// What `picture` was decoded for, or is being decoded for.
    private var filled: CGSize = .zero
    private var loading: Task<Void, Never>?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        layer?.contentsGravity = .resizeAspectFill
        layer?.masksToBounds = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// `size` is that of the expanded note. While the user drags its edge, the picture that is there is stretched.
    func show(_ url: URL?, filling size: CGSize) {
        if url != self.url {
            self.url = url
            loading?.cancel()
            filled = .zero
            if picture != nil { picture = nil }
        }
        guard let url, size.width > filled.width || size.height > filled.height else { return }
        let size = CGSize(width: max(filled.width, size.width), height: max(filled.height, size.height))
        filled = size
        loading?.cancel()
        if loadsAtOnce { return picture = BackdropImage.load(url, filling: size, scale: 2) }
        // Decoding twenty photos on the main thread would be felt at launch (N-01).
        let scale = window?.backingScaleFactor ?? 2
        loading = Task { [weak self] in
            let picture = await Decoder.shared.load(url, filling: size, scale: scale)
            guard !Task.isCancelled else { return }
            self?.picture = picture
        }
    }
}

/// Asks for a picture and lays it under a note.
@MainActor
enum PicturePanel {
    /// By id: the window may be gone when the answer comes.
    static func ask(for id: UUID, in store: NoteStore) {
        let panel = NSOpenPanel()
        panel.message = L("Choose a picture for the background of the note.")
        panel.prompt = L("Choose")
        panel.allowedContentTypes = [.image]
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            defer { Activation.shared.giveBack(closing: panel) }
            guard response == .OK, let file = panel.url, !use(file, for: id, in: store) else { return }
            let alert = NSAlert()
            alert.messageText = L("The picture could not be read")
            alert.informativeText = file.lastPathComponent
            alert.runModal()
        }
    }

    /// False when the file is not a picture. A copy that cannot be stored is told by the store.
    static func use(_ file: URL, for id: UUID, in store: NoteStore) -> Bool {
        guard let png = (try? Data(contentsOf: file)).flatMap(ImageFile.png) else { return false }
        do {
            let name = try store.addImage(png)
            store.update(id) { $0.picture = name }
        } catch { store.onError?(error) }
        return true
    }
}
