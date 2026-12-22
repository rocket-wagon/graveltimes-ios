// The native panel (⚡ button): follow a car on the Lock Screen, see what's being followed, and choose
// where the app gets its data (production, or a replay on your computer).
import ActivityKit
import SwiftUI

struct LiveActivitySheet: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var manager: LiveActivityManager
    @Environment(\.dismiss) private var dismiss

    let prefill: Prefill
    /// reload the web view after the web address changes
    let reloadWeb: () -> Void

    @State private var rallies: [LiveActivityManager.SlotRally] = []
    @State private var loading = false
    @State private var slot: Int?
    @State private var car: String?
    @State private var computerHost = ""
    @State private var showAdvanced = false

    var body: some View {
        NavigationStack {
            Form {
                if !manager.enabled {
                    Section {
                        Label("Live Activities are turned off for Gravel Times. Turn them on in Settings → Gravel Times.", systemImage: "exclamationmark.triangle")
                    }
                }

                if !manager.activities.isEmpty {
                    Section("On your Lock Screen") {
                        ForEach(manager.activities, id: \.id) { a in
                            VStack(alignment: .leading, spacing: 4) {
                                Text("#\(a.attributes.carNumber) \(a.attributes.crew)").font(.headline)
                                Text(a.attributes.rallyTitle).font(.subheadline).foregroundStyle(.secondary)
                                Text(a.content.state.overallLine(carClass: a.attributes.carClass)).font(.subheadline)
                                if let token = manager.pushTokens[a.id] {
                                    Text("Push token: \(token)").font(.caption2.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                                    if let st = manager.tokenStatus[a.id] {
                                        Text("Background updates: \(st)").font(.caption2).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .swipeActions { Button("End", role: .destructive) { Task { await manager.end(a) } } }
                        }
                        Button("End all", role: .destructive) { Task { await manager.endAll() } }
                    }
                }

                Section {
                    Toggle("Start for followed competitors", isOn: $settings.autoStart)
                        .onChange(of: settings.autoStart) { manager.autoStartChanged() }
                } footer: {
                    Text(settings.followedUids.isEmpty
                         ? "Follow competitors with ☆ in Gravel Times. Their Live Activity then starts by itself each rally day, with an alert when a stage time comes in."
                         : "\(settings.followedUids.count) followed. Their Live Activity starts by itself each rally day (up to 2 cars per rally), with an alert when a stage time comes in.")
                }

                Section {
                    if loading {
                        ProgressView()
                    } else if rallies.isEmpty {
                        Text("No live rallies right now.").foregroundStyle(.secondary)
                    } else {
                        Picker("Rally", selection: $slot) {
                            Text("Choose…").tag(Int?.none)
                            ForEach(rallies) { r in Text(r.summary.title).tag(Int?.some(r.slot)) }
                        }
                        if let cars = rallies.first(where: { $0.slot == slot })?.summary.cars {
                            Picker("Car", selection: $car) {
                                Text("Choose…").tag(String?.none)
                                ForEach(cars) { c in Text(c.label).tag(String?.some(c.number)) }
                            }
                        }
                        Button("Follow on Lock Screen") {
                            guard let slot, let car else { return }
                            Task {
                                await manager.start(slot: slot, car: car)
                                if manager.lastError == nil { dismiss() }
                            }
                        }
                        .disabled(slot == nil || car == nil || !manager.enabled)
                    }
                } header: {
                    Text("Follow a car")
                } footer: {
                    Text("Updates while Gravel Times is open. With the app closed, the Lock Screen keeps the last result until you open it again.")
                }

                if let err = manager.lastError {
                    Section { Text(err).foregroundStyle(.red) }
                }

                Section {
                    DisclosureGroup("Data source", isExpanded: $showAdvanced) {
                        Text(settings.isProduction ? "graveltimes.com (live)" : "Testing: \(settings.feedBase)")
                            .font(.subheadline)
                        TextField("Computer's IP, e.g. 192.168.1.20", text: $computerHost)
                            .keyboardType(.numbersAndPunctuation)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Button("Use replay on this computer") {
                            settings.useComputer(host: computerHost)
                            sourceChanged()
                        }
                        .disabled(computerHost.trimmingCharacters(in: .whitespaces).isEmpty)
                        Button("Back to graveltimes.com") {
                            settings.resetToProduction()
                            sourceChanged()
                        }
                        .disabled(settings.isProduction)
                        LabeledContent("Web app", value: settings.webBase).font(.caption)
                        LabeledContent("Live files", value: settings.feedBase).font(.caption)
                        LabeledContent("Worker", value: settings.workerBase).font(.caption)
                        Toggle("Request push tokens", isOn: $settings.requestPushToken)
                        if let st = manager.startStatus {
                            LabeledContent("Auto-start", value: st).font(.caption)
                        }
                    }
                } footer: {
                    Text("For testing: run the stage-times replay server and `node server.js --live` on your computer (README → Testing with a replay).")
                }
            }
            .navigationTitle("Live Activities")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { await loadRallies() }
            .refreshable { await loadRallies() }
        }
    }

    private func loadRallies() async {
        loading = true
        rallies = await manager.liveRallies()
        loading = false
        // suggest the car on the page being viewed, else the only live rally
        if slot == nil { slot = prefill.slot.flatMap { s in rallies.contains { $0.slot == s } ? s : nil } ?? (rallies.count == 1 ? rallies[0].slot : nil) }
        if car == nil, let c = prefill.car, slot == prefill.slot { car = c }
    }

    private func sourceChanged() {
        manager.feedChanged()
        reloadWeb()
        slot = nil
        car = nil
        Task { await loadRallies() }
    }
}
