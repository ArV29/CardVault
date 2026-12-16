import SwiftUI
import UIKit

/// Settings → Diagnostics: the on-device event log, newest first, with copy and clear.
struct DiagnosticsView: View {
    @State private var log = DebugLog.shared
    @State private var area: DebugLog.Area?
    @State private var copied = false

    private var shown: [DebugLog.Entry] {
        log.entries.reversed().filter { area == nil || $0.area == area }
    }

    var body: some View {
        List {
            Section {
                Picker("Show", selection: $area) {
                    Text("All").tag(DebugLog.Area?.none)
                    ForEach(DebugLog.Area.allCases, id: \.self) { Text($0.rawValue.capitalized).tag(Optional($0)) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } footer: {
                Text("The last \(DebugLog.capacity) events on this iPhone. No card numbers, merchants or other secrets are logged.")
            }

            if shown.isEmpty {
                ContentUnavailableView("Nothing logged yet", systemImage: "list.bullet.rectangle")
            } else {
                ForEach(shown) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(entry.area.rawValue.uppercased())
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(entry.area == .error ? Theme.due : Theme.accent)
                            Spacer()
                            Text(entry.date.formatted(.dateTime.day().month(.abbreviated).hour().minute().second()))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(Theme.ink3)
                        }
                        Text(entry.message)
                            .font(.footnote)
                            .foregroundStyle(Theme.ink)
                            .textSelection(.enabled)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .navigationTitle("Diagnostics")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    UIPasteboard.general.string = log.text
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        copied = false
                    }
                }
                .disabled(log.entries.isEmpty)
                Button("Clear", systemImage: "trash", role: .destructive) { log.clear() }
                    .disabled(log.entries.isEmpty)
            }
        }
    }
}
