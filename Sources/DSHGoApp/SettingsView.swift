import SwiftUI
import DSHGoCore

struct SettingsView: View {
    @Binding var config: AppConfig
    var onSave: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("运行环境") {
                    HStack {
                        Image(systemName: Env.isUnsandboxed
                              ? "lock.open.fill" : "lock.fill")
                            .foregroundStyle(Env.isUnsandboxed ? .green : .secondary)
                        Text(Env.capabilityText)
                            .font(.system(size: 12))
                    }
                }

                Section("模型端点") {
                    ForEach(AppConfig.presets) { p in
                        Button {
                            config.baseURL = p.baseURL
                            config.model = p.model
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.id)
                                    Text(p.baseURL)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if config.baseURL == p.baseURL {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                    TextField("Base URL", text: $config.baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.system(.body, design: .monospaced))
                    TextField("模型", text: $config.model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                    TextField("API Key（本地端点随便填）", text: $config.apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                }

                Section("运行参数") {
                    Stepper("最大步数：\(config.policy.maxSteps)",
                            value: Binding(
                                get: { config.policy.maxSteps },
                                set: { config.policy.maxSteps = $0 }),
                            in: 1...64)
                    HStack {
                        Text("温度")
                        Slider(value: $config.temperature, in: 0...2, step: 0.1)
                        Text(String(format: "%.1f", config.temperature))
                            .font(.system(.body, design: .monospaced))
                    }
                    Stepper("最大输出：\(config.maxTokens)",
                            value: $config.maxTokens, in: 256...32768, step: 256)
                    Picker("审批", selection: $config.policy.approval) {
                        ForEach(ApprovalMode.allCases, id: \.self) {
                            Text($0.rawValue).tag($0)
                        }
                    }
                    Picker("沙箱", selection: $config.policy.sandbox) {
                        ForEach(SandboxMode.allCases, id: \.self) {
                            Text($0.rawValue).tag($0)
                        }
                    }
                }

                Section("系统提示词") {
                    TextEditor(text: $config.systemPrompt)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(minHeight: 220)
                    Button("恢复默认（无限制）") {
                        config.systemPrompt = Prompt.unrestricted
                    }
                }

                Section {
                    Button("保存并应用") {
                        onSave()
                        dismiss()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}
