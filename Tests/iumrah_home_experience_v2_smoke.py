#!/usr/bin/env python3
"""Static integration and executable copy/geometry contracts; no claim of iOS rendering."""
from pathlib import Path
import subprocess, tempfile, re
root=Path(__file__).resolve().parents[1]
def read(path):return (root/path).read_text()
home=read('Sources/Views/Home/HomeDashboardView.swift'); layout=home.split('private var marketingHome:',1)[1].split('private var dashboardCopy:',1)[0]
card=read('Sources/Views/Home/HomeStorefrontCarousel.swift'); smart=read('Sources/Views/SmartConfigurator/SmartConfiguratorFlow.swift').split('struct SmartConfiguratorHomeCard:',1)[1]; footer=read('Sources/Views/Home/IumrahHomeBrandFooter.swift'); recent=read('Sources/Views/Home/HomePersonalizationSections.swift'); sidebar=read('Sources/AppShell/SidebarDrawerView.swift'); why=read('Sources/Views/Home/IumrahBrandExperience.swift'); labels=read('Sources/Core/IumrahServiceLabels.swift')
order=['HomeVideoCarousel(', 'IumrahHomeHeaderActions(', 'if journeySearchExpanded {\n                        IumrahHomeSearchForm(', 'publishedFlightSection', 'WhyIumrahCarousel(', 'HomeJourneyServicesSection()', 'HomeDestinationsSection(', 'SystemNotificationsCarouselView(', 'HomeProductsSection(', 'HomeRecentActivitySection(', 'IumrahHomeBrandFooter()']
assert [layout.index(x) for x in order]==sorted(layout.index(x) for x in order)
products=read('Sources/Views/Home/HomeJourneySections.swift').split('struct HomeProductsSection:',1)[1]
assert layout.count('HomeProductsSection(')==1 and products.count('SmartConfiguratorHomeCard(')==1
assert 'UmrahFlowRootView(' in products and 'artwork: .voiceGuide' in products
orbit=card.split('struct IumrahHomeOrbitCard:',1)[1]
assert 'IumrahHomeOrbitCard' in smart and 'IumrahOrbitV5' in orbit and 'fill: .iumrahTertiaryBackground' in orbit and 'background(.white' not in orbit and 'IumrahHomeCardGeometry.width' in orbit
assert 'IumrahHomeCardGeometry.radius' in orbit and 'IumrahHomeCardGeometry.radius' in card
assert recent.count('compact: true')>=4 and 'HomeRecentHotelDestination(visit: visit)' in recent
assert 'IumrahHomeStorefrontCard' in why.split('struct WhyIumrahCarousel:',1)[1].split('struct WhyIumrahView:',1)[0]
assert all(x in footer for x in ['HeaderWordmarkLight','Color.iumrahLine','ChatService().loadTeamProfiles()','members.prefix(3)','IumrahTeamProfileSheet(member: member)','the iumrah team','3–5 лет служим паломникам','iumrah.uz','iumrahproject.com','iumrah.app','background(Color.iumrahPageBackground)','IumrahPolicyDetailView','IumrahPolicyKind.privacy, .refund, .paymentSecurity','chrome.navigate(to: .care)'])
assert 'value.members.filter { $0.active && $0.publicVisible }' in read('Sources/Services/ChatService.swift')
assert all(x in sidebar for x in ['SavedJourneysView(initialPackageID: id)','HomeActivityPreferences()','IumrahFamilyCircleView()','IumrahLanguageSelectionSheet','IumrahAccountSecurityView','IumrahUserDataView','UmrahAdvisorHomeCard','if account.isAuthenticated','chrome.openHomeActivity()'])
assert all(x not in sidebar for x in ['go(.home)','go(.booking)','go(.care)'])
for name in ['MakkahBackground','AboutIumrahPilgrims','IumrahCareTeamHero','TransferCarnival','IumrahConfiguratorHero','IumrahFlightsHomeCard','AboutIumrahKaabaTouch','TravelCompanionsCover','IumrahFlightsShowcaseHero','AboutIumrahKaabaCorner','HeaderWordmarkDark']:
    assert (root/'Resources/Assets.xcassets'/f'{name}.imageset'/'Contents.json').exists(),name
stub='''import Foundation
struct AppSettingsStore { enum Language: CaseIterable { case russian, english, uzbek, uzbekCyrillic, turkish, arabic, indonesian, malay } }
'''+ '\n'.join('enum '+x+'Localization { static func phrase(_ s: String)->String { s } }' for x in ['Turkish','Arabic','Indonesian','Malay'])
geometry=card.split('enum IumrahHomeCardGeometry',1)[1].split('struct IumrahHomeEditorialCard',1)[0]
foundation=read('Sources/Core/IumrahFoundation.swift')
radius=foundation.split('    enum Radius {',1)[1].split('    }',1)[0]
stub+='\nenum IumrahFoundation { enum Radius {\n'+radius+'\n} }\n'
program=stub+'\n'+labels+'\nenum IumrahHomeCardGeometry'+geometry+'''
for language in AppSettingsStore.Language.allCases {
  precondition(!IumrahServiceLabels.sidebarTagline(language).isEmpty)
  for value in [IumrahServiceLabels.smart(language), IumrahServiceLabels.advisor(language)] {
    precondition(!value.isEmpty && !["iumrah Smart", "iumrah Advisor"].contains(value))
  }
}
for w: CGFloat in [320, 375, 390, 768, 1024] {
  for a in [false,true] {
    let standard=IumrahHomeCardGeometry.width(w,accessibility:a)
    let compact=IumrahHomeCardGeometry.width(w,accessibility:a,compact:true)
    precondition(abs(compact-standard*0.7)<0.001 && standard<=w)
  }
}
precondition(IumrahHomeCardGeometry.radius == 36 && IumrahHomeCardGeometry.radius == IumrahFoundation.Radius.card)
print("PASS: eight-language service labels and exact 70% compact width at five viewport sizes")
'''
with tempfile.TemporaryDirectory() as d:
    p=Path(d)/'main.swift';p.write_text(program);exe=Path(d)/'check';subprocess.run(['swiftc',str(p),'-o',str(exe)],check=True);subprocess.run([str(exe)],check=True)
print('PASS: layout order, original Smart animation, profile directory, footer, routes, assets, signed-out menu gates')
