// ╔══════════════════════════════════════════════════════════════╗
// ║           KAUAI VIP 2026 — Reorder Trips Sheet              ║
// ║           ReorderTripsView.swift                             ║
// ╚══════════════════════════════════════════════════════════════╝

import SwiftUI

/// Drag-to-reorder list for one pay period's trips. Saving stores a custom
/// order on the period (`isManuallyOrdered`); "Sort by Date & Time" goes back
/// to the automatic order. Nothing is written until Save.
/// Presented as a sheet — the caller MUST inject `.environmentObject(store)`.
struct ReorderTripsView: View {
    let periodID: UUID

    @EnvironmentObject var store: TimesheetStore
    @Environment(\.dismiss) private var dismiss

    @State private var working: [Trip] = []
    @State private var isAuto = true
    @State private var loaded = false

    private var period: PayPeriod? { store.periods.first { $0.id == periodID } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(working) { trip in
                        ReorderTripRow(trip: trip)
                            .listRowBackground(AppTheme.oceanMedium)
                    }
                    .onMove { from, to in
                        working.move(fromOffsets: from, toOffset: to)
                        isAuto = false
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                } header: {
                    Text(isAuto ? "Automatic order · newest first" : "Custom order")
                        .foregroundColor(AppTheme.textTertiary)
                } footer: {
                    Text("Drag the handles to set the order trips appear in this period. PDF and CSV exports stay in date order.")
                        .foregroundColor(AppTheme.textTertiary)
                }

                Section {
                    Button {
                        withAnimation { working = period?.autoSortedTrips ?? working }
                        isAuto = true
                    } label: {
                        Label("Sort by Date & Time", systemImage: "calendar.badge.clock")
                            .foregroundColor(isAuto ? AppTheme.textTertiary : AppTheme.coral)
                    }
                    .disabled(isAuto)
                    .listRowBackground(AppTheme.oceanMedium)
                }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background(AppTheme.oceanDeep.ignoresSafeArea())
            .navigationTitle("Reorder Trips")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(AppTheme.oceanDeep, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundColor(AppTheme.coral)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.bold)
                        .foregroundColor(AppTheme.coral)
                }
            }
            .onAppear {
                guard !loaded, let p = period else { return }
                working = p.displayTrips
                isAuto  = !p.hasManualOrder
                loaded  = true
            }
        }
    }

    private func save() {
        if isAuto {
            store.resetTripOrder(inPeriod: periodID)
        } else {
            store.reorderTrips(working.map(\.id), inPeriod: periodID)
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

// MARK: - Compact row
private struct ReorderTripRow: View {
    let trip: Trip

    private var timeText: String {
        if trip.hasPUTime { return "PU \(trip.formattedPickup)" }
        if trip.hasLeftBase { return "LB \(trip.formattedLeftBase)" }
        if trip.hasDOTime { return "DO \(trip.formattedDropoff)" }
        return ""
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(trip.date.formatted(.dateTime.day()))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(AppTheme.textPrimary)
                Text(trip.date.formatted(.dateTime.month(.abbreviated)))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(AppTheme.textTertiary)
            }
            .frame(width: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(trip.clientName.isEmpty ? trip.service.rawValue : trip.clientName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(AppTheme.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text("\(trip.service.icon) \(trip.service.rawValue)")
                    if !timeText.isEmpty { Text("· \(timeText)") }
                    if !trip.isActive { Text("· Inactive") }
                }
                .font(.system(size: 12))
                .foregroundColor(AppTheme.textSecondary)
                .lineLimit(1)
            }
        }
        .opacity(trip.isActive ? 1 : 0.55)
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
