import Foundation

extension String {
    /// Whether this cookie domain or host is `site` or under it — never a
    /// bare suffix match, which read box.com as x.com (security review
    /// 2026-12-18). A cookie's leading dot is ignored.
    func isCookieDomain(of site: String) -> Bool {
        var d = lowercased(), site = site.lowercased()
        if d.hasPrefix(".") { d.removeFirst() }
        if site.hasPrefix(".") { site.removeFirst() }
        return d == site || d.hasSuffix("." + site)
    }
}
