import AppKit

/// Spotify's small covers and artist pictures, kept in memory once loaded, so Stats' wall of 50
/// draws at once when it opens again or switches range, instead of every tile loading anew.
/// One request per picture at a time; `prefetch` warms a whole list as soon as it arrives.
@MainActor
final class SpotifyImageCache {
    static let shared = SpotifyImageCache()

    private let images = NSCache<NSURL, NSImage>()
    private var loading: [URL: Task<NSImage?, Never>] = [:]
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 10
        // Pictures also survive a relaunch on disk, in their own cache, for as long as Spotify's
        // headers allow.
        configuration.urlCache = URLCache(memoryCapacity: 0, diskCapacity: 40 * 1024 * 1024,
                                          directory: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
                                            .appendingPathComponent("MacSpaces/SpotifyImages", isDirectory: true))
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: configuration)
    }()

    private init() { images.countLimit = 600 }

    /// The picture if it's already loaded, for drawing without a placeholder.
    func cached(_ url: URL) -> NSImage? { images.object(forKey: url as NSURL) }

    /// The picture, loading it once however many tiles ask.
    func image(for url: URL) async -> NSImage? {
        if let image = cached(url) { return image }
        if let pending = loading[url] { return await pending.value }
        let session = session
        let task = Task<NSImage?, Never> {
            guard let (data, response) = try? await session.data(from: url),
                  (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true else { return nil }
            return NSImage(data: data)
        }
        loading[url] = task
        let image = await task.value
        loading[url] = nil
        if let image { images.setObject(image, forKey: url as NSURL) }
        return image
    }

    /// Starts loading every picture of a list in the background.
    func prefetch(_ urls: [URL]) {
        for url in urls where cached(url) == nil && loading[url] == nil {
            Task { _ = await image(for: url) }
        }
    }
}
