import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, UIDocumentPickerDelegate {
  private let backupSizeLimit = 16 * 1024 * 1024
  private var backupResult: FlutterResult?
  private var backupExport: (url: URL, data: Data)?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      FlutterMethodChannel(name: "tyf/backup_documents", binaryMessenger: controller.binaryMessenger)
        .setMethodCallHandler { [weak self, weak controller] call, result in
          guard let self = self, let controller = controller else {
            result(FlutterError(code: "picker", message: "Could not open the file picker.", details: nil))
            return
          }
          self.pickBackupDocument(call, result: result, controller: controller)
        }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func pickBackupDocument(
    _ call: FlutterMethodCall,
    result: @escaping FlutterResult,
    controller: UIViewController
  ) {
    guard backupResult == nil else {
      result(FlutterError(code: "busy", message: "A file dialog is already open.", details: nil))
      return
    }
    let picker: UIDocumentPickerViewController
    switch call.method {
    case "open":
      picker = UIDocumentPickerViewController(documentTypes: ["public.data"], in: .open)
    case "save":
      guard let arguments = call.arguments as? [String: Any],
        let name = arguments["name"] as? String,
        name == (name as NSString).lastPathComponent,
        name.hasSuffix(".tyfbackup"),
        let bytes = arguments["bytes"] as? FlutterStandardTypedData,
        bytes.data.count <= backupSizeLimit
      else {
        result(FlutterError(code: "size", message: "Invalid backup file.", details: nil))
        return
      }
      let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      do {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(name)
        try bytes.data.write(to: url, options: .atomic)
        backupExport = (url, bytes.data)
        picker = UIDocumentPickerViewController(url: url, in: .exportToService)
      } catch {
        try? FileManager.default.removeItem(at: directory)
        result(FlutterError(code: "file", message: "Could not prepare the backup file.", details: nil))
        return
      }
    default:
      result(FlutterMethodNotImplemented)
      return
    }
    backupResult = result
    picker.delegate = self
    var presenter = controller
    while let presented = presenter.presentedViewController {
      presenter = presented
    }
    presenter.present(picker, animated: true)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finishBackupDocument(nil)
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController,
    didPickDocumentsAt urls: [URL]
  ) {
    guard let url = urls.first else {
      finishBackupDocument(nil)
      return
    }
    let expected = backupExport?.data
    DispatchQueue.global(qos: .userInitiated).async {
      let output: Any
      let hasAccess = url.startAccessingSecurityScopedResource()
      defer {
        if hasAccess { url.stopAccessingSecurityScopedResource() }
      }
      do {
        let data = try self.readBackupDocument(url)
        if let expected = expected {
          guard data == expected else { throw CocoaError(.fileReadCorruptFile) }
          output = true
        } else {
          output = FlutterStandardTypedData(bytes: data)
        }
      } catch {
        output = FlutterError(code: "file", message: "Could not read or verify the backup file.", details: nil)
      }
      DispatchQueue.main.async { self.finishBackupDocument(output) }
    }
  }

  private func readBackupDocument(_ url: URL) throws -> Data {
    var result: Result<Data, Error>?
    var coordinationError: NSError?
    NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { file in
      result = Result {
        let handle = try FileHandle(forReadingFrom: file)
        defer { handle.closeFile() }
        var bytes = Data()
        while true {
          let remaining = min(8192, backupSizeLimit - bytes.count + 1)
          let chunk: Data
          if #available(iOS 13.4, *) {
            chunk = try handle.read(upToCount: remaining) ?? Data()
          } else {
            chunk = handle.readData(ofLength: remaining)
          }
          if chunk.isEmpty { return bytes }
          bytes.append(chunk)
          if bytes.count > backupSizeLimit { throw CocoaError(.fileReadTooLarge) }
        }
      }
    }
    if let error = coordinationError { throw error }
    guard let result = result else { throw CocoaError(.fileReadUnknown) }
    return try result.get()
  }

  private func finishBackupDocument(_ value: Any?) {
    let result = backupResult
    backupResult = nil
    if let export = backupExport {
      try? FileManager.default.removeItem(at: export.url.deletingLastPathComponent())
      backupExport = nil
    }
    result?(value)
  }
}
