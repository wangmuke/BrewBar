import SwiftUI

/// 添加/编辑自定义启动项:名称、命令、工作目录、自动重启;内嵌于面板,避免 sheet 与菜单栏窗口冲突
struct CustomItemEditor: View {
    let definition: CustomItemDefinition
    let isAdding: Bool
    let onSave: (CustomItemDefinition) -> Void
    let onCancel: () -> Void

    @State private var name: String
    @State private var command: String
    @State private var workdir: String
    @State private var autoRestart: Bool
    @State private var autoStart: Bool

    init(
        definition: CustomItemDefinition,
        isAdding: Bool,
        onSave: @escaping (CustomItemDefinition) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.definition = definition
        self.isAdding = isAdding
        self.onSave = onSave
        self.onCancel = onCancel
        _name = State(initialValue: definition.name)
        _command = State(initialValue: definition.command)
        _workdir = State(initialValue: definition.workdir ?? "")
        _autoRestart = State(initialValue: definition.autoRestart)
        _autoStart = State(initialValue: definition.autoStart)
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }
    private var trimmedCommand: String { command.trimmingCharacters(in: .whitespaces) }
    private var trimmedWorkdir: String { workdir.trimmingCharacters(in: .whitespaces) }
    private var isValid: Bool { !trimmedName.isEmpty && !trimmedCommand.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isAdding ? "添加自定义启动项" : "编辑自定义启动项")
                .font(.system(size: 13, weight: .semibold))

            field("名称", text: $name, prompt: "如 redis-dev")
            field("命令", text: $command, prompt: "如 redis-server /opt/homebrew/etc/redis.conf")
            field("工作目录(可选)", text: $workdir, prompt: "/Users/muke/projects/demo")

            Toggle("退出后自动重启", isOn: $autoRestart)
                .font(.system(size: 12))
                .toggleStyle(.checkbox)
            Toggle("应用启动时自动运行", isOn: $autoStart)
                .font(.system(size: 12))
                .toggleStyle(.checkbox)

            HStack(spacing: 8) {
                Spacer()
                Button("取消") { onCancel() }
                Button("保存") {
                    var saved = definition
                    saved.name = trimmedName
                    saved.command = trimmedCommand
                    saved.workdir = trimmedWorkdir.isEmpty ? nil : trimmedWorkdir
                    saved.autoRestart = autoRestart
                    saved.autoStart = autoStart
                    onSave(saved)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!isValid)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func field(_ label: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            TextField(prompt, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))
        }
    }
}
