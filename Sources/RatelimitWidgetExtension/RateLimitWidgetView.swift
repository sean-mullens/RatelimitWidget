import SwiftUI
import WidgetKit
import Shared

struct RateLimitWidgetView: View {
    let entry: RateLimitEntry

    @Environment(\.widgetFamily) var family

    var body: some View {
        if entry.isPlaceholder {
            PlaceholderView()
        } else if let usage = entry.usage {
            switch family {
            case .systemSmall:
                SmallWidgetView(usage: usage)
            case .systemMedium:
                MediumWidgetView(usage: usage)
            case .systemLarge:
                LargeWidgetView(usage: usage)
            default:
                MediumWidgetView(usage: usage)
            }
        } else {
            NoDataView()
        }
    }
}

// MARK: - Shared

enum OverallStatus {
    case active, warning, rateLimited, unknown

    static func from(usage: UsageData) -> OverallStatus {
        let statuses: [UsageData.UsageStatus] = [usage.claude?.status, usage.codex.flatMap { codex in
            if let r = codex.requestsRemaining, let l = codex.requestsLimit, l > 0 {
                return UsageData.UsageStatus.from(utilization: Double(l - r) / Double(l))
            }
            return codex.fiveHourUtilization.map { UsageData.UsageStatus.from(utilization: $0) }
        }].compactMap { $0 }
        guard !statuses.isEmpty else { return .unknown }
        for s in statuses {
            if s == .rateLimited { return .rateLimited }
        }
        for s in statuses {
            if s == .warning { return .warning }
        }
        return .active
    }
}

extension UsageData.UsageStatus {
    var overall: OverallStatus {
        switch self {
        case .active: return .active
        case .warning: return .warning
        case .rateLimited: return .rateLimited
        case .unknown: return .unknown
        }
    }
}

extension OverallStatus {
    var gradient: Gradient {
        switch self {
        case .active:
            return Gradient(colors: [Color(white: 0.12), Color(white: 0.18)])
        case .warning:
            return Gradient(colors: [Color(white: 0.14), Color(white: 0.2)])
        case .rateLimited:
            return Gradient(colors: [Color(white: 0.16), Color(white: 0.22)])
        case .unknown:
            return Gradient(colors: [Color(white: 0.1), Color(white: 0.15)])
        }
    }

    var accent: Color {
        switch self {
        case .active: return Color.green
        case .warning: return Color.orange
        case .rateLimited: return Color.red
        case .unknown: return Color.gray
        }
    }

    var accentGradient: Gradient {
        switch self {
        case .active: return Gradient(colors: [Color.green, Color.teal])
        case .warning: return Gradient(colors: [Color.orange, Color.yellow])
        case .rateLimited: return Gradient(colors: [Color.red, Color.orange])
        case .unknown: return Gradient(colors: [Color.gray, Color(white: 0.5)])
        }
    }
}

// MARK: - Placeholder / No Data

struct PlaceholderView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 28))
                .foregroundStyle(.tertiary)
                .symbolRenderingMode(.hierarchical)
            Text("RateLimit Widget")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text("Launch app to start monitoring")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .containerBackground(.background, for: .widget)
    }
}

struct NoDataView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "antenna.radiowaves.left.and.right.slash")
                .font(.system(size: 24))
                .foregroundStyle(.tertiary)
                .symbolRenderingMode(.hierarchical)
            Text("No Data")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text("Open RatelimitWidget to fetch usage data")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .containerBackground(.background, for: .widget)
    }
}

// MARK: - Small Widget

struct SmallWidgetView: View {
    let usage: UsageData
    let status: OverallStatus

    init(usage: UsageData) {
        self.usage = usage
        self.status = OverallStatus.from(usage: usage)
    }

    var body: some View {
        VStack(spacing: 0) {
            topSection
            Spacer(minLength: 0)
            bottomBar
        }
        .padding(12)
        .containerBackground(status.gradient, for: .widget)
    }

    @ViewBuilder
    private var topSection: some View {
        if let claude = usage.claude {
            ServiceSmallView(
                icon: "brain.head.profile",
                name: "Claude",
                utilization: claude.fiveHourUtilization,
                sevenDayUtilization: claude.sevenDayUtilization,
                status: claude.status,
                reset: claude.resetCountdownString
            )
        } else if let codex = usage.codex {
            codexSmallView(codex)
        } else {
            VStack(spacing: 4) {
                Image(systemName: "questionmark.circle")
                    .font(.title2)
                    .foregroundStyle(.tertiary)
                if let error = usage.claudeLastError ?? usage.codexLastError {
                    Text(error)
                        .font(.caption2)
                        .foregroundStyle(.red.opacity(0.7))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                } else {
                    Text("No sources")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    @ViewBuilder
    private func codexSmallView(_ codex: UsageData.CodexUsage) -> some View {
        let utilization = codex.requestsLimit.map { limit -> Double in
            guard limit > 0, let remaining = codex.requestsRemaining else { return 0 }
            return Double(limit - remaining) / Double(limit)
        } ?? codex.fiveHourUtilization ?? 0
        let codexStatus = UsageData.UsageStatus.from(utilization: utilization)

        ServiceSmallView(
            icon: "chevron.left.forwardslash.chevron.right",
            name: "Codex",
            utilization: utilization,
            sevenDayUtilization: codex.weeklyUtilization,
            status: codexStatus,
            reset: codex.resetCountdownString ?? (usage.claude?.resetCountdownString ?? "")
        )
    }

    private var bottomBar: some View {
        HStack(spacing: 4) {
            if usage.isStale {
                Image(systemName: "clock")
                    .font(.caption2)
                Text("Stale")
                    .font(.caption2)
            } else if let lastUpdated = usage.lastUpdated {
                Text(lastUpdated, style: .time)
                    .font(.caption2)
            }
            Spacer()
            if usage.claude == nil && usage.codex != nil {
                Text("Codex")
                    .font(.caption2.weight(.medium))
            } else if usage.codex == nil && usage.claude != nil {
                Text("Claude")
                    .font(.caption2.weight(.medium))
            }
        }
        .foregroundStyle(.white.opacity(0.5))
    }
}

struct ServiceSmallView: View {
    let icon: String
    let name: String
    let utilization: Double
    let sevenDayUtilization: Double?
    let status: UsageData.UsageStatus
    let reset: String

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.medium))
                    .symbolRenderingMode(.hierarchical)
                Text(name)
                    .font(.caption.weight(.medium))
                Spacer()
                statusDot
            }
            .foregroundStyle(.white.opacity(0.7))

            ZStack {
                Text("\(Int(utilization * 100))")
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [statusColor, statusColor.opacity(0.6)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                if status == .rateLimited {
                    Text("\(Int(utilization * 100))")
                        .font(.system(size: 52, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.2))
                        .blur(radius: 4)
                }
            }
            .overlay(alignment: .topTrailing) {
                Text("%")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.4))
                    .padding(.top, 6)
            }

            PillBar(value: utilization, color: statusColor)
                .frame(height: 5)

            Text("Reset \(reset)")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    private var statusDot: some View {
        Circle()
            .fill(statusColor)
            .frame(width: 7, height: 7)
    }

    var statusColor: Color {
        switch status {
        case .active: return Color.green
        case .warning: return Color.orange
        case .rateLimited: return Color.red
        case .unknown: return Color.gray
        }
    }
}

struct PillBar: View {
    let value: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(0.15))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [color, color.opacity(0.7)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: geo.size.width * CGFloat(min(value, 1.0)))
            }
        }
    }
}

// MARK: - Medium Widget

struct MediumWidgetView: View {
    let usage: UsageData
    let status: OverallStatus

    init(usage: UsageData) {
        self.usage = usage
        self.status = OverallStatus.from(usage: usage)
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                if let claude = usage.claude {
                    MediumCardView(
                        icon: "brain.head.profile",
                        name: "Claude",
                        primaryUtil: claude.fiveHourUtilization,
                        secondaryUtil: claude.sevenDayUtilization,
                        secondaryLabel: "7d",
                        status: claude.status,
                        reset: claude.resetCountdownString
                    )
                } else {
                    noServiceCard(
                        icon: "brain.head.profile",
                        name: "Claude",
                        message: usage.claudeLastError ?? "Not configured",
                        isError: usage.claudeLastError != nil
                    )
                }

                if let codex = usage.codex {
                    codexMediumCard(codex)
                } else {
                    noServiceCard(
                        icon: "chevron.left.forwardslash.chevron.right",
                        name: "Codex",
                        message: usage.codexLastError ?? "Not configured",
                        isError: usage.codexLastError != nil
                    )
                }
            }

            footer
        }
        .padding(12)
        .containerBackground(status.gradient, for: .widget)
    }

    @ViewBuilder
    private func codexMediumCard(_ codex: UsageData.CodexUsage) -> some View {
        let utilization = codex.requestsLimit.map { limit -> Double in
            guard limit > 0, let remaining = codex.requestsRemaining else { return 0 }
            return Double(limit - remaining) / Double(limit)
        } ?? codex.fiveHourUtilization ?? 0
        let codexStatus = UsageData.UsageStatus.from(utilization: utilization)

        MediumCardView(
            icon: "chevron.left.forwardslash.chevron.right",
            name: "Codex",
            primaryUtil: utilization,
            secondaryUtil: codex.weeklyUtilization,
            secondaryLabel: "7d",
            status: codexStatus,
            reset: codex.resetCountdownString ?? ""
        )
    }

    private func noServiceCard(icon: String, name: String, message: String, isError: Bool = false) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3)
                .symbolRenderingMode(.hierarchical)
            Text(name)
                .font(.caption.weight(.medium))
            Text(message)
                .font(.caption2)
                .foregroundStyle(isError ? .red.opacity(0.6) : .white.opacity(0.4))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .foregroundStyle(.white.opacity(0.5))
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if usage.isStale {
                Label("Stale data", systemImage: "clock")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
            Spacer()
            if let lastUpdated = usage.lastUpdated {
                Text("Updated \(lastUpdated, style: .relative)")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
    }
}

struct MediumCardView: View {
    let icon: String
    let name: String
    let primaryUtil: Double
    let secondaryUtil: Double?
    let secondaryLabel: String
    let status: UsageData.UsageStatus
    let reset: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption)
                    .symbolRenderingMode(.hierarchical)
                Text(name)
                    .font(.caption.weight(.semibold))
                Spacer()
                Circle()
                    .fill(statusColor)
                    .frame(width: 6, height: 6)
            }
            .foregroundStyle(.white.opacity(0.7))

            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("\(Int(primaryUtil * 100))")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                Text("%")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.4))
                    .padding(.leading, 1)
            }
            .foregroundStyle(statusColor)

            PillBar(value: primaryUtil, color: statusColor)
                .frame(height: 4)

            if let secondary = secondaryUtil {
                HStack(spacing: 4) {
                    Text("\(secondaryLabel) \(Int(secondary * 100))%")
                        .font(.caption2)
                    Spacer()
                }
                .foregroundStyle(.white.opacity(0.45))
            }

            Text(reset.isEmpty ? "" : "Reset \(reset)")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.35))
                .lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    var statusColor: Color {
        switch status {
        case .active: return Color.green
        case .warning: return Color.orange
        case .rateLimited: return Color.red
        case .unknown: return Color.gray
        }
    }
}

// MARK: - Large Widget

struct LargeWidgetView: View {
    let usage: UsageData
    let status: OverallStatus

    init(usage: UsageData) {
        self.usage = usage
        self.status = OverallStatus.from(usage: usage)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.bottom, 12)

            if let claude = usage.claude {
                LargeServiceSection(
                    icon: "brain.head.profile",
                    name: "Claude Code",
                    status: claude.status,
                    bars: [
                        ("5 Hour", claude.fiveHourUtilization, claude.status),
                        ("7 Day", claude.sevenDayUtilization, claude.status),
                    ],
                    reset: claude.resetCountdownString
                )
            } else {
                unavailableSection(icon: "brain.head.profile", name: "Claude Code", message: usage.claudeLastError ?? "Authenticate in Claude Code CLI to enable", isError: usage.claudeLastError != nil)
            }

            if usage.claude != nil && usage.codex != nil {
                Divider()
                    .background(.white.opacity(0.1))
                    .padding(.vertical, 8)
            }

            if let codex = usage.codex {
                codexLargeSection(codex)
            } else {
                unavailableSection(icon: "chevron.left.forwardslash.chevron.right", name: "Codex CLI", message: usage.codexLastError ?? "Install Codex CLI to enable", isError: usage.codexLastError != nil)
            }
        }
        .padding(14)
        .containerBackground(status.gradient, for: .widget)
    }

    private var header: some View {
        HStack {
            Text("Rate Limits")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))

            Spacer()

            HStack(spacing: 4) {
                if usage.isStale {
                    Image(systemName: "clock")
                        .font(.caption2)
                    Text("Stale")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                } else if let lastUpdated = usage.lastUpdated {
                    Text(lastUpdated, style: .time)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
        }
    }

    private func codexLargeSection(_ codex: UsageData.CodexUsage) -> some View {
        let codexStatus: UsageData.UsageStatus
        let bars: [(String, Double, UsageData.UsageStatus)]
        (bars, codexStatus) = buildCodexBars(codex)
        return LargeServiceSection(
            icon: "chevron.left.forwardslash.chevron.right",
            name: "Codex CLI",
            status: codexStatus,
            bars: bars,
            reset: codex.resetCountdownString ?? ""
        )
    }

    private func buildCodexBars(_ codex: UsageData.CodexUsage) -> (bars: [(label: String, utilization: Double, status: UsageData.UsageStatus)], status: UsageData.UsageStatus) {
        let utilization = codex.requestsLimit.map { limit -> Double in
            guard limit > 0, let remaining = codex.requestsRemaining else { return 0 }
            return Double(limit - remaining) / Double(limit)
        } ?? codex.fiveHourUtilization ?? 0
        let codexStatus = UsageData.UsageStatus.from(utilization: utilization)
        var bars: [(label: String, utilization: Double, status: UsageData.UsageStatus)] = []

        if codex.requestsRemaining != nil || codex.requestsLimit != nil {
            let reqUtil = codex.requestsLimit.map { limit -> Double in
                guard limit > 0, let remaining = codex.requestsRemaining else { return 0 }
                return Double(limit - remaining) / Double(limit)
            } ?? 0
            bars.append(("Requests", reqUtil, codexStatus))
        }
        if let tokensRemaining = codex.tokensRemaining, let tokensLimit = codex.tokensLimit, tokensLimit > 0 {
            let tokUtil = Double(tokensLimit - tokensRemaining) / Double(tokensLimit)
            bars.append(("Tokens", tokUtil, codexStatus))
        }
        if codex.requestsRemaining == nil, let fiveHr = codex.fiveHourUtilization {
            bars.append(("5 Hour", fiveHr, codexStatus))
        }
        if let weekly = codex.weeklyUtilization {
            bars.append(("7 Day", weekly, codexStatus))
        }
        return (bars, codexStatus)
    }

    private func unavailableSection(icon: String, name: String, message: String, isError: Bool = false) -> some View {
        HStack(spacing: 10) {
            Image(systemName: isError ? "exclamationmark.triangle" : icon)
                .font(.title3)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(isError ? .red.opacity(0.5) : .white.opacity(0.4))
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.headline)
                Text(message)
                    .font(.caption)
            }
            .foregroundStyle(isError ? .red.opacity(0.7) : .white.opacity(0.4))
        }
        .padding(.vertical, 4)
    }

}

struct LargeServiceSection: View {
    let icon: String
    let name: String
    let status: UsageData.UsageStatus
    let bars: [(label: String, utilization: Double, status: UsageData.UsageStatus)]
    let reset: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.subheadline)
                    .symbolRenderingMode(.hierarchical)
                Text(name)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                Spacer()
                statusBadge
            }
            .foregroundStyle(.white.opacity(0.8))

            ForEach(Array(bars.enumerated()), id: \.offset) { _, bar in
                LargeUtilRow(
                    label: bar.label,
                    utilization: bar.utilization,
                    status: bar.status
                )
            }

            if !reset.isEmpty {
                Text("Reset \(reset)")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
    }

    private var statusBadge: some View {
        Text(statusText)
            .font(.caption2.weight(.medium))
            .foregroundStyle(statusColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(statusColor.opacity(0.15))
            .clipShape(Capsule())
    }

    var statusColor: Color {
        switch status {
        case .active: return Color.green
        case .warning: return Color.orange
        case .rateLimited: return Color.red
        case .unknown: return Color.gray
        }
    }

    var statusText: String {
        switch status {
        case .active: return "Active"
        case .warning: return "Warning"
        case .rateLimited: return "Limited"
        case .unknown: return "Unknown"
        }
    }
}

struct LargeUtilRow: View {
    let label: String
    let utilization: Double
    let status: UsageData.UsageStatus

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.55))
                .frame(width: 52, alignment: .leading)

            PillBar(value: utilization, color: statusColor)
                .frame(height: 5)

            Text("\(Int(utilization * 100))%")
                .font(.caption.weight(.medium))
                .foregroundStyle(statusColor)
                .frame(width: 34, alignment: .trailing)
                .monospacedDigit()
        }
    }

    var statusColor: Color {
        switch status {
        case .active: return Color.green
        case .warning: return Color.orange
        case .rateLimited: return Color.red
        case .unknown: return Color.gray
        }
    }
}
