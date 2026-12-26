import Foundation

/// The company behind a linked app whose name is not the app's own, so search
/// finds MetaMask Card by "Consensys" and Contacts by "Apple".
enum AppMakers {
    static let company: [String: String] = [
        "App Store Connect": "Apple",
        "Apple Wallet": "Apple",
        "Contacts": "Apple",
        "Gemini Exchange": "Gemini",
        "MetaMask Card": "Consensys",
        "Plasma One": "Plasma",
        "Privacy Pools": "0xBow",
        "Rocket Money": "Rocket Companies",
    ]
}
