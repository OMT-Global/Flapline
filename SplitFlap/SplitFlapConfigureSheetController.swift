import AppKit
import UniformTypeIdentifiers

final class SplitFlapConfigureSheetController: NSObject, NSWindowDelegate, NSTextViewDelegate, NSTextFieldDelegate {
    private var profiles: DisplayProfiles
    private var selectedID: String?
    private let screenPopup = NSPopUpButton()
    private let useDefault = NSButton(checkboxWithTitle: "Use default", target: nil, action: nil)
    private let tabs = NSTabView()
    private let preview = NSView()
    private var previewGrid: CharacterGrid?
    private let problem = NSTextField(labelWithString: "")
    private let use24Hour = NSButton(checkboxWithTitle: "24-hour clock", target: nil, action: nil)
    private let showSeconds = NSButton(checkboxWithTitle: "Seconds", target: nil, action: nil)
    private let leadingZero = NSButton(checkboxWithTitle: "Leading zero", target: nil, action: nil)
    private let reduceMotion = NSButton(checkboxWithTitle: "Reduce motion", target: nil, action: nil)
    private let dateStyle = NSPopUpButton()
    private let zones = NSTextField()
    private let foreground = NSColorWell()
    private let background = NSColorWell()

    private var configuration: SplitFlapConfiguration
    private let onSave: (DisplayProfiles) -> Void

    let window: NSWindow
    var onClose: (() -> Void)?

    private let modePopup = NSPopUpButton()
    private let messageSourcePopup = NSPopUpButton()
    private let fileLabel = NSTextField(labelWithString: "No file selected")
    private let coordinates = NSTextField()
    private let sounds = NSButton(checkboxWithTitle: "Play a click when a wave begins", target: nil, action: nil)
    private let volume = NSSlider(value: 0.25, minValue: 0, maxValue: 1, target: nil, action: nil)
    private let volumeLabel = NSTextField(labelWithString: "")
    private let messageTextView = NSTextView()
    private let customURLField = NSTextField()
    private let feedStatus = NSTextField(labelWithString: "")
    private let refreshSlider = NSSlider(value: 15, minValue: 1, maxValue: 1440, target: nil, action: nil)
    private let refreshValueLabel = NSTextField(labelWithString: "")
    private let orderPopup = NSPopUpButton()
    private let holdSlider = NSSlider(value: 4, minValue: 0, maxValue: 30, target: nil, action: nil)
    private let holdValueLabel = NSTextField(labelWithString: "")
    private let waveSlider = NSSlider(value: 8, minValue: 2, maxValue: 60, target: nil, action: nil)
    private let waveValueLabel = NSTextField(labelWithString: "")
    private let randomAlphabetPopup = NSPopUpButton()
    private let idleShuffleButton = NSButton(checkboxWithTitle: "Shuffle idle panels between waves", target: nil, action: nil)
    private let idleDensitySlider = NSSlider(value: 0.04, minValue: 0, maxValue: 0.2, target: nil, action: nil)
    private let idleDensityValueLabel = NSTextField(labelWithString: "")
    private let rowsSlider = NSSlider(value: 9, minValue: 4, maxValue: 24, target: nil, action: nil)
    private let rowsValueLabel = NSTextField(labelWithString: "")
    private let themePopup = NSPopUpButton()

    init(profiles: DisplayProfiles, onSave: @escaping (DisplayProfiles) -> Void) {
        self.profiles = profiles
        self.configuration = profiles.standard
        self.onSave = onSave
        self.window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 610, height: 670),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        super.init()
        buildWindow()
        loadConfiguration()
    }

    func showFeedStatus(_ message: String) {
        feedStatus.stringValue = message
        feedStatus.isHidden = message.isEmpty
    }

    private func buildWindow() {
        window.title = "Flapline Options"
        window.isReleasedWhenClosed = false
        window.delegate = self

        let contentView = NSView()
        contentView.translatesAutoresizingMaskIntoConstraints = false
        window.contentView = contentView

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 9
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        modePopup.addItems(withTitles: SplitFlapDisplayMode.allCases.map(\.title))
        messageSourcePopup.addItems(withTitles: SplitFlapMessageSource.allCases.map(\.title))
        orderPopup.addItems(withTitles: SplitFlapMessageOrder.allCases.map(\.title))
        randomAlphabetPopup.addItems(withTitles: SplitFlapRandomAlphabet.allCases.map(\.title))
        themePopup.addItems(withTitles: SplitFlapTheme.allCases.map(\.title))

        messageTextView.minSize = NSSize(width: 0, height: 120)
        messageTextView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        messageTextView.isVerticallyResizable = true
        messageTextView.isHorizontallyResizable = false
        messageTextView.autoresizingMask = [.width]
        messageTextView.textContainer?.containerSize = NSSize(width: 500, height: CGFloat.greatestFiniteMagnitude)
        messageTextView.textContainer?.widthTracksTextView = true
        messageTextView.font = .systemFont(ofSize: 13)
        messageTextView.frame = NSRect(x: 0, y: 0, width: 500, height: 120)
        customURLField.placeholderString = "https://example.com/flapline.json"
        customURLField.translatesAutoresizingMaskIntoConstraints = false
        customURLField.widthAnchor.constraint(equalToConstant: 360).isActive = true

        let scrollView = NSScrollView()
        scrollView.borderType = .bezelBorder
        scrollView.hasVerticalScroller = true
        scrollView.documentView = messageTextView
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.heightAnchor.constraint(equalToConstant: 130).isActive = true
        scrollView.widthAnchor.constraint(equalToConstant: 500).isActive = true

        [refreshSlider, holdSlider, waveSlider, idleDensitySlider, rowsSlider, volume].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            $0.target = self
            $0.action = #selector(sliderChanged(_:))
            $0.widthAnchor.constraint(equalToConstant: 300).isActive = true
        }

        screenPopup.addItem(withTitle: "Default for all displays")
        for (index, screen) in NSScreen.screens.enumerated() {
            guard let id = screen.layoutIdentifier else { continue }
            screenPopup.addItem(withTitle: "\(index + 1). \(screen.localizedName)")
            screenPopup.lastItem?.representedObject = id
        }
        screenPopup.target = self
        screenPopup.action = #selector(changeScreen)
        screenPopup.widthAnchor.constraint(equalToConstant: 270).isActive = true
        useDefault.target = self
        useDefault.action = #selector(toggleDefault)
        stack.addArrangedSubview(row(label: "Layout for", control: NSStackView(views: [screenPopup, useDefault])))
        preview.wantsLayer = true
        preview.widthAnchor.constraint(equalToConstant: 560).isActive = true
        preview.heightAnchor.constraint(equalToConstant: 154).isActive = true
        stack.addArrangedSubview(preview)
        stack.addArrangedSubview(row(label: "Display", control: modePopup))

        feedStatus.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        feedStatus.isHidden = true
        feedStatus.lineBreakMode = .byTruncatingTail
        feedStatus.widthAnchor.constraint(equalToConstant: 510).isActive = true
        dateStyle.addItems(withTitles: ["Automatic", "Date", "Weekday", "Weekday and date"])
        zones.widthAnchor.constraint(equalToConstant: 370).isActive = true
        zones.delegate = self
        messageTextView.delegate = self
        messageTextView.isRichText = false
        customURLField.delegate = self
        coordinates.delegate = self
        coordinates.placeholderString = "Latitude, longitude"
        coordinates.widthAnchor.constraint(equalToConstant: 360).isActive = true
        fileLabel.lineBreakMode = .byTruncatingMiddle
        fileLabel.widthAnchor.constraint(equalToConstant: 240).isActive = true
        for control in [modePopup, messageSourcePopup, orderPopup, randomAlphabetPopup, themePopup,
                        idleShuffleButton, use24Hour, showSeconds, leadingZero, reduceMotion, dateStyle,
                        foreground, background, sounds] as [NSControl] {
            control.target = self
            control.action = #selector(refreshPreview)
        }

        tab("Messages", controls: [
            labeledBlock(label: "Manual messages and fallback (one per line)", control: scrollView),
            row(label: "Message order", control: orderPopup),
            NSTextField(labelWithString: "Optional prefix for weekdays and local time (Monday = 1)."),
            NSTextField(labelWithString: "[12345 09:00-17:00] Good morning"),
            NSTextField(labelWithString: "Choose a file, online feed or weather in Sources.")
        ])
        tab("Sources", controls: [
            row(label: "Message source", control: messageSourcePopup),
            row(label: "Local file", control: NSStackView(views: [
                NSButton(title: "Choose…", target: self, action: #selector(chooseFile)), fileLabel
            ])),
            row(label: "Weather", control: coordinates),
            NSTextField(labelWithString: "Weather sends coordinates (2 decimal places) and IP to Open-Meteo."),
            NSTextField(labelWithString: "Non-commercial use only. Full screen only. At least 30 min between requests."),
            row(label: "Custom URL", control: customURLField),
            sliderRow(label: "Refresh", slider: refreshSlider, valueLabel: refreshValueLabel),
            feedStatus
        ])
        tab("Clock & Date", controls: [
            row(label: "Time", control: NSStackView(views: [use24Hour, showSeconds, leadingZero])),
            row(label: "Calendar", control: dateStyle),
            row(label: "World clocks", control: zones),
            NSTextField(labelWithString: "Enter up to eight time zones separated by commas."),
            NSTextField(labelWithString: "For example, America/Chicago, Europe/Paris, Asia/Tokyo.")
        ])
        tab("Appearance", controls: [
            sliderRow(label: "Board rows", slider: rowsSlider, valueLabel: rowsValueLabel),
            row(label: "Theme", control: themePopup),
            row(label: "Custom colors", control: NSStackView(views: [
                NSTextField(labelWithString: "Text"), foreground,
                NSTextField(labelWithString: "Background"), background
            ])),
            row(label: "Random alphabet", control: randomAlphabetPopup),
            reduceMotion,
            NSTextField(labelWithString: "The macOS Reduce motion setting always takes precedence.")
        ])
        tab("Timing", controls: [
            sliderRow(label: "Message hold", slider: holdSlider, valueLabel: holdValueLabel),
            sliderRow(label: "Idle interval", slider: waveSlider, valueLabel: waveValueLabel),
            idleShuffleButton,
            sliderRow(label: "Idle density", slider: idleDensitySlider, valueLabel: idleDensityValueLabel),
            sounds,
            sliderRow(label: "Click volume", slider: volume, valueLabel: volumeLabel)
        ])
        tabs.widthAnchor.constraint(equalToConstant: 560).isActive = true
        tabs.heightAnchor.constraint(greaterThanOrEqualToConstant: 340).isActive = true
        stack.addArrangedSubview(tabs)
        problem.textColor = .systemRed
        problem.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        stack.addArrangedSubview(problem)

        let buttons = NSStackView()
        buttons.orientation = .horizontal
        buttons.alignment = .centerY
        buttons.spacing = 10
        buttons.translatesAutoresizingMaskIntoConstraints = false

        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancel(_:)))
        let save = NSButton(title: "Save", target: self, action: #selector(save(_:)))
        save.keyEquivalent = "\r"
        cancel.keyEquivalent = "\u{1b}"
        buttons.addArrangedSubview(NSButton(title: "Import…", target: self, action: #selector(importLayout)))
        buttons.addArrangedSubview(NSButton(title: "Export…", target: self, action: #selector(exportLayout)))
        buttons.addArrangedSubview(spacer)
        buttons.addArrangedSubview(cancel)
        buttons.addArrangedSubview(save)
        buttons.widthAnchor.constraint(equalToConstant: 560).isActive = true
        stack.addArrangedSubview(buttons)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 24),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -18)
        ])
    }

    private func tab(_ title: String, controls: [NSView]) {
        let item = NSTabViewItem(identifier: title)
        item.label = title
        let content = NSView()
        let form = NSStackView(views: controls)
        form.orientation = .vertical
        form.alignment = .leading
        form.spacing = 9
        form.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(form)
        NSLayoutConstraint.activate([
            form.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            form.topAnchor.constraint(equalTo: content.topAnchor, constant: 12)
        ])
        item.view = content
        tabs.addTabViewItem(item)
    }

    @objc private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText, .json]
        panel.beginSheetModal(for: window) { [weak self] result in
            guard let self, result == .OK, let url = panel.url else { return }
            var source = self.configuration.sources ?? BoardSources()
            source.filePath = url.path
            self.configuration.sources = source
            self.fileLabel.stringValue = url.lastPathComponent
            self.messageSourcePopup.selectItem(withTitle: SplitFlapMessageSource.localFile.title)
            self.refreshPreview()
        }
    }

    private func loadConfiguration() {
        let source = configuration.sources ?? BoardSources()
        fileLabel.stringValue = source.filePath.isEmpty ? "No file selected" : URL(fileURLWithPath: source.filePath).lastPathComponent
        coordinates.stringValue = source.coordinates
        sounds.state = source.clickEnabled ? .on : .off
        volume.doubleValue = source.volume
        useDefault.isHidden = selectedID == nil
        use24Hour.state = configuration.layout.use24Hour ? .on : .off
        showSeconds.state = configuration.layout.showSeconds ? .on : .off
        leadingZero.state = configuration.layout.leadingZero ? .on : .off
        reduceMotion.state = configuration.layout.reducedMotion ? .on : .off
        dateStyle.selectItem(at: DateStyle.allCases.firstIndex { $0 == configuration.layout.dateStyle }.map { $0 + 1 } ?? 0)
        zones.stringValue = configuration.layout.zones.joined(separator: ", ")
        foreground.color = BoardLayout.color(configuration.layout.foreground) ?? .yellow
        background.color = BoardLayout.color(configuration.layout.background) ?? .black
        modePopup.selectItem(at: SplitFlapDisplayMode.allCases.firstIndex(of: configuration.displayMode) ?? 0)
        messageSourcePopup.selectItem(at: SplitFlapMessageSource.allCases.firstIndex(of: configuration.messageSource) ?? 0)
        messageTextView.string = configuration.messageText
        customURLField.stringValue = configuration.customMessageURL
        refreshSlider.doubleValue = configuration.contentRefreshSeconds / 60
        orderPopup.selectItem(at: SplitFlapMessageOrder.allCases.firstIndex(of: configuration.messageOrder) ?? 0)
        holdSlider.doubleValue = configuration.messageHoldSeconds
        waveSlider.doubleValue = configuration.waveIntervalSeconds
        randomAlphabetPopup.selectItem(at: SplitFlapRandomAlphabet.allCases.firstIndex(of: configuration.randomAlphabet) ?? 0)
        idleShuffleButton.state = configuration.idleShuffleEnabled ? .on : .off
        idleDensitySlider.doubleValue = configuration.idleDensity
        rowsSlider.integerValue = configuration.targetRows
        themePopup.selectItem(at: SplitFlapTheme.allCases.firstIndex(of: configuration.theme) ?? 0)
        redrawPreview()
        useDefault.state = selectedID.flatMap { profiles.overrides[$0] } == nil ? .on : .off
    }

    private func row(label: String, control: NSView) -> NSView {
        let labelView = NSTextField(labelWithString: label)
        labelView.translatesAutoresizingMaskIntoConstraints = false
        labelView.widthAnchor.constraint(equalToConstant: 120).isActive = true

        let row = NSStackView(views: [labelView, control])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 14
        return row
    }

    private func sliderRow(label: String, slider: NSSlider, valueLabel: NSTextField) -> NSView {
        valueLabel.alignment = .right
        valueLabel.translatesAutoresizingMaskIntoConstraints = false
        valueLabel.widthAnchor.constraint(equalToConstant: 70).isActive = true
        return row(label: label, control: NSStackView(views: [slider, valueLabel]))
    }

    private func labeledBlock(label: String, control: NSView) -> NSView {
        let labelView = NSTextField(labelWithString: label)
        let block = NSStackView(views: [labelView, control])
        block.orientation = .vertical
        block.alignment = .leading
        block.spacing = 6
        return block
    }

    @objc private func sliderChanged(_ sender: NSSlider) {
        refreshPreview()
    }

    private func updateValueLabels() {
        volumeLabel.stringValue = "\(Int((volume.doubleValue * 100).rounded()))%"
        volume.isEnabled = sounds.state == .on
        refreshValueLabel.stringValue = "\(Int(refreshSlider.doubleValue.rounded())) min"
        holdValueLabel.stringValue = "\(Int(holdSlider.doubleValue.rounded())) sec"
        waveValueLabel.stringValue = "\(Int(waveSlider.doubleValue.rounded())) sec"
        idleDensityValueLabel.stringValue = "\(Int((idleDensitySlider.doubleValue * 100).rounded()))%"
        rowsValueLabel.stringValue = "\(rowsSlider.integerValue)"
    }

    private func readConfiguration() -> SplitFlapConfiguration {
        var configuration = configuration
        var source = configuration.sources ?? BoardSources()
        source.coordinates = coordinates.stringValue
        source.clickEnabled = sounds.state == .on
        source.volume = volume.doubleValue
        configuration.sources = source
        configuration.layout.use24Hour = use24Hour.state == .on
        configuration.layout.showSeconds = showSeconds.state == .on
        configuration.layout.leadingZero = leadingZero.state == .on
        configuration.layout.reducedMotion = reduceMotion.state == .on
        configuration.layout.dateStyle = DateStyle.allCases[safe: dateStyle.indexOfSelectedItem - 1]
        configuration.layout.foreground = BoardLayout.hex(foreground.color)
        configuration.layout.background = BoardLayout.hex(background.color)
        configuration.layout.zones = zones.stringValue.components(separatedBy: ",").map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        configuration.displayMode = SplitFlapDisplayMode.allCases[safe: modePopup.indexOfSelectedItem] ?? .messages
        configuration.messageSource = SplitFlapMessageSource.allCases[safe: messageSourcePopup.indexOfSelectedItem] ?? .manual
        configuration.messageText = messageTextView.string
        configuration.customMessageURL = customURLField.stringValue
        configuration.contentRefreshSeconds = refreshSlider.doubleValue.rounded() * 60
        configuration.messageOrder = SplitFlapMessageOrder.allCases[safe: orderPopup.indexOfSelectedItem] ?? .sequential
        configuration.messageHoldSeconds = holdSlider.doubleValue.rounded()
        configuration.waveIntervalSeconds = waveSlider.doubleValue.rounded()
        configuration.randomAlphabet = SplitFlapRandomAlphabet.allCases[safe: randomAlphabetPopup.indexOfSelectedItem] ?? .classic
        configuration.idleShuffleEnabled = idleShuffleButton.state == .on
        configuration.idleDensity = idleDensitySlider.doubleValue
        configuration.targetRows = rowsSlider.integerValue
        configuration.theme = SplitFlapTheme.allCases[safe: themePopup.indexOfSelectedItem] ?? .classic

        return configuration
    }

    func textDidChange(_ notification: Notification) { refreshPreview() }
    func controlTextDidChange(_ notification: Notification) { refreshPreview() }

    @objc private func refreshPreview() {
        if selectedID != nil { useDefault.state = .off }
        redrawPreview()
    }

    private func redrawPreview() {
        problem.stringValue = ""
        updateValueLabels()
        let draft = readConfiguration()
        foreground.isEnabled = draft.theme == .custom
        background.isEnabled = draft.theme == .custom
        // Use the actual grid at full density, scaled down without ever starting a feed or clock.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let size = CGRect(x: 0, y: 0, width: 822, height: 462)
        preview.layer?.backgroundColor = draft.palette.screenBg
        if previewGrid == nil {
            previewGrid = CharacterGrid(bounds: size, isPreview: false, scale: 1, configuration: draft)
            if let grid = previewGrid {
                grid.containerLayer.anchorPoint = .zero
                preview.layer?.addSublayer(grid.containerLayer)
            }
        }
        guard let grid = previewGrid else { return }
        grid.containerLayer.setAffineTransform(.identity)
        grid.rebuild(bounds: size, isPreview: false, scale: 1, configuration: draft)
        grid.containerLayer.position = CGPoint(x: 143, y: 0)
        grid.containerLayer.setAffineTransform(CGAffineTransform(scaleX: 1/3, y: 1/3))
        let clock = DisplayClock(grid: grid, configuration: draft, isPreview: false)
        clock.showImmediateFrame()
    }

    private func validDraft() -> SplitFlapConfiguration? {
        let draft = readConfiguration()
        if draft.displayMode == .messages && draft.messageSource == .weather,
           WeatherBoard.url(for: draft.sources?.coordinates ?? "") == nil {
            problem.stringValue = "In Sources, enter a latitude and longitude separated by a comma."
            return nil
        }
        if draft.displayMode == .messages && draft.messageSource == .localFile,
           draft.sources?.filePath.isEmpty != false {
            problem.stringValue = "Select a local text or JSON file in Sources."
            return nil
        }
        if draft.displayMode == .world && !BoardLayout.validZones(draft.layout.zones) {
            problem.stringValue = "Choose one to eight valid time zones in Clock & Date."
            return nil
        }
        if draft.displayMode == .messages, draft.messageSource == .customURL,
           SplitFlapMessageFeedLoader.feedURL(for: draft) == nil {
            problem.stringValue = SplitFlapMessageFeedLoader.FeedError.invalidURL.advice
            return nil
        }
        return draft
    }

    private func stageDraft() -> Bool {
        guard let draft = validDraft() else { return false }
        if let id = selectedID {
            profiles.overrides[id] = useDefault.state == .on ? nil : draft
        } else {
            profiles.standard = draft
        }
        return true
    }

    @objc private func changeScreen() {
        guard stageDraft() else {
            screenPopup.selectItem(at: screenPopup.itemArray.firstIndex {
                ($0.representedObject as? String) == selectedID
            } ?? 0)
            return
        }
        selectedID = screenPopup.selectedItem?.representedObject as? String
        configuration = profiles.resolved(for: selectedID)
        loadConfiguration()
    }

    @objc private func toggleDefault() {
        guard let id = selectedID, useDefault.state == .on else { return }
        profiles.overrides[id] = nil
        configuration = profiles.standard
        loadConfiguration()
    }

    @objc private func importLayout() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.beginSheetModal(for: window) { [weak self] result in
            guard let self, result == .OK, let url = panel.url else { return }
            do {
                let file = try FileHandle(forReadingFrom: url)
                defer { try? file.close() }
                let bytes = try file.read(upToCount: PortableLayout.byteLimit + 1) ?? Data()
                self.configuration = try PortableLayout.decode(bytes)
                self.loadConfiguration()
                self.useDefault.state = .off
            } catch {
                self.problem.stringValue = "Choose a valid Flapline v1 JSON layout under 1 MB."
            }
        }
    }

    @objc private func exportLayout() {
        guard let draft = validDraft() else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Flapline.json"
        panel.message = "Shares layout settings and typed messages. Excludes feeds and display IDs."
        panel.beginSheetModal(for: window) { [weak self] result in
            guard result == .OK, let url = panel.url else { return }
            do { try PortableLayout(draft).encoded().write(to: url, options: .atomic) }
            catch { self?.problem.stringValue = "Could not export. Check file access and message size (64 KiB)." }
        }
    }

    @objc private func save(_ sender: Any?) {
        guard stageDraft() else { return }
        onSave(profiles)
        closeSheet()
    }

    @objc private func cancel(_ sender: Any?) {
        closeSheet()
    }

    private func closeSheet() {
        if let sheetParent = window.sheetParent {
            sheetParent.endSheet(window)
        }
        window.close()
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
        onClose = nil
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        guard indices.contains(index) else { return nil }
        return self[index]
    }
}
