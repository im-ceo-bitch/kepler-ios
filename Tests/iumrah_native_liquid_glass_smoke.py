#!/usr/bin/env python3
"""Source contracts, not an iOS SDK compilation or screenshot test."""
from pathlib import Path
root=Path(__file__).resolve().parents[1]
def read(p): return (root/p).read_text()
chrome=read('Sources/Core/Components/IumrahFlightUXChrome.swift')
design=read('Sources/Core/DesignSystem.swift')
header=read('Sources/Core/Components/IumrahSignatureHeaders.swift')
root_title=read('Sources/Views/Components/IumrahRootPageTitle.swift')
sidebar=read('Sources/AppShell/SidebarDrawerView.swift')
care=read('Sources/Views/Chat/CareNativeGlass.swift')
ritual=read('Sources/Umrah Flow/Components/UmrahGlassControls.swift')
assert 'if #available(iOS 26.0, *)' in chrome
assert 'content.buttonStyle(.glass).buttonBorderShape(.circle)' in chrome
assert 'IumrahOpaqueChromeButtonStyle(tint: tint)' in chrome
assert 'IumrahHeaderActionLabelStyle' not in chrome
section=chrome.split('struct IumrahNativeHeaderActionGroup',1)[1].split('struct IumrahJourneySheetStyle',1)[0]
assert 'IumrahGlassGroup(spacing: 0)' in section and 'IumrahHeaderGlassButton.spacing' in section
assert '.modifier(IumrahNativeChromeButton())' not in section
control=chrome.split('struct IumrahHeaderGlassButton:',1)[1].split('struct IumrahNativeHeaderActionGroup',1)[0]
assert 'static let diameter: CGFloat = 44' in control and '.frame(width: Self.diameter, height: Self.diameter)' in control
assert '.glassEffect(.regular.interactive(), in: Circle())' in control and control.count('.glassEffect(')==1
assert 'if #available(iOS 26.0, *)' in control and 'icon.background(Color(white: 0.18), in: Circle())' in control
assert all(x not in control for x in ['.stroke', '.overlay', '.shadow', '.blur', '.buttonStyle(.glass'])
assert '.iumrahGlass(' not in section and '.opacity(' not in section
assert 'GlassEffectContainer(spacing: spacing)' in design
assert '.glassEffect(.regular.interactive(interactive)' in design
fallback=design.split('} else if chrome || allowsStaticGlass {',1)[1].split('} else {',1)[0]
assert 'secondarySystemBackground' in fallback and '.stroke(' not in fallback
assert 'chrome.openSidebar()' in header and 'chrome.openNotifications()' in header
assert 'IumrahNativeHeaderActionGroup' in header and 'helpInHeader ? IumrahHeaderGlassButton.pairWidth : IumrahHeaderGlassButton.diameter' in header
assert 'IumrahHeaderGlassButton(systemName: "line.3.horizontal"' in header and 'IumrahHeaderGlassButton(systemName: notifications.unreadCount' in header and 'IumrahHeaderGlassButton(systemName: "questionmark"' in header
pinned=read('Sources/Core/Components/IumrahSignatureChrome.swift').split('private var trailingControls:',1)[1].split('/// The scroll view',1)[0]
assert pinned.count('IumrahHeaderGlassButton(')==2 and 'IumrahNativeHeaderActionGroup' in pinned and 'IumrahNativeChromeButton' not in pinned
assert read('Sources/Views/Package/FinalPackageView.swift').split('var summaryHeader:',1)[1].split('var ',1)[0].count('IumrahHeaderGlassButton(')==2
assert 'IumrahSignatureHelpButton()' in chrome and 'IumrahHeaderGlassButton(systemName: "chevron.backward"' in chrome
assert 'IumrahGlassIconButton(systemName: clientNotifications.unreadCount' in root_title
assert 'IumrahGlassIconButton(systemName: "line.3.horizontal"' in root_title
assert '.allowsHitTesting(false)' in root_title
assert 'NavigationOverlay(isPresented:' in sidebar and '.overlayGlassCapsule()' not in sidebar
controls=sidebar.split('private struct SidebarBottomControls:',1)[1]
assert 'chrome.startNewTrip()' in controls and controls.count('Button {')==1 and 'Image(systemName:' not in controls
assert '.iumrahGlass(' not in controls
assert '.buttonStyle(.glass)' in care and 'tint: tint, chrome: true' in care
assert 'chrome: true' in ritual
assert 'struct IumrahPrimaryButtonStyle' in design and 'Color.iumrahPrimaryButtonBackground.opacity(configuration.isPressed' in design
assert 'IumrahHeaderActionLabelStyle' not in '\n'.join(p.read_text() for p in (root/'Sources').rglob('*.swift'))
print('PASS: native button renderer, grouped controls, opaque fallback, header routes, sidebar, chat, ritual navigation, opaque CTA')
