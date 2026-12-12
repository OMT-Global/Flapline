import AppKit

@main
private enum ProgramValidationTests {
    @MainActor
    static func main() {
        var draft = SplitFlapConfiguration(displayMode: .playlist)
        draft.program = BoardProgram()

        // Check every slot, including sources after the first one.
        draft.program?.playlist = "clock 30\nweather 10\nrss 15\nworld 10"
        draft.program?.rssURL = "https://example.org/news"
        draft.sources = BoardSources(coordinates: "91, 10")
        precondition(SplitFlapConfigureSheetController.validationProblem(draft) != nil)
        draft.sources?.coordinates = "41.8, -87.6"
        draft.program?.rssURL = "http://example.org/news"
        precondition(SplitFlapConfigureSheetController.validationProblem(draft) != nil)
        draft.program?.rssURL = "https://example.org/news"
        precondition(SplitFlapConfigureSheetController.validationProblem(draft) == nil)
        draft.layout.zones = ["Invalid/Place"]
        precondition(SplitFlapConfigureSheetController.validationProblem(draft) != nil)

        // The selected source applies to messages only. Unused settings must
        // not prevent a user from switching to an offline display.
        draft.sources = nil
        draft.program?.rssURL = ""
        for source in [SplitFlapMessageSource.weather, .rss, .localFile, .customURL] {
            draft.messageSource = source
            draft.program?.playlist = "clock 30"
            precondition(SplitFlapConfigureSheetController.validationProblem(draft) == nil)
            draft.program?.playlist = "clock 30\nmessages 10"
            precondition(SplitFlapConfigureSheetController.validationProblem(draft) != nil)
            draft.displayMode = .messages
            precondition(SplitFlapConfigureSheetController.validationProblem(draft) != nil)
            draft.displayMode = .playlist
        }

        draft.program?.playlist = "countdown 5\ndepartures 10"
        draft.program?.eventTime = "2027-02-29 09:00"
        precondition(SplitFlapConfigureSheetController.validationProblem(draft) != nil)
        draft.program?.eventTime = "2028-02-29 09:00"
        precondition(SplitFlapConfigureSheetController.validationProblem(draft) == nil)
        draft.program?.departures = "07:00|Lisbon"
        precondition(SplitFlapConfigureSheetController.validationProblem(draft) != nil)

        draft.displayMode = .holiday
        draft.program?.nightEnabled = true
        draft.program?.nightEnd = "22:00"
        precondition(SplitFlapConfigureSheetController.validationProblem(draft) != nil)
        draft.program?.nightEnd = "07:00"
        precondition(SplitFlapConfigureSheetController.validationProblem(draft) == nil)
    }
}
