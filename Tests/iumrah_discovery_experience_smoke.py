#!/usr/bin/env python3
"""Discovery navigation and presentation contracts checked in source."""
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
def read(path): return (ROOT / 'Sources' / path).read_text()
def part(s,a,b): return s.split(a,1)[1].split(b,1)[0]
design=read('Core/Components/IumrahDiscoveryStyles.swift')
assert all(k in design for k in ['IumrahDiscoveryFilterLabel', 'IumrahFoundation.Size.minimumTapTarget',
  'IumrahDiscoveryStatus', 'case loading, empty, failed', 'IumrahDiscoveryChoiceLabel',
  'IumrahDiscoveryFooter', 'iumrahFieldSurface(.standard)', 'Color.iumrahPageBackground'])
assert 'iumrahGlass(' not in design
home=read('Views/Home/HomeDashboardView.swift')
sections = ['HomeVideoCarousel(', '.id("journey-search")', 'WhyIumrahCarousel(', 'HomeJourneyServicesSection(',
            'HomeDestinationsSection(', 'HomeProductsSection(', 'HomeRecentActivitySection(']
assert [home.index(k) for k in sections] == sorted(home.index(k) for k in sections)
assert 'IumrahFamilyEntryCard()' not in home and 'HomeAvailablePackagesSection(' not in home
assert 'IumrahAirportBoardScreen(' not in home and 'chrome.openPackages()' in home
shortcuts=read('AppShell/IumrahTripShortcuts.swift')
assert 'case find, saved' in shortcuts and 'IumrahTripPanel.available(' in shortcuts
assert '[.status, .package, .airport, .lovedOnes, .schedule] : [.lovedOnes, .airport]' in shortcuts
host=read('Views/Tabs/BookingsHomeView.swift')
assert all(k in host for k in ['IumrahHeaderPills(hasActiveBooking:', 'onShortcut:', '.lovedOnes', 'IumrahFamilyCircleView(embedded: true)', '.airport', 'IumrahAirportBoardScreen('])
assert 'IumrahTripShortcut' not in read('AppShell/IumrahAdaptivePageView.swift')
assert 'IumrahDiscoveryLayout.searchOverlap' not in home and 'IumrahDiscoveryLayout.sectionSpacing' in home
assert 'journey.resetAfterTripChange()' in home and '.disabled(!isValidSearch)' in home
search=read('Core/Components/IumrahSignatureChrome.swift')
assert '.modifier(IumrahSearchCardSurface())' in search and 'Color.iumrahLine' in search
assert 'AngularGradient' not in search and 'IumrahDecorativeTimeline' not in search
assert 'Text(summary)' in search and 'headlineOpacity' not in search and 'reduceMotion' in search
assert 'isExpanded.toggle()' in search and 'Text(subtitle)' in search
selector=read('Core/Components/IumrahFlightUXChrome.swift')
assert all(k in selector for k in ['Picker(selection: value)', '.tag(option.value)', '.disabled(!option.enabled)', '.pickerStyle(.segmented)', '.pickerStyle(.menu)'])
assert 'glassEffect(' not in selector and 'IumrahJourneyNavigationRow' in selector
assert 'fixedSize(horizontal: false, vertical: true)' in search
packages=read('Views/Tabs/IumrahPackageCatalog.swift')
assert all(k in packages for k in ['IumrahDiscoveryPolicy.eligible','IumrahDiscoveryPolicy.ranked',
    'open(item)', 'startSmart(model.requestedDuration ?? 7)', 'item.isEstimated', 'settings.language.localeIdentifier',
    'selection: $model.requestedDuration', '.pickerStyle(.segmented)', 'IumrahDiscoveryStatus'])
hotels=read('Views/Hotels/NuiteeHotelsCatalogView.swift')
card=part(hotels,'struct NuiteeHotelListingCard:', 'private struct NuiteeHotelCollage:')
assert 'Button(action: onOpen)' in card and 'onTapGesture' not in card
assert 'IumrahDiscoveryLayout.imageHeight' in card and '.frame(height: 232)' not in card
assert '.iumrahCircularGlassButton(size: .regular)' in card and 'ShareLink(item: hotel.name' in card
assert '.overlay(alignment: .leading)' in card and 'NuiteeHotelCollage(images: photos)' in card
assert 'action: onFavorite' in card and '.accessibilityAddTraits(favorite ? .isSelected : [])' in card
assert all(k in card for k in ['rate.currency.uppercased() == "USD"','rate.price.isFinite','rate.price > 0','rateStatus == "cached"', 'rate.verifiedAt', 'reviewCount > 0', 'rateStatus == "no_availability"', 'rateStatus == "not_returned"', 'IumrahDistinctHotelPhotos.shared.select'])
assert 'guard loadedRatesKey == reloadID, !ratesLoading, ratesError == nil, rates.contains(rate), rate.isUsable' in hotels
assert 'Button { saveRate(rate) }' in hotels and '.disabled(!rate.isUsable || ratesLoading)' in hotels
assert 'IumrahDiscoveryFooter' in hotels and 'IumrahDiscoveryStatus' in hotels
tabs=read('Views/Tabs/HotelsHomeView.swift')
assert all(k in tabs for k in ['IumrahPackageCatalog(model: packages, open: openOffer', 'storefront.ingestPackageSnapshot(offer)',
                              'IumrahHotelCitySelector(city: $hotelCity)', 'favoritesOnly: true', 'showFavorites = true'])
assert 'summary: searchSummary' in tabs and 'subtitle: searchSubtitle' in tabs
assert 'iumrahField(.search)' in tabs and tabs.count('iumrahDiscoveryFormRow()')>=10
assert 'IumrahDiscoveryFooter' in tabs and 'manual.select(room)' in tabs
assert 'private func roomSearch(' in tabs and 'showFamilyJourney = true' in tabs
flight=read('Views/Flights/IumrahFlightResultCard.swift')
assert 'private var usablePrice' in flight and 'price.isFinite, price > 0' in flight
assert 'IumrahFlightClock.arrival(actual:' in flight and 'if estimated' in flight
assert 'isRoundTripFare' in flight and 'Button(action: onSelect)' in flight
assert 'AnyLayout(VStackLayout' in flight and 'IumrahDiscoveryFilterLabel' in flight
assert '.frame(height: 42)' not in part(flight,'struct IumrahFlightResultCard:', 'enum IumrahFlightCopy')
assert 'IumrahCenteredFareChart(days: days' in flight
guided=read('Views/Flights/IumrahGuidedFlightSelectionView.swift')
assert 'IumrahDiscoveryFooter' in guided and 'confirmPendingChoice()' in guided
assert 'Нет совместимого обратного рейса' in guided and 'Нет рейсов по фильтрам' in guided
assert 'snapshot.direct.isEmpty && snapshot.connecting.isEmpty && snapshot.nearby.isEmpty' in guided
manual=read('Views/Package/IumrahManualPackageView.swift')
assert 'Цена ещё не рассчитана' in manual and 'Text("$0.00")' not in manual
assert 'currentQuote?.bookingAllowed == true' in manual and 'if canBook { showFinal = true }' in manual
transfer=read('Views/Package/TransferSelectionView.swift')
assert 'IumrahDiscoveryFooter' in transfer and 'selectedVehicle.passengerCapacity < journey.trip.travelerCount' in transfer
assert 'await confirmTransfer()' in transfer and 'selectedVehicle.publicUpgradeUsd(for: journey.trip.scope)' in transfer
assert 'IumrahPillSelector<Int>(' in transfer and 'TransferVehicleKind.allCases' in transfer
assert 'DragGesture(' in transfer and 'journey.chooseTransferVehicle(selected)' in transfer
assert 'TransferStageBackground' not in transfer and r'.environment(\.colorScheme' not in transfer
guide=read('Views/Guides/IumrahGuideCatalog.swift')
assert 'IumrahDiscoveryStatus' in guide and 'onSelect(nil)' in guide and 'guide.guideAvailable == true' in guide
assert 'IumrahPrimaryButtonStyle()).disabled(guide.guideAvailable != true)' in guide
smart=read('Views/SmartConfigurator/SmartConfiguratorFlow.swift')
assert 'IumrahFoundationCompactSteps(total: steps.count' in smart and 'IumrahDiscoveryChoiceLabel' in smart
assert 'IumrahDiscoveryFooter' in smart and 'store.reviewReady { openReview() }' in smart
assert 'pendingEdit != nil) : !canContinue' in smart
assert 'typeSize.isAccessibilitySize ? 1 : 3' in smart
assert 'SmartDiscoveryIconSurface(interactive: interactive)' in smart
assert 'IumrahDiscoveryFooter' in read('Views/Hotels/NuiteeJourneyHotelsView.swift')
assert 'IumrahDiscoveryFooter' in read('Views/Trip/TripBuilderView.swift')
assert 'IumrahNavigationCopy.text(settings.language' in part(read('AppShell/IumrahFamilyCircleView.swift'),'struct IumrahFamilyEntryCard:', 'struct IumrahFamilyCircleView:')
assert 'path: Sources' in (ROOT/'project.yml').read_text()
print('PASS: shared Discovery styles, opaque search forms and selection controls, accessible results, genuine hotel/flight selection, package and Smart gates, safe-area actions')
