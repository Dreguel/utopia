import AVFoundation
import AVKit
import Flutter
import UIKit
import UserNotifications

public class OndeNativePlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "onde/native", binaryMessenger: registrar.messenger())
    let plugin = OndeNativePlugin()
    plugin.assetKey = { registrar.lookupKey(forAsset: $0) }
    registrar.addMethodCallDelegate(plugin, channel: channel)
    registrar.addApplicationDelegate(plugin)
    Telechargements.I.demarre()
  }

  /// iOS a fini des téléchargements pendant que l'appli dormait.
  public func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String, completionHandler: @escaping () -> Void) -> Bool {
    guard identifier == "com.dreguel.onde.telechargements" else { return false }
    Telechargements.I.reveille(completionHandler)
    return true
  }

  private var assetKey: (String) -> String = { $0 }
  private var intro: AVAudioPlayer?
  private var playStatus: NSKeyValueObservation?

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
        self.present(url: url, userAgent: ua, start: start, pip: args["pip"] as? Bool ?? false, result: result)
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
      if introView != nil, let p = introPlayer {
        let t = p.currentTime().seconds
        result(t.isFinite ? Int(max(0, t) * 1000) : -1)
        return
      }
      result(intro?.isPlaying == true ? Int((intro?.currentTime ?? 0) * 1000) : -1)
    case "introVideo":
      let args = call.arguments as? [String: Any]
      playIntroVideo(
        args?["name"] as? String ?? "", sound: args?["sound"] as? Bool ?? true,
        end: Double(args?["end"] as? Int ?? 0) / 1000,
        gap: [args?["gapFrom"] as? Int, args?["gapTo"] as? Int].compactMap { $0 }.map { Double($0) / 1000 }, result: result)
    case "stopIntro":
      intro?.setVolume(0, fadeDuration: 0.3)
      if introView != nil {
        introPlayer?.pause()
        closeIntroVideo(true)
      }
      result(true)
    case "notifyAt":
      let a = call.arguments as? [String: Any]
      let id = "utopia-\(a?["id"] as? Int ?? 0)"
      let center = UNUserNotificationCenter.current()
      center.requestAuthorization(options: [.alert, .sound]) { ok, _ in
        guard ok else { return DispatchQueue.main.async { result(false) } }
        let c = UNMutableNotificationContent()
        c.title = a?["title"] as? String ?? "UTOPIA"
        c.body = a?["body"] as? String ?? ""
        c.sound = .default
        let wait = max(1, Double(a?["at"] as? Int ?? 0) / 1000 - Date().timeIntervalSince1970)
        center.add(UNNotificationRequest(identifier: id, content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false))) { e in
          DispatchQueue.main.async { result(e == nil) }
        }
      }
    case "notifyCancel":
      let id = "utopia-\((call.arguments as? [String: Any])?["id"] as? Int ?? 0)"
      UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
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
    case "dlFile":
      let a = call.arguments as? [String: Any] ?? [:]
      Telechargements.I.recoit(a["file"] as? [[String: Any]] ?? [], ua: a["ua"] as? String ?? "", wifi: a["wifi"] as? Bool ?? true, pause: a["pause"] as? Bool ?? false) { c in
        DispatchQueue.main.async { result(c) }
      }
    case "reglages":
      if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
      result(true)
    case "eveil":
      Eveil.I.regle((call.arguments as? [String: Any])?["on"] as? Bool ?? false)
      result(true)
    case "dlEtat":
      Telechargements.I.etat { e in DispatchQueue.main.async { result(e) } }
    case "place":
      let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
      result(v?.volumeAvailableCapacityForImportantUsage)
    case "sansSauvegarde":
      if let path = (call.arguments as? [String: Any])?["path"] as? String {
        var url = URL(fileURLWithPath: path)
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? url.setResourceValues(v)
      }
      result(true)
    case "backupPick":
      DispatchQueue.main.async { self.pick(result: result) }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // ---- Intro en vidéo, par-dessus l'appli (les touchers passent au travers : Flutter gère « passer »)
  private var introView: IntroVideoView?
  private var introPlayer: AVPlayer?
  private var introAnswer: FlutterResult?
  private var introObserver: Any?
  private var introGap: Any?

  private func playIntroVideo(_ name: String, sound: Bool, end: Double, gap: [Double], result: @escaping FlutterResult) {
    closeIntroVideo(false)
    guard end > 0, let host = topController()?.view.window,
          let path = Bundle.main.path(forResource: assetKey("assets/intro_\(name).mp4"), ofType: nil) else {
      result(false)
      return
    }
    try? AVAudioSession.sharedInstance().setCategory(.ambient)
    let player = AVPlayer(url: URL(fileURLWithPath: path))
    player.isMuted = !sound
    player.allowsExternalPlayback = false
    let view = IntroVideoView(frame: host.bounds)
    view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.backgroundColor = UIColor(red: 8 / 255, green: 8 / 255, blue: 14 / 255, alpha: 1)
    view.isUserInteractionEnabled = false
    view.playerLayer.player = player
    view.playerLayer.videoGravity = .resizeAspectFill
    host.addSubview(view)
    introView = view
    introPlayer = player
    introAnswer = result
    introObserver = player.addBoundaryTimeObserver(
      forTimes: [NSValue(time: CMTime(seconds: end, preferredTimescale: 600))], queue: .main
    ) { [weak self] in self?.closeIntroVideo(true) }
    if gap.count == 2 {
      // L'image s'efface de gap[0] à gap[1], le son continue : l'appli dessine ce plan elle-même
      introGap = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 60), queue: .main) { [weak self] t in
        self?.introView?.isHidden = t.seconds >= gap[0] && t.seconds < gap[1]
      }
    }
    player.play()
    // Rien au bout de 3 s : l'intro dessinée prend le relais
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self, weak player] in
      guard let self = self, let p = player, self.introPlayer === p, self.introView != nil, p.currentTime().seconds < 0.05 else { return }
      self.closeIntroVideo(false)
    }
  }

  /// Retire l'image ; l'écho du son se termine derrière.
  private func closeIntroVideo(_ ok: Bool) {
    if let o = introObserver { introPlayer?.removeTimeObserver(o) }
    introObserver = nil
    if let g = introGap { introPlayer?.removeTimeObserver(g) }
    introGap = nil
    introView?.removeFromSuperview()
    introView = nil
    if !ok { introPlayer = nil }
    introAnswer?(ok)
    introAnswer = nil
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
  private func present(url: URL, userAgent: String, start: Double, pip: Bool, result: @escaping FlutterResult) {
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
    controller.allowsPictureInPicturePlayback = pip
    if pip {
      controller.delegate = self
      if #available(iOS 14.2, *) { controller.canStartPictureInPictureAutomaticallyFromInline = true }
    }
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
      // On a touché « AirPlay » : la liste des appareils s'ouvre toute seule
      if !pip, let hote = controller.contentOverlayView {
        let choix = AVRoutePickerView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        choix.prioritizesVideoDevices = true
        choix.alpha = 0.02
        hote.addSubview(choix)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
          (choix.subviews.first { $0 is UIButton } as? UIButton)?.sendActions(for: .touchUpInside)
        }
      }
    }
    // Fichier refusé : on ferme et on le dit, au lieu de laisser une image barrée
    let item = player.currentItem
    playStatus = item?.observe(\.status, options: [.new]) { [weak self, weak controller] i, _ in
      guard i.status == .failed else { return }
      DispatchQueue.main.async {
        self?.playStatus = nil
        guard !answered else { return }
        answered = true
        player.pause()
        controller?.dismiss(animated: true)
        result(FlutterError(code: "FORMAT", message: i.error?.localizedDescription ?? "illisible", details: nil))
      }
    }
  }
}

class IntroVideoView: UIView {
  override class var layerClass: AnyClass { AVPlayerLayer.self }
  var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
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

/// Mini-fenêtre : le lecteur reste ouvert derrière, on y revient en touchant la fenêtre.
extension OndeNativePlugin: AVPlayerViewControllerDelegate {
  public func playerViewControllerShouldAutomaticallyDismissAtPictureInPictureStart(_ c: AVPlayerViewController) -> Bool { false }
  public func playerViewController(
    _ c: AVPlayerViewController,
    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler done: @escaping (Bool) -> Void
  ) { done(true) }
}
