import SwiftUI
import UIKit

public struct PadAuthenticatedImage: View {
    @Environment(PadAppState.self) private var appState
    public let path: String?
    public let aspectRatio: CGFloat
    public let placeholderTitle: String

    @State private var loadedImage: UIImage?
    @State private var loadedForPath: String?
    @State private var isLoading = false

    public init(path: String?, aspectRatio: CGFloat = 1.6, placeholderTitle: String = "") {
        self.path = path
        self.aspectRatio = aspectRatio
        self.placeholderTitle = placeholderTitle
    }

    private var taskKey: String {
        "\(path ?? "")|\(appState.sessionRevision)"
    }

    public var body: some View {
        let displayImage: UIImage? = {
            if let path, loadedForPath == path, let loadedImage { return loadedImage }
            return path.flatMap { appState.cachedImage(for: $0) }
        }()

        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(StudioPalette.elevatedSurface)

            if let image = displayImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity.animation(.easeOut(duration: 0.2)))
            } else if isLoading {
                VStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    if !placeholderTitle.isEmpty {
                        Text(placeholderTitle)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .padding(.horizontal, 6)
                    }
                }
            } else {
                VStack(spacing: 4) {
                    Image(systemName: "rectangle.on.rectangle.angled")
                        .font(.system(size: 18, weight: .light))
                        .foregroundStyle(.tertiary)
                    if !placeholderTitle.isEmpty {
                        Text(placeholderTitle)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.tertiary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 6)
                    }
                }
            }
        }
        .aspectRatio(max(0.55, min(2.2, aspectRatio)), contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(StudioPalette.hairline, lineWidth: 0.7)
        )
        .task(id: taskKey) {
            guard let path, !path.isEmpty else {
                loadedImage = nil
                loadedForPath = nil
                isLoading = false
                return
            }
            if let hit = appState.cachedImage(for: path) {
                loadedImage = hit
                loadedForPath = path
                isLoading = false
                return
            }
            isLoading = true
            let fetched = await appState.loadImage(path: path)
            isLoading = false
            if let fetched {
                loadedImage = fetched
                loadedForPath = path
            }
        }
    }
}
