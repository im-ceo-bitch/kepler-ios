#!/usr/bin/env python3
"""Hotel card source contracts + production favorite and hydration logic with no live supplier calls."""
from pathlib import Path
from tempfile import TemporaryDirectory
import platform
import subprocess

root = Path(__file__).resolve().parents[1]
src = root / "Sources"
hotels = src / "Views/Hotels"
catalog = (hotels / "NuiteeHotelsCatalogView.swift").read_text()
journey = (hotels / "NuiteeJourneyHotelsView.swift").read_text()
button = (src / "Core/Components/IumrahCircularGlassButton.swift").read_text()
card = catalog.split("struct NuiteeHotelListingCard: View", 1)[1].split("struct NuiteeHotelDetailView:", 1)[0]
selectors = catalog.split("struct IumrahHotelCitySelector:", 1)[1].split("final class NuiteeCatalogModel", 1)[0]
assert selectors.count(".pickerStyle(.segmented)") == 2
assert all(part in selectors for part in ("selection: $city", "selection: $stars", "Text(all).tag(0)", "ForEach(1...5,"))
assert "IumrahHotelCitySelector(city: $city)" in journey
assert "IumrahHotelFavorites.shared.toggle(hotel.id)" in journey
assert all(part in button for part in ("buttonStyle(.glass)", "buttonStyle(.bordered)", "buttonBorderShape(.circle)"))
assert all(part in card for part in ("NuiteeHotelCollage(images: photos)", "Button(action: onFavorite)", ".iumrahCircularGlassButton(size: .regular)",
                                     "HStack(spacing: 0)", ".overlay(alignment: .leading)", "IumrahSearchCardSurface()",
                                     "IumrahDistinctHotelPhotos.shared.select", "if images.count > 2", "photo(images[1])"))
# The photo overlay has compact system chrome and its own separate hit target.
foundation = (src / "Core/IumrahFoundation.swift").read_text()
assert "static let minimumTapTarget: CGFloat = 44" in foundation
assert button.index(".controlSize(size)") < button.index(".fixedSize()") < button.index(".frame(minWidth: IumrahFoundation.Size.minimumTapTarget") < button.index(".contentShape(.interaction, Rectangle())")
assert "minHeight: IumrahFoundation.Size.minimumTapTarget" in button
heart = card.split("Button(action: onFavorite)", 1)[1].split(".task(id: hotel.id)", 1)[0]
assert all(part in heart for part in ('.font(.subheadline.weight(.medium))', '.iumrahCircularGlassButton(size: .regular)',
                                      '.accessibilityLabel(favorite', '.accessibilityValue(hotel.name)', '.isSelected', '.sensoryFeedback('))
assert not any(part in heart for part in (".large)", ".background(", ".onTapGesture", "GeometryReader"))
assert ".frame(height: IumrahDiscoveryLayout.imageHeight)" not in card
print("PASS native controls and horizontal collage source contracts", flush=True)

model = catalog[catalog.index("@MainActor\nfinal class NuiteeCatalogModel"):catalog.index("struct NuiteeHotelsCatalogView: View")]
fixture = (root / "Tests/NuiteeCatalogHydrationSmoke.swift").read_text().split("@main struct", 1)[0]
meals = (src / "Models/LocalJourneySelection.swift").read_text()
meals = meals[meals.index("struct HotelMealChoices: Codable, Hashable {"):]
meals = meals[:meals.index("\n}") + 2]
photos = (src / "Core/Components/IumrahFlightUXChrome.swift").read_text()
photos = photos[photos.index("enum IumrahHotelPhotoIdentity {"):]
photos = photos[:photos.index("\n}") + 2]
smoke = r'''
@main struct TestSavedHotels {
    @MainActor static func main() async {
        let domain = "iumrah.tests.favorites." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set(["lp2", "lp2"], forKey: "iumrah.nuitee.favorites.v1")
        let saved = IumrahHotelFavorites(defaults: defaults)
        precondition(saved.ids == ["lp2"])
        saved.toggle("lp2")
        saved.toggle("")
        let catalog = NuiteeCatalogModel()
        let start = Date(), end = start.addingTimeInterval(86_400)
        await catalog.reload(city: .madinah, checkin: start, checkout: end, adults: 2, favorites: saved.ids)
        precondition(catalog.hotels.isEmpty)
        saved.toggle("lp2")
        precondition(IumrahHotelFavorites(defaults: defaults).ids == ["lp2"])
        for _ in 0..<20 {
            await catalog.reload(city: .madinah, checkin: start, checkout: end, adults: 2, favorites: saved.ids)
        }
        let visible = catalog.visibleHotels(stars: 0, favorites: saved.ids)
        precondition(visible.count == 1 && visible.first?.minimumRate?.price == 300)
        for id in ["lp1", "lp2", "lp3", "lp4"] {
            let count = await CatalogFixture.shared.count(id)
            precondition(count == (id == "lp2" ? 1 : 0))
        }
        print("PASS existing favorites persist, empty selection skips the catalog, 20 reads request only the one saved rate once")
        let images = IumrahHotelPhotoIdentity.unique(["https://example.org/a?w=144", "https://example.org/a?w=512",
                                                       "https://example.org/b", "https://example.org/c", ""])
        precondition(images.count == 3)
        print("PASS resized and empty photo variants excluded from collage")
    }
}
'''
with TemporaryDirectory() as temp:
    program, output = Path(temp) / "HotelCards.swift", Path(temp) / "cards"
    program.write_text("\n".join((fixture, model, meals, photos, smoke)))
    options = ["-target", platform.machine() + "-apple-macosx14.0"] if platform.system() == "Darwin" else []
    # Swift 6.2 Debian's shared Observation library has an unresolved internal
    # fatal-error hook at link time. Keep the actual Observation and UserDefaults
    # implementations in this executable and resolve shared symbols at runtime.
    if platform.system() == "Linux":
        options = ["-Xlinker", "--allow-shlib-undefined"]
    subprocess.run(["swiftc", "-swift-version", "5", *options, src / "Models/NuiteeHotelModels.swift",
                    src / "Services/NuiteeRateSnapshotStore.swift", hotels / "IumrahHotelFavorites.swift",
                    program, "-o", output], check=True)
    subprocess.run([output], check=True, timeout=20)
