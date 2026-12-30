#if os(iOS)
import ImageIO
import SwiftUI
import UIKit
import os

/// A portrait and a comic panel have distinct identities, even when their names match.
@available(iOS 17, *)
public struct ArtworkRequest: Hashable, Sendable {
    fileprivate enum Source: Hashable, Sendable {
        case portrait(URL)
        case comic(String)
    }

    fileprivate let source: Source
    fileprivate let maxPixels: Int

    public init(portrait: URL, maxPixels: Int = .max) {
        source = .portrait(portrait)
        self.maxPixels = max(1, maxPixels)
    }

    init(comic id: String) {
        source = .comic(id)
        // Bundled panels are already capped at 1224 px wide. A cover can be reused in the reader.
        maxPixels = .max
    }
}

@available(iOS 17, *)
public struct ArtworkBitmap: Sendable {
    public let image: UIImage
    let paper: ComicPaper?
    fileprivate let resolution: Int
    fileprivate let cost: Int
}

@available(iOS 17, *)
public actor ArtworkImageStore {
    public static let shared = ArtworkImageStore()

    // The lock covers bookkeeping only. A cache hit must never wait for an AVIF decode.
    private struct Cache: Sendable {
        var images: [ArtworkRequest.Source: ArtworkBitmap] = [:]
        var order: [ArtworkRequest.Source] = []
        var cost = 0
        var generation: UInt64 = 0
        var visibleLoads = 0
        var resumePrefetch = ContinuousClock.now

        mutating func lookup(_ request: ArtworkRequest) -> ArtworkBitmap? {
            guard let entry = images[request.source], entry.resolution >= request.maxPixels else { return nil }
            order.removeAll { $0 == request.source }
            order.append(request.source)
            return entry
        }

        mutating func insert(_ bitmap: ArtworkBitmap, for request: ArtworkRequest) {
            let limit = 72 * 1024 * 1024
            guard bitmap.cost <= limit else { return }
            if let old = images[request.source] {
                guard old.resolution < bitmap.resolution else { return }
                cost -= old.cost
                order.removeAll { $0 == request.source }
            }
            images[request.source] = bitmap
            order.append(request.source)
            cost += bitmap.cost
            while cost > limit, let first = order.first {
                order.removeFirst()
                cost -= images.removeValue(forKey: first)?.cost ?? 0
            }
        }
    }

    private nonisolated let cache = OSAllocatedUnfairLock(initialState: Cache())

    private init() {
        // One observer for the lifetime of the process singleton.
        _ = NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification,
                                                    object: nil, queue: nil) { [cache] _ in
            cache.withLock { state in
                state = Cache(generation: state.generation &+ 1, visibleLoads: state.visibleLoads,
                              resumePrefetch: .now + .seconds(15))
            }
        }
    }

    public nonisolated func cached(_ request: ArtworkRequest) -> ArtworkBitmap? {
        cache.withLock { $0.lookup(request) }
    }

    public nonisolated func load(_ request: ArtworkRequest) async -> ArtworkBitmap? {
        if let hit = cached(request) { return hit }
        let generation = cache.withLock { state in
            state.visibleLoads += 1
            return state.generation
        }
        defer { cache.withLock { $0.visibleLoads -= 1 } }
        return await prepare(request, generation: generation, prefetch: false)
    }

    fileprivate nonisolated func prefetch(_ request: ArtworkRequest) async {
        let generation = cache.withLock { state in
            ContinuousClock.now >= state.resumePrefetch ? state.generation : nil
        }
        guard let generation, cached(request) == nil else { return }
        _ = await prepare(request, generation: generation, prefetch: true)
    }

    // No suspension between the second lookup and insertion. Concurrent requests for
    // the same pixels coalesce, and cancelled offscreen work is skipped before decoding.
    private func prepare(_ request: ArtworkRequest, generation: UInt64, prefetch: Bool) -> ArtworkBitmap? {
        // Drop queued lookahead if another tab has since submitted a visible miss.
        if prefetch && cache.withLock({ $0.generation != generation || $0.visibleLoads > 0 }) { return nil }
        guard !Task.isCancelled else { return nil }
        if let hit = cached(request) { return hit }
        assert(!Thread.isMainThread)
        guard let bitmap = Self.decode(request) else { return nil }
        // A warning can arrive while ImageIO is drawing. Complete the visible request
        // without repopulating the cache with work submitted before the warning.
        cache.withLock { state in
            if state.generation == generation { state.insert(bitmap, for: request) }
        }
        return bitmap
    }

    private static func decode(_ request: ArtworkRequest) -> ArtworkBitmap? {
        let provider: CGImageSource?
        let comic: Bool
        switch request.source {
        case .portrait(let url):
            provider = CGImageSourceCreateWithURL(url as CFURL, nil)
            comic = false
        case .comic(let id):
            guard let bytes = NSDataAsset(name: "Comic-" + id)?.data else { return nil }
            provider = CGImageSourceCreateWithData(bytes as CFData, nil)
            comic = true
        }
        guard let provider,
              let source = CGImageSourceCreateImageAtIndex(provider, 0, [kCGImageSourceShouldCache: false] as CFDictionary),
              !Task.isCancelled else { return nil }

        // The bundled artwork is upright. Render directly into independent pixels:
        // an ImageIO thumbnail may still invoke the AVIF provider at layer commit.
        let scale = min(1, CGFloat(request.maxPixels) / CGFloat(max(source.width, source.height)))
        let width = max(1, Int((CGFloat(source.width) * scale).rounded()))
        let height = max(1, Int((CGFloat(source.height) * scale).rounded()))
        let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: format)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let bitmap = context.makeImage() else { return nil }
        return ArtworkBitmap(image: UIImage(cgImage: bitmap), paper: comic ? ComicPaper.sample(bitmap) : nil,
                             resolution: scale == 1 ? .max : request.maxPixels,
                             cost: bitmap.bytesPerRow * bitmap.height)
    }
}

/// Hold a visible image across eviction, releasing it when the lazy cell disappears.
@available(iOS 17, *)
public struct ArtworkImageView<Content: View>: View {
    private let request: ArtworkRequest
    private let neighbors: [ArtworkRequest]
    private let isActive: Bool
    private let failureMessage: String?
    private let content: (ArtworkBitmap?) -> Content
    @State private var displayed: (request: ArtworkRequest, bitmap: ArtworkBitmap?)?

    public init(_ request: ArtworkRequest, neighbors: [ArtworkRequest] = [], isActive: Bool = true,
                failureMessage: String? = nil,
                @ViewBuilder content: @escaping (ArtworkBitmap?) -> Content) {
        self.request = request
        self.neighbors = neighbors
        self.isActive = isActive
        self.failureMessage = failureMessage
        self.content = content
    }

    public var body: some View {
        let store = ArtworkImageStore.shared
        let current = displayed?.request == request
        let bitmap = current ? displayed?.bitmap : store.cached(request)
        content(bitmap)
            .overlay {
                // A nil bitmap is also normal while a new request is loading.
                if current, bitmap == nil, let failureMessage {
                    SunTzuStatusView(.error, message: failureMessage)
                }
            }
            .task(id: isActive ? request : nil) {
                guard isActive else { return }
                if !current {
                    let ready: ArtworkBitmap?
                    if let bitmap { ready = bitmap }
                    else { ready = await store.load(request) }
                    guard !Task.isCancelled else { return }
                    displayed = (request, ready)
                }
                guard !neighbors.isEmpty else { return }
                // Wait until the visible cards have submitted their work before looking ahead.
                do { try await Task.sleep(for: .milliseconds(65)) } catch { return }
                for neighbor in neighbors {
                    guard !Task.isCancelled else { return }
                    await store.prefetch(neighbor)
                }
            }
            .onDisappear { displayed = nil }
    }
}
#endif
