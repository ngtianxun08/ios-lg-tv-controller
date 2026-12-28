import SwiftUI

/// Everything that can be opened on the TV.
struct AppsPanel: View {
    enum Page: String { case apps, inputs }

    @Environment(Remote.self) private var remote
    @AppStorage("appsPage") private var page = Page.apps
    private let preferences = Preferences()

    var body: some View {
        VStack(spacing: 0) {
            SegmentedToggle(selection: $page, choices: [(.apps, "Apps"), (.inputs, "Inputs")])
                .padding([.horizontal, .top], 18)
                .padding(.bottom, 8)
            ScrollView {
                switch page {
                case .apps: apps
                case .inputs: inputs
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var apps: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 8, alignment: .top)], spacing: 16) {
            ForEach(remote.state.apps) { app in
                Button {
                    Haptics.tap()
                    remote.launch(app.id, title: app.title)
                } label: {
                    VStack(spacing: 6) {
                        AppIcon(app: app)
                            .frame(width: 58, height: 58)
                            .clipShape(.rect(cornerRadius: 14))
                            .overlay { selection(isShown: app.id == remote.state.foregroundAppID, radius: 14) }
                        Text(app.title)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .contextMenu { addShortcut(Shortcut(app)) }
                .accessibilityLabel(app.title)
                .accessibilityAddTraits(app.id == remote.state.foregroundAppID ? .isSelected : [])
            }
        }
        .padding(18)
    }

    private var inputs: some View {
        VStack(spacing: 10) {
            ForEach(remote.state.inputs) { input in
                let isShown = input.appID != nil && input.appID == remote.state.foregroundAppID
                Button {
                    Haptics.tap()
                    remote.show(input.id, title: input.title)
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "rectangle.on.rectangle")
                            .foregroundStyle(Theme.lavender)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(input.title).font(.callout.weight(.semibold)).foregroundStyle(Theme.ink)
                            Text(input.isConnected ? input.id.replacingOccurrences(of: "_", with: " ") : "Nothing connected")
                                .font(.caption)
                                .foregroundStyle(Theme.faintInk)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 60)
                    .background(Theme.key, in: .rect(cornerRadius: 16))
                    .overlay { selection(isShown: isShown, radius: 16) }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .contextMenu { addShortcut(Shortcut(input)) }
                .accessibilityAddTraits(isShown ? .isSelected : [])
            }
        }
        .padding(18)
    }

    @ViewBuilder private func selection(isShown: Bool, radius: CGFloat) -> some View {
        if isShown { RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.rose, lineWidth: 2.5) }
    }

    @ViewBuilder private func addShortcut(_ shortcut: Shortcut) -> some View {
        let items = preferences.shortcuts.items
        if let index = items.firstIndex(where: { $0.id == shortcut.id }) {
            Button("Remove Shortcut", systemImage: "minus.circle") { preferences.shortcuts.items.remove(at: index) }
        } else {
            Button("Add Shortcut", systemImage: "plus.circle") { preferences.shortcuts.items.append(shortcut) }
                .disabled(items.count >= Shortcut.limit)
        }
    }
}

/// An app's icon, or its initial until that has loaded.
private struct AppIcon: View {
    let app: TVApp
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Rectangle().fill(Theme.indigo)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text(app.title.prefix(1)).font(.title2.weight(.semibold)).foregroundStyle(Theme.ink)
            }
        }
        .task(id: app.icon) {
            if let url = app.icon { image = await IconLoader.image(at: url) }
        }
    }
}

/// Loads pictures from the TV.
private enum IconLoader {
    private static let session = URLSession(configuration: .default, delegate: TVCertificateTrust(), delegateQueue: nil)

    static func image(at url: URL) async -> UIImage? {
        guard let (data, _) = try? await session.data(from: url) else { return nil }
        return await UIImage(data: data)?.byPreparingForDisplay()
    }
}

/// Accepts the certificate the TV signed itself, but only from addresses, never from websites.
private final class TVCertificateTrust: NSObject, URLSessionDelegate {
    func urlSession(
        _ session: URLSession, didReceive challenge: URLAuthenticationChallenge
    ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard IPv4(challenge.protectionSpace.host) != nil, let trust = challenge.protectionSpace.serverTrust else {
            return (.performDefaultHandling, nil)
        }
        return (.useCredential, URLCredential(trust: trust))
    }
}
