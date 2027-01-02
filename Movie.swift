import AVFoundation
import UIKit
import ImageIO

/// Writes a list of images to a silent H.264 .mp4 (used by cards and GIFs).
final class MovieWriter {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".mp4")
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let width: Int, height: Int

    init?(width: Int, height: Int) {
        self.width = width; self.height = height
        guard let w = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return nil }
        writer = w
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height])
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height])
        writer.add(input)
        guard writer.startWriting() else { return nil }
        writer.startSession(atSourceTime: .zero)
    }

    /// `time` is in seconds. Transparent pixels come out white.
    func add(_ image: CGImage, at time: Double) async -> Bool {
        while !input.isReadyForMoreMediaData {
            if writer.status != .writing { return false }
            try? await Task.sleep(for: .milliseconds(5))
        }
        guard let pool = adaptor.pixelBufferPool else { return false }
        var made: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
        guard let buffer = made else { return false }
        CVPixelBufferLockBaseAddress(buffer, [])
        if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height, bitsPerComponent: 8,
                               bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) {
            let all = CGRect(x: 0, y: 0, width: width, height: height)
            ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            ctx.fill(all)
            ctx.draw(image, in: all)
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        return adaptor.append(buffer, withPresentationTime: CMTime(seconds: time, preferredTimescale: 600))
    }

    func finish(at end: Double) async -> URL? {
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(seconds: end, preferredTimescale: 600))
        await writer.finishWriting()
        return writer.status == .completed ? url : nil
    }
}

enum GIF {
    static func isAnimated(_ data: Data) -> Bool {
        CGImageSourceCreateWithData(data as CFData, nil).map { CGImageSourceGetCount($0) > 1 } ?? false
    }

    /// Keeps each frame's own delay; short loops repeat until the video is at least 2 seconds.
    static func video(_ data: Data) async -> URL? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let first = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        let delays: [Double] = (0..<count).map { i in
            let all = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any]
            let gif = all?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let d = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double).flatMap { $0 > 0 ? $0 : nil }
                ?? gif?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.1
            return d < 0.02 ? 0.1 : d
        }
        let total = delays.reduce(0, +)
        let loops = max(1, min(20, Int((2 / total).rounded(.up))))
        let scale = min(1, 720 / Double(max(first.width, first.height)))
        func even(_ v: Int) -> Int { max(2, Int(Double(v) * scale) / 2 * 2) }
        guard let movie = MovieWriter(width: even(first.width), height: even(first.height)) else { return nil }
        var time = 0.0
        for _ in 0..<loops {
            for i in 0..<count {
                guard let frame = CGImageSourceCreateImageAtIndex(source, i, nil),
                      await movie.add(frame, at: time) else { return nil }
                time += delays[i]
            }
        }
        return await movie.finish(at: time)
    }
}
