#!/usr/bin/env python3
"""Run the shipping captions and playback policy with Swift Foundation."""
from pathlib import Path
import re
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
home = root / 'Sources/Views/Home'
media = root / 'Resources/Animations'
dashboard = (home / 'HomeDashboardView.swift').read_text()
assert dashboard.index('IumrahHomeHeaderActions(') < dashboard.index('HomeVideoCarousel(') < dashboard.index('IumrahHomeSearchForm(')
assert 'path: Resources/Animations' in (root / 'project.yml').read_text()
stories = sorted(path.stem for path in media.glob('home-story-*.mp4'))
assert len(stories) == 7 and 'home-story-02' in stories
for name in stories + ['flight-search','iumrah-security-identity','password-recovery-confirmation']:
    path = media / (name + '.mp4')
    with path.open('rb') as src:
        assert src.read(12)[4:8] == b'ftyp', path
for name in stories:
    poster = media / (name + '-poster.jpg')
    with poster.open('rb') as src:
        assert src.read(3) == b'\xff\xd8\xff', poster

settings = (root / 'Sources/AppShell/AppSettingsStore.swift').read_text()
language = settings.split('enum Language:',1)[1].split('var id:',1)[0]
cases = re.findall(r'case\s+(\w+)\s*=\s*"[^"]+"', language)
assert len(cases) == 8
stub = """import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
""" + "struct AppSettingsStore { enum Language: CaseIterable { case " + ', '.join(cases) + " } }\n"
main = r'''
let all = HomeStory.all
let names = CommandLine.arguments.dropFirst()
precondition(all.map(\.id).sorted() == Array(names))
let controls: [HomeStoryLabel] = [.watch, .mute, .unmute, .play, .pause, .previous, .next, .close, .stories]
for language in AppSettingsStore.Language.allCases {
    let titles = all.map { $0.title(language) }
    let subtitles = all.map { $0.subtitle(language) }
    let labels = controls.map { $0.text(language) }
    precondition(Set(titles).count == 7 && Set(subtitles).count == 7 && Set(labels).count == 9)
    for text in titles + subtitles + labels {
        precondition(!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        if language == .arabic {
            precondition(text.unicodeScalars.contains { 0x0600...0x06ff ~= $0.value })
        }
    }
}
typealias Policy = HomeStoryPlayback
for bits in 0..<32 {
    let state = Policy(mounted: bits & 1 != 0, foreground: bits & 2 != 0,
                       tabActive: bits & 4 != 0, visible: bits & 8 != 0, covered: bits & 16 != 0)
    precondition(state.canPresent == (bits == 15))
}
for i in all.indices {
    let next = Policy.page(after: i, by: 1, count: all.count)
    precondition(next == (i + 1) % all.count)
    precondition(Policy.page(after: next, by: -1, count: all.count) == i)
}
for (screen, top, bottom) in [(667,20,49), (812,50,83), (896,44,83), (874,62,83), (956,62,83)] {
    let available = CGFloat(screen - bottom)
    let height = Policy.height(viewport: available)
    for title in [0, 24, 52] {
        let inset = CGFloat(top + 44 + title)
        precondition(height == Policy.height(viewport: (available - inset) + inset))
    }
    precondition((0.55...0.62).contains(height / CGFloat(screen)))
}
let viewport: CGFloat = 700
precondition(Policy.isVisible(frame: CGRect(x:0, y:0, width:390, height:600), viewportHeight:viewport))
precondition(!Policy.isVisible(frame: CGRect(x:0, y:-500, width:390, height:600), viewportHeight:viewport))
precondition(!Policy.isVisible(frame: CGRect(x:0, y:710, width:390, height:600), viewportHeight:viewport))
precondition(!Policy.isVisible(frame:.zero, viewportHeight:0))
print("PASS: 7 stories, 56 caption pairs, 72 controls, paging, 32 playback states and 5 phone layouts")
'''
with tempfile.TemporaryDirectory() as d:
    path = Path(d)/'main.swift'
    path.write_text(stub+main)
    exe = Path(d)/'stories'
    subprocess.run(['swiftc', '-swift-version', '5', str(path), str(home/'HomeStory.swift'),
                    str(home/'HomeStoryPlayback.swift'), '-o', str(exe)],check=True)
    subprocess.run([str(exe), *stories],check=True)
