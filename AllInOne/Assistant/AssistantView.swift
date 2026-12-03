import SwiftUI

struct AssistantView: View {
    @State private var messages: [ChatMessage] = []
    @State private var input = ""
    @State private var isSending = false
    @State private var errorText: String?
    @State private var hasKey = KeychainHelper.hasKey

    var body: some View {
        Group {
            if !AssistantConfig.isEnabled {
                EmptyStateView(icon: "sparkles", title: "المساعد غير مفعّل",
                               message: "يمكن تفعيله من ملف AssistantConfig.swift")
            } else if !hasKey {
                VStack(spacing: 16) {
                    EmptyStateView(icon: "key", title: "يحتاج مفتاح API",
                                   message: "المساعد يستخدم Claude من Anthropic، ويحتاج مفتاح API خاص فيك (خدمة مدفوعة حسب الاستخدام). باقي التطبيق يعمل بدونه.")
                    NavigationLink("إضافة المفتاح") { AssistantSettingsView() }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                chat
            }
        }
        .navigationTitle("المساعد الذكي")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if hasKey {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button(role: .destructive) {
                            messages = []
                            saveHistory()
                        } label: { Label("محادثة جديدة", systemImage: "trash") }
                        NavigationLink { AssistantSettingsView() } label: { Label("الإعدادات", systemImage: "gearshape") }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
        }
        .onAppear {
            hasKey = KeychainHelper.hasKey
            loadHistory()
        }
    }

    private var chat: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        if messages.isEmpty {
                            Text("اسألني أي شي 👋\nمثال: رتب لي جدول مذاكرة، أو اقترح وجبة صحية للعشاء.")
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.secondary)
                                .padding(.top, 40)
                        }
                        ForEach(messages) { msg in
                            bubble(msg).id(msg.id)
                        }
                        if isSending {
                            HStack { ProgressView(); Text("يكتب...").foregroundStyle(.secondary); Spacer() }
                                .padding(.horizontal).id("typing")
                        }
                        if let errorText {
                            Text(errorText).font(.caption).foregroundStyle(.red).padding(.horizontal)
                        }
                    }
                    .padding(.vertical)
                }
                .onChange(of: messages) { _, _ in
                    withAnimation { proxy.scrollTo(messages.last?.id, anchor: .bottom) }
                }
            }
            Divider()
            HStack(alignment: .bottom, spacing: 8) {
                TextField("اكتب رسالتك...", text: $input, axis: .vertical)
                    .lineLimit(1...5)
                    .padding(10)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
                Button {
                    Task { await send() }
                } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 34))
                }
                .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
            }
            .padding()
        }
        .background(Theme.background)
    }

    private func bubble(_ msg: ChatMessage) -> some View {
        HStack {
            if msg.role == .assistant { Spacer(minLength: 40) }
            Text(LocalizedStringKey(msg.text))
                .textSelection(.enabled)
                .padding(12)
                .foregroundStyle(msg.role == .user ? .white : .primary)
                .background(msg.role == .user ? Theme.accent : Theme.card, in: RoundedRectangle(cornerRadius: 16))
            if msg.role == .user { Spacer(minLength: 40) }
        }
        .padding(.horizontal)
    }

    private func send() async {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        input = ""
        errorText = nil
        messages.append(ChatMessage(role: .user, text: text))
        isSending = true
        defer { isSending = false; saveHistory() }
        do {
            let client = ClaudeClient(apiKey: KeychainHelper.load() ?? "")
            let reply = try await client.send(history: messages)
            messages.append(ChatMessage(role: .assistant, text: reply))
        } catch {
            errorText = error.localizedDescription
            // نحذف رسالة المستخدم الفاشلة حتى تبقى المحادثة متناوبة، ونعيد النص للحقل
            if messages.last?.role == .user {
                messages.removeLast()
                input = text
            }
        }
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(messages.suffix(100)) {
            UserDefaults.standard.set(data, forKey: AssistantConfig.historyKey)
        }
    }

    private func loadHistory() {
        guard messages.isEmpty,
              let data = UserDefaults.standard.data(forKey: AssistantConfig.historyKey),
              let saved = try? JSONDecoder().decode([ChatMessage].self, from: data) else { return }
        messages = saved
    }
}

struct AssistantSettingsView: View {
    @State private var key = ""
    @State private var saved = KeychainHelper.hasKey
    @AppStorage(AssistantConfig.modelKey) private var model = AssistantConfig.defaultModel

    var body: some View {
        Form {
            Section {
                SecureField("sk-ant-...", text: $key)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                Button("حفظ المفتاح") {
                    KeychainHelper.save(key.trimmingCharacters(in: .whitespacesAndNewlines))
                    key = ""
                    saved = KeychainHelper.hasKey
                }
                .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)
                if saved {
                    Label("يوجد مفتاح محفوظ", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                    Button("حذف المفتاح", role: .destructive) {
                        KeychainHelper.delete()
                        saved = false
                    }
                }
            } header: {
                Text("مفتاح Anthropic API")
            } footer: {
                Text("احصل على المفتاح من platform.claude.com ← API Keys. يُحفظ في Keychain جهازك فقط ولا يُرسل إلا إلى api.anthropic.com. الاستخدام مدفوع حسب عدد الكلمات (tokens).")
            }

            Section("النموذج") {
                Picker("النموذج", selection: $model) {
                    ForEach(AssistantConfig.models) { Text($0.title).tag($0.id) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
        }
        .navigationTitle("المساعد الذكي")
    }
}
