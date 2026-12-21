import SwiftUI

enum HiddenSpaceRoute: Hashable {
    case btDownloads
    case javDBSettings
    case fourKHD
    case fourKHDFavorites
    case fourKHDFavoriteImages
    case fourKHDFavoriteAlbums
    case fourKHDAlbum(HiddenAlbum)
    case javDB
    case javDBFavorites
    case javDBMovie(HiddenJavDBMovie)
}

enum HiddenSpacePresentedModal: Hashable {
    case fourKHDFavoritesPreview(PreviewImage)
    case albumDetailPreview(albumID: String, preview: PreviewImage)
    case javDBFavoritesPlayer(HiddenSharedPlayerItem)
    case javDBFavoritesWebPage(HiddenSharedWebPageItem)
    case javDBMoviePreview(movieID: String, preview: HiddenJavDBPreviewImage)
    case javDBMoviePlayer(movieID: String, item: HiddenSharedPlayerItem)
    case javDBMovieWebPage(movieID: String, item: HiddenSharedWebPageItem)
}

@MainActor
final class HiddenSpacePresentationState: ObservableObject {
    @Published var modal: HiddenSpacePresentedModal?
}

struct HiddenSpaceView: View {
    @State private var fourKHDFavoritesCount = 0
    @State private var javDBFavoritesCount = 0
    @State private var javDBPlaybackCount = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ESUI.Space.lg) {
                VStack(spacing: 0) {
                    NavigationLink(value: HiddenSpaceRoute.fourKHD) {
                        hiddenMonolithRow(
                            title: "4khd",
                            summary: "随机封面、专辑与喜欢",
                            systemImage: "photo.stack",
                            metrics: "\(fourKHDFavoritesCount) 喜欢"
                        )
                    }
                    .buttonStyle(AtelierCardPressStyle())

                    Rectangle()
                        .fill(ESUI.hairline)
                        .frame(height: 0.75)

                    NavigationLink(value: HiddenSpaceRoute.javDB) {
                        hiddenMonolithRow(
                            title: "javdb",
                            summary: "随机影片、喜欢与播放",
                            systemImage: "film.stack",
                            metrics: "\(javDBFavoritesCount) 喜欢 · \(javDBPlaybackCount) 点位"
                        )
                    }
                    .buttonStyle(AtelierCardPressStyle())

                    Rectangle()
                        .fill(ESUI.hairline)
                        .frame(height: 0.75)

                    NavigationLink(value: HiddenSpaceRoute.btDownloads) {
                        hiddenMonolithRow(
                            title: "BT / eD2k 下载",
                            summary: "磁力链接、电驴链接与种子文件",
                            systemImage: "arrow.down.circle",
                            metrics: "本机"
                        )
                    }
                    .buttonStyle(AtelierCardPressStyle())
                }
                .background(
                    RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous)
                        .fill(ESUI.surface)
                )
                .clipShape(RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous)
                        .strokeBorder(ESUI.hairline, lineWidth: 0.75)
                )
            }
            .padding(.horizontal, ESUI.screenHorizontalPadding)
            .padding(.top, ESUI.Space.sm)
            .padding(.bottom, ESUI.Space.xxl)
        }
        .esScreenBackground()
        .navigationTitle("隐藏空间")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: refreshSummary)
        .onReceive(NotificationCenter.default.publisher(for: .hiddenSpaceSettingsDidChange)) { _ in
            refreshSummary()
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            refreshSummary()
        }
    }

    private func hiddenMonolithRow(
        title: String,
        summary: String,
        systemImage: String,
        metrics: String
    ) -> some View {
        let accent = ESUI.moduleColor(for: "hidden-space")
        return HStack(spacing: ESUI.Space.md) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(accent)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(ESUI.inkPrimary)
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(ESUI.inkSecondary)
            }

            Spacer(minLength: 8)

            Text(metrics)
                .font(.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(ESUI.inkSecondary)

            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(ESUI.inkTertiary)
        }
        .padding(20)
        .contentShape(Rectangle())
    }

    private func refreshSummary() {
        fourKHDFavoritesCount = Hidden4KHDLocalStore.loadFavoriteAlbums().count + Hidden4KHDLocalStore.loadFavoriteImages().count
        javDBFavoritesCount = HiddenJavDBLocalStore.loadFavoriteMovies().count
        javDBPlaybackCount = HiddenJavDBLocalStore.loadFavoritePlaybacks().count
    }
}
