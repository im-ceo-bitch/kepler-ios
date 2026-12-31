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
for name, value in [('page',18), ('cardInset',18), ('section',18), ('md',16),
                    ('card',36), ('control',28), ('hero',42), ('buttonHeight',56), ('fieldHeight',56), ('minimumTapTarget',44)]:
    assert re.search(rf'static let {name}: CGFloat = {value}\b',foundation),name
for name, reference in [('pagePadding','Space.page'),('cardPadding','Space.cardInset'),
                        ('cardRadius','Radius.card'),('heroRadius','Radius.hero'),
                        ('controlHeight','Size.buttonHeight'),('fieldHeight','Size.fieldHeight'),
                        ('iconControlSize','Size.chromeDiameter')]:
    assert f'static let {name} = IumrahFoundation.{reference}' in design
assert not re.search(r'design:\s*\.rounded\b',sources)
assert '.textFieldStyle(.roundedBorder)' not in sources
assert all(x in forms for x in ['case standard','case search','case multiline','case oneTimeCode',
    '@FocusState private var focused', 'invalid: Bool','@Environment(\\.isEnabled)',
    'row.background(Color.iumrahRaisedBackground, in: Capsule())','minHeight: IumrahDesign.fieldHeight',
    'content\n                .textFieldStyle(.plain)', '.focused($focused)'])
assert all(x in design for x in ['enum IumrahActionAppearance: Equatable','case primary, secondary, outline, tertiary, destructive',
    'IumrahActionButtonBody','@Environment(\\.accessibilityReduceMotion)', '.background(surface, in: Capsule())',
    'case .primary: return .iumrahPrimaryButtonBackground', 'func iumrahSurface(',
    'shape.strokeBorder(stroke, lineWidth: lineWidth)', 'lineWidth: CGFloat = 0.75',
    'IumrahCardModifier()', 'pressed ? 0.76', '.clipShape(shape)'])
assert '.glassEffect(' not in sources and '.iumrahGlass(' not in sources
assert 'default: return Color.primary' in design and '.systemBlue' not in design.split('enum IumrahIconRole',1)[1].split('static func inferred',1)[0]
airport = read('Sources/AppShell/IumrahAirportBoardView.swift')
assert 'text: $query).autocorrectionDisabled().iumrahField(.search)' in airport
assert 'Button(tr("Фильтры", "Filters", "Filtrlar", "Фильтрлар")) { showFilters = true }.buttonStyle(IumrahSecondaryButtonStyle())' in airport
assert 'guard !demo, initialized, visible, scenePhase == .active else { return }' in airport
catalog = read('Sources/Views/Hotels/NuiteeHotelsCatalogView.swift')
assert '.focused($hotelSearchFocused)' in catalog and '.iumrahFieldSurface(.search, focused: hotelSearchFocused)' in catalog
assert 'Button { saveRate(rate) }' in catalog and '.disabled(!rate.isUsable || ratesLoading)' in catalog
account = read('Sources/AppShell/IumrahGuestAccessForm.swift')
security = read("Sources/AppShell/IumrahAccountContactSecurityView.swift")
recovery = read("Sources/AppShell/IumrahPasswordRecoveryView.swift")
assert 'SecureField(' in security and '.textContentType(.password)' in security
assert 'SecureField(' in recovery and '.textContentType(.newPassword)' in recovery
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
print('PASS: central tokens, SF Pro, fields, opaque CTA, opaque navigation, semantic roles, existing input/actions, confirmation feedback')
