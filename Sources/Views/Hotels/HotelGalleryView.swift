import SwiftUI

struct HotelGalleryView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettingsStore
    let hotelName: String
    let images: [HotelImage]

    @State private var selectedCategory = "all"
    @State private var viewerImage: HotelImage?

    private var sortedImages: [HotelImage] { images.sorted(by: imageSort) }

    private var categories: [String] {
        var values = ["all"]
        for image in sortedImages {
            let category = image.category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !category.isEmpty && !values.contains(category) { values.append(category) }
        }
        return values
    }

    private var filteredImages: [HotelImage] {
        guard selectedCategory != "all" else { return sortedImages }
        return sortedImages.filter { $0.category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == selectedCategory }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(categories, id: \.self) { category in
                                Button {
                                    selectedCategory = category
                                    IumrahHaptics.selection()
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(categoryTitle(category))
                                            .font(.subheadline.weight(.semibold))
                                        Text("\(count(for: category))")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 15)
                                    .frame(height: 56)
                                    .background(
                                        selectedCategory == category ? Color.iumrahRaisedBackground : Color.iumrahCardBackground,
                                        in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    )
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                                            .strokeBorder(selectedCategory == category ? Color.primary.opacity(0.38) : Color.primary.opacity(0.07), lineWidth: selectedCategory == category ? 1.2 : 0.7)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, IumrahDesign.pagePadding)
                    }


                    Text(selectedCategory == "all"
                         ? "\(L10n.text("hotel_gallery_all", settings.language)) (\(filteredImages.count))"
                         : "\(categoryTitle(selectedCategory)) (\(filteredImages.count))")
                        .font(.system(size: 27, weight: .bold, design: .default))

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 3), spacing: 5) {
                        ForEach(filteredImages) { image in
                            Button {
                                viewerImage = image
                            } label: {
                                HotelCachedImage(rawURL: image.url)
                                    .aspectRatio(1, contentMode: .fill)
                                    .frame(maxWidth: .infinity)
                                    .clipped()
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, IumrahDesign.pagePadding)
                .padding(.bottom, 34)
            }
            .background(Color.iumrahPageBackground.ignoresSafeArea())
            .navigationTitle(hotelName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.text("settings_done", settings.language)) { dismiss() }
                }
            }
        }
        .fullScreenCover(item: $viewerImage) { image in
            HotelImageViewer(images: filteredImages, initialImageID: image.id)
        }
    }

    private func count(for category: String) -> Int {
        category == "all" ? sortedImages.count : sortedImages.filter { $0.category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == category }.count
    }

    private func categoryTitle(_ category: String) -> String {
        guard category != "all" else { return L10n.text("hotel_gallery_all", settings.language) }
        let normalized = category.lowercased()
        if normalized.contains("room") { return L10n.text("hotel_gallery_rooms", settings.language) }
        if normalized.contains("bath") { return L10n.text("hotel_gallery_bathroom", settings.language) }
        if normalized.contains("restaurant") || normalized.contains("food") { return L10n.text("hotel_gallery_restaurant", settings.language) }
        if normalized.contains("lobby") || normalized.contains("reception") { return L10n.text("hotel_gallery_lobby", settings.language) }
        if normalized.contains("view") || normalized.contains("exterior") { return L10n.text("hotel_gallery_view", settings.language) }
        if normalized.contains("facility") || normalized.contains("amenit") { return L10n.text("hotel_gallery_facility", settings.language) }
        return category.replacingOccurrences(of: "_", with: " ").capitalized
    }

    private func imageSort(_ lhs: HotelImage, _ rhs: HotelImage) -> Bool {
        if lhs.isCover != rhs.isCover { return lhs.isCover && !rhs.isCover }
        return lhs.position < rhs.position
    }
}

private struct HotelImageViewer: View {
    @Environment(\.dismiss) private var dismiss
    let images: [HotelImage]
    @State private var index: Int

    init(images: [HotelImage], initialImageID: String) {
        self.images = images
        _index = State(initialValue: images.firstIndex(where: { $0.id == initialImageID }) ?? 0)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if images.isEmpty {
                Image(systemName: "photo")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.white.opacity(0.45))
            } else {
                TabView(selection: $index) {
                    ForEach(Array(images.enumerated()), id: \.element.id) { offset, image in
                        ZoomableHotelImage(rawURL: image.url)
                            .tag(offset)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
        }
        .overlay(alignment: .topLeading) {
            IumrahGlassIconButton(systemName: "xmark", size: 46, foreground: .white,
                tint: .black.opacity(0.22), accessibilityLabel: "Close") { dismiss() }
                .environment(\.colorScheme, .dark)
            .padding(18)
        }
        .overlay(alignment: .topTrailing) {
            if !images.isEmpty {
                Text("\(min(index + 1, images.count))/\(images.count)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .iumrahGlass(in: Capsule(), tint: .black.opacity(0.22), allowsStaticGlass: true, chrome: true)
                    .padding(22)
            }
        }
    }
}

private struct ZoomableHotelImage: View {
    let rawURL: String
    @State private var scale: CGFloat = 1
    @State private var previousScale: CGFloat = 1

    var body: some View {
        HotelCachedImage(rawURL: rawURL, contentMode: .fit, placeholderSystemName: "photo")
            .scaleEffect(scale)
            .gesture(
                MagnificationGesture()
                    .onChanged { value in
                        scale = min(4, max(1, previousScale * value))
                    }
                    .onEnded { _ in
                        previousScale = scale
                        if scale < 1.05 {
                            scale = 1
                            previousScale = 1
                        }
                    }
            )
            .onTapGesture(count: 2) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    scale = scale > 1 ? 1 : 2
                    previousScale = scale
                }
            }
    }
}

