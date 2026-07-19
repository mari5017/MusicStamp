//
//  Song.swift
//  MusicStamp
//
//  Created by 藤平真里奈 on 2026/03/28.
//

import Foundation

struct StickerSong: Hashable {
    let id: String
    let title: String
    let artistName: String
    let artworkURL: URL?
    let previewURL: URL?
}

actor PreviewAudioLoader {
    static let shared = PreviewAudioLoader()

    private let session = URLSession(configuration: .ephemeral)
    private var cache: [URL: Data] = [:]
    private var inFlightTasks: [URL: Task<Data, Error>] = [:]

    func preload(url: URL?) async {
        _ = try? await data(for: url)
    }

    func preload(urls: [URL]) async {
        for url in urls {
            await preload(url: url)
        }
    }

    func data(for url: URL?) async throws -> Data {
        guard let url else {
            throw URLError(.badURL)
        }

        if let cachedData = cache[url] {
            return cachedData
        }

        if let inFlightTask = inFlightTasks[url] {
            return try await inFlightTask.value
        }

        let task = Task<Data, Error> { [session] in
            let (data, _) = try await session.data(from: url)
            return data
        }

        inFlightTasks[url] = task

        do {
            let data = try await task.value
            cache[url] = data
            inFlightTasks[url] = nil
            return data
        } catch {
            inFlightTasks[url] = nil
            throw error
        }
    }
}
