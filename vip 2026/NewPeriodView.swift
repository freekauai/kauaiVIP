// ╔══════════════════════════════════════════════════════════════╗
// ║           KAUAI VIP 2026 — New Pay Period Screen            ║
// ║           NewPeriodView.swift                                ║
// ╚══════════════════════════════════════════════════════════════╝

import SwiftUI

struct NewPeriodView: View {
    @EnvironmentObject var store: TimesheetStore
    @Environment(\.dismiss) var dismiss

    @State private var startDate = PeriodCalendar.nextStart(after: [])
    @State private var endDate   = PeriodCalendar.suggestedEnd(for: PeriodCalendar.nextStart(after: []))
    @State private var didSeedDates = false
    @State private var showAlert  = false
    @State private var alertMsg   = ""

    private var dayCount: Int {
        PeriodCalendar.dayCount(from: startDate, to: endDate)
    }
    private var isValid: Bool { PeriodCalendar.isValid(start: startDate, end: endDate) }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.oceanDeep.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: AppTheme.cardSpacing) {

                        // ── Date Range ─────────────────────────────────
                        AppCard {
                            VStack(alignment: .leading, spacing: 20) {
                                Text("📅 PERIOD DATES").labelStyle()

                                // Start
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Start Date")
                                        .font(.system(size: 13))
                                        .foregroundColor(AppTheme.textSecondary)
                                    DatePicker("Start Date", selection: $startDate, displayedComponents: .date)
                                        .datePickerStyle(.compact)
                                        .labelsHidden()
                                        .tint(AppTheme.coral)
                                        .onChange(of: startDate) { _, newDate in
                                            // Snap to the semi-monthly end (1st → 15th, 16th → month end).
                                            endDate = PeriodCalendar.suggestedEnd(for: newDate)
                                        }
                                }

                                Divider().background(AppTheme.oceanLight)

                                // End
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("End Date")
                                        .font(.system(size: 13))
                                        .foregroundColor(AppTheme.textSecondary)
                                    DatePicker("End Date", selection: $endDate,
                                               in: startDate...,
                                               displayedComponents: .date)
                                        .datePickerStyle(.compact)
                                        .labelsHidden()
                                        .tint(AppTheme.coral)
                                }
                            }
                        }

                        // ── Day Count Indicator ────────────────────────
                        dayCountBadge

                        // ── Info Box ───────────────────────────────────
                        AppCard {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "info.circle.fill")
                                    .foregroundColor(AppTheme.info)
                                    .font(.system(size: 18))
                                Text("Pay periods run **1st–15th** and **16th–end of month** (14–16 days; 13 for late February). Pick a start date and the end date fills in.")
                                    .font(.system(size: 13))
                                    .foregroundColor(AppTheme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        // ── Overlap Warning ────────────────────────────
                        if hasOverlap {
                            AppCard {
                                HStack(spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundColor(AppTheme.warning)
                                    Text("This period overlaps with an existing period.")
                                        .font(.system(size: 13))
                                        .foregroundColor(AppTheme.warning)
                                }
                            }
                        }

                        // ── Create Button ──────────────────────────────
                        CoralButton("Create Period", disabled: !isValid, action: createPeriod)
                            .padding(.bottom, 32)
                    }
                    .padding(AppTheme.screenPad)
                }
            }
            .onAppear {
                // Pre-fill with the period right after the latest one.
                guard !didSeedDates else { return }
                didSeedDates = true
                startDate = PeriodCalendar.nextStart(after: store.periods)
                endDate   = PeriodCalendar.suggestedEnd(for: startDate)
            }
            .navigationTitle("New Pay Period")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(AppTheme.oceanDeep, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundColor(AppTheme.coral)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Create") { createPeriod() }
                        .foregroundColor(AppTheme.coral)
                        .fontWeight(.semibold)
                        .disabled(!isValid)
                        .opacity(isValid ? 1 : 0.4)
                }
            }
            .alert("Invalid Period", isPresented: $showAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMsg)
            }
        }
    }

    // MARK: - Day Count Badge
    private var dayCountBadge: some View {
        AppCard {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("PERIOD LENGTH").labelStyle()
                    Text("\(dayCount) days")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(isValid ? AppTheme.success : AppTheme.error)
                }
                Spacer()
                Image(systemName: isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(isValid ? AppTheme.success : AppTheme.error)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.cardRadius)
                .stroke(isValid ? AppTheme.success : AppTheme.error, lineWidth: 1.5)
        )
        .animation(.easeInOut, value: isValid)
    }

    // MARK: - Overlap Check
    private var hasOverlap: Bool {
        store.periods.contains { existing in
            PeriodCalendar.overlaps(startDate, endDate, existing.startDate, existing.endDate)
        }
    }

    // MARK: - Create
    private func createPeriod() {
        guard isValid else {
            alertMsg = "Period must be \(PeriodCalendar.lengthRule)."
            showAlert = true
            return
        }
        let cal = Calendar.current
        let period = PayPeriod(startDate: cal.startOfDay(for: startDate),
                               endDate:   cal.startOfDay(for: endDate))
        store.addPeriod(period)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}
