import SwiftUI
import DSHGoCore

struct ChatView: View {
    @ObservedObject var model: ChatModel
    @Binding var showSettings: Bool
    @State private var input: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(model.messages) { b in
                            bubble(b).id(b.id)
                        }
                        if !model.streaming.isEmpty {
                            bubble(ChatModel.Bubble(kind: .assistant,
                                                    text: model.streaming))
                                .id("streaming")
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
                .onChange(of: model.messages.count) { _, _ in
                    withAnimation { proxy.scrollTo(model.messages.last?.id,
                                                   anchor: .bottom) }
                }
                .onChange(of: model.streaming) { _, _ in
                    proxy.scrollTo("streaming", anchor: .bottom)
                }
            }

            Divider()

            HStack(spacing: 8) {
                TextField("说点什么…", text: $input, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...6)
                    .focused($focused)
                    .padding(10)
                    .background(Color(white: 0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .onSubmit(send)

                if model.busy {
                    Button {
                        model.stop()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .frame(width: 42, height: 42)
                            .background(Color.red.opacity(0.85))
                            .foregroundStyle(.white)
                            .clipShape(Circle())
                    }
                } else {
                    Button(action: send) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 18, weight: .bold))
                            .frame(width: 42, height: 42)
                            .background(input.isEmpty ? Color.gray : Color.accentColor)
                            .foregroundStyle(.white)
                            .clipShape(Circle())
                    }
                    .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            HStack(spacing: 6) {
                Circle()
                    .fill(model.busy ? Color.orange : Color.green)
                    .frame(width: 7, height: 7)
                Text(model.status.isEmpty ? "就绪" : model.status)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(model.config.model)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 6)
        }
        .background(Color(white: 0.08))
    }

    private func send() {
        let t = input
        input = ""
        model.send(t)
    }

    @ViewBuilder
    private func bubble(_ b: ChatModel.Bubble) -> some View {
        switch b.kind {
        case .user:
            HStack {
                Spacer(minLength: 40)
                Text(b.text)
                    .padding(10)
                    .background(Color.accentColor.opacity(0.85))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        case .assistant:
            HStack {
                Text(b.text)
                    .padding(10)
                    .background(Color(white: 0.16))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .textSelection(.enabled)
                Spacer(minLength: 40)
            }
        case .tool:
            VStack(alignment: .leading, spacing: 4) {
                Label(b.title, systemImage: "wrench.and.screwdriver")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.orange)
                Text(b.text)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(white: 0.12))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        case .error:
            Label(b.text, systemImage: "exclamationmark.triangle")
                .font(.system(size: 12))
                .foregroundStyle(.red)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.red.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        case .note:
            Text(b.text)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }
}
