// Log di Stazione — registro di stazione in stile cartaceo per MacLoggerDX
// App nativa macOS (AppKit + WebKit + SQLite). IU6CWS
//
// Legge in SOLA LETTURA il database SQLite di MacLoggerDX
// (~/Documents/MLDX_Logs/MacLoggerDX.sql) e lo mostra come un registro
// di stazione cartaceo, pronto da stampare. Menu in italiano e inglese.

import Cocoa
import WebKit
import SQLite3

// MARK: - Configurazione (stesso file della versione Python)

let fm = FileManager.default
let cartellaCfg = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/LogStazione")
let fileCfg = cartellaCfg.appendingPathComponent("config.json")
let dbPredefinito = "~/Documents/MLDX_Logs/MacLoggerDX.sql"
let chiaviCfg = ["db", "operatore", "qth", "nominativo", "locatore", "fonte", "qrzkey"]
let cfgBase: [String: String] = ["db": dbPredefinito, "operatore": "Damian", "qth": "Cupello (CH)",
                                 "nominativo": "", "locatore": "", "fonte": "mldx", "qrzkey": ""]

func leggiCfg() -> [String: String] {
    var cfg = cfgBase
    if let d = try? Data(contentsOf: fileCfg),
       let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] {
        for k in chiaviCfg { if let v = j[k] as? String { cfg[k] = v } }
    }
    return cfg
}

func salvaCfg(_ nuova: [String: Any]) -> [String: String] {
    var cfg = leggiCfg()
    for k in chiaviCfg {
        if let v = nuova[k] as? String {
            cfg[k] = String(v.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        }
    }
    if (cfg["db"] ?? "").isEmpty { cfg["db"] = dbPredefinito }
    if cfg["fonte"] != "qrz" { cfg["fonte"] = "mldx" }
    try? fm.createDirectory(at: cartellaCfg, withIntermediateDirectories: true)
    if let d = try? JSONSerialization.data(withJSONObject: cfg, options: [.prettyPrinted, .sortedKeys]) {
        try? d.write(to: fileCfg)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileCfg.path)   // contiene la API key
    }
    return cfg
}

func percorsoDB() -> String { ((leggiCfg()["db"] ?? dbPredefinito) as NSString).expandingTildeInPath }

// MARK: - Messaggi

let MSG: [String: [String: String]] = [
    "it": [
        "tabella": "Nel file non trovo la tabella dei QSO di MacLoggerDX.",
        "manca": "Non trovo il log di MacLoggerDX in: ",
        "nokey": "Inserisci la API key del Logbook di QRZ.com nelle Impostazioni.",
        "qrz": "QRZ.com ha risposto: ",
        "rete": "Non riesco a collegarmi a QRZ.com: ",
        "permesso": "  —  Probabilmente macOS non ha dato il permesso di leggere la cartella Documenti: apri Impostazioni di Sistema › Privacy e sicurezza › File e cartelle e abilita “Log di Stazione” per la cartella Documenti, poi riapri l'app.",
    ],
    "en": [
        "tabella": "The file does not contain the MacLoggerDX QSO table.",
        "manca": "MacLoggerDX log not found at: ",
        "nokey": "Enter your QRZ.com Logbook API key in Settings.",
        "qrz": "QRZ.com replied: ",
        "rete": "Can't connect to QRZ.com: ",
        "permesso": "  —  macOS probably hasn't granted permission to read the Documents folder: open System Settings › Privacy & Security › Files and Folders and enable “Log di Stazione” for the Documents folder, then reopen the app.",
    ],
]

func msg(_ k: String, _ l: String) -> String { MSG[l]?[k] ?? MSG["it"]![k]! }

func spiega(_ testo: String, _ l: String) -> String {
    let t = testo.lowercased()
    if t.contains("unable to open") || t.contains("authorization denied") || t.contains("not authorized")
        || t.contains("permission") { return testo + msg("permesso", l) }
    return testo
}

struct ErroreLog: Error { let testo: String }

// MARK: - Lettura del log di MacLoggerDX

let reRumore = try! NSRegularExpression(
    pattern: #"^((Uploaded|Updated|Confirmed|Sent) (to|in|by|via) .*|\\\d+.*|(qrzloc|aliases|Class|Born|efdate|expdate|MY[_ ]ANTENNA)\s*:.*|jtdx|wsjt-?x|Auto login|USB|LSB|SSB|CW|FT8|FT4|.*not found on.*|\w+\s+Sent:.*Rcvd:.*|Y|N)$"#,
    options: [.caseInsensitive])
let reNumeroIniziale = try! NSRegularExpression(pattern: #"^\d+\s+"#)

func pulisciNote(_ testo: String) -> String {
    let pezzi = testo.split(separator: ",", omittingEmptySubsequences: false)
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { p in
            !p.isEmpty && reRumore.firstMatch(in: p, range: NSRange(p.startIndex..., in: p)) == nil
        }
    return String(pezzi.joined(separator: ", ").prefix(80))
}

func qslRicevuta(_ v: String) -> Bool {
    let s = v.trimmingCharacters(in: .whitespaces).uppercased()
    return !s.isEmpty && !["N", "R", "I", "Q"].contains(s)
}

func impronta() -> String {
    // cambia quando MacLoggerDX scrive un QSO (anche nel file -wal)
    var parti: [String] = []
    for p in [percorsoDB(), percorsoDB() + "-wal"] {
        if let a = try? fm.attributesOfItem(atPath: p),
           let d = a[.modificationDate] as? Date, let n = a[.size] as? NSNumber {
            parti.append("\(Int64(d.timeIntervalSince1970 * 1000))-\(n.int64Value)")
        }
    }
    return parti.isEmpty ? "assente" : parti.joined(separator: "/")
}

final class DB {
    var h: OpaquePointer?
    let lingua: String

    init(_ percorso: String, lingua: String) throws {
        self.lingua = lingua
        let uri = "file:" + percorso.replacingOccurrences(of: "%", with: "%25")
            .replacingOccurrences(of: "?", with: "%3f").replacingOccurrences(of: "#", with: "%23") + "?mode=ro"
        // SOLA LETTURA: il log di MacLoggerDX non viene MAI modificato
        if sqlite3_open_v2(uri, &h, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) != SQLITE_OK {
            let e = h.map { String(cString: sqlite3_errmsg($0)) } ?? "sqlite"
            sqlite3_close(h)
            h = nil
            throw ErroreLog(testo: spiega(e, lingua))
        }
        sqlite3_busy_timeout(h, 5000)
    }

    deinit { sqlite3_close(h) }

    func righe(_ sql: String, _ ognuna: (OpaquePointer) -> Void) throws {
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(h, sql, -1, &st, nil) == SQLITE_OK, let s = st else {
            throw ErroreLog(testo: spiega(String(cString: sqlite3_errmsg(h)), lingua))
        }
        defer { sqlite3_finalize(s) }
        while true {
            let rc = sqlite3_step(s)
            if rc == SQLITE_ROW { ognuna(s) } else if rc == SQLITE_DONE { break } else {
                throw ErroreLog(testo: spiega(String(cString: sqlite3_errmsg(h)), lingua))
            }
        }
    }
}

func testo(_ s: OpaquePointer, _ i: Int32) -> String {
    guard let c = sqlite3_column_text(s, i) else { return "" }
    return String(cString: c)
}

func leggiLog(lingua: String) throws -> [String: Any] {
    let cfg = leggiCfg()
    let percorso = percorsoDB()
    guard fm.fileExists(atPath: percorso) else { throw ErroreLog(testo: msg("manca", lingua) + percorso) }
    let db = try DB(percorso, lingua: lingua)

    var tabelle: [String] = []
    try db.righe("SELECT name FROM sqlite_master WHERE type='table' AND name LIKE 'qso_table%'") {
        tabelle.append(testo($0, 0))
    }
    guard let tab = tabelle.sorted().last else { throw ErroreLog(testo: msg("tabella", lingua)) }

    var presenti = Set<String>()
    try db.righe("PRAGMA table_info(\"\(tab)\")") { presenti.insert(testo($0, 1)) }

    let campi = ["pk", "qso_start", "qso_done", "call", "tx_frequency", "band_tx", "mode",
                 "rst_sent", "rst_received", "power", "qsl_sent", "qsl_received",
                 "first_name", "last_name", "city", "dxcc_country", "comments",
                 "my_call", "my_grid", "my_rig"]
    let sel = campi.map { presenti.contains($0) ? "\"\($0)\"" : "NULL" }.joined(separator: ", ")
    let ordine = presenti.contains("qso_start") ? "qso_start" : "rowid"

    var qso: [[Any]] = []
    var stazione: [String: String] = ["nominativo": "", "locatore": "", "apparato": ""]
    try db.righe("SELECT \(sel) FROM \"\(tab)\" ORDER BY \(ordine), \(presenti.contains("pk") ? "pk" : "rowid")") { s in
        let nomeC = [testo(s, 12), testo(s, 13)].map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: " ")
        let qth = [testo(s, 14).trimmingCharacters(in: .whitespaces).capitalized,
                   testo(s, 15).trimmingCharacters(in: .whitespaces)]
            .filter { !$0.isEmpty }.joined(separator: ", ")
        var modo = testo(s, 6).uppercased()
        if modo == "UCW" || modo == "LCW" { modo = "CW" }
        let freq = (sqlite3_column_double(s, 4) * 10000).rounded() / 10000
        let pot = Int(sqlite3_column_double(s, 9).rounded())
        qso.append([
            sqlite3_column_int64(s, 0), sqlite3_column_double(s, 1), sqlite3_column_double(s, 2),
            testo(s, 3).uppercased(), freq, testo(s, 5).lowercased(), modo,
            testo(s, 7), testo(s, 8), pot,
            testo(s, 10).trimmingCharacters(in: .whitespaces).isEmpty ? 0 : 1,
            qslRicevuta(testo(s, 11)) ? 1 : 0,
            String(nomeC.prefix(60)), String(qth.prefix(70)), pulisciNote(testo(s, 16)),
        ])
        let rig = testo(s, 19)
        stazione = ["nominativo": testo(s, 17).uppercased(),
                    "locatore": String(testo(s, 18).prefix(6)),
                    "apparato": reNumeroIniziale.stringByReplacingMatches(
                        in: rig, range: NSRange(rig.startIndex..., in: rig), withTemplate: "")]
    }
    return ["qso": qso, "stazione": stazione, "cfg": cfg, "impronta": impronta(), "file": percorso]
}

func json(_ v: Any) -> String {
    guard let d = try? JSONSerialization.data(withJSONObject: v), let s = String(data: d, encoding: .utf8) else {
        return "{\"errore\":\"JSON\"}"
    }
    return s
}

// MARK: - QRZ.com Logbook (API key)

let calUTC: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}()

func epochADIF(_ d: String, _ t: String) -> Double {
    let dd = d.filter(\.isNumber), tt = t.filter(\.isNumber)
    guard dd.count == 8, let y = Int(dd.prefix(4)), let m = Int(dd.dropFirst(4).prefix(2)),
          let g = Int(dd.suffix(2)) else { return 0 }
    var c = DateComponents()
    c.year = y; c.month = m; c.day = g
    c.hour = Int(tt.prefix(2)) ?? 0
    c.minute = Int(tt.dropFirst(2).prefix(2)) ?? 0
    c.second = Int(tt.dropFirst(4).prefix(2)) ?? 0
    return calUTC.date(from: c)?.timeIntervalSince1970 ?? 0
}

func decodificaEntita(_ s: String) -> String {
    guard s.contains("&lt;") else { return s }
    return s.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
        .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#39;", with: "'")
        .replacingOccurrences(of: "&apos;", with: "'").replacingOccurrences(of: "&amp;", with: "&")
}

/// Legge i record ADIF: <campo:lunghezza>valore ... <eor>
func parseADIF(_ s: String) -> [[String: String]] {
    let b = Array(s.utf8)
    var i = 0
    var rec: [String: String] = [:]
    var out: [[String: String]] = []
    while i < b.count {
        guard let lt = b[i...].firstIndex(of: 60), let gt = b[lt...].firstIndex(of: 62) else { break }
        let tag = String(decoding: b[(lt + 1)..<gt], as: UTF8.self)
        let parti = tag.split(separator: ":", omittingEmptySubsequences: false)
        let nome = (parti.first.map(String.init) ?? "").lowercased()
        i = gt + 1
        if nome == "eor" { if rec["call"] != nil { out.append(rec) }; rec = [:]; continue }
        if nome == "eoh" { rec = [:]; continue }
        guard parti.count >= 2, let n = Int(parti[1].trimmingCharacters(in: .whitespaces)), n >= 0 else { continue }
        var fine = min(b.count, i + n)
        var valore = String(decoding: b[i..<fine], as: UTF8.self)
        // se la lunghezza era in caratteri (non in byte) ricalcolo
        var j = fine
        while j < b.count, b[j] == 32 || b[j] == 10 || b[j] == 13 || b[j] == 9 { j += 1 }
        if j < b.count, b[j] != 60 {
            let resto = String(decoding: b[i...], as: UTF8.self)
            let v = String(resto.prefix(n))
            let nb = v.utf8.count
            var k = i + nb
            while k < b.count, b[k] == 32 || b[k] == 10 || b[k] == 13 || b[k] == 9 { k += 1 }
            if k >= b.count || b[k] == 60 { valore = v; fine = i + nb }
        }
        rec[nome] = valore
        i = fine
    }
    if rec["call"] != nil { out.append(rec) }
    return out
}

func parseRisposta(_ t: String) -> (campi: [String: String], adif: String) {
    var testa = t, adif = ""
    if let r = t.range(of: "ADIF=") { testa = String(t[..<r.lowerBound]); adif = String(t[r.upperBound...]) }
    var campi: [String: String] = [:]
    for p in testa.split(separator: "&") {
        let kv = p.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        guard let k = kv.first else { continue }
        let v = kv.count > 1 ? String(kv[1]).replacingOccurrences(of: "+", with: " ") : ""
        campi[k.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()] = v.removingPercentEncoding ?? v
    }
    for k in ["RESULT", "COUNT", "REASON", "LOGIDS"] where campi[k] == nil {
        if let r = t.range(of: "(^|&)\(k)=[^&]*", options: .regularExpression) {
            let s = String(t[r]).drop(while: { $0 == "&" }).dropFirst(k.count + 1)
            campi[k] = String(s).removingPercentEncoding ?? String(s)
        }
    }
    if !adif.contains("<"), adif.contains("%3C") || adif.contains("%3c") { adif = adif.removingPercentEncoding ?? adif }
    return (campi, decodificaEntita(adif))
}

struct RigaLog {
    let id: Int
    let inizio: Double
    let dati: [Any]
    let staz: [String: String]
}

func rigaDaADIF(_ r: [String: String]) -> RigaLog? {
    let v = { (k: String) -> String in (r[k] ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    let call = v("call").uppercased()
    guard !call.isEmpty else { return nil }
    let ini = epochADIF(v("qso_date"), v("time_on"))
    var fin = v("time_off").isEmpty ? 0 : epochADIF(v("qso_date_off").isEmpty ? v("qso_date") : v("qso_date_off"), v("time_off"))
    if fin > 0, fin < ini - 60, v("qso_date_off").isEmpty { fin += 86400 }   // passato la mezzanotte
    let id = Int(v("app_qrzlog_logid")) ?? -(abs((call + v("qso_date") + v("time_on")).hashValue % 1_000_000_000) + 1)
    var modo = v("mode").uppercased()
    if modo == "UCW" || modo == "LCW" { modo = "CW" }
    let freq = ((Double(v("freq")) ?? 0) * 10000).rounded() / 10000
    let pot = Int((Double(v("tx_pwr").filter { "0123456789.".contains($0) }) ?? 0).rounded())
    let si = { (k: String) -> Bool in v(k).uppercased() == "Y" }
    let qslRic = si("qsl_rcvd") || si("lotw_qsl_rcvd") || v("app_qrzlog_status").uppercased() == "C"
    let qth = [v("qth").capitalized, v("country")].filter { !$0.isEmpty }.joined(separator: ", ")
    let note = pulisciNote(v("comment").isEmpty ? v("notes") : v("comment"))
    let dati: [Any] = [id, ini, fin, call, freq, v("band").lowercased(), modo, v("rst_sent"), v("rst_rcvd"), pot,
                       si("qsl_sent") ? 1 : 0, qslRic ? 1 : 0, String(v("name").prefix(60)), String(qth.prefix(70)), note]
    let staz = ["nominativo": (v("station_callsign").isEmpty ? v("operator") : v("station_callsign")).uppercased(),
                "locatore": String(v("my_gridsquare").prefix(6)), "apparato": v("my_rig")]
    return RigaLog(id: id, inizio: ini, dati: dati, staz: staz)
}

let fileCacheQRZ = cartellaCfg.appendingPathComponent("qrz-cache.json")

@MainActor
final class QRZ {
    static let shared = QRZ()
    let perPagina = 250

    var qso: [Int: RigaLog] = [:]
    var accum: [Int: RigaLog] = [:]
    var chiave = ""
    var inCorso = false
    var inAttesa: [() -> Void] = []
    var errore: (k: String, x: String)? = nil
    var aggiornato: Date? = nil
    var ultimoCompleto = Date.distantPast
    var versione = 0
    var timer: Timer?

    var attivo: Bool { leggiCfg()["fonte"] == "qrz" }

    /// all'avvio e dopo ogni salvataggio delle impostazioni
    func avvia() {
        guard attivo else { timer?.invalidate(); timer = nil; return }
        let k = (leggiCfg()["qrzkey"] ?? "").trimmingCharacters(in: .whitespaces)
        if k != chiave {
            chiave = k; qso = [:]; errore = nil; aggiornato = nil; versione += 1
            caricaCache()
        }
        aggiorna(completo: true)
        if timer == nil {
            // ogni 2 minuti scarico i QSO nuovi, ogni 30 minuti tutto il log (conferme QSL)
            timer = Timer.scheduledTimer(withTimeInterval: 120, repeats: true) { _ in
                Task { @MainActor in QRZ.shared.periodico() }
            }
        }
    }

    func periodico() {
        guard attivo else { return }
        aggiorna(completo: Date().timeIntervalSince(ultimoCompleto) > 1800)
    }

    func improntaQ() -> String { "qrz-\(versione)" }

    func richiedi(_ l: String, _ fatto: @escaping ([String: Any]) -> Void) {
        if qso.isEmpty, errore == nil, inCorso || aggiornato == nil {
            inAttesa.append { fatto(self.risultato(l)) }
            if !inCorso { aggiorna(completo: true) }
        } else {
            fatto(risultato(l))
        }
    }

    func aggiorna(completo: Bool, poi: (() -> Void)? = nil) {
        if let poi = poi { inAttesa.append(poi) }
        if inCorso { return }
        guard !chiave.isEmpty else { fine("nokey", ""); return }
        inCorso = true
        accum = [:]
        let da = completo ? 0 : max(0, qso.keys.max() ?? 0)
        pagina(dopo: da, completo: completo)
    }

    func pagina(dopo: Int, completo: Bool) {
        var req = URLRequest(url: URL(string: "https://logbook.qrz.com/api")!, timeoutInterval: 90)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue("LogDiStazione/2.0 (IU6CWS)", forHTTPHeaderField: "User-Agent")
        var ok = CharacterSet.alphanumerics
        ok.insert(charactersIn: "-._~")
        let enc = { (s: String) in s.addingPercentEncoding(withAllowedCharacters: ok) ?? s }
        req.httpBody = "KEY=\(enc(chiave))&ACTION=FETCH&OPTION=\(enc("MAX:\(perPagina),AFTERLOGID:\(dopo)"))".data(using: .utf8)
        let k = chiave
        URLSession.shared.dataTask(with: req) { data, _, err in
            let testo = data.map { String(data: $0, encoding: .utf8) ?? String(decoding: $0, as: UTF8.self) }
            let msgErr = err?.localizedDescription
            Task { @MainActor in
                QRZ.shared.risposta(testo: testo, errRete: msgErr, dopo: dopo, completo: completo, chiave: k)
            }
        }.resume()
    }

    func risposta(testo: String?, errRete: String?, dopo: Int, completo: Bool, chiave k: String) {
        guard k == chiave else {            // la chiave è cambiata nel frattempo: ricomincio
            inCorso = false; aggiorna(completo: true); return
        }
        guard let testo = testo, !testo.isEmpty else { fine("rete", errRete ?? "?"); return }
        let r = parseRisposta(testo)
        if (r.campi["RESULT"] ?? "").uppercased() != "OK" {
            let motivo = r.campi["REASON"] ?? String(testo.prefix(200))
            if r.campi["COUNT"] == "0" || motivo.lowercased().contains("no log") || motivo.lowercased().contains("no qso") {
                concludi(completo); return              // nessun QSO (o nessun QSO nuovo)
            }
            fine("qrz", motivo); return
        }
        var maxId = dopo
        for s in (r.campi["LOGIDS"] ?? "").split(separator: ",") {
            if let n = Int(s.trimmingCharacters(in: .whitespaces)) { maxId = max(maxId, n) }
        }
        let recs = parseADIF(r.adif)
        for rec in recs {
            if let riga = rigaDaADIF(rec) { accum[riga.id] = riga; maxId = max(maxId, riga.id) }
        }
        if recs.count >= perPagina, maxId > dopo {
            pagina(dopo: maxId, completo: completo)
        } else {
            concludi(completo)
        }
    }

    func concludi(_ completo: Bool) {
        var cambiato = !accum.isEmpty || errore != nil
        if completo {
            if accum.count != qso.count { cambiato = true }
            qso = accum
            ultimoCompleto = Date()
            cambiato = true
        } else {
            qso.merge(accum) { $1 }
        }
        accum = [:]
        errore = nil
        aggiornato = Date()
        if cambiato { versione += 1; salvaCache() }
        inCorso = false
        svuota()
    }

    func fine(_ k: String, _ x: String) {
        accum = [:]
        errore = (k, x)
        inCorso = false
        versione += 1
        svuota()
    }

    func svuota() {
        let lista = inAttesa
        inAttesa = []
        lista.forEach { $0() }
    }

    func risultato(_ l: String) -> [String: Any] {
        if qso.isEmpty, let e = errore { return ["errore": msg(e.k, l) + e.x, "cfg": leggiCfg()] }
        let ord = qso.values.sorted { $0.inizio != $1.inizio ? $0.inizio < $1.inizio : $0.id < $1.id }
        var r: [String: Any] = ["qso": ord.map { $0.dati },
                                "stazione": ord.last?.staz ?? ["nominativo": "", "locatore": "", "apparato": ""],
                                "cfg": leggiCfg(), "impronta": improntaQ(), "file": "QRZ.com", "fonte": "qrz"]
        if let a = aggiornato { r["aggiornato"] = a.timeIntervalSince1970 }
        if let e = errore { r["avviso"] = msg(e.k, l) + e.x }
        return r
    }

    // copia locale: all'avvio il registro compare subito, poi si aggiorna da QRZ.com
    func salvaCache() {
        let righe: [[String: Any]] = qso.values.map { ["id": $0.id, "inizio": $0.inizio, "dati": $0.dati, "staz": $0.staz] }
        let c: [String: Any] = ["chiave": String(chiave.suffix(6)), "qso": righe]
        try? fm.createDirectory(at: cartellaCfg, withIntermediateDirectories: true)
        if let d = try? JSONSerialization.data(withJSONObject: c) {
            try? d.write(to: fileCacheQRZ)
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileCacheQRZ.path)
        }
    }

    func caricaCache() {
        guard let d = try? Data(contentsOf: fileCacheQRZ),
              let c = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              (c["chiave"] as? String) == String(chiave.suffix(6)),
              let righe = c["qso"] as? [[String: Any]] else { return }
        for r in righe {
            if let id = r["id"] as? Int, let ini = r["inizio"] as? Double, let dati = r["dati"] as? [Any] {
                qso[id] = RigaLog(id: id, inizio: ini, dati: dati, staz: r["staz"] as? [String: String] ?? [:])
            }
        }
    }
}

// MARK: - App

@MainActor
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, WKScriptMessageHandler,
                 WKScriptMessageHandlerWithReply, WKUIDelegate {
    var window: NSWindow!
    var web: WKWebView!
    let ud = UserDefaults.standard

    var prefPagina: [String: String] {
        get { ud.dictionary(forKey: "pagina") as? [String: String] ?? [:] }
        set { ud.set(newValue, forKey: "pagina") }
    }
    var lingua: String {
        if let l = prefPagina["lingua"], l == "it" || l == "en" { return l }
        return (Locale.preferredLanguages.first ?? "it").hasPrefix("it") ? "it" : "en"
    }
    func t(_ it: String, _ en: String) -> String { lingua == "en" ? en : it }

    func applicationDidFinishLaunching(_ n: Notification) {
        var p = prefPagina
        if p["lingua"] == nil { p["lingua"] = lingua; prefPagina = p }

        let uc = WKUserContentController()
        uc.addScriptMessageHandler(self, contentWorld: .page, name: "api")
        uc.add(self, name: "pref")
        uc.add(self, name: "stampa")
        uc.addUserScript(WKUserScript(source: "window.PREF=\(json(prefPagina));",
                                      injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let conf = WKWebViewConfiguration()
        conf.userContentController = uc

        web = WKWebView(frame: NSRect(x: 0, y: 0, width: 1400, height: 900), configuration: conf)
        web.uiDelegate = self

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1400, height: 900),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Log di Stazione"
        window.minSize = NSSize(width: 900, height: 600)
        window.backgroundColor = NSColor(red: 0.23, green: 0.16, blue: 0.11, alpha: 1)
        window.contentView = web
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("FinestraRegistro")
        window.makeKeyAndOrderFront(nil)

        creaMenu()
        QRZ.shared.avvia()

        if let html = Bundle.main.url(forResource: "registro", withExtension: "html") {
            web.loadFileURL(html, allowingReadAccessTo: html.deletingLastPathComponent())
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }

    // MARK: menu

    func voce(_ titolo: String, _ azione: Selector?, _ tasto: String = "",
              _ mod: NSEvent.ModifierFlags = .command, js: String? = nil) -> NSMenuItem {
        let v = NSMenuItem(title: titolo, action: js != nil ? #selector(eseguiJS(_:)) : azione, keyEquivalent: tasto)
        v.keyEquivalentModifierMask = mod
        if let js = js { v.representedObject = js; v.target = self }
        return v
    }

    func menu(_ titolo: String, _ voci: [NSMenuItem]) -> NSMenuItem {
        let m = NSMenu(title: titolo)
        voci.forEach { m.addItem($0) }
        let v = NSMenuItem(title: titolo, action: nil, keyEquivalent: "")
        v.submenu = m
        return v
    }

    @objc func apriKofi(_ v: Any?) { NSWorkspace.shared.open(paginaKofi) }

    func creaMenu() {
        let barra = NSMenu()
        let nome = "Log di Stazione"

        barra.addItem(menu(nome, [
            voce(t("Informazioni su \(nome)", "About \(nome)"),
                 #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            voce(t("Impostazioni…", "Settings…"), nil, ",", js: "$('bImp').click()"),
            voce("☕ Buy me a Coffee…", #selector(apriKofi(_:))),
            .separator(),
            voce(t("Nascondi \(nome)", "Hide \(nome)"), #selector(NSApplication.hide(_:)), "h"),
            voce(t("Nascondi altre", "Hide Others"), #selector(NSApplication.hideOtherApplications(_:)), "h",
                 [.command, .option]),
            voce(t("Mostra tutte", "Show All"), #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            voce(t("Esci da \(nome)", "Quit \(nome)"), #selector(NSApplication.terminate(_:)), "q"),
        ]))

        barra.addItem(menu("File", [
            voce(t("Stampa…", "Print…"), nil, "p", js: "$('bSta').click()"),
            .separator(),
            voce(t("Ricarica il log", "Reload Log"), nil, "r", js: "ricarica()"),
            .separator(),
            voce(t("Chiudi finestra", "Close Window"), #selector(NSWindow.performClose(_:)), "w"),
        ]))

        barra.addItem(menu(t("Composizione", "Edit"), [
            voce(t("Annulla", "Undo"), Selector(("undo:")), "z"),
            voce(t("Ripeti", "Redo"), Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            voce(t("Taglia", "Cut"), #selector(NSText.cut(_:)), "x"),
            voce(t("Copia", "Copy"), #selector(NSText.copy(_:)), "c"),
            voce(t("Incolla", "Paste"), #selector(NSText.paste(_:)), "v"),
            voce(t("Seleziona tutto", "Select All"), #selector(NSText.selectAll(_:)), "a"),
            .separator(),
            voce(t("Cerca nominativo", "Find Callsign"), nil, "f", js: "$('cerca').focus();$('cerca').select()"),
        ]))

        let it = voce("Italiano", nil, js: "cambiaLingua('it')")
        let en = voce("English", nil, js: "cambiaLingua('en')")
        it.state = lingua == "it" ? .on : .off
        en.state = lingua == "en" ? .on : .off
        let sottoLingua = menu(t("Lingua", "Language"), [it, en])

        barra.addItem(menu(t("Vista", "View"), [
            voce(t("Primo foglio", "First Sheet"), nil, "[", [.command, .option], js: "$('primo').click()"),
            voce(t("Foglio precedente", "Previous Sheet"), nil, "[", js: "$('prec').click()"),
            voce(t("Foglio successivo", "Next Sheet"), nil, "]", js: "$('succ').click()"),
            voce(t("Ultimo foglio", "Last Sheet"), nil, "]", [.command, .option], js: "$('ultimo').click()"),
            .separator(),
            voce(t("Azzera filtri", "Reset Filters"), nil, "0", [.command, .option], js: "$('azzera').click()"),
            .separator(),
            sottoLingua,
            .separator(),
            voce(t("Entra a schermo intero", "Enter Full Screen"), #selector(NSWindow.toggleFullScreen(_:)), "f",
                 [.command, .control]),
        ]))

        let finestra = menu(t("Finestra", "Window"), [
            voce(t("Contrai", "Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m"),
            voce(t("Ridimensiona", "Zoom"), #selector(NSWindow.performZoom(_:))),
            .separator(),
            voce(t("Porta tutto in primo piano", "Bring All to Front"), #selector(NSApplication.arrangeInFront(_:))),
        ])
        barra.addItem(finestra)

        NSApp.mainMenu = barra
        NSApp.windowsMenu = finestra.submenu
    }

    @objc func eseguiJS(_ v: NSMenuItem) {
        if let js = v.representedObject as? String { web.evaluateJavaScript(js, completionHandler: nil) }
    }

    // MARK: ponte JavaScript → Swift

    func userContentController(_ uc: WKUserContentController, didReceive m: WKScriptMessage,
                               replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        let corpo = m.body as? [String: Any] ?? [:]
        let azione = corpo["azione"] as? String ?? ""
        let dati = corpo["dati"] as? [String: Any] ?? [:]
        var r: Any = ["errore": "?"]
        switch azione {
        case "log":
            let l = (dati["lingua"] as? String) == "en" ? "en" : "it"
            if QRZ.shared.attivo {
                QRZ.shared.richiedi(l) { replyHandler(json($0), nil) }
                return
            }
            do { r = try leggiLog(lingua: l) }
            catch let e as ErroreLog { r = ["errore": e.testo, "cfg": leggiCfg()] }
            catch { r = ["errore": spiega("\(error)", l), "cfg": leggiCfg()] }
        case "impronta":
            r = ["impronta": QRZ.shared.attivo ? QRZ.shared.improntaQ() : impronta()]
        case "ricarica":
            if QRZ.shared.attivo {
                QRZ.shared.aggiorna(completo: true) { replyHandler(json(["ok": true]), nil) }
                return
            }
            r = ["ok": true]
        case "cfg":
            r = salvaCfg(dati)
            QRZ.shared.avvia()
        case "kofi":
            NSWorkspace.shared.open(paginaKofi)
            r = ["ok": true]
        case "esci":
            r = ["ok": true]
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 200_000_000)
                NSApp.terminate(nil)
            }
        default:
            break
        }
        replyHandler(json(r), nil)
    }

    func userContentController(_ uc: WKUserContentController, didReceive m: WKScriptMessage) {
        switch m.name {
        case "pref":
            guard let d = m.body as? [String: Any], let k = d["k"] as? String, let v = d["v"] as? String else { return }
            var p = prefPagina
            p[k] = v
            prefPagina = p
            if k == "lingua" { creaMenu() }
        case "stampa":
            stampa()
        default:
            break
        }
    }

    // MARK: stampa

    func stampa() {
        let pi = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        pi.paperSize = NSSize(width: 595.28, height: 841.89)        // A4
        pi.orientation = .landscape
        pi.topMargin = 0; pi.bottomMargin = 0; pi.leftMargin = 0; pi.rightMargin = 0
        pi.horizontalPagination = .automatic
        pi.verticalPagination = .automatic
        pi.isHorizontallyCentered = false
        pi.isVerticallyCentered = false

        let op = web.printOperation(with: pi)
        op.jobTitle = "Log di Stazione"
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        op.view?.frame = web.bounds
        op.runModal(for: window, delegate: self,
                    didRun: #selector(fineStampa(_:success:contextInfo:)), contextInfo: nil)
    }

    @objc func fineStampa(_ op: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?) {
        web.evaluateJavaScript("window.dopoStampa&&dopoStampa()", completionHandler: nil)
    }

    // MARK: finestre di dialogo JavaScript

    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor @Sendable (Bool) -> Void) {
        let a = NSAlert()
        a.messageText = message
        a.addButton(withTitle: "OK")
        a.addButton(withTitle: t("Annulla", "Cancel"))
        a.beginSheetModal(for: window) { completionHandler($0 == .alertFirstButtonReturn) }
    }

    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor @Sendable () -> Void) {
        let a = NSAlert()
        a.messageText = message
        a.beginSheetModal(for: window) { _ in completionHandler() }
    }
}

// MARK: - Ko-fi

/// Pagina "Buy me a Coffee" di IU6CWS (offerta volontaria).
let paginaKofi = URL(string: "https://ko-fi.com/iu6cws")!

// MARK: - Avvio

@main
enum Avvio {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegato = App()
        app.delegate = delegato
        app.setActivationPolicy(.regular)
        app.run()
        withExtendedLifetime(delegato) {}
    }
}
