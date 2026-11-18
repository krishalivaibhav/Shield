import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: ShieldModel
    @State private var newDomain = ""
    @State private var selection = Set<String>()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            GroupBox("Extensions") {
                VStack(spacing: 8) {
                    ForEach(model.blockers) { b in
                        row(title: "Shield \(b.definition.title)",
                            detail: b.definition.sources.map(\.name).joined(separator: ", "),
                            enabled: b.enabled,
                            count: b.ruleCount)
                    }
                    Divider()
                    row(title: "ShieldTube", detail: "YouTube ad removal (web extension)",
                        enabled: model.webExtensionEnabled, count: nil)
                }
                .padding(6)
            }
            HStack {
                Button {
                    Task { await model.updateFilters() }
                } label: {
                    Label("Update filters", systemImage: "arrow.down.circle")
                }
                .disabled(model.isUpdating)
                if model.isUpdating { ProgressView().controlSize(.small) }
                Spacer()
                Button("Refresh status") { Task { await model.refreshStates() } }
                Button("Open Safari Extensions settings") { model.openSafariSettings() }
            }
            Text(lastUpdatedText).font(.caption).foregroundStyle(.secondary)
            if let msg = model.statusMessage {
                Text(msg).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
            allowlistEditor
        }
        .padding(20)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "shield.lefthalf.filled").font(.system(size: 34)).foregroundStyle(.tint)
            VStack(alignment: .leading) {
                Text("Shield").font(.title.bold())
                Text("Ad, tracker and YouTube ad blocking for Safari").foregroundStyle(.secondary)
            }
        }
    }

    private func row(title: String, detail: String, enabled: Bool?, count: Int?) -> some View {
        HStack {
            Image(systemName: enabled == true ? "checkmark.circle.fill" : (enabled == false ? "xmark.circle" : "questionmark.circle"))
                .foregroundStyle(enabled == true ? .green : .secondary)
            VStack(alignment: .leading) {
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let count { Text("\(count.formatted()) rules").monospacedDigit().foregroundStyle(.secondary) }
            Text(enabled == true ? "On" : (enabled == false ? "Off" : "Unknown"))
                .frame(width: 64, alignment: .trailing)
        }
    }

    private var lastUpdatedText: String {
        guard let d = model.lastUpdated else { return "Last updated: never" }
        return "Last updated: \(d.formatted(date: .abbreviated, time: .shortened))"
    }

    private var allowlistEditor: some View {
        GroupBox("Allowlist – blocking is off on these sites") {
            VStack(alignment: .leading) {
                List(model.allowlist, id: \.self, selection: $selection) { Text($0) }
                    .frame(minHeight: 120)
                HStack {
                    TextField("example.com", text: $newDomain).onSubmit(add)
                    Button("Add", action: add).disabled(newDomain.isEmpty)
                    Button("Remove") {
                        let sel = selection
                        selection.removeAll()
                        Task { await model.removeAllowlisted(sel) }
                    }
                    .disabled(selection.isEmpty)
                }
            }
            .padding(6)
        }
    }

    private func add() {
        let d = newDomain
        newDomain = ""
        Task { await model.addAllowlisted(d) }
    }
}
