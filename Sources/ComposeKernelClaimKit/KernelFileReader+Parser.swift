extension KernelFileReader {
    /// Reads a compose file line by line, keeping the path of keys above each line.
    struct Parser {
        var services: [String: Service] = [:]
        var order: [String] = []
        var stack: [(indent: Int, key: String)] = []

        mutating func read(_ line: String) {
            let text = line.trimmed
            guard !text.isEmpty, !text.hasPrefix("#") else { return }
            let indent = line.prefix { $0 == " " }.count
            if text.hasPrefix("- ") || text == "-" {
                item(String(text.dropFirst()).trimmed, indent: indent)
                return
            }
            guard let (key, value) = KernelFileReader.pair(text) else { return }
            while let last = stack.last, last.indent >= indent { stack.removeLast() }
            stack.append((indent, key))
            let path = stack.map(\.key)
            guard path.count >= 3, path[0] == "services" else {
                if path.count == 2, path[0] == "services", services[path[1]] == nil {
                    services[path[1]] = Service()
                    order.append(path[1])
                }
                return
            }
            // The service's own line (`  api:`) came first and created it.
            services[path[1]]?.record(Array(path.dropFirst(2)), value)
        }

        /// `- net.core.somaxconn=1024` under `sysctls:` (indented, or at the key's own indent).
        mutating func item(_ value: String, indent: Int) {
            while let last = stack.last, last.indent > indent { stack.removeLast() }
            let path = stack.map(\.key)
            guard path.count == 3, path[0] == "services", !value.isEmpty else { return }
            var cleaned = value
            if let hash = cleaned.range(of: " #") { cleaned = cleaned[..<hash.lowerBound].trimmed }
            services[path[1]]?.items[path[2], default: []].append(cleaned)
        }
    }

    /// `key: value` (the value may be empty); `nil` for a line without a plain key.
    static func pair(_ text: String) -> (String, String)? {
        guard let colon = text.firstIndex(of: ":") else { return nil }
        let key = String(text[..<colon])
        let after = text[text.index(after: colon)...]
        guard !key.isEmpty, key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" || $0 == "." }),
              after.isEmpty || after.hasPrefix(" ") else { return nil }
        var value = after.trimmed
        if let hash = value.range(of: " #") { value = value[..<hash.lowerBound].trimmed }
        return (key, value)
    }
}

extension KernelFileReader.Service {
    /// A key under the service: `path` starts at the service's own key (`ulimits`, `nofile`, `soft`).
    mutating func record(_ path: [String], _ value: String) {
        let key = path[0]
        guard path.count > 1 else { return recordKey(key, value) }
        switch (key, path.count) {
        case ("ulimits", 2):
            recordLimit(path[1], value)
        case ("ulimits", 3):
            setBound(path[1], path[2], value)
        case ("sysctls", 2):
            sysctls.append((path[1], value))
        default:
            return
        }
    }

    /// A key right under the service; a flow list or mapping (`[a, b]`, `{a: 1}`) is read as its items.
    mutating func recordKey(_ key: String, _ value: String) {
        keys[key] = value
        if value.hasPrefix("["), value.hasSuffix("]") {
            items[key] = value.dropFirst().dropLast().split(separator: ",").map { $0.trimmed }.filter { !$0.isEmpty }
        } else if let pairs = KernelFileReader.flowPairs(value) {
            for (name, inner) in pairs { record([key, name], inner) }
        }
    }

    /// `nofile: 65536`, `nofile: {soft: 1024, hard: 4096}`, or `nofile:` with its bounds on the lines below.
    mutating func recordLimit(_ name: String, _ value: String) {
        if value.isEmpty { return }
        guard let pairs = KernelFileReader.flowPairs(value) else { return setLimit(name, .single(value)) }
        for (bound, inner) in pairs { setBound(name, bound, inner) }
        if pairs.isEmpty { setLimit(name, .pair(soft: nil, hard: nil)) }
    }
}
