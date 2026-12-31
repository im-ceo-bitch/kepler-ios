#!/usr/bin/env python3
"""Static Home layout and navigation contract; not an iOS rendering test."""
from pathlib import Path
import re
root = Path(__file__).resolve().parents[1]
home = (root / 'Sources/Views/Home/HomeDashboardView.swift').read_text()
components = (root / 'Sources/Views/Home/HomeStorefrontCarousel.swift').read_text()
personal = (root / 'Sources/Views/Home/HomePersonalizationSections.swift').read_text()
services = (root / 'Sources/Views/Home/IumrahServicesView.swift').read_text()
layout = home.split('private var marketingHome:', 1)[1].split('private var dashboardCopy:', 1)[0]
planning = home.split('private var dashboardPlanningSection:', 1)[1].split('private var dashboardServicesSection:', 1)[0]
service = home.split('private var dashboardServicesSection:', 1)[1].split('private var homeIncludedServicesSection:', 1)[0]
destinations = personal.split('struct HomeDestinationsSection:', 1)[1].split('struct HomeAvailablePackagesSection:', 1)[0]
checks = {
    'Three editorial shelves': all('IumrahHomeStorefrontShelf {' in s for s in (planning, service, destinations)),
    'No small planning/services grids': 'LazyVGrid' not in planning + service,
    'Native horizontal snapping': all(x in components for x in ['ScrollView(.horizontal', 'LazyHStack', '.scrollTargetLayout()', '.viewAligned', '.containerRelativeFrame(.horizontal)']),
    'Single rounded split card': all(x in components for x in ['spacing: 0', '.frame(height: IumrahHomeCardGeometry.mediaHeight * scale)', '.background(Color.iumrahCardBackground)', 'static let radius: CGFloat = IumrahFoundation.Radius.card', 'static let mediaHeight: CGFloat = 192', '.frame(minHeight: panelHeight * scale', '@ScaledMetric', '.accessibilityLabel(']),
    'Existing planners preserved': all(x in planning for x in ['journeySearchExpanded = true', 'focusJourneySearchRevision += 1', 'chrome.openHotels(board: .flights)']),
    'Direct service destinations preserved': all(x in service for x in ['board: .flights', 'board: .hotels', 'board: .transfer', 'board: .guide', 'showZiyarats = true', 'ESIMView()', 'IumrahServicesView(initialService: .visa)', 'IumrahServicesView(initialService: .haramain)']),
    'Both hotel search routes preserved': all(x in destinations for x in ['city("makkah"', 'city("madinah"', 'chrome.findHotels(']),
    'Live Home content retained': all(x in layout for x in ['publishedFlightSection', 'activeBookingCard(session)', 'SmartConfiguratorHomeCard', 'HomeRecentActivitySection', 'SystemNotificationsCarouselView', 'HomeAvailablePackagesSection(refreshRevision: packageRefreshRevision', 'homeIncludedServicesSection', 'IumrahFamilyEntryCard()', 'WhyIumrahCarousel', 'IumrahHomeBrandFooter', 'HomeWhyAndPreferencesSection']),
    'Home starts expanded and removes redundant shortcuts': '@State private var journeySearchExpanded = true' in home and 'dashboardSavedJourneyLink' not in layout and 'IumrahTelegramIntegrationView' not in layout,
    'Saved trips in Trips, Telegram integration in Account': 'SavedJourneysView()' in (root/'Sources/Views/Tabs/BookingsHomeView.swift').read_text() and 'IumrahTelegramIntegrationView(' in (root/'Sources/AppShell/IumrahAccountPreferences.swift').read_text(),
    'Service reference deep links retained': 'IumrahServicesView(initialService: kind)' in home and 'IumrahServiceKind.visa, .flights, .hotels, .transfer, .guide, .ziyarat' in home,
    'Photos exist in original asset catalogue': all((root / 'Resources/Assets.xcassets' / (name + '.imageset') / 'Contents.json').is_file() for name in set(re.findall(r'(?:image: |return )"([A-Za-z0-9]+)"', planning + service + destinations + services.split('var icon:',1)[0]))),
}
for name, passed in checks.items():
    print(('PASS' if passed else 'FAIL') + ': ' + name)
assert all(checks.values())
print(f'Home storefront contract: {sum(checks.values())}/{len(checks)}')
