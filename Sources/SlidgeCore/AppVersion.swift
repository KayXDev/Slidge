public enum AppVersion {
    /// Compares dotted version numbers, so "1.10.0" is newer than "1.9.0".
    /// A leading "v" and a suffix such as "-beta" are ignored.
    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        func parts(_ version: String) -> [Int] {
            let digits = version.hasPrefix("v") || version.hasPrefix("V") ? version.dropFirst() : Substring(version)
            return digits.split(separator: ".").map { part in Int(part.prefix(while: { $0.isASCII && $0.isNumber })) ?? 0 }
        }
        let a = parts(candidate), b = parts(current)
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
