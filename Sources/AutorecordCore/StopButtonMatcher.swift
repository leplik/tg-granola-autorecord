import Foundation

/// The accessibility attributes this tool reads from a button in Granola's window.
public struct AXButtonInfo: Equatable, Sendable {
    public var title: String?
    public var label: String?
    public var help: String?
    /// DOM classes that Chromium exposes as `AXDOMClassList`.
    public var classes: [String]

    public init(title: String? = nil, label: String? = nil, help: String? = nil, classes: [String] = []) {
        self.title = title
        self.label = label
        self.help = help
        self.classes = classes
    }

    /// Whether the button shows a name, usually its text.
    public var hasName: Bool {
        [title, label].contains { !($0?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }
    }
}

public struct StopButtonCandidate: Equatable, Sendable {
    public var button: AXButtonInfo
    /// DOM classes found on the button's siblings and their close descendants.
    public var siblingClasses: Set<String>

    public init(button: AXButtonInfo, siblingClasses: Set<String>) {
        self.button = button
        self.siblingClasses = siblingClasses
    }
}

/// Decides which button in Granola's note view stops the transcript.
///
/// Since Granola 7.934 the meeting control in the note header has an icon-only stop button with the
/// accessible name "Stop transcription". Older builds render the button without a name, with its
/// "Stop transcript" text in a hover tooltip. The matcher accepts a button whose whole label is exactly
/// "Stop transcription", "Stop transcript" or "Stop transcribing", and otherwise falls back to Tailwind
/// classes. Two shapes match structurally:
///
/// - the trailing button of the old transcript pill, next to the pill's waveform button;
/// - the stop button of the floating recording indicator, which Granola 7.934 shows while its window
///   is on another page than the recorded note. That button has no name either.
///
/// The Resume, Start now and Retry buttons take the same place in the old pill and have the same classes,
/// but they show text. A structural match must therefore have no name, so a stop never presses Resume.
public enum StopButtonMatcher {
    static let labelNeedles = ["stop transcription", "stop transcript", "stop transcribing"]
    /// Classes of the trailing half of the transcript pill (`joined: "trailing"`).
    static let stopButtonClasses: Set<String> = ["min-w-10", "pr-[3px]", "pl-0"]
    /// Class of the leading half, the show/hide transcript button with the waveform.
    static let transcriptPillClass = "min-w-[48px]"
    /// Classes of the stop button in the floating recording indicator.
    static let indicatorStopClasses: Set<String> = ["size-6", "rounded-full", "text-white/80", "hover:text-white"]
    /// Classes of the indicator's dark background and of its note title, next to the stop button.
    static let indicatorClasses: Set<String> = ["bg-surface-tooltip", "text-ink-secondary-strong-inverse-static"]

    /// Exact, case-insensitive match, so a note titled "Why we stop transcribing" never counts.
    public static func hasStopLabel(_ button: AXButtonInfo) -> Bool {
        [button.title, button.label, button.help].contains { text in
            guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return false }
            return labelNeedles.contains(text)
        }
    }

    /// Cheap pre-check on the button alone, before its siblings are read.
    public static func hasStopButtonClasses(_ button: AXButtonInfo) -> Bool {
        let classes = Set(button.classes)
        return stopButtonClasses.isSubset(of: classes) || indicatorStopClasses.isSubset(of: classes)
    }

    public static func looksLikeStopButton(_ candidate: StopButtonCandidate) -> Bool {
        guard !candidate.button.hasName else { return false }
        let classes = Set(candidate.button.classes)
        let inTranscriptPill = stopButtonClasses.isSubset(of: classes)
            && candidate.siblingClasses.contains(transcriptPillClass)
        let inIndicator = indicatorStopClasses.isSubset(of: classes)
            && indicatorClasses.isSubset(of: candidate.siblingClasses)
        return inTranscriptPill || inIndicator
    }

    /// Returns the index of the button to press, or nil when there is no single unambiguous match.
    /// Pressing nothing is always safer than pressing the wrong button.
    public static func pick(_ candidates: [StopButtonCandidate]) -> Int? {
        let labeled = candidates.indices.filter { hasStopLabel(candidates[$0].button) }
        if labeled.count == 1 { return labeled[0] }
        let structural = candidates.indices.filter { looksLikeStopButton(candidates[$0]) }
        return structural.count == 1 ? structural[0] : nil
    }
}
