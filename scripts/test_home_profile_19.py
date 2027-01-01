#!/usr/bin/env python3
"""Source-level Home 2.0 + Profile 2.0 regression checks; not an iOS build."""
from pathlib import Path
import sys
root = Path(__file__).resolve().parents[1]
r = root / 'Sources'
h = (r/'Views/Home/HomeDashboardView.swift').read_text()
a = (r/'AppShell/IumrahAccountView.swift').read_text()
p = (r/'Views/Home/HomePersonalizationSections.swift').read_text()
checks = {}
home = h.split('private var marketingHome: some View {',1)[1].split('private var dashboardCopy:',1)[0]
expected = ['HomeVideoCarousel(', 'IumrahHomeHeaderActions(', 'if journeySearchExpanded {\n                        IumrahHomeSearchForm(', 'publishedFlightSection', 'WhyIumrahCarousel(', 'HomeJourneyServicesSection()', 'HomeDestinationsSection(', 'SystemNotificationsCarouselView(', 'HomeProductsSection(', 'HomeRecentActivitySection(', 'IumrahHomeBrandFooter()']
checks['Home follows agreed order'] = all(x in home for x in expected) and [home.index(x) for x in expected]==sorted(home.index(x) for x in expected)
checks['Search and selected flights persist'] = all(x in h for x in ['IumrahHomeSearchForm(', 'IumrahAllPublishedFlightBoard(', 'publishedSelection.commit(', 'showPublishedHotels = true'])
checks['Manual return retains direction'] = all('direction: '+str(i) in h for i in range(2))
checks['Smart flow accessible'] = 'startNewSmart()' in h and 'SmartConfiguratorFlow(' in h
services = (r/'Views/Home/HomeJourneySections.swift').read_text()
checks['Included services open existing details'] = all(x in services for x in ['IumrahServicesView(initialService: kind)', '.visa, .flights, .hotels, .transfer, .haramain, .guide, .ziyarat, .digital'])
catalog = (r/'Views/Tabs/IumrahPackageCatalog.swift').read_text()
checks['Published offers only in Packages'] = 'IumrahPackageCatalog(' in (r/'Views/Tabs/HotelsHomeView.swift').read_text() and 'IumrahDiscoveryPolicy.eligible' in catalog and 'HomeAvailablePackagesSection' not in h and 'IumrahPackageCatalog(' not in h
checks['Home no background endless polling'] = 'while !Task.isCancelled {' not in h.split('var body: some View',1)[1].split('private var marketingHome:',1)[0]
prefs = (r/'AppShell/IumrahAccountPreferences.swift').read_text()
identity = (r/'AppShell/IumrahIdentityRevealComponents.swift').read_text()
session = (r/'AppShell/IumrahSessionActions.swift').read_text()
checks['Account is grouped without duplicates'] = a.count('IumrahUserDataView()') == 1 and all(x in a for x in ['IumrahAccountCard(profile:', 'IumrahAccountPersonalLinks()', 'IumrahAccountPreferences(', 'IumrahGuestAccessForm()']) and 'IumrahHeaderPills' not in a
trips=(r/'Views/Tabs/BookingsHomeView.swift').read_text()
checks['Lookup and saved belong to the single Trips root'] = trips.count('IumrahFindBookingView()') == trips.count('SavedJourneysView()') == 1 and 'IumrahFindBookingView()' not in a and 'IumrahFindBookingView()' not in (r/'AppShell/IumrahAdaptivePageView.swift').read_text()
checks['Favorite hotels retained in Hotels, family in Account'] = 'favoritesOnly: true' in (r/'Views/Tabs/HotelsHomeView.swift').read_text() and 'IumrahTravelCompanionsView()' in a and 'IumrahFamilyCircleView()' in a
checks['Identity and Wallet available'] = 'showIdentity = true' in a and 'PKPassLibrary.isPassLibraryAvailable()' in identity and 'await addIdentityToWallet()' in identity
checks['Sign out and delete use common centered label'] = session.count('actionLabel(')==3 and '.frame(maxWidth: .infinity, minHeight: 56, alignment: .center)' in session and session.count('.confirmationDialog(')==2
checks['Recent history controls retained'] = all(x in prefs for x in ['history.setEnabled($0)', 'history.clear(owner: HomePersonalizationStore.owner(account))', 'confirmationDialog'])
checks['Profile free of advertising'] = 'IumrahSloganCard()' not in a
for k,v in checks.items(): print(('PASS' if v else 'FAIL')+': '+k)
assert all(checks.values())
print(f'HOME + PROFILE static regression: {len(checks)}/{len(checks)}')
