import AppKit
import SwiftUI

/// 观察面板窗口的 key 状态:打开时刷新并轮询,关闭时停止轮询,空闲零开销
struct PanelLifecycleObserver: NSViewRepresentable {
    let onOpen: () -> Void
    let onClose: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onOpen: onOpen, onClose: onClose)
    }

    func makeNSView(context: Context) -> NSView {
        // SwiftUI 保证 makeNSView 在主线程调用
        MainActor.assumeIsolated {
            let view = NSView()
            context.coordinator.view = view
            DispatchQueue.main.async {
                context.coordinator.attach()
            }
            return view
        }
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.detach()
    }

    // 仅在通知回调(主队列)中使用,手动声明 Sendable 以适配严格并发
    final class Coordinator: NSObject, @unchecked Sendable {
        let onOpen: () -> Void
        let onClose: () -> Void
        weak var view: NSView?
        private var tokens: [NSObjectProtocol] = []

        init(onOpen: @escaping () -> Void, onClose: @escaping () -> Void) {
            self.onOpen = onOpen
            self.onClose = onClose
        }

        // 通知回调始终在主队列触发
        func attach() {
            MainActor.assumeIsolated {
                self.attachOnMain()
            }
        }

        @MainActor
        private func attachOnMain() {
            detach()
            guard let window = view?.window else { return }
            let center = NotificationCenter.default
            tokens.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
                self?.onOpen()
            })
            tokens.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
                self?.onClose()
            })
        }

        func detach() {
            tokens.forEach { NotificationCenter.default.removeObserver($0) }
            tokens = []
        }
    }
}