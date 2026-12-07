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
assert 'IumrahGlassGroup(spacing: 4)' in section and '.modifier(IumrahNativeChromeButton())' in section
assert '.iumrahGlass(' not in section and '.opacity(' not in section
assert 'GlassEffectContainer(spacing: spacing)' in design
assert '.glassEffect(.regular.interactive(interactive)' in design
fallback=design.split('} else if chrome || allowsStaticGlass {',1)[1].split('} else {',1)[0]
assert 'secondarySystemBackground' in fallback and '.stroke(' not in fallback
assert 'chrome.openSidebar()' in header and 'chrome.openNotifications()' in header
assert 'IumrahNativeHeaderActionGroup' in header and 'helpInHeader ? 96 : 48' in header
assert 'IumrahGlassIconButton(systemName: clientNotifications.unreadCount' in root_title
assert 'IumrahGlassIconButton(systemName: "line.3.horizontal"' in root_title
assert '.allowsHitTesting(false)' in root_title
assert 'NavigationOverlay(isPresented:' in sidebar and '.overlayGlassCapsule()' not in sidebar
assert '.iumrahGlass(in: Capsule(), interactive: true, chrome: true)' in sidebar
assert '.buttonStyle(.glass)' in care and 'tint: tint, chrome: true' in care
assert 'chrome: true' in ritual
assert 'struct IumrahPrimaryButtonStyle' in design and 'Color.iumrahPrimaryButtonBackground.opacity(configuration.isPressed' in design
assert 'IumrahHeaderActionLabelStyle' not in '\n'.join(p.read_text() for p in (root/'Sources').rglob('*.swift'))
print('PASS: native button renderer, grouped controls, opaque fallback, header routes, sidebar, chat, ritual navigation, opaque CTA')
