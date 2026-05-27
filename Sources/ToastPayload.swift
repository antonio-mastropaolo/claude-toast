import Foundation

// ToastLevel is declared in ToastView.swift (owned by the ui-designer).
// We add Codable conformance here so the listener can decode it from JSON.
extension ToastLevel: Codable {}

public struct ToastPayload: Codable {
    public let title: String
    public let body: String
    public let level: ToastLevel
    public let icon: String?
    public let progress: Double?
    public let duration: Double?

    public init(
        title: String,
        body: String,
        level: ToastLevel,
        icon: String? = nil,
        progress: Double? = nil,
        duration: Double? = nil
    ) {
        self.title = title
        self.body = body
        self.level = level
        self.icon = icon
        self.progress = progress
        self.duration = duration
    }

    enum CodingKeys: String, CodingKey {
        case title, body, level, icon, progress, duration
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        self.body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        // Tolerate unknown levels by mapping to .info.
        if let raw = try c.decodeIfPresent(String.self, forKey: .level),
           let parsed = ToastLevel(rawValue: raw) {
            self.level = parsed
        } else {
            self.level = .info
        }
        self.icon = try c.decodeIfPresent(String.self, forKey: .icon)
        self.progress = try c.decodeIfPresent(Double.self, forKey: .progress)
        self.duration = try c.decodeIfPresent(Double.self, forKey: .duration)
    }
}
