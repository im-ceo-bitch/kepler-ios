#!/usr/bin/env python3
"""Block 01 source contracts. This does not replace Xcode type checking or device QA."""
from pathlib import Path
import re
root = Path(__file__).resolve().parents[1]
def read(path): return (root / path).read_text()
foundation = read('Sources/Core/IumrahFoundation.swift')
design = read('Sources/Core/DesignSystem.swift')
forms = read('Sources/Core/Components/IumrahFormComponents.swift')
sources = '\n'.join(p.read_text() for p in (root / 'Sources').rglob('*.swift'))
for name, value in [('page',20), ('cardInset',20), ('section',32), ('md',16),
                    ('card',28), ('hero',30), ('buttonHeight',56), ('fieldHeight',56), ('minimumTapTarget',44)]:
    assert re.search(rf'static let {name}: CGFloat = {value}\b',foundation),name
for name, reference in [('pagePadding','Space.page'),('cardPadding','Space.cardInset'),
                        ('cardRadius','Radius.card'),('heroRadius','Radius.hero'),
                        ('controlHeight','Size.buttonHeight'),('fieldHeight','Size.fieldHeight'),
                        ('glassIconSize','Size.chromeDiameter')]:
    assert f'static let {name} = IumrahFoundation.{reference}' in design
# Only the restored drawer keeps its original typography.
rounded = {str(p.relative_to(root)): len(re.findall(r'design:\s*\.rounded\b',p.read_text()))
           for p in (root/'Sources').rglob('*.swift') if 'design: .rounded' in p.read_text()}
assert rounded == {'Sources/AppShell/SidebarDrawerView.swift': 1, 'Sources/AppShell/IumrahJourneySidebarSections.swift': 5}
assert '.textFieldStyle(.roundedBorder)' not in sources
assert all(x in forms for x in ['case standard','case search','case multiline','case oneTimeCode',
    '@FocusState private var focused', 'invalid: Bool','@Environment(\\.isEnabled)',
    '.iumrahGlass(in: Capsule(), interactive: false, chrome: true)','.frame(minHeight: IumrahDesign.fieldHeight)',
    'content\n                .textFieldStyle(.plain)', '.focused($focused)'])
assert all(x in design for x in ['enum IumrahActionAppearance: Equatable','case primary, secondary, outline, tertiary, destructive',
    'IumrahActionButtonBody','@Environment(\\.accessibilityReduceMotion)', '.background(surface, in: Capsule())',
    'case .primary: return .iumrahPrimaryButtonBackground','struct IumrahGlassActionButtonStyle',
    'if #available(iOS 26.0, *), (chrome || allowsStaticGlass), !reduceTransparency', 'GlassEffectContainer(spacing: spacing)'])
assert 'IumrahCardModifier(' in foundation
assert 'default: return Color.primary' in design and '.systemBlue' not in design.split('enum IumrahIconRole',1)[1].split('static func inferred',1)[0]
airport = read('Sources/AppShell/IumrahAirportBoardView.swift')
assert 'text: $query).autocorrectionDisabled().iumrahField(.search)' in airport
assert 'Button(tr("Фильтры", "Filters", "Filtrlar", "Фильтрлар")) { showFilters = true }.buttonStyle(IumrahGlassActionButtonStyle())' in airport
assert 'guard !demo, initialized, visible, scenePhase == .active else { return }' in airport
catalog = read('Sources/Views/Hotels/NuiteeHotelsCatalogView.swift')
assert '.focused($hotelSearchFocused)' in catalog and '.iumrahFieldSurface(.search, focused: hotelSearchFocused)' in catalog
assert 'Button { saveRate(rate) }' in catalog and '.disabled(!rate.isUsable || ratesLoading)' in catalog
account = read('Sources/AppShell/IumrahAccountView.swift')
assert 'SecureField(placeholder, text: text)' in account and '.textContentType(.password)' in account
assert 'contentType == .oneTimeCode ? .oneTimeCode : .standard' in account
assert '.onChange(of: text.wrappedValue) { _, raw in onChange?(raw) }' in account
traveler=read('Sources/Views/Booking/TravelerFormEditorSheet.swift')
assert 'Self.formatDateInput(value)' in traveler and 'Self.isoDate(text.wrappedValue) == nil' in traveler
success=read('Sources/Views/Booking/IumrahBookingCreatedContent.swift')
assert 'IumrahSuccessMark(revealed: tickVisible)' in success
assert 'guard !didPlay else { return }' in success and 'IumrahBookingCreatedSound.play()' in success
assert 'guard !Task.isCancelled else { return }' in success
assert 'checkmark.circle.fill' in forms and '.symbolEffect(.bounce, value: revealed)' in forms
assert 'if reduceMotion {' in forms
assert (root / 'Resources/Animations/iumrah-booking-created.wav').is_file()
assert 'path: Sources' in read('project.yml')
print('PASS: central tokens, SF Pro, fields, opaque CTA, genuine guarded glass, semantic roles, existing input/actions, confirmation feedback')
