import Flutter
import PhotosUI
import QuickLook
import UIKit
import UniformTypeIdentifiers

final class AirBridge: NSObject, UIDocumentPickerDelegate, PHPickerViewControllerDelegate,
                       QLPreviewControllerDataSource {
  private let discovery = Discovery()
  private var pending: FlutterResult?
  private var method = ""
  private var preview: NSURL?
  private let files = FileManager.default
  private let bookmarkKey = "receiveFolder"
  private var scopedFolder: URL?
  private let staging = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("Outgoing", isDirectory: true)

  private var presenter: UIViewController? {
    UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .first(where: { $0.activationState == .foregroundActive })?.keyWindow?.rootViewController
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    do {
      switch call.method {
      case "storage":
        let home = try files.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                 appropriateFor: nil, create: true)
        let documents = try files.url(for: .documentDirectory, in: .userDomainMask,
                                      appropriateFor: nil, create: true)
        let inbox = documents.appendingPathComponent("Полученные", isDirectory: true)
        try files.createDirectory(at: inbox, withIntermediateDirectories: true)
        let folder = restoreFolder()
        DispatchQueue.global(qos: .utility).async { self.pruneCache() }
        result(["home": home.path, "folder": (folder ?? inbox).path, "inbox": inbox.path,
                "staging": staging.path])
      case "discover":
        guard let args = call.arguments as? [String: Any],
              let id = args["id"] as? String, let port = args["port"] as? NSNumber else {
          result(FlutterMethodNotImplemented)
          return
        }
        discovery.start(id: id, port: port.int32Value)
        result(discovery.peers())
      case "resetFolder":
        scopedFolder?.stopAccessingSecurityScopedResource()
        scopedFolder = nil
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        result(nil)
      case "files", "folder", "destination", "photos", "videos", "open":
        guard pending == nil, let host = presenter, host.presentedViewController == nil else {
          result(FlutterError(code: "busy", message: "Закройте текущее окно", details: nil))
          return
        }
        if call.method == "open" {
          guard let path = call.arguments as? String else { result(false); return }
          open(URL(fileURLWithPath: path), from: host)
          result(true)
          return
        }
        pending = result
        method = call.method
        if method == "photos" || method == "videos" {
          var config = PHPickerConfiguration()
          config.filter = method == "photos" ? .images : .videos
          config.selectionLimit = 0
          config.selection = .ordered
          config.preferredAssetRepresentationMode = .current
          let picker = PHPickerViewController(configuration: config)
          picker.delegate = self
          host.present(picker, animated: true)
        } else {
          let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: method == "files" ? [.data] : [.folder], asCopy: false)
          picker.allowsMultipleSelection = method == "files"
          picker.delegate = self
          host.present(picker, animated: true)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    } catch {
      result(failure(error))
    }
  }

  private func failure(_ error: Error) -> FlutterError {
    FlutterError(code: "storage", message: error.localizedDescription, details: nil)
  }

  private func finish(_ value: Any) {
    let reply = pending
    pending = nil
    reply?(value)
  }

  private func activate(_ folder: URL) throws {
    let scoped = folder.startAccessingSecurityScopedResource()
    do {
      guard files.isWritableFile(atPath: folder.path) else {
        throw CocoaError(.fileWriteNoPermission)
      }
      let data = try folder.bookmarkData(options: .minimalBookmark,
                                         includingResourceValuesForKeys: nil, relativeTo: nil)
      UserDefaults.standard.set(data, forKey: bookmarkKey)
      scopedFolder?.stopAccessingSecurityScopedResource()
      scopedFolder = scoped ? folder : nil
    } catch {
      if scoped { folder.stopAccessingSecurityScopedResource() }
      throw error
    }
  }

  private func restoreFolder() -> URL? {
    guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }
    do {
      var stale = false
      let folder = try URL(resolvingBookmarkData: data, options: [],
                           relativeTo: nil, bookmarkDataIsStale: &stale)
      try activate(folder)
      return folder
    } catch {
      return nil
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finish([String]())
  }

  func documentPicker(_ controller: UIDocumentPickerViewController,
                      didPickDocumentsAt urls: [URL]) {
    if method == "destination", let folder = urls.first {
      do {
        try activate(folder)
        finish([folder.path])
      } catch {
        finish(failure(error))
      }
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      var paths = [String]()
      do {
        for url in urls {
          let scoped = url.startAccessingSecurityScopedResource()
          defer { if scoped { url.stopAccessingSecurityScopedResource() } }
          var coordinationError: NSError?
          var copy: Result<String, Error>?
          NSFileCoordinator().coordinate(readingItemAt: url, options: [],
                                         error: &coordinationError) { source in
            copy = Result { try self.stage(source, name: url.lastPathComponent) }
          }
          if let error = coordinationError { throw error }
          guard let copy else { throw CocoaError(.fileReadUnknown) }
          paths.append(try copy.get())
        }
        let completed = paths
        DispatchQueue.main.async { self.finish(completed) }
      } catch {
        self.discard(paths)
        DispatchQueue.main.async { self.finish(self.failure(error)) }
      }
    }
  }

  // The provider owns its temporary URL only until the completion handler returns.
  // Import one at a time to keep large video selections off the main thread.
  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    let kind: UTType = method == "photos" ? .image : .movie
    var paths = [String]()
    func next(_ index: Int) {
      guard index < results.count else { finish(paths); return }
      let provider = results[index].itemProvider
      let type = provider.registeredContentTypes.first { $0.conforms(to: kind) } ?? kind
      provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, error in
        do {
          if let error { throw error }
          guard let url else { throw CocoaError(.fileReadUnknown) }
          var name = provider.suggestedName ?? url.lastPathComponent
          if name.isEmpty { name = url.lastPathComponent }
          let ext = url.pathExtension.isEmpty ? type.preferredFilenameExtension : url.pathExtension
          if let ext, (name as NSString).pathExtension.lowercased() != ext.lowercased() {
            name = (name as NSString).deletingPathExtension + "." + ext
          }
          let path = try self.stage(url, name: name)
          DispatchQueue.main.async {
            paths.append(path)
            next(index + 1)
          }
        } catch {
          DispatchQueue.main.async {
            self.discard(paths)
            self.finish(self.failure(error))
          }
        }
      }
    }
    next(0)
  }

  private func stage(_ source: URL, name: String) throws -> String {
    guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else {
      throw CocoaError(.fileWriteInvalidFileName)
    }
    let dir = staging.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try files.createDirectory(at: dir, withIntermediateDirectories: true)
    let dest = dir.appendingPathComponent(name)
    do {
      try files.copyItem(at: source, to: dest)
      return dest.path
    } catch {
      try? files.removeItem(at: dir)
      throw error
    }
  }

  private func discard(_ paths: [String]) {
    for path in paths {
      try? files.removeItem(at: URL(fileURLWithPath: path).deletingLastPathComponent())
    }
  }

  // Only prune our own outgoing copies on launch, never the received documents.
  private func pruneCache() {
    let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
    let dirs = try? files.contentsOfDirectory(at: staging, includingPropertiesForKeys: [.creationDateKey])
    for dir in dirs ?? [] where UUID(uuidString: dir.lastPathComponent) != nil {
      if let values = try? dir.resourceValues(forKeys: [.creationDateKey]),
         let date = values.creationDate, date < cutoff {
        try? files.removeItem(at: dir)
      }
    }
  }

  private func open(_ url: URL, from host: UIViewController) {
    if QLPreviewController.canPreview(url as NSURL) {
      preview = url as NSURL
      let controller = QLPreviewController()
      controller.dataSource = self
      host.present(controller, animated: true)
    } else {
      let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
      sheet.popoverPresentationController?.sourceView = host.view
      sheet.popoverPresentationController?.sourceRect = CGRect(
        x: host.view.bounds.midX, y: host.view.bounds.midY, width: 1, height: 1)
      host.present(sheet, animated: true)
    }
  }

  func numberOfPreviewItems(in controller: QLPreviewController) -> Int { preview == nil ? 0 : 1 }

  func previewController(_ controller: QLPreviewController,
                         previewItemAt index: Int) -> QLPreviewItem { preview! }
}
