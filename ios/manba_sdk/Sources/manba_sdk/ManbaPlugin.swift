import AdServices
import Flutter
import Foundation

/// The small native part of Manba: asks iOS for the token that tells which
/// Apple ad brought this install, and gives the SDK a folder that is never
/// backed up. Needs no tracking permission, and reads no advertising ID.
public class ManbaPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "io.manba/sdk", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(ManbaPlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "storageDirectory":
      result(storageDirectory())
    case "installEvidence":
      // Asking for the token can take a moment.
      DispatchQueue.global(qos: .utility).async {
        let evidence = ManbaPlugin.installEvidence()
        DispatchQueue.main.async { result(evidence) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func installEvidence() -> [String: Any] {
    var reply: [String: Any] = ["alreadyInstalled": isOldInstall()]
    do {
      reply["appleToken"] = try AAAttribution.attributionToken()
    } catch {
      // Always on the simulator. On a phone, usually no network.
      reply["unavailable"] = true
    }
    return reply
  }

  /// iOS does not say whether an app was updated. Its Documents folder is made
  /// when it is installed, so one more than a day old at the first open with
  /// Manba almost always means Manba came with an update.
  private static func isOldInstall() -> Bool {
    guard
      let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
      let made = try? folder.resourceValues(forKeys: [.creationDateKey]).creationDate
    else { return false }
    return Date().timeIntervalSince(made) > 24 * 60 * 60
  }

  private func storageDirectory() -> String? {
    guard
      var url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
        .first?.appendingPathComponent("manba", isDirectory: true)
    else { return nil }
    do {
      try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try url.setResourceValues(values)
      return url.path
    } catch {
      return nil
    }
  }
}
