import AuthenticationServices
import SwiftUI
import WebKit

/// Sony's official page inside the app. Only what it returns at the end is kept.
struct PSNSignIn: View {
    @Environment(\.dismiss) private var close
    @Environment(\.webAuthenticationSession) private var safari
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @State private var accepted = false
    @State private var loading = true
    @State private var redeeming = false
    @State private var failure: String?
    @State private var attempt = 0

    var body: some View {
        NavigationStack {
            Group { if accepted { page } else { notice } }
                .navigationTitle(loc("Connect PlayStation"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(loc("Cancel"), systemImage: "xmark") { close() } } }
        }
    }

    private var notice: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(loc("Before you sign in")).font(.label(28))
                BulletList(texts: [
                    loc("This brings in your trophies, your play time and the screenshots of your progress automatically."),
                    loc("You type your password on Sony's page and the app never sees it. This iPhone keeps a token that expires and that you can delete whenever you want."),
                    loc("The app only reads. It does not send messages or touch anything on your account or console."),
                ], symbol: "checkmark", color: Palette.turquoise)
                Label { Text(loc("Sony has no official sign-in for apps like this one, so it uses the same one as the PlayStation App. Many people do this to see their trophies, but Sony's terms do not provide for it and the risk to your account is not zero.")) } icon: { Image(systemName: "exclamationmark.triangle").foregroundStyle(Palette.gold) }
                VStack(spacing: 10) {
                    Button { withAnimation { accepted = true } } label: { Text(loc("Sign in to PlayStation")).frame(maxWidth: .infinity) }.buttonStyle(.glassProminent).tint(Palette.coral)
                    Button { close() } label: { Text(loc("I'd rather not connect")).frame(maxWidth: .infinity) }.buttonStyle(.glass)
                }
                .controlSize(.large)
                .font(.headline)
                Text(loc("Without connecting, everything works the same: you tick trophies yourself and your progress is read from your photos.")).font(.footnote).foregroundStyle(Palette.muted)
            }
            .padding(24)
        }
    }

    private var page: some View {
        ZStack {
            SonyPage(loading: $loading) { r in
                guard !redeeming else { return }
                switch r {
                case .success(let c, let p, let f): finish(c, p, f)
                case .failed(let t): failure = t
                }
            }
            .id(attempt)
            .opacity(redeeming || failure != nil ? 0 : 1)
            if let f = failure {
                ContentUnavailableView { Label(loc("PlayStation did not let you in"), systemImage: "exclamationmark.triangle") } description: { Text(f) } actions: { Button(loc("Try again")) { failure = nil; loading = true; attempt += 1 }.buttonStyle(.glassProminent).tint(Palette.coral) }
            } else if loading || redeeming {
                ProgressView(redeeming ? loc("Reading your trophies…") : loc("Opening PlayStation…")).padding(24).glassEffect(in: .rect(cornerRadius: 24))
            }
        }
        .safeAreaInset(edge: .bottom) {
            // Passkeys only work in the iPhone's own browser.
            if !redeeming { Button(loc("I use a passkey")) { Task { await signInWithSafari() } }.font(.subheadline.weight(.semibold)).buttonStyle(.glass).padding(12) }
        }
    }

    private func finish(_ c: String, _ pass: String?, _ expires: Date?) {
        redeeming = true
        Task {
            await psn.signIn(code: c, pass: pass, expires: expires, content, save)
            redeeming = false
            if psn.connected { save.data.settings.readCapturesEnabled = true; close() } else { failure = psn.failure }
        }
    }

    private func signInWithSafari() async {
        do {
            let u = try await safari.authenticate(using: PSNClient.signInURL, callback: .customScheme("com.scee.psxandroid.scecompcall"), additionalHeaderFields: [:])
            if let c = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "code" })?.value { finish(c, nil, nil) } else { failure = loc("Sony did not return the permission.") }
        } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {} catch { failure = error.localizedDescription }
    }
}

struct SonyPage: UIViewRepresentable {
    enum SearchResult { case success(String, String?, Date?), failed(String) }
    @Binding var loading: Bool
    var onFinish: (SearchResult) -> Void
    /// A store just for Sony: it remembers this browser and is erased completely when you disconnect.
    static let storage = UUID(uuidString: "5B0C2C7E-6B1D-4B7E-9C0A-5A07A4E50001")!

    static func forget() async { try? await WKWebsiteDataStore.remove(forIdentifier: storage) }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = WKWebsiteDataStore(forIdentifier: Self.storage)
        let w = WKWebView(frame: .zero, configuration: c)
        w.navigationDelegate = context.coordinator
        w.load(URLRequest(url: PSNClient.signInURL))
        return w
    }

    func updateUIView(_ w: WKWebView, context: Context) { context.coordinator.parent = self }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: SonyPage
        init(_ p: SonyPage) { parent = p }

        func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            guard let u = a.request.url, u.scheme == "com.scee.psxandroid.scecompcall" else { return decisionHandler(.allow) }
            decisionHandler(.cancel)
            let q = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? []
            guard let c = q.first(where: { $0.name == "code" })?.value else {
                parent.onFinish(.failed(q.first { $0.name == "error_description" }?.value ?? loc("Sony did not return the permission.")))
                return
            }
            let storage = w.configuration.websiteDataStore.httpCookieStore
            Task {
                let every = await storage.allCookies(), n = every.first { $0.name == "npsso" && !$0.value.isEmpty }
                if let n { parent.onFinish(.success(c, n.value, n.expiresDate)) } else { parent.onFinish(.success(c, await Self.requestPass(every), nil)) }
            }
        }

        /// If the page does not expose the cookie, Sony gives it to whoever already has the session open. Everything works without it, but you have to sign in again after ten days.
        private static func requestPass(_ g: [HTTPCookie]) async -> String? {
            struct SessionPass: Decodable { var npsso: String? }
            var r = URLRequest(url: URL(string: "https://ca.account.sony.com/api/v1/ssocookie")!, timeoutInterval: 12)
            r.httpShouldHandleCookies = false
            for (k, v) in HTTPCookie.requestHeaderFields(with: g.filter { "ca.account.sony.com".hasSuffix($0.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))) }) { r.setValue(v, forHTTPHeaderField: k) }
            guard let (d, h) = try? await URLSession.shared.data(for: r), (h as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return (try? JSONDecoder().decode(SessionPass.self, from: d))?.npsso
        }

        func webView(_ w: WKWebView, didFinish n: WKNavigation!) { parent.loading = false }
        func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
            parent.loading = false
            let e = e as NSError
            // Cancelling the return to the app also arrives here as an error, and it is not one.
            if e.domain == NSURLErrorDomain, e.code != NSURLErrorCancelled { parent.onFinish(.failed(e.localizedDescription)) }
        }
    }
}
