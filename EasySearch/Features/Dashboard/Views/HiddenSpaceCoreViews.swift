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
    @EnvironmentObject private var albums: HiddenSpaceViewModel
    @EnvironmentObject private var movies: HiddenJavDBViewModel

    var body: some View {
        List {
            Section {
                NavigationLink(value: HiddenSpaceRoute.fourKHD) {
                    row("4khd", icon: "photo.stack", detail: "随机专辑 · \(albums.totalFavoritesCount) 个喜欢")
                }
                NavigationLink(value: HiddenSpaceRoute.javDB) {
                    row("javdb", icon: "film.stack", detail: "随机影片 · \(movies.favoriteMovies.count) 个喜欢 · \(movies.favoritePlaybacks.count) 个点位")
                }
            }
            .listRowBackground(ESUI.surface)

            Section {
                NavigationLink(value: HiddenSpaceRoute.btDownloads) {
                    row("BT / eD2k 下载", icon: "arrow.down.circle", detail: "磁力链接、电驴链接与种子文件")
                }
            }
            .listRowBackground(ESUI.surface)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .esScreenBackground()
        .navigationTitle("隐藏空间")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ title: String, icon: String, detail: String) -> some View {
        HStack(spacing: ESUI.Space.sm) {
            ESFeatureIcon(systemName: icon, color: ESUI.moduleColor(for: "hidden-space"))
            VStack(alignment: .leading, spacing: ESUI.Space.xxs) {
                Text(title).font(.body.weight(.medium))
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, ESUI.Space.xs)
        .accessibilityElement(children: .combine)
    }
}
