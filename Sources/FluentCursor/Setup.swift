import CoreGraphics
import Foundation

typealias Screen = (String, CGRect)

func namedScreens(_ raw: [Screen]) -> [Screen] {
    let sorted = raw.sorted {
        ($0.1.minX, $0.1.minY) < ($1.1.minX, $1.1.minY)
    }
    let groups = Dictionary(grouping: sorted, by: { $0.0 })
    var indices = [String: Int]()
    return sorted.map { name, frame in
        guard let group = groups[name], group.count > 1 else { return (name, frame) }
        indices[name, default: 0] += 1
        return ("\(name)#\(indices[name]!)", frame)
    }
}

func suggestedLinks(_ screens: [Screen]) -> [Config.Link] {
    var links = [Config.Link]()
    for stacked in [false, true] {
        for (left, first) in screens {
            let a = first.oriented(stacked)
            for (right, second) in screens {
                let b = second.oriented(stacked)
                guard Layout.adjacent(a, b) else { continue }
                var link = Config.Link(left: left, right: right, stacked: stacked ? true : nil)
                // Seed split edges from the logical intersection until measured.
                let neighbors = screens.map { $0.1.oriented(stacked) }
                if neighbors.filter({ Layout.adjacent(a, $0) }).count > 1 ||
                    neighbors.filter({ Layout.adjacent($0, b) }).count > 1 {
                    func span(_ rect: CGRect) -> [CGFloat] {
                        [max(a.minY, b.minY), min(a.maxY, b.maxY)].map {
                            Percentage.measured(($0 - rect.minY) / rect.height)
                        }
                    }
                    link.leftPercent = span(a)
                    link.rightPercent = span(b)
                }
                links.append(link)
            }
        }
    }
    return links
}

func selectedConfig(_ answer: String, links: [Config.Link], screens: [Screen]) throws -> Config {
    let tokens = answer.split { $0.isWhitespace || $0 == "," }
    let chosen = try tokens.map { token -> Config.Link in
        guard let n = Int(token), n > 0, n <= links.count else {
            throw Failure("Choose pair numbers from the list.")
        }
        return links[n - 1]
    }
    let config = Config(links: answer.isEmpty ? links : chosen)
    guard (try? Layout(config: config, screens: screens)) != nil else {
        throw Failure("Choose unique pairs with shared edges.")
    }
    return config
}

func describe(_ screens: [Screen]) {
    print("Displays from left to right in macOS")
    for (name, frame) in screens {
        let orientation = frame.width < frame.height ? "portrait" : "landscape"
        let main = frame.origin == .zero ? ", main" : ""
        print("  \(name)  ·  \(Int(frame.width)) × \(Int(frame.height))  ·  \(orientation)\(main)  ·  x=\(Int(frame.minX)), y=\(Int(frame.minY))")
    }
}

func prompt(_ text: String) -> String? {
    print(text, terminator: " ")
    fflush(stdout)
    return readLine()?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
}

func editOverlap(_ config: Config, screens: [Screen]) throws -> Config? {
    var links = config.links
    for i in links.indices {
        var link = links[i]
        print("\n\(link.left) \(link.symbol) \(link.right) · percent from the \(link.vertical ? "left" : "top")")
        for left in [true, false] {
            let name = left ? link.left : link.right
            let current = (left ? link.leftPercent : link.rightPercent) ?? [0, 100]
            while true {
                guard let answer = prompt("\(name) · start and end separated by a space [\(current[0]) \(current[1])] >"),
                      answer != "q" else { return nil }
                if answer.isEmpty { break }
                let tokens = answer.split(whereSeparator: { $0.isWhitespace })
                let limits = tokens.compactMap { Double($0.replacingOccurrences(of: ",", with: ".")).map { CGFloat($0) } }
                var trial = link
                if left { trial.leftPercent = limits } else { trial.rightPercent = limits }
                guard tokens.count == 2,
                      (try? Layout(config: Config(links: [trial]), screens: screens)) != nil else {
                    print("Enter two increasing values between 0 and 100.")
                    continue
                }
                link = trial
                break
            }
        }
        links[i] = link
    }
    return Config(links: links)
}

func setup(_ screens: [Screen], url: URL, current: () -> [Screen]) throws {
    let saved = FileManager.default.fileExists(atPath: url.path)
        ? try JSONDecoder().decode(Config.self, from: Data(contentsOf: url)) : nil
    let links = suggestedLinks(screens).map { suggested in
        saved?.links.first { $0.left == suggested.left && $0.right == suggested.right && $0.vertical == suggested.vertical } ?? suggested
    }
    guard Set(screens.map { $0.0 }).count == screens.count else {
        throw Failure("Ambiguous display identifiers. No changes saved.")
    }
    guard !links.isEmpty else {
        throw Failure("No displays share an edge. Check the display arrangement in macOS.")
    }
    print("\nAvailable pairs")
    for (i, link) in links.enumerated() {
        print("  [\(i + 1)]  \(link.left)  \(link.symbol)  \(link.right)")
    }
    while let answer = prompt("\nPair numbers separated by spaces · Enter for all · r or r 1 2 to edit overlap · q to cancel >") {
        if answer == "q" { break }
        var config: Config
        do {
            let edit = answer == "r" || answer.hasPrefix("r ")
            let selection = edit ? String(answer.dropFirst()).trimmingCharacters(in: .whitespaces) : answer
            let chosen = try selectedConfig(selection, links: links, screens: screens)
            if edit {
                guard let edited = try editOverlap(chosen, screens: screens) else { break }
                config = edited
            } else { config = chosen }
        }
        catch { print(error); continue }
        config.name = saved?.profileName
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let json = try encoder.encode(config) + Data([10])
        print("\n\(url.path)\n\(String(decoding: json, as: UTF8.self))")
        let action = FileManager.default.fileExists(atPath: url.path) ? "Overwrite" : "Save"
        guard let reply = prompt("\(action) file? [y/yes · Enter to cancel] >"),
              ["y", "yes"].contains(reply) else { break }
        guard screens.elementsEqual(current(), by: { $0.0 == $1.0 && $0.1 == $1.1 }) else {
            throw Failure("Display layout changed. Run setup again.")
        }
        try json.write(to: url, options: .atomic)
        print("Saved. Restart Fluent Cursor to use these settings.")
        return
    }
    print("Cancelled. No changes saved.")
}
