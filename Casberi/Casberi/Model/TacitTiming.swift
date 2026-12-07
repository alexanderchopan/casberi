import os

/// **TACIT'S STAGE TIMES, READABLE IN A TESTFLIGHT BUILD.** An
/// `NSLog` argument is `<private>` outside a debug build, so a slow Make
/// private on a phone said nothing about which stage it waited on. These
/// lines carry stage names and times only, never a key, note or address.
enum TacitTiming {
    static let log = Logger(subsystem: "com.casberi.app", category: "tacit")
}
