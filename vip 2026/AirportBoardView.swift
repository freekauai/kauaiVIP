// ╔══════════════════════════════════════════════════════════════╗
// ║           KAUAI VIP 2026 — Airport Flights Board            ║
// ║           AirportBoardView.swift                             ║
// ╚══════════════════════════════════════════════════════════════╝
//
// Live arrivals / departures for the driver's chosen airport (Settings →
// Flights Board Airport). Shows FlightAware's public airport page in an
// in-app web view and jumps to the section picked in the segmented control.
//
// Why a web view and not a scraper: the official HDOT airport sites have no
// flight board (and sit behind bot protection), and third-party boards forbid
// scraping and change their HTML often. Loading the page as-is never breaks
// on a redesign — at worst the section jump stops lining up.

import SwiftUI
import WebKit
import Combine   // Timer.publish(...).autoconnect()

// MARK: - Airport Catalog
struct AirportOption: Identifiable, Hashable {
    let iata: String
    let icao: String
    let name: String
    var id: String { iata }
    var label: String { "\(iata) · \(name)" }
}

enum AirportCatalog {
    /// @AppStorage key for the selected airport (IATA, or a typed custom code).
    static let storageKey  = "boardAirportCode"
    static let defaultCode = "LIH"

    static let hawaii: [AirportOption] = [
        AirportOption(iata: "LIH", icao: "PHLI", name: "Līhuʻe (Kauaʻi)"),
        AirportOption(iata: "HNL", icao: "PHNL", name: "Honolulu (Oʻahu)"),
        AirportOption(iata: "OGG", icao: "PHOG", name: "Kahului (Maui)"),
        AirportOption(iata: "KOA", icao: "PHKO", name: "Kona (Hawaiʻi Island)"),
        AirportOption(iata: "ITO", icao: "PHTO", name: "Hilo (Hawaiʻi Island)"),
    ]

    static let westCoast: [AirportOption] = [
        AirportOption(iata: "LAX", icao: "KLAX", name: "Los Angeles"),
        AirportOption(iata: "SFO", icao: "KSFO", name: "San Francisco"),
        AirportOption(iata: "SEA", icao: "KSEA", name: "Seattle–Tacoma"),
        AirportOption(iata: "PDX", icao: "KPDX", name: "Portland"),
        AirportOption(iata: "SJC", icao: "KSJC", name: "San José"),
        AirportOption(iata: "OAK", icao: "KOAK", name: "Oakland"),
        AirportOption(iata: "SAN", icao: "KSAN", name: "San Diego"),
    ]

    static var all: [AirportOption] { hawaii + westCoast }

    static func option(for code: String) -> AirportOption? {
        let c = code.uppercased()
        return all.first { $0.iata == c || $0.icao == c }
    }

    /// Cleans a typed airport code: 3 (IATA) or 4 (ICAO) letters/digits,
    /// uppercased. Nil when it can't be a code — this also keeps anything
    /// odd out of the board URL.
    static func normalized(_ raw: String) -> String? {
        let c = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard (3...4).contains(c.count),
              c.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        return c
    }

    static func displayName(for code: String) -> String {
        option(for: code)?.label ?? code.uppercased()
    }

    /// FlightAware's public airport page — arrivals, departures, en-route and
    /// scheduled lists on one page, no login. Its per-list sub-pages DO need
    /// a login, so we load the overview and scroll. FlightAware redirects
    /// 3-letter codes to the 4-letter one, so typed IATA codes work too.
    static func boardURL(for code: String) -> URL? {
        guard let clean = normalized(code) else { return nil }
        let fa = option(for: clean)?.icao ?? clean
        return URL(string: "https://www.flightaware.com/live/airport/\(fa)")
    }
}

// MARK: - Board Sections
enum BoardSection: String, CaseIterable, Identifiable {
    case inbound  = "Inbound"
    case landed   = "Landed"
    case leaving  = "Leaving"
    case departed = "Departed"

    var id: String { rawValue }

    /// Start of the matching section heading on FlightAware's airport page.
    var heading: String {
        switch self {
        case .inbound:  return "EN ROUTE"
        case .landed:   return "ARRIVALS"
        case .leaving:  return "SCHEDULED DEPARTURES"
        case .departed: return "DEPARTURES"
        }
    }

    var hint: String {
        switch self {
        case .inbound:  return "In the air or scheduled to land — use for pickups"
        case .landed:   return "Recently landed"
        case .leaving:  return "Scheduled to depart — use for drop-offs"
        case .departed: return "Recently departed"
        }
    }
}

// MARK: - Airport Board Screen
struct AirportBoardView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AirportCatalog.storageKey) private var airportCode: String = AirportCatalog.defaultCode

    @State private var section:     BoardSection = .inbound
    @State private var isLoading    = true
    @State private var loadFailed   = false
    @State private var reloadToken  = 0
    @State private var lastUpdated: Date? = nil

    /// Auto-refresh while the board is open (FlightAware updates ~every minute).
    private let refreshTimer = Timer.publish(every: 120, on: .main, in: .common).autoconnect()

    private var boardURL: URL? { AirportCatalog.boardURL(for: airportCode) }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.oceanDeep.ignoresSafeArea()

                VStack(spacing: 0) {
                    airportHeader

                    Picker("Board", selection: $section) {
                        ForEach(BoardSection.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, AppTheme.screenPad)
                    .padding(.top, 8)

                    Text(section.hint)
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, AppTheme.screenPad)
                        .padding(.vertical, 6)

                    ZStack {
                        if let url = boardURL {
                            FlightBoardWebView(url: url,
                                               section: section,
                                               reloadToken: reloadToken,
                                               isLoading: $isLoading,
                                               loadFailed: $loadFailed,
                                               lastUpdated: $lastUpdated)
                        }
                        if isLoading && !loadFailed {
                            ProgressView()
                                .tint(AppTheme.coral)
                                .scaleEffect(1.2)
                        }
                        if loadFailed || boardURL == nil {
                            failureCard
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    footer
                }
            }
            .navigationTitle("✈️ Flights")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(AppTheme.oceanDeep, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") { dismiss() }
                        .foregroundColor(AppTheme.coral)
                        .fontWeight(.semibold)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { reload() } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .foregroundColor(AppTheme.coral)
                    .accessibilityLabel("Refresh flights")
                }
            }
            .onReceive(refreshTimer) { _ in reload() }
        }
    }

    private func reload() {
        loadFailed  = false
        reloadToken += 1
    }

    // MARK: Header — quick airport switch (same setting as Settings)
    private var airportHeader: some View {
        HStack(spacing: 10) {
            Image(systemName: "airplane.circle.fill")
                .font(.system(size: 26))
                .foregroundColor(AppTheme.coral)
            VStack(alignment: .leading, spacing: 1) {
                Text("AIRPORT").labelStyle()
                Text(AirportCatalog.displayName(for: airportCode))
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(AppTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer()
            Menu {
                Section("Hawaii") {
                    ForEach(AirportCatalog.hawaii) { a in
                        Button(a.label) { airportCode = a.iata }
                    }
                }
                Section("West Coast") {
                    ForEach(AirportCatalog.westCoast) { a in
                        Button(a.label) { airportCode = a.iata }
                    }
                }
            } label: {
                Text("Change")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(AppTheme.coral)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(AppTheme.coral.opacity(0.15))
                    .cornerRadius(8)
            }
        }
        .padding(.horizontal, AppTheme.screenPad)
        .padding(.top, 10)
    }

    private var failureCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 30))
                .foregroundColor(AppTheme.textTertiary)
            Text(boardURL == nil ? "“\(airportCode)” isn't a valid airport code."
                                 : "Couldn't load the flight board.")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(AppTheme.textPrimary)
                .multilineTextAlignment(.center)
            if boardURL != nil {
                Button("Try Again") { reload() }
                    .foregroundColor(AppTheme.coral)
                    .fontWeight(.semibold)
            } else {
                Text("Pick an airport in Settings.")
                    .font(.system(size: 13))
                    .foregroundColor(AppTheme.textTertiary)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.oceanDeep)
    }

    private var footer: some View {
        HStack {
            Text("Live data: FlightAware")
            Spacer()
            if let t = lastUpdated {
                Text("Updated \(t.formatted(date: .omitted, time: .shortened))")
            }
            if let url = boardURL {
                Link(destination: url) {
                    Image(systemName: "safari")
                }
                .foregroundColor(AppTheme.coral)
                .accessibilityLabel("Open in Safari")
            }
        }
        .font(.system(size: 11))
        .foregroundColor(AppTheme.textTertiary)
        .padding(.horizontal, AppTheme.screenPad)
        .padding(.vertical, 8)
        .background(AppTheme.oceanMedium)
    }
}

// MARK: - Web View
/// WKWebView showing the airport page. Reloads when `url` or `reloadToken`
/// changes, scrolls to `section` after every load, supports pull-to-refresh,
/// and sends links to other sites out to Safari.
struct FlightBoardWebView: UIViewRepresentable {
    let url:         URL
    let section:     BoardSection
    let reloadToken: Int
    @Binding var isLoading:   Bool
    @Binding var loadFailed:  Bool
    @Binding var lastUpdated: Date?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let web = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        web.navigationDelegate = context.coordinator
        web.isOpaque = false
        web.backgroundColor = .clear
        web.allowsBackForwardNavigationGestures = true

        let refresh = UIRefreshControl()
        refresh.addTarget(context.coordinator, action: #selector(Coordinator.pulledToRefresh), for: .valueChanged)
        web.scrollView.refreshControl = refresh

        context.coordinator.webView = web
        context.coordinator.load(url)
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        let c = context.coordinator
        c.parent = self
        if c.loadedURL != url || c.loadedToken != reloadToken {
            c.loadedToken = reloadToken
            c.load(url)
        } else if c.scrolledSection != section {
            c.scroll(to: section)
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: FlightBoardWebView
        weak var webView: WKWebView?
        var loadedURL:       URL?
        var loadedToken:     Int
        var scrolledSection: BoardSection?

        init(_ parent: FlightBoardWebView) {
            self.parent      = parent
            self.loadedToken = parent.reloadToken
        }

        func load(_ url: URL) {
            loadedURL       = url
            scrolledSection = nil
            setState(loading: true, failed: false)
            webView?.load(URLRequest(url: url,
                                     cachePolicy: .reloadIgnoringLocalCacheData,
                                     timeoutInterval: 20))
        }

        func scroll(to section: BoardSection) {
            scrolledSection = section
            webView?.evaluateJavaScript(Self.scrollScript(heading: section.heading),
                                        completionHandler: nil)
        }

        @objc func pulledToRefresh() {
            if let url = loadedURL { load(url) }
        }

        /// Binding writes are deferred so they never land mid view-update.
        private func setState(loading: Bool, failed: Bool, updated: Date? = nil) {
            DispatchQueue.main.async { [parent] in
                parent.isLoading  = loading
                parent.loadFailed = failed
                if let updated { parent.lastUpdated = updated }
            }
        }

        // MARK: WKNavigationDelegate
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.scrollView.refreshControl?.endRefreshing()
            setState(loading: false, failed: false, updated: Date())
            scroll(to: parent.section)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handle(error, in: webView)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handle(error, in: webView)
        }

        private func handle(_ error: Error, in webView: WKWebView) {
            webView.scrollView.refreshControl?.endRefreshing()
            // A newer load cancelling an older one isn't a failure.
            if (error as NSError).code == NSURLErrorCancelled { return }
            setState(loading: false, failed: true)
        }

        /// FlightAware pages stay in the app; anything else opens in Safari.
        func webView(_ webView: WKWebView,
                     decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else { return decisionHandler(.allow) }
            let host = url.host?.lowercased() ?? ""
            let isFlightAware = host == "flightaware.com" || host.hasSuffix(".flightaware.com")
            let isWebLink     = url.scheme == "https" || url.scheme == "http"
            let opensNewWindow = action.targetFrame == nil

            // FlightAware itself (and about:blank etc.) stays in the board.
            if isFlightAware || !isWebLink {
                if opensNewWindow && isFlightAware {
                    webView.load(action.request)   // target=_blank → same view
                    return decisionHandler(.cancel)
                }
                return decisionHandler(.allow)
            }
            // Other sites inside sub-frames (ads, embeds) load normally.
            if let frame = action.targetFrame, !frame.isMainFrame {
                return decisionHandler(.allow)
            }
            // A tapped link to another site opens in Safari; script-driven
            // redirects away from the board are blocked.
            if action.navigationType == .linkActivated || opensNewWindow {
                UIApplication.shared.open(url)
            }
            decisionHandler(.cancel)
        }

        /// Finds the section heading (e.g. "EN ROUTE/SCHEDULED TO LIH (MORE)")
        /// and scrolls it to the top. Headings carry "(MORE)", which skips the
        /// map's "Arrivals"/"Departures" overlay labels. Best-effort: if the
        /// page layout changes, the board just stays where it is.
        static func scrollScript(heading: String) -> String {
            """
            (function(key) {
              function find(requireMore) {
                var nodes = document.querySelectorAll('h1,h2,h3,h4,th,caption,div,span,a');
                for (var i = 0; i < nodes.length; i++) {
                  var t = (nodes[i].innerText || '').trim().toUpperCase();
                  if (t.length > 0 && t.length < 70 && t.indexOf(key) === 0 &&
                      (!requireMore || t.indexOf('MORE') !== -1)) { return nodes[i]; }
                }
                return null;
              }
              var el = find(true) || find(false);
              if (el) { el.scrollIntoView({ behavior: 'smooth', block: 'start' }); return true; }
              return false;
            })('\(heading)');
            """
        }
    }
}
