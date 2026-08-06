import AppKit

final class VoiceViewController: BaseSectionViewController {
  override var sectionTitle: String { "Voice" }
  override var sectionSubtitle: String? {
    "Voice Mode is coming soon. These controls preview Cove's future voice experience."
  }

  override func buildContent() {
    let modeCard = SettingsCard(title: "Voice Mode")
    modeCard.addRow(SettingsRow(
      title: "Enable Voice Mode",
      subtitle: "Use voice as an optional way to interact with Cove.",
      accessory: ComingSoonVoiceControl.toggle()
    ))
    modeCard.addDivider()
    modeCard.addRow(SettingsRow(
      title: "Push-to-Talk",
      subtitle: "Hold a shortcut while speaking to Cove.",
      accessory: ComingSoonVoiceControl.toggle()
    ))
    modeCard.addDivider()
    modeCard.addRow(SettingsRow(
      title: "Wake Word (Coming Soon)",
      subtitle: "Start a voice request hands-free with a wake phrase.",
      accessory: ComingSoonVoiceControl.toggle()
    ))
    addCard(modeCard)

    let voiceCard = SettingsCard(title: "Voice & Responses")
    voiceCard.addRow(SettingsRow(
      title: "Voice Selection",
      subtitle: "Choose the voice Cove will use for spoken responses.",
      accessory: ComingSoonVoiceControl.popup(
        items: ["Cove Voice", "macOS System Voice"]
      )
    ))
    voiceCard.addDivider()
    voiceCard.addRow(SettingsRow(
      title: "Speak Responses",
      subtitle: "Read conversational responses aloud.",
      accessory: ComingSoonVoiceControl.toggle()
    ))
    voiceCard.addDivider()
    voiceCard.addRow(SettingsRow(
      title: "Confirmation Sounds",
      subtitle: "Play subtle sounds when listening starts or an action completes.",
      accessory: ComingSoonVoiceControl.toggle(isOn: true)
    ))
    addCard(voiceCard)

    let devicesCard = SettingsCard(title: "Audio Devices")
    devicesCard.addRow(SettingsRow(
      title: "Microphone",
      subtitle: "Select the input device Cove will listen to.",
      accessory: ComingSoonVoiceControl.popup(items: ["Default Microphone"])
    ))
    devicesCard.addDivider()
    devicesCard.addRow(SettingsRow(
      title: "Speaker",
      subtitle: "Select the output device for Cove's voice.",
      accessory: ComingSoonVoiceControl.popup(items: ["Default Speaker"])
    ))
    addCard(devicesCard)

    let languageCard = SettingsCard(title: "Language")
    languageCard.addRow(SettingsRow(
      title: "Language",
      subtitle: "Choose the language Cove will listen and respond in.",
      accessory: ComingSoonVoiceControl.popup(
        items: ["System Language", "English (US)"]
      )
    ))
    addCard(languageCard)
  }
}

private enum ComingSoonVoiceControl {
  static func toggle(isOn: Bool = false) -> NSView {
    let toggle = NSSwitch()
    toggle.state = isOn ? .on : .off
    return wrap(toggle)
  }

  static func popup(items: [String]) -> NSView {
    let popup = NSPopUpButton(frame: .zero, pullsDown: false)
    popup.addItems(withTitles: items)
    popup.widthAnchor.constraint(equalToConstant: 176).isActive = true
    return wrap(popup)
  }

  private static func wrap(_ control: NSControl) -> NSView {
    control.isEnabled = false
    control.alphaValue = 0.5
    control.translatesAutoresizingMaskIntoConstraints = false

    let badge = SettingsBadge("COMING SOON")
    let stack = NSStackView(views: [control, badge])
    stack.translatesAutoresizingMaskIntoConstraints = false
    stack.orientation = .horizontal
    stack.alignment = .centerY
    stack.spacing = 8

    badge.widthAnchor.constraint(equalToConstant: 94).isActive = true
    return stack
  }
}
