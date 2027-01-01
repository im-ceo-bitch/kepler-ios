"""Test the header and map coordinate calculations without rendering system chrome."""
from pathlib import Path
import re
import subprocess
import tempfile
core = Path(__file__).resolve().parents[1] / 'Sources/Core/Components'
page = (core / 'IumrahNativeTabPage.swift').read_text()
art = (core / 'IumrahTabMap.swift').read_text()
for token in ('HeaderWordmarkLight', 'showsBrand', 'UINavigationBar.appearance', 'UIVisualEffectView', '.blur('):
    assert token not in page
assert '.toolbarColorScheme(.dark, for: .navigationBar)' in page
assert '.navigationBarTitleDisplayMode(.large)' in page
assert '.environment(\\.colorScheme, .dark)' in page.split('VStack(spacing: IumrahDesign.pagePadding)')[0]
assert 'Material.regular' in page and '.toolbarBackground(.visible, for: .navigationBar)' in page
assert page.index('header\n                    .environment') < page.index('.background { IumrahTabHeaderBackground() }') < page.index('VStack(spacing: IumrahDesign.pagePadding)')
assert '.frame(width: proxy.size.width, height: top + proxy.size.height)' in page and '.offset(y: -top)' in page
assert '.allowsHitTesting(false)' in art and '.accessibilityHidden(true)' in art
assert '.layoutDirection' not in art and 'static let map: Path' in art
rows = re.findall(r'"([01]{10,})"', art)
assert len(rows) > 30 and all(len(row) == 100 for row in rows)
math = art[art.index('let columns = CGFloat'):art.index('context.scaleBy(')]
swift = """
import Foundation
struct Placement {
    static let columns = 100
    static let rows = Array(repeating: 0, count: ROW_COUNT)
    var origin = CGPoint.zero
    mutating func translateBy(x: CGFloat, y: CGFloat) { origin = CGPoint(x: x, y: y) }
    static func verify(_ size: CGSize) {
        var context = Placement()
        MATH
        let rect = CGRect(origin: context.origin, size: CGSize(width: columns * scale, height: rows * scale))
        precondition(rect.minX >= 0 && rect.minY >= 0 && rect.maxX <= size.width && rect.maxY <= size.height)
        precondition(abs(rect.midX - size.width/2) < 0.001 && abs(rect.midY - size.height/2) < 0.001)
    }
}
for width in [320, 375, 390, 402, 430, 768, 1024] {
    for height in [0, 44, 96, 164, 194, 237, 299, 356] {
        Placement.verify(CGSize(width: width, height: height))
    }
}
print("PASS: 56 header sizes, centered vector map, native title, theme isolation and no wordmark")
""".replace('ROW_COUNT',str(len(rows))).replace('MATH', math)
with tempfile.TemporaryDirectory() as tmp:
    main = Path(tmp)/'main.swift'
    main.write_text(swift)
    subprocess.run(['swift',str(main)], check=True, timeout=60)
