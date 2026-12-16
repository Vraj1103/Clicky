@preconcurrency import ScreenCaptureKit
import AppKit
import CuefinCore
import ImageIO
import UniformTypeIdentifiers
import Vision

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    static var underPointer: NSScreen? {
        let mouse = NSEvent.mouseLocation
        return screens.first(where: { $0.frame.contains(mouse) }) ?? main
    }
}

struct CaptureArea: Equatable, Sendable {
    let index: Int
    let id: CGDirectDisplayID
    let display: CGRect
    let frame: CGRect
    let scale: CGFloat
    var canvas: CuefinCore.Canvas { .init(frame: frame) }

    init(index: Int, id: CGDirectDisplayID, display: CGRect, frame: CGRect, scale: CGFloat) {
        self.index = index
        self.id = id
        self.display = display
        self.frame = frame
        self.scale = scale
    }

    @MainActor init(_ screen: NSScreen, index: Int, region: CGRect? = nil) throws {
        let frame = region?.integral ?? screen.frame
        guard screen.frame.contains(frame), frame.width >= 32, frame.height >= 32, screen.displayID != 0 else {
            throw AppIssue("Select an area at least 32 points wide and high.")
        }
        self.init(index: index, id: screen.displayID, display: screen.frame,
                  frame: frame, scale: screen.backingScaleFactor)
    }

    @MainActor var stillConnected: Bool {
        NSScreen.screens.contains { $0.displayID == id && $0.frame == display && $0.backingScaleFactor == scale }
    }
}

struct FrameCapture: Sendable {
    let area: CaptureArea
    let image: ScreenImage
    let sample: SceneSample?
}

@MainActor
protocol ScreenReading {
    func capture(_ areas: [CaptureArea], excluding: Set<String>, sample: Bool) async throws -> [FrameCapture]
}

@MainActor
struct DesktopCapture: ScreenReading {
    static func areas(for mode: CaptureMode, region: CGRect? = nil) throws -> [CaptureArea] {
        if mode == .off { return [] }
        guard let chosen = NSScreen.underPointer else { throw AppIssue("No display is available.") }
        if mode == .region {
            guard let region, let screen = NSScreen.screens.first(where: { $0.frame.contains(region) })
            else { throw AppIssue("Select a new area on one display.") }
            return [try CaptureArea(screen, index: 1, region: region)]
        }
        var screens = [chosen]
        if mode == .all {
            screens += NSScreen.screens.filter { $0.displayID != chosen.displayID }
            guard screens.count <= 6 else { throw AppIssue("Choose one display or a region when using more than six displays.") }
        }
        return try screens.enumerated().map { try CaptureArea($0.element, index: $0.offset + 1) }
    }

    func capture(_ areas: [CaptureArea], excluding: Set<String>, sample: Bool) async throws -> [FrameCapture] {
        if areas.isEmpty { return [] }
        guard CGPreflightScreenCaptureAccess() else {
            throw AppIssue("Allow Screen Recording in Privacy and reopen Cuefin, or choose No screen.")
        }
        try Task.checkCancellation()
        do {
            let shareable = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let pid = ProcessInfo.processInfo.processIdentifier
            let hidden = shareable.applications.filter {
                $0.processID == pid || excluding.contains($0.bundleIdentifier.lowercased())
            }
            let pointer = NSEvent.mouseLocation
            var result: [FrameCapture] = []
            for area in areas {
                try Task.checkCancellation()
                guard area.stillConnected, let display = shareable.displays.first(where: { $0.displayID == area.id }) else {
                    throw AppIssue("Display layout changed. Ask again on the display you want to share.")
                }
                let filter = SCContentFilter(display: display, excludingApplications: hidden, exceptingWindows: [])
                let config = SCStreamConfiguration()
                let resolution = area.canvas.rasterSize(scale: area.scale, longestSide: areas.count > 2 ? 1280 : 1568)
                config.width = Int(resolution.width)
                config.height = Int(resolution.height)
                config.showsCursor = false
                config.sourceRect = area.canvas.sourceRect(in: area.display)
                let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                let cursor = area.frame.contains(pointer) ? area.canvas.modelPoint(pointer) : nil
                let capture = try await Self.encode(image, area: area, cursor: cursor, sample: sample)
                result.append(capture)
            }
            return result
        } catch let issue as AppIssue { throw issue }
        catch is CancellationError { throw CancellationError() }
        catch { throw AppIssue("Couldn’t capture the display. Check Screen Recording in Privacy and reopen Cuefin.") }
    }

    nonisolated static func encode(_ image: CGImage, area: CaptureArea, cursor: CGPoint?, sample: Bool) async throws -> FrameCapture {
        let bytes = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw CuefinError.invalidImage
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.84] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CuefinError.invalidImage }
        return FrameCapture(area: area, image: ScreenImage(index: area.index, jpeg: bytes as Data, cursor: cursor),
                            sample: sample ? sceneSample(image) : nil)
    }

    nonisolated static func sceneSample(_ image: CGImage) -> SceneSample? {
        let width = SceneSample.columns, height = SceneSample.rows
        var pixels = [UInt8](repeating: 0, count: width * height)
        let success = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return success ? SceneSample(pixels) : nil
    }

    nonisolated static func refine(_ marks: [Mark], captures: [FrameCapture]) async -> [Mark] {
        var result = marks
        for frame in captures where marks.contains(where: { $0.screen == frame.area.index && $0.type == .point && $0.label != nil }) {
            guard !Task.isCancelled else { return marks }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .fast
            request.usesLanguageCorrection = false
            let handler = VNImageRequestHandler(data: frame.image.jpeg, options: [:])
            guard (try? handler.perform([request])) != nil else { continue }
            let anchors = (request.results ?? []).compactMap { item -> TextAnchor? in
                guard let match = item.topCandidates(1).first, match.confidence >= 0.45 else { return nil }
                let bounds = item.boundingBox
                return TextAnchor(text: match.string,
                                  position: CGPoint(x: bounds.midX * 1000, y: (1 - bounds.midY) * 1000))
            }
            result = result.map { $0.screen == frame.area.index ? $0.aligned(to: anchors) : $0 }
        }
        return result
    }
}
