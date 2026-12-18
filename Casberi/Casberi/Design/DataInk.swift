import SwiftUI

/// Colours that belong to someone else's data, kept as published: re-tinting
/// them to the app's inks would change what they say. The app's own colours
/// are `DS`'s; these are the only literal hexes outside it.
enum DataInk {
    /// GitHub Linguist's canonical language colours; a neutral dot for the rest.
    static func language(_ language: String) -> Color {
        languages[language] ?? DS.textTertiary
    }

    /// Open Food Facts' Nutri-Score scale, A to E. Fixed hex rather than a
    /// status ink: re-tinting somebody else's five steps to green, amber and
    /// red would be re-grading the food.
    static func nutriScore(_ letter: Character) -> Color {
        switch letter {
        case "A": Color(hex: "#038141")
        case "B": Color(hex: "#85bb2f")
        case "C": Color(hex: "#fecb02")
        case "D": Color(hex: "#ee8100")
        default:  Color(hex: "#e63e11")
        }
    }

    private static let languages: [String: Color] = [
        "Swift": Color(hex: "#F05138"),       "JavaScript": Color(hex: "#F1E05A"),
        "TypeScript": Color(hex: "#3178C6"),  "Python": Color(hex: "#3572A5"),
        "Rust": Color(hex: "#DEA584"),        "Go": Color(hex: "#00ADD8"),
        "Ruby": Color(hex: "#701516"),        "Java": Color(hex: "#B07219"),
        "Kotlin": Color(hex: "#A97BFF"),      "C": Color(hex: "#555555"),
        "C++": Color(hex: "#F34B7D"),         "C#": Color(hex: "#178600"),
        "Objective-C": Color(hex: "#438EFF"), "Shell": Color(hex: "#89E051"),
        "HTML": Color(hex: "#E34C26"),        "CSS": Color(hex: "#563D7C"),
        "PHP": Color(hex: "#4F5D95"),         "Dart": Color(hex: "#00B4AB"),
        "Scala": Color(hex: "#C22D40"),       "Elixir": Color(hex: "#6E4A7E"),
        "Haskell": Color(hex: "#5E5086"),     "Lua": Color(hex: "#000080"),
        "Vue": Color(hex: "#41B883"),         "Zig": Color(hex: "#EC915C"),
        "Solidity": Color(hex: "#AA6746"),    "Nix": Color(hex: "#7E7EFF"),
    ]
}
