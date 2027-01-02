import Foundation

@main
enum IumrahAIComposerPolicySmoke {
    typealias Policy = IumrahAIComposerPolicy

    static func main() {
        let flags = [false, true]
        var combinations = 0
        for running in flags {
            for canSend in flags {
                for canSearch in flags {
                    for marked in flags {
                        let button = Policy.action(running: running, canSend: canSend, composing: marked, keyboard: false)
                        let shortcut = Policy.action(running: running, canSend: canSend, composing: marked, keyboard: true)
                        let menu = Policy.allowsSearch(running: running, canSearch: canSearch, composing: marked)
                        if running {
                            precondition(button == .stop && shortcut == nil && !menu)
                        } else if marked {
                            precondition(button == nil && shortcut == nil && !menu)
                        } else {
                            precondition(menu == canSearch)
                            precondition(button == (canSend ? .send : nil) && shortcut == button)
                        }
                        combinations += 1
                    }
                }
            }
        }
        precondition(combinations == 16)
        let configurations = [(false, false, 6), (true, false, 2), (false, true, 2), (true, true, 1)]
        for (compact, accessibility, lines) in configurations {
            for line: CGFloat in [14.5, 21.48, 26, 40.2, 68] {
                let size = Policy.Metrics(lineHeight: line, compact: compact, accessibility: accessibility)
                precondition(size.minimum >= 44 && size.inset >= 5)
                precondition(size.height(for: 0) == size.minimum)
                precondition(size.height(for: line + 2 * size.inset) == size.minimum)
                precondition(size.maximum == line.rounded(.up) * CGFloat(lines) + 2 * size.inset)
                precondition(size.height(for: .greatestFiniteMagnitude) == size.maximum)
                var previous: CGFloat = 0
                for n in 1...12 {
                    let measured = size.height(for: CGFloat(n) * line + 2 * size.inset)
                    precondition(measured >= previous && measured <= size.maximum)
                    if n > lines { precondition(measured == size.maximum) }
                    previous = measured
                }
            }
        }
        print("PASS composer policy • 16 action combinations and 20 layout configurations")
    }
}
