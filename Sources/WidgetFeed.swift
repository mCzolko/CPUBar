import Foundation
import WidgetKit

/// Feeds the desktop widget: writes a snapshot to the shared container and asks WidgetKit to
/// redraw, but only while a CPUBar widget is placed somewhere.
@MainActor
final class WidgetFeed {
    private static let configurationCheckInterval: TimeInterval = 30

    private var hasWidgets = false
    private var lastConfigurationCheck = Date.distantPast

    func publish(_ snapshot: @autoclosure () -> Snapshot) {
        checkConfigurations()
        guard hasWidgets else { return }
        do {
            try snapshot().write()
            WidgetCenter.shared.reloadTimelines(ofKind: Snapshot.widgetKind)
        } catch {
            hasWidgets = false // no app group container; try again after the next check
        }
    }

    private func checkConfigurations() {
        let now = Date()
        guard now.timeIntervalSince(lastConfigurationCheck) >= Self.configurationCheckInterval else { return }
        lastConfigurationCheck = now
        WidgetCenter.shared.getCurrentConfigurations { [weak self] result in
            let placed = (try? result.get())?.contains { $0.kind == Snapshot.widgetKind } ?? false
            Task { @MainActor in self?.hasWidgets = placed }
        }
    }
}
