import SwiftUI
import ServiceManagement
import OSLog
import Shared
import AppKit

private let log = Logger(subsystem: "com.seanmullens.ratelimitwidget", category: "App")

@main
struct RatelimitWidgetApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?

    override init() {
        super.init()
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        log.notice("=== APP LAUNCHED ===")

        setupMenuBar()

        log.notice("Starting UsageRefreshScheduler...")
        UsageRefreshScheduler.shared.start()

        registerLoginItem()
        log.notice("=== APP LAUNCH COMPLETE ===")
    }

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "gauge.with.dots.needle.33percent", accessibilityDescription: "RatelimitWidget")
            button.action = #selector(togglePopover)
            button.target = self
        }

        let popover = NSPopover()
        popover.contentSize = NSSize(width: 240, height: 200)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: MenuBarView())
        self.popover = popover
    }

    @objc private func togglePopover() {
        guard let button = statusItem?.button, let popover else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func registerLoginItem() {
        if #available(macOS 13.0, *) {
            log.notice("Attempting SMAppService.mainApp.register()...")
            log.notice("SMAppService status BEFORE: \(SMAppService.mainApp.status.rawValue) (0=notRegistered, 1=enabled, 2=requiresApproval, 3=notFound)")
            do {
                try SMAppService.mainApp.register()
                log.notice("SMAppService.mainApp.register() SUCCEEDED")
            } catch {
                log.error("SMAppService.mainApp.register() FAILED: \(error.localizedDescription)")
                log.error("Error details: \(error)")
            }
            log.notice("SMAppService status AFTER: \(SMAppService.mainApp.status.rawValue)")
        } else {
            log.notice("SMAppService not available (pre-macOS 13)")
        }
    }
}

struct MenuBarView: View {
    @State private var usage: UsageData?

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "gauge.with.dots.needle.33percent")
                .font(.title2)
                .foregroundStyle(.tint)

            Text("RatelimitWidget")
                .font(.headline)

            Divider()

            if let usage {
                serviceRow(
                    name: "Claude",
                    utilization: usage.claude.map { "\(Int($0.fiveHourUtilization * 100))% / \(Int($0.sevenDayUtilization * 100))%" },
                    error: usage.claudeLastError,
                    unavailable: "No token — install Claude Code"
                )
                serviceRow(
                    name: "Codex",
                    utilization: usage.codex.map { "\(Int(($0.fiveHourUtilization ?? 0) * 100))% / \(Int(($0.weeklyUtilization ?? 0) * 100))%" },
                    error: usage.codexLastError,
                    unavailable: "No token — install Codex CLI"
                )

                if let updated = usage.lastUpdated {
                    Text("Updated \(updated, style: .time)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Fetching usage...")
                    .foregroundStyle(.secondary)
            }

            Divider()

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding()
        .frame(width: 220)
        .onAppear {
            usage = AppGroup.loadUsageData()
        }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            usage = AppGroup.loadUsageData()
        }
    }

    @ViewBuilder
    private func serviceRow(name: String, utilization: String?, error: String?, unavailable: String) -> some View {
        HStack {
            Text("\(name):")
            Spacer()
            if let utilization {
                Text(utilization)
                    .monospacedDigit()
            } else if let error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(1)
            } else {
                Text(unavailable)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
