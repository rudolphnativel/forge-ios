import Foundation
import Observation
import Security

/// Service en ligne de Forge (F-41, F-44, F-47, F-51) : compte pour l'IA en ligne, contenus mis à jour
/// depuis la console, compteurs anonymes « ça rentre ». Rien ne part sans un geste ou un accord.
/// Le service garde l'adresse e-mail et le mot de passe haché ; aucune pièce ni aucun scan.
@MainActor @Observable
final class OnlineService {
    static let shared = OnlineService()
    static let endpoint = URL(string: "https://ylopvewzwierhiwjuwsz.supabase.co/functions/v1/forge")!

    struct Account: Codable, Equatable {
        var id: String
        var email: String
        var valide: Bool
        var offre: String
        var quota: Int?
        var bloque: Bool
        var demandesDuMois: Int?
    }

    struct Failure: LocalizedError {
        let message: String
        let code: String?
        var errorDescription: String? { message }
    }

    private(set) var account: Account?
    var isSignedIn: Bool { session != nil }

    private var session: String? {
        didSet { Keychain.write(session, for: Keychain.sessionKey) }
    }

    private init() {
        session = Keychain.read(Keychain.sessionKey)
        if let data = UserDefaults.standard.data(forKey: "compteForge") {
            account = try? JSONDecoder().decode(Account.self, from: data)
        }
    }

    // MARK: Compte

    /// Crée le compte : un lien de validation part par e-mail. Renvoie le message à afficher.
    func createAccount(email: String, password: String) async throws -> String {
        let r: Message = try await call("compte-creer", ["email": email, "motDePasse": password])
        return r.message
    }

    func signIn(email: String, password: String) async throws {
        struct Answer: Decodable { let session: String; let compte: Account }
        let r: Answer = try await call("compte-connexion", ["email": email, "motDePasse": password])
        session = r.session
        store(r.compte)
    }

    /// Relit le compte (validation faite depuis l'e-mail, quota du mois).
    func refresh() async {
        guard session != nil else { return }
        do {
            let a: Account = try await call("compte", [:])
            store(a)
        } catch let f as Failure where f.code == "session" {
            signOut()
        } catch {}
    }

    func signOut() {
        session = nil
        store(nil)
    }

    func forgotPassword(email: String) async throws -> String {
        let r: Message = try await call("mot-de-passe-perdu", ["email": email])
        return r.message
    }

    func changePassword(email: String, code: String, newPassword: String) async throws -> String {
        let r: Message = try await call("mot-de-passe-changer", ["email": email, "code": code, "motDePasse": newPassword])
        return r.message
    }

    /// Efface le compte et ses données du serveur (F-41). Les projets restent sur l'iPhone.
    func deleteAccount() async throws -> String {
        let r: Message = try await call("compte-supprimer", [:])
        signOut()
        return r.message
    }

    // MARK: IA en ligne (relais DeepSeek du serveur, la clé n'est jamais dans l'app)

    struct ChatMessage: Encodable { let role: String; let content: String }

    func ask(_ messages: [ChatMessage], kind: String, json: Bool = false) async throws -> String {
        struct Answer: Decodable { let reponse: String }
        let list = messages.map { ["role": $0.role, "content": $0.content] }
        let r: Answer = try await call("ia", ["messages": list, "type": kind, "json": json])
        return r.reponse
    }

    // MARK: Contenus mis à jour depuis la console (F-15, F-31)

    /// Lu au lancement ; en cas d'échec, l'app garde les dernières valeurs reçues ou celles d'origine.
    func refreshContents() async {
        struct Item: Decodable { let key: String; let value: JSONValue }
        struct Answer: Decodable { let contenus: [Item] }
        guard let r: Answer = try? await call("contenus", [:]) else { return }
        for item in r.contenus {
            if let data = try? JSONEncoder().encode(item.value) {
                UserDefaults.standard.set(data, forKey: "contenu.\(item.key)")
            }
        }
    }

    /// Seuils de surface de plancher (m²) : 140 et 150 par défaut, réglables depuis la console.
    nonisolated static var buildingThresholds: (warning: Double, limit: Double) {
        struct Seuils: Decodable { let alerte_m2: Double?; let architecte_m2: Double? }
        guard let data = UserDefaults.standard.data(forKey: "contenu.seuils_batiment"),
              let s = try? JSONDecoder().decode(Seuils.self, from: data) else { return (140, 150) }
        let limit = s.architecte_m2 ?? 150
        return (min(s.alerte_m2 ?? 140, limit), limit)
    }

    // MARK: Compteurs anonymes (F-44), seulement avec l'accord donné dans les réglages

    nonisolated static let countersKey = "compteursAnonymes"

    func count(mode: String, result: String) {
        guard UserDefaults.standard.bool(forKey: Self.countersKey) else { return }
        Task { let _: Empty? = try? await call("compteur", ["mode": mode, "resultat": result]) }
    }

    // MARK: Appel du service

    private struct Message: Decodable { let message: String }
    private struct Empty: Decodable {}
    private struct ErrorBody: Decodable { let message: String?; let erreur: String? }

    private func call<T: Decodable>(_ action: String, _ body: [String: Any]) async throws -> T {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: action == "ia" ? 70 : 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let session { request.setValue("Bearer \(session)", forHTTPHeaderField: "Authorization") }
        var payload = body
        payload["action"] = action
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw Failure(message: "Pas de connexion au service. Vérifie le réseau et réessaie.", code: "reseau")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let e = try? JSONDecoder().decode(ErrorBody.self, from: data)
            throw Failure(message: e?.message ?? "Le service ne répond pas (\(status)).", code: e?.erreur)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw Failure(message: "Réponse du service illisible.", code: nil)
        }
    }

    private func store(_ a: Account?) {
        account = a
        if let a, let data = try? JSONEncoder().encode(a) {
            UserDefaults.standard.set(data, forKey: "compteForge")
        } else {
            UserDefaults.standard.removeObject(forKey: "compteForge")
        }
    }
}

/// Valeur JSON quelconque, pour garder un contenu tel que la console l'a envoyé.
enum JSONValue: Codable, Equatable {
    case string(String), number(Double), bool(Bool), object([String: JSONValue]), array([JSONValue]), null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .object(let o): try c.encode(o)
        case .array(let a): try c.encode(a)
        case .null: try c.encodeNil()
        }
    }
}

/// Jeton de session gardé dans le trousseau de l'iPhone, jamais dans les réglages.
enum Keychain {
    static let sessionKey = "forge.session"

    static func read(_ key: String) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key,
                                    kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ value: String?, for key: String) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key]
        SecItemDelete(query as CFDictionary)
        guard let value else { return }
        var add = query
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
}
