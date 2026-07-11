//
//  FileCache.swift
//  Voca
//
//  Created by liujie on 2026/1/27.
//

import Foundation
import UniformTypeIdentifiers
import Defaults

actor FileCache {

	nonisolated let folder: URL
	init(folder: URL) {
		self.folder = folder
	}
	init(named folderName: String) {
		let url = AppGroup.containerURL.appendingPathComponent(
			folderName,
			conformingTo: .folder
		)
		self.folder = url
	}

	static let `default` = FileCache(named: "cache")

	@inline(__always) private var fileManager: FileManager { .default }

	/// `"word-tts/index.json"` → `"word-tts/{userID}-index.json"`
	nonisolated static func filePrefixedKey(_ key: String) -> String {
		guard let id = Defaults[.user]?.id else {
			return key
		}
		if let lastSlash = key.lastIndex(of: "/") {
			let dir = key[...lastSlash]
			let file = key[key.index(after: lastSlash)...]
			return "\(dir)\(id)-\(file)"
		}
		return "\(id)-\(key)"
	}

	private func fileURL(for key: String) -> URL {
		folder.appendingPathComponent(Self.filePrefixedKey(key), conformingTo: .data)
	}

	private func folderURL(named name: String) -> URL {
		folder.appendingPathComponent(name, conformingTo: .folder)
	}

	func deleteFolder(named name: String) {
		do {
			let folderURL = folderURL(named: name)
			try deleteFolder(at: folderURL)
		} catch {
			Logger
				.fault(
					"[FileCache] Failed to delete folder named \(name) at \(folder), error: \(error.localizedDescription)"
				)
		}
	}

	private func deleteFolder(at folderURL: URL) throws {
		let fm = FileManager.default

		// 可选：先判断是否存在
		guard fm.fileExists(atPath: folderURL.path) else { return }

		// 删除整个目录（递归）
		try fm.removeItem(at: folderURL)
	}

	func delete<K>(for key: K) where K: RawRepresentable, K.RawValue == String {
		delete(for: key.rawValue)
	}

	func delete(for key: String) {
		do {
			let fileURL = fileURL(for: key)
			try fileManager.removeItem(at: fileURL)
		} catch {
			Logger
				.fault(
					"[FileCache] Failed to delete data for key '\(key)', error: \(error.localizedDescription)"
				)
		}
	}

	func save<T: Encodable, K: RawRepresentable>(data: T, for key: K)
	where K.RawValue == String {
		save(data: data, for: key.rawValue)
	}

	func save<T: Encodable>(data: T, for key: String) {
		do {

			let data = try JSONEncoder().encode(data)

			let fileURL = fileURL(for: key)
			createFolderIfNeeded(url: fileURL.deletingLastPathComponent())
			try data.write(to: fileURL)
		} catch {
			Logger
				.fault(
					"[FileCache] Failed to save data for key '\(key)', error: \(error.localizedDescription)"
				)
		}
	}
	func load<T: Decodable, K: RawRepresentable>(for key: K) throws -> T
	where K.RawValue == String {
		try load(for: key.rawValue)
	}
	func load<T: Decodable>(for key: String) throws -> T {
		do {
			let fileURL = fileURL(for: key)
			let data = try Data(contentsOf: fileURL)
			return try JSONDecoder().decode(T.self, from: data)
		} catch {
			Logger
				.fault(
					"[FileCache] Failed to load data for key '\(key)', error: \(error.localizedDescription)"
				)
			throw error
		}
	}

	private func createFolderIfNeeded(url: URL) {
		try? fileManager
			.createDirectory(at: url, withIntermediateDirectories: true)
	}
}
