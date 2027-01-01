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
sections = (root / 'Sources/Views/Home/HomeJourneySections.swift').read_text()
service, planning = sections.split('struct HomeProductsSection:',1)
catalog = (root / 'Sources/Views/Tabs/IumrahPackageCatalog.swift').read_text()
destinations = personal.split('struct HomeDestinationsSection:', 1)[1].split('struct HomeActivityPreferences:', 1)[0]
checks = {
    'Three editorial shelves': all('IumrahHomeStorefrontShelf {' in s for s in (planning, service, destinations)),
    'No small planning/services grids': 'LazyVGrid' not in planning + service,
    'Native horizontal snapping': all(x in components for x in ['ScrollView(.horizontal', 'LazyHStack', '.scrollTargetLayout()', '.viewAligned', '.containerRelativeFrame(.horizontal)']),
    'Single rounded split card': all(x in components for x in ['spacing: 0', '.frame(height: IumrahHomeCardGeometry.mediaHeight * scale)', '.background(Color.iumrahCardBackground)', 'static let radius: CGFloat = IumrahFoundation.Radius.card', 'static let mediaHeight: CGFloat = 192', '.frame(height: height, alignment: .topLeading)', 'IumrahHomeCardGeometry.panelHeight', '@ScaledMetric', '.accessibilityLabel(']),
    'Existing planners preserved': 'journeySearchExpanded = true' in home and 'focusJourneySearchRevision &+= 1' in home and 'chrome.openHotels(board: .flights)' in service and 'SmartConfiguratorHomeCard' in planning,
    'Direct service destinations preserved': all(x in service for x in ['board: .flights', 'board: .hotels', 'board: .transfer', 'board: .guide', 'ZiyaratJourneyView()', 'ESIMView()', 'IumrahServicesView(initialService: kind)', 'case .visa, .haramain:']),
    'Both hotel search routes preserved': all(x in destinations for x in ['city("makkah"', 'city("madinah"', 'chrome.findHotels(']),
    'Live Home content retained': all(x in layout for x in ['publishedFlightSection', 'HomeProductsSection(', 'HomeRecentActivitySection', 'SystemNotificationsCarouselView', 'HomeJourneyServicesSection()', 'WhyIumrahCarousel', 'IumrahHomeBrandFooter']) and 'IumrahDiscoveryPolicy.ranked' in catalog and 'IumrahAdaptivePageView(page: page' in home,
    'Only user-driven search on Home': '@State private var journeySearchExpanded = false' in home and all(x not in layout for x in ['IumrahFamilyEntryCard()', 'IumrahAirportBoardScreen', 'IumrahPackageCatalog(', 'dashboardSavedJourneyLink', 'IumrahTelegramIntegrationView']),
    'Saved trips in Trips, Telegram integration in Account': 'SavedJourneysView()' in (root/'Sources/Views/Tabs/BookingsHomeView.swift').read_text() and 'IumrahTelegramIntegrationView(' in (root/'Sources/AppShell/IumrahAccountPreferences.swift').read_text(),
    'Service order and three cities': '.visa, .flights, .hotels, .transfer, .haramain, .guide, .ziyarat, .digital' in service and re.findall(r'city\("([a-z]+)"',destinations)==['makkah','madinah','jeddah'],
    'Photos exist in original asset catalogue': all((root / 'Resources/Assets.xcassets' / (name + '.imageset') / 'Contents.json').is_file() for name in set(re.findall(r'(?:image: |return )"([A-Za-z0-9]+)"', planning + service + destinations + services.split('var icon:',1)[0]))),
}
for name, passed in checks.items():
    print(('PASS' if passed else 'FAIL') + ': ' + name)
assert all(checks.values())
print(f'Home storefront contract: {sum(checks.values())}/{len(checks)}')
