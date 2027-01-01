#!/usr/bin/env python3
"""Source contract smoke checks, not a substitute for iOS UI/network tests."""
from pathlib import Path
root = Path(__file__).resolve().parents[1]
s = (root/'Sources/Views/Chat/BookingChatView.swift').read_text()
y = (root/'project.yml').read_text()
assert 'import NativeComposerKit' in s
assert 'NativeComposerKit:\n    path: Packages/NativeComposerKit' in y
assert '      - package: NativeComposerKit' in y
assert '      - package: NativeSplashKit' in y and '      - package: NavigationOverlayKit' in y
assert s.count('NativeComposerHost(focused:') == 1 and s.count('NativeComposer(') == 1
assert 'text: $draft' in s and 'attachments: $composerAttachments' in s and 'focused: $composerFocused' in s
assert '.safeAreaInset(edge: .bottom' not in s and 'PhotosPicker(' not in s and 'TextField(' not in s
assert '.scrollDismissesKeyboard(.interactively)' in s
assert 'config.clearOnSend = false' in s and 'config.dismissKeyboardOnSend = false' in s
for option in ('showModel','showPlugins','showFiles','showCamera','showMicrophone'):
    assert f'config.{option} = false' in s
assert 'config.showPhotos = true' in s and 'config.useLiquidGlass = false' in s
assert 'ComposerImportLimits(maxCount: 1' in s
assert 'guard composerScopeIsCurrent(scope, epoch), !isSending, !isSendingPhoto' in s
assert 'bookings.send(message: message, for: scope, clientMessageID: requestID)' in s
assert 'bookings.sendPhoto(data: data, for: scope)' in s
assert 'if draft == originalDraft { draft = "" }' in s
assert 'composerAttachments.removeAll { $0.id == attachment.id }' in s
assert 'failedMessageID ?? UUID().uuidString' in s
assert 'composerEpoch = UUID()' in s and 'composerAttachments = []' in s
assert 'chatAvailable && bookingID == scope && composerEpoch == epoch' in s
assert 'if failedDraft == nil && failedPhotoID == nil' in s
print('PASS: composer package wiring, single host, draft retention, existing API, scope checks, localized configuration')

host = (root/'Packages/NativeComposerKit/Sources/NativeComposerKit/Presentation.swift').read_text()
assert 'extendsScrollEdge: true' in s and 'safeAreaBar(edge: .bottom' in host
assert '.scrollEdgeEffectStyle(.soft, for: [.top, .bottom])' in s
assert '.navigationBarTitleDisplayMode(.inline)' in s and '.navigationSubtitle(Text(verbatim: subtitle))' in s
assert 'Служба поддержки' in s and 'CareProfileAvatar(size: 38)' in s
assert 'ToolbarItem(placement: .topBarTrailing) { profileButton }' in s
assert 'State(initialValue: initialDraft)' in s and 'Button(action: openProfile)' in s
print('PASS: native Care chat title, profile, edge effects and unsent draft wiring')
