import AVFoundation
import Foundation
import Network
import UIKit

/// Téléchargements confiés à iOS : ils continuent appli en arrière-plan, écran éteint, ou fermée par le système.
/// (Si on la ferme soi-même en la balayant, iOS les arrête : ils reprennent à la prochaine ouverture.)
/// Un seul fichier à la fois : la session n'ouvre qu'une connexion par serveur.
final class Telechargements: NSObject, URLSessionDownloadDelegate {
  static let I = Telechargements()
  private let q = OperationQueue()
  private var fini: (() -> Void)? // à appeler quand iOS nous a réveillés
  private var vus: [String: (Int64, Date, Double)] = [:] // reçu, quand, vitesse
  private var prises: [String: URLSessionDownloadTask] = [:]
  private var arrets: Set<String> = [] // en train de s'arrêter : iOS prépare de quoi reprendre
  private var pret = false
  private var attente: (([[String: Any]], String, Bool, Bool), (Bool) -> Void)?
  private var wifiLa = true
  private let reseau = NWPathMonitor()
  private lazy var session: URLSession = {
    let c = URLSessionConfiguration.background(withIdentifier: "com.dreguel.onde.telechargements")
    c.httpMaximumConnectionsPerHost = 1
    c.sessionSendsLaunchEvents = true
    c.isDiscretionary = false
    c.timeoutIntervalForRequest = 60
    return URLSession(configuration: c, delegate: self, delegateQueue: q)
  }()

  override init() {
    super.init()
    q.maxConcurrentOperationCount = 1
    reseau.pathUpdateHandler = { [weak self] p in self?.q.addOperation { self?.wifiLa = p.status == .satisfied && !p.isExpensive } }
    reseau.start(queue: DispatchQueue(label: "utopia.reseau"))
  }

  // ---- Mémoire : ce qu'on veut, et où ça en est (relu si iOS relance l'appli en fond)
  private let m = UserDefaults.standard
  private var file: [[String: Any]] {
    get { m.array(forKey: "dl.file") as? [[String: Any]] ?? [] }
    set { m.set(newValue, forKey: "dl.file") }
  }
  private var etats: [String: [String: Any]] {
    get { m.dictionary(forKey: "dl.etats") as? [String: [String: Any]] ?? [:] }
    set { m.set(newValue, forKey: "dl.etats") }
  }
  private var pause: Bool {
    get { m.bool(forKey: "dl.pause") }
    set { m.set(newValue, forKey: "dl.pause") }
  }

  private func note(_ cle: String, _ v: [String: Any]) {
    var e = etats
    e[cle] = (e[cle] ?? [:]).merging(v) { $1 }
    etats = e
  }

  private func chemin(_ x: [String: Any]) -> URL { URL(fileURLWithPath: x["chemin"] as? String ?? "") }
  private func reprise(_ x: [String: Any]) -> URL { chemin(x).appendingPathExtension("reprise") }
  private func taille(_ u: URL) -> Int64 { ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.int64Value ?? 0 }
  private func element(_ cle: String) -> [String: Any]? { file.first { $0["cle"] as? String == cle } }

  func demarre() {
    q.addOperation {
      // Ce qu'iOS a continué sans nous
      self.session.getAllTasks { l in
        self.q.addOperation {
          for t in l { if let t = t as? URLSessionDownloadTask, let k = t.taskDescription { self.prises[k] = t } }
          self.pret = true
          if let (a, f) = self.attente {
            self.attente = nil
            f(self.applique(a.0, a.1, a.2, a.3))
          }
        }
      }
    }
  }

  func reveille(_ f: @escaping () -> Void) { q.addOperation { self.fini = f } }

  /// La file voulue par l'appli. Répond vrai si un transfert a été coupé.
  func recoit(_ l: [[String: Any]], ua: String, wifi: Bool, pause: Bool, _ f: @escaping (Bool) -> Void) {
    q.addOperation {
      if !self.pret {
        self.attente?.1(false)
        self.attente = ((l, ua, wifi, pause), f)
        return
      }
      f(self.applique(l, ua, wifi, pause))
    }
  }

  private func applique(_ l: [[String: Any]], _ ua: String, _ wifi: Bool, _ enPause: Bool) -> Bool {
    let avant = Set(file.compactMap { $0["cle"] as? String }), change = m.string(forKey: "dl.ua") != ua || m.object(forKey: "dl.wifi") as? Bool != wifi
    m.set(ua, forKey: "dl.ua")
    m.set(wifi, forKey: "dl.wifi")
    file = l
    pause = enPause
    let voulus = Set(l.compactMap { $0["cle"] as? String })
    etats = etats.filter { voulus.contains($0.key) }
    for x in l {
      let k = x["cle"] as? String ?? ""
      if !avant.contains(k) || etats[k] == nil { note(k, ["nom": "wait", "rates": 0, "total": x["total"] ?? 0, "pourquoi": ""]) }
    }
    var coupe = false
    for (k, t) in prises where enPause || change || !voulus.contains(k) {
      coupe = coupe || t.countOfBytesReceived > 0
      arrete(k, t)
    }
    remplit()
    return coupe
  }

  private func arrete(_ cle: String, _ t: URLSessionDownloadTask) {
    prises[cle] = nil
    vus[cle] = nil
    arrets.insert(cle)
    let r = element(cle).map { reprise($0) }
    t.cancel { d in
      self.q.addOperation {
        if let d = d, let r = r { try? d.write(to: r) }
        self.arrets.remove(cle)
        self.remplit()
      }
    }
  }

  /// Donne à iOS tout ce qui reste : il enchaîne seul, sans que l'appli soit ouverte.
  private func remplit() {
    guard pret, !pause else { return }
    for x in file {
      guard let k = x["cle"] as? String, prises[k] == nil, !arrets.contains(k), (etats[k]?["nom"] as? String ?? "wait") == "wait" else { continue }
      let urls = x["urls"] as? [String] ?? [], rates = etats[k]?["rates"] as? Int ?? 0
      guard !urls.isEmpty, let u = URL(string: urls[rates % urls.count]) else {
        note(k, ["nom": "error", "pourquoi": "Pas de compte ouvert"])
        continue
      }
      let t: URLSessionDownloadTask, r = reprise(x)
      if let d = try? Data(contentsOf: r) {
        try? FileManager.default.removeItem(at: r)
        t = session.downloadTask(withResumeData: d)
      } else {
        var q = URLRequest(url: u)
        if let ua = m.string(forKey: "dl.ua"), !ua.isEmpty { q.setValue(ua, forHTTPHeaderField: "User-Agent") }
        q.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        q.allowsExpensiveNetworkAccess = !m.bool(forKey: "dl.wifi")
        let deja = taille(chemin(x))
        note(k, ["base": deja]) // ce que la vidéo a déjà sur le téléphone avant cette demande
        if deja > 0 { q.setValue("bytes=\(deja)-", forHTTPHeaderField: "Range") }
        t = session.downloadTask(with: q)
      }
      t.taskDescription = k
      if rates > 0 { t.earliestBeginDate = Date().addingTimeInterval(3 * Double(min(rates, 4))) }
      prises[k] = t
      t.resume()
    }
  }

  func etat(_ f: @escaping ([String: Any]) -> Void) {
    q.addOperation {
      var r: [String: Any] = [:]
      for x in self.file {
        guard let k = x["cle"] as? String else { continue }
        var e = self.etats[k] ?? ["nom": "wait"]
        let deja = self.taille(self.chemin(x))
        var recu = deja, vitesse = 0.0
        if let t = self.prises[k], t.countOfBytesReceived > 0, e["nom"] as? String == "wait" {
          e["nom"] = "run"
          let base = (e["base"] as? NSNumber)?.int64Value ?? 0
          recu = base + t.countOfBytesReceived
          let (a, q, v) = self.vus[k] ?? (recu, Date(), 0), dt = Date().timeIntervalSince(q)
          vitesse = v
          if dt > 0.6 {
            let n = max(0, Double(recu - a) / dt)
            vitesse = v == 0 ? n : v * 0.7 + n * 0.3
            self.vus[k] = (recu, Date(), vitesse)
          } else if self.vus[k] == nil { self.vus[k] = (recu, Date(), 0) }
          if t.countOfBytesExpectedToReceive > 0 { e["total"] = base + t.countOfBytesExpectedToReceive }
        }
        r[k] = ["nom": e["nom"] ?? "wait", "recu": recu, "total": e["total"] ?? 0, "vitesse": vitesse, "pourquoi": e["pourquoi"] ?? ""]
      }
      f(["etats": r, "wifi": self.wifiLa, "sansWifi": self.m.bool(forKey: "dl.wifi") && !self.wifiLa])
    }
  }

  // ---- Réponses d'iOS
  func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo tmp: URL) {
    guard let k = t.taskDescription, let x = element(k) else { return }
    let r = t.response as? HTTPURLResponse, code = r?.statusCode ?? 0, type = (r?.mimeType ?? "").lowercased(), but = chemin(x)
    if code == 416, taille(but) > 0, (etats[k]?["total"] as? NSNumber)?.int64Value == taille(but) { return note(k, ["nom": "done"]) }
    guard code == 200 || code == 206 else { return echec(k, code == 404 ? "Cette vidéo n’est plus disponible" : "Le serveur a refusé (\(code))") }
    if type.hasPrefix("text/") || type.contains("json") || type.contains("mpegurl") || taille(tmp) < 1024 { return echec(k, "Le serveur n’a pas envoyé la vidéo") }
    do {
      try FileManager.default.createDirectory(at: but.deletingLastPathComponent(), withIntermediateDirectories: true)
      let deja = taille(but), base = (etats[k]?["base"] as? NSNumber)?.int64Value ?? 0
      // Suite d'un fichier déjà commencé : on la colle au bout
      if code == 206, base > 0 {
        guard deja == base else { try? FileManager.default.removeItem(at: but); return echec(k, "La connexion s’est coupée") }
        let place = (try? but.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? Int64.max
        guard place > taille(tmp) + (100 << 20) else { return note(k, ["nom": "error", "pourquoi": "Plus assez de place sur le téléphone"]) }
        let a = try FileHandle(forReadingFrom: tmp), b = try FileHandle(forWritingTo: but)
        defer { a.closeFile(); b.closeFile() }
        b.seekToEndOfFile()
        while autoreleasepool(invoking: { () -> Bool in
          let d = a.readData(ofLength: 4 << 20)
          if d.isEmpty { return false }
          b.write(d)
          return true
        }) {}
      } else {
        if deja > 0 { try FileManager.default.removeItem(at: but) }
        try FileManager.default.moveItem(at: tmp, to: but)
      }
      note(k, ["nom": "done", "total": taille(but)])
    } catch {
      let plein = (error as NSError).code == NSFileWriteOutOfSpaceError
      note(k, ["nom": "error", "pourquoi": plein ? "Plus assez de place sur le téléphone" : "Impossible d’écrire sur le téléphone"])
    }
  }

  private func echec(_ k: String, _ pourquoi: String, vide: Bool = false) {
    let n = (etats[k]?["rates"] as? Int ?? 0) + 1
    // Rien reçu du tout, deux fois de suite : inutile d'insister, l'appli prend le relais avec son propre moteur
    note(k, n > (vide ? 1 : 7) ? ["nom": "error", "pourquoi": pourquoi, "rates": 0] : ["rates": n])
  }

  func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError error: Error?) {
    guard let k = t.taskDescription else { return }
    if let p = prises[k], p.taskIdentifier != t.taskIdentifier { return } // déjà remplacé
    let connu = prises[k] != nil
    prises[k] = nil
    vus[k] = nil
    if let e = error as NSError?, let x = element(k) {
      // Appli balayée par l'utilisateur, ou coupure : iOS rend de quoi reprendre là où ça en était
      if let d = e.userInfo[NSURLSessionDownloadTaskResumeData] as? Data { try? d.write(to: reprise(x)) }
      if e.code == NSURLErrorCancelled { if !connu && !pret { return } }
      else { echec(k, (e.code == NSURLErrorTimedOut ? "Le serveur ne répond plus" : "Pas de connexion au serveur") + " (\(e.code))", vide: t.countOfBytesReceived == 0) }
    }
    remplit()
  }

  func urlSessionDidFinishEvents(forBackgroundURLSession s: URLSession) {
    let f = fini
    fini = nil
    DispatchQueue.main.async { f?() }
  }
}

/// Le moteur de l'appli télécharge : un son muet la garde éveillée, écran éteint ou autre appli devant.
final class Eveil: NSObject {
  static let I = Eveil()
  private var muet: AVAudioPlayer?
  private var actif = false

  override init() {
    super.init()
    let n = NotificationCenter.default
    n.addObserver(self, selector: #selector(part), name: UIApplication.willResignActiveNotification, object: nil)
    n.addObserver(self, selector: #selector(revient), name: UIApplication.didBecomeActiveNotification, object: nil)
    n.addObserver(self, selector: #selector(coupure(_:)), name: AVAudioSession.interruptionNotification, object: nil)
  }

  func regle(_ v: Bool) {
    actif = v
    if !v { muet?.stop() } else if UIApplication.shared.applicationState != .active { part() }
  }

  @objc private func part() {
    guard actif else { return }
    let s = AVAudioSession.sharedInstance()
    // (un film regardé en ce moment garde ses propres réglages de son)
    if s.category != .playback { try? s.setCategory(.playback, options: [.mixWithOthers]) }
    try? s.setActive(true)
    if muet == nil { muet = try? AVAudioPlayer(data: Eveil.silence()) }
    muet?.numberOfLoops = -1
    muet?.play()
  }

  @objc private func revient() { muet?.stop() }

  @objc private func coupure(_ n: Notification) {
    guard let v = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt, v == AVAudioSession.InterruptionType.ended.rawValue,
          UIApplication.shared.applicationState != .active else { return }
    part()
  }

  /// Dix secondes de silence (WAV, 8 kHz, 16 bits).
  private static func silence() -> Data {
    let n: UInt32 = 160_000
    var d = Data()
    func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
    func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
    d.append(contentsOf: Array("RIFF".utf8)); u32(36 + n); d.append(contentsOf: Array("WAVEfmt ".utf8))
    u32(16); u16(1); u16(1); u32(8000); u32(16000); u16(2); u16(16)
    d.append(contentsOf: Array("data".utf8)); u32(n); d.append(Data(count: Int(n)))
    return d
  }
}
