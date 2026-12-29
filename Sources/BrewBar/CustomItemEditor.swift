import SwiftUI

/// 添加/编辑自定义启动项:分组字段 + iOS 式开关;内嵌于面板,避免 sheet 与菜单栏窗口冲突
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
        VStack(alignment: .leading, spacing: 14) {
            Text(isAdding ? "添加自定义启动项" : "编辑自定义启动项")
                .font(.system(size: 13, weight: .semibold))

            groupLabel("基本信息")
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    field("名称", text: $name, prompt: "如 redis-dev")
                    field("命令", text: $command, prompt: "如 redis-server /opt/homebrew/etc/redis.conf")
                    field("工作目录(可选)", text: $workdir, prompt: "/Users/muke/projects/demo")
                }
                .padding(12)
            }

            groupLabel("运行选项")
            Card {
                VStack(spacing: 0) {
                    switchRow("退出后自动重启", $autoRestart)
                    hairDivider
                    switchRow("应用启动时自动运行", $autoStart)
                }
            }

            HStack(spacing: 8) {
                Spacer()
                Button("取消") { onCancel() }
                    .buttonStyle(.bordered)
                Button("保存") {
                    var saved = definition
                    saved.name = trimmedName
                    saved.command = trimmedCommand
                    saved.workdir = trimmedWorkdir.isEmpty ? nil : trimmedWorkdir
                    saved.autoRestart = autoRestart
                    saved.autoStart = autoStart
                    onSave(saved)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!isValid)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func groupLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
    }

    private var hairDivider: some View {
        Divider()
            .padding(.leading, 12)
            .padding(.trailing, 12)
            .opacity(0.5)
    }

    /// 开关行:说明在左、开关在右,左右对齐
    private func switchRow(_ label: String, _ binding: Binding<Bool>) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
            Spacer()
            Toggle("", isOn: binding)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func field(_ label: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            TextField(prompt, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.primary.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
        }
    }
}