import AVFoundation
import AVKit
import Flutter
import UIKit

public class OndeNativePlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "onde/native", binaryMessenger: registrar.messenger())
    let plugin = OndeNativePlugin()
    plugin.assetKey = { registrar.lookupKey(forAsset: $0) }
    registrar.addMethodCallDelegate(plugin, channel: channel)
  }

  private var assetKey: (String) -> String = { $0 }
  private var intro: AVAudioPlayer?

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "playNative":
      guard let args = call.arguments as? [String: Any],
            let urlString = args["url"] as? String,
            let url = URL(string: urlString) else {
        result(FlutterError(code: "ARG", message: "url manquante", details: nil))
        return
      }
      let ua = args["userAgent"] as? String ?? ""
      let start = args["start"] as? Double ?? 0
      DispatchQueue.main.async {
        self.present(url: url, userAgent: ua, start: start, result: result)
      }
    case "introSound":
      let name = (call.arguments as? [String: Any])?["name"] as? String ?? ""
      guard let path = Bundle.main.path(forResource: assetKey("assets/intro_\(name).m4a"), ofType: nil) else {
        result(-1)
        return
      }
      // « ambient » : respecte le bouton silencieux et ne coupe pas la musique en cours
      try? AVAudioSession.sharedInstance().setCategory(.ambient)
      intro = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
      result(intro?.play() == true ? Int((intro?.currentTime ?? 0) * 1000) : -1)
    case "introPosition":
      result(intro?.isPlaying == true ? Int((intro?.currentTime ?? 0) * 1000) : -1)
    case "stopIntro":
      intro?.setVolume(0, fadeDuration: 0.3)
      result(true)
    case "getIcon":
      result(UIApplication.shared.alternateIconName != nil)
    case "setIcon":
      let alt = (call.arguments as? [String: Any])?["alt"] as? Bool ?? false
      guard UIApplication.shared.supportsAlternateIcons else {
        result(FlutterError(code: "ICON", message: "Icônes alternatives non supportées", details: nil))
        return
      }
      UIApplication.shared.setAlternateIconName(alt ? "AppIconAlt" : nil) { error in
        if let error = error {
          result(FlutterError(code: "ICON", message: error.localizedDescription, details: nil))
        } else {
          result(true)
        }
      }
    case "backupWrite":
      guard let args = call.arguments as? [String: Any],
            let name = args["name"] as? String,
            let content = args["content"] as? String else {
        result(FlutterError(code: "ARG", message: "arguments manquants", details: nil))
        return
      }
      do {
        let dir = try backupDir()
        try content.write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
        result("Fichiers › Sur mon iPhone › UTOPIA")
      } catch {
        result(FlutterError(code: "BACKUP", message: error.localizedDescription, details: nil))
      }
    case "backupRead":
      let name = (call.arguments as? [String: Any])?["name"] as? String ?? ""
      if let dir = try? backupDir(), let s = try? String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8) {
        result(s)
      } else {
        result(nil)
      }
    case "backupPick":
      DispatchQueue.main.async { self.pick(result: result) }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func backupDir() throws -> URL {
    let docs = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    let dir = docs.appendingPathComponent("UTOPIA", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  private var pickResult: FlutterResult?

  /// Choisir un fichier de sauvegarde (iCloud Drive, Fichiers…).
  private func pick(result: @escaping FlutterResult) {
    guard let top = topController() else {
      result(nil)
      return
    }
    pickResult = result
    let picker = UIDocumentPickerViewController(documentTypes: ["public.json", "public.text", "public.data"], in: .import)
    picker.delegate = self
    picker.allowsMultipleSelection = false
    top.present(picker, animated: true)
  }

  private func topController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let windows = scenes.flatMap { $0.windows }
    var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }

  /// Lecteur iOS natif : bouton AirPlay intégré, lecture HLS / MP4.
  private func present(url: URL, userAgent: String, start: Double, result: @escaping FlutterResult) {
    try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    try? AVAudioSession.sharedInstance().setActive(true)
    var options: [String: Any] = [:]
    if !userAgent.isEmpty {
      options["AVURLAssetHTTPHeaderFieldsKey"] = ["User-Agent": userAgent]
    }
    let asset = AVURLAsset(url: url, options: options)
    let player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
    player.allowsExternalPlayback = true
    player.usesExternalPlaybackWhileExternalScreenIsActive = true

    let controller = OndePlayerController()
    controller.player = player
    controller.allowsPictureInPicturePlayback = false
    controller.modalPresentationStyle = .fullScreen
    var answered = false
    controller.onClose = { [weak player] in
      guard !answered else { return }
      answered = true
      let t = player?.currentTime().seconds ?? 0
      player?.pause()
      result(t.isFinite ? t : 0)
    }
    guard let top = topController() else {
      result(FlutterError(code: "UI", message: "Écran introuvable", details: nil))
      return
    }
    top.present(controller, animated: true) {
      if start > 0 {
        player.seek(to: CMTime(seconds: start, preferredTimescale: 600))
      }
      player.play()
    }
  }
}

class OndePlayerController: AVPlayerViewController {
  var onClose: (() -> Void)?

  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    if isBeingDismissed || presentingViewController == nil {
      onClose?()
      onClose = nil
    }
  }
}

extension OndeNativePlugin: UIDocumentPickerDelegate {
  public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let r = pickResult
    pickResult = nil
    guard let url = urls.first else {
      r?(nil)
      return
    }
    let ok = url.startAccessingSecurityScopedResource()
    defer { if ok { url.stopAccessingSecurityScopedResource() } }
    r?(try? String(contentsOf: url, encoding: .utf8))
  }

  public func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    pickResult?(nil)
    pickResult = nil
  }
}
