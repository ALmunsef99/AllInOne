import Foundation

struct ChatMessage: Codable, Identifiable, Equatable {
    enum Role: String, Codable { case user, assistant }
    var id = UUID()
    var role: Role
    var text: String
}

enum ClaudeError: LocalizedError {
    case missingKey
    case http(Int, String)
    case refusal
    case empty

    var errorDescription: String? {
        switch self {
        case .missingKey: return "لم يتم إدخال مفتاح API. أضفه من الإعدادات ← المساعد الذكي."
        case .http(let code, let message):
            switch code {
            case 401: return "المفتاح غير صحيح (401). تأكد من نسخه كاملاً."
            case 429: return "تم تجاوز حد الطلبات مؤقتاً (429). حاول بعد قليل."
            case 529, 503: return "الخدمة مشغولة حالياً. حاول بعد قليل."
            default: return "خطأ من الخادم (\(code)): \(message)"
            }
        case .refusal: return "اعتذر النموذج عن الإجابة على هذا الطلب."
        case .empty: return "لم يصل أي رد."
        }
    }
}

/// اتصال مباشر بـ Claude Messages API عبر HTTPS (لا يوجد SDK رسمي لـ Swift)
struct ClaudeClient {
    var apiKey: String
    var model: String = AssistantConfig.selectedModel

    func send(history: [ChatMessage]) async throws -> String {
        guard !apiKey.isEmpty else { throw ClaudeError.missingKey }

        var request = URLRequest(url: AssistantConfig.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(AssistantConfig.apiVersion, forHTTPHeaderField: "anthropic-version")

        // نرسل آخر 30 رسالة فقط لتقليل التكلفة
        let recent = history.suffix(30).drop { $0.role == .assistant }
        var body: [String: Any] = [
            "model": model,
            "max_tokens": 16000,
            "system": AssistantConfig.systemPrompt,
            "output_config": ["effort": "medium"],
            "messages": recent.map { ["role": $0.role.rawValue, "content": $0.text] }
        ]
        // التحويل التلقائي لنموذج بديل إذا رفض النموذج الطلب (غير متاح لـ Haiku)
        if !model.contains("haiku") {
            request.setValue(AssistantConfig.fallbackBeta, forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]

        guard status == 200 else {
            let message = (json["error"] as? [String: Any])?["message"] as? String
                ?? String(data: data, encoding: .utf8) ?? ""
            throw ClaudeError.http(status, message)
        }
        if (json["stop_reason"] as? String) == "refusal" { throw ClaudeError.refusal }

        let blocks = json["content"] as? [[String: Any]] ?? []
        let text = blocks
            .filter { ($0["type"] as? String) == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ClaudeError.empty }
        if (json["stop_reason"] as? String) == "max_tokens" {
            return text + "\n\n(تم اقتصاص الرد لطوله)"
        }
        return text
    }
}
