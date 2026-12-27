import AppKit

final class AIViewController: BaseSectionViewController, NSTextFieldDelegate {
  private var cloudPermissions: [AIProvider: NSSwitch] = [:]
  private let modelPopup = NSPopUpButton(frame: .zero, pullsDown: false)
  private let apiKeyField = NSSecureTextField()
  private let testConnectionButton = PillButton(title: "Test Connection", style: .tinted)
  private(set) var isTestingConnection = false
  // Injectable presentation seam for deterministic lifecycle checks; production uses NSAlert.
  var connectionAlertPresenter: ((String, String, NSAlert.Style) -> Void)?
  private var connectionTestID: UUID?
  private var connectionTestTask: Task<Void, Never>?

  override func viewWillDisappear() {
    super.viewWillDisappear()
    connectionTestID = nil
    connectionTestTask?.cancel()
    connectionTestTask = nil
    isTestingConnection = false
    testConnectionButton.title = "Test Connection"
    updateTestConnectionButton()
  }

  override var sectionTitle: String { "AI" }
  override var sectionSubtitle: String? {
    "Prepare Cove's reasoning layer for cloud or local providers."
  }

  override func buildContent() {
    let providerCard = SettingsCard(title: "Provider")
    let providerSelector = PillSegmentedControl(
      items: AIProvider.allCases.map(\.displayName),
      selectedIndex: selectedProviderIndex
    )
    providerSelector.onChange = { [weak self] index in
      let providers = AIProvider.allCases
      guard providers.indices.contains(index) else { return }
      self?.saveAPIKey(for: SettingsStore.shared.aiProvider)
      SettingsStore.shared.aiProvider = providers[index]
      self?.updateConfigurationControls()
    }
    providerCard.addRow(providerSelector)
    providerCard.addRow(SettingsRow(
      title: "Active Provider",
      subtitle: "Selection and provider configuration are saved locally.",
      accessory: SettingsBadge("FOUNDATION", tone: .accent)
    ))
    addCard(providerCard)

    let configurationCard = SettingsCard(title: "Configuration")
    configureModelPopup()
    configurationCard.addRow(SettingsRow(
      title: "Model",
      subtitle: "Choose the model used by the selected provider.",
      accessory: modelPopup
    ))
    configurationCard.addDivider()
    configureAPIKeyField()
    configurationCard.addRow(SettingsRow(
      title: "API Key",
      subtitle: "Credentials will be stored securely in the macOS Keychain.",
      accessory: apiKeyField
    ))
    configurationCard.addDivider()
    configureTestConnectionButton()
    configurationCard.addRow(SettingsRow(
      title: "Connection",
      subtitle: "Verify the saved API key and selected provider model.",
      accessory: testConnectionButton
    ))
    addCard(configurationCard)
    updateConfigurationControls()

    let privacyCard = SettingsCard(title: "Cloud privacy")
    for provider in AIProvider.cloudProviders {
      let control = NSSwitch()
      control.state = SettingsStore.shared.authorizedCloudProviders.contains(provider) ? .on : .off
      control.target = self
      control.action = #selector(cloudPermissionChanged(_:))
      cloudPermissions[provider] = control
      privacyCard.addRow(SettingsRow(title: "Allow \(provider.displayName)",
        subtitle: "Permit new requests and eligible context to this provider. Local-only history stays local.", accessory: control))
    }
    addCard(privacyCard)

    let runtimeCard = SettingsCard(title: "Future Runtime")
    runtimeCard.addRow(SettingsRow(
      title: "Agent Mode",
      subtitle: "Allow long-running goals with visible status, scope, and interruption controls.",
      accessory: SettingsControlFactory.placeholderSwitch()
    ))
    runtimeCard.addDivider()
    runtimeCard.addRow(SettingsRow(
      title: "Memory",
      subtitle: "Let the selected provider use approved local memories as context.",
      accessory: SettingsControlFactory.placeholderSwitch()
    ))
    addCard(runtimeCard)
  }

  @objc private func cloudPermissionChanged(_ sender: NSSwitch) {
    guard let provider = cloudPermissions.first(where: { $0.value === sender })?.key else { return }
    var allowed = SettingsStore.shared.authorizedCloudProviders
    if sender.state == .on { allowed.insert(provider) } else { allowed.remove(provider) }
    SettingsStore.shared.authorizedCloudProviders = allowed
  }

  func controlTextDidEndEditing(_ notification: Notification) {
    guard notification.object as? NSSecureTextField === apiKeyField else { return }
    saveAPIKey(for: SettingsStore.shared.aiProvider)
  }

  func controlTextDidChange(_ notification: Notification) {
    guard notification.object as? NSSecureTextField === apiKeyField else { return }
    updateTestConnectionButton()
  }

  private func configureModelPopup() {
    modelPopup.target = self
    modelPopup.action = #selector(modelChanged)
    modelPopup.widthAnchor.constraint(equalToConstant: 190).isActive = true
  }

  private func configureAPIKeyField() {
    apiKeyField.placeholderString = "Enter API key"
    apiKeyField.delegate = self
    apiKeyField.widthAnchor.constraint(equalToConstant: 210).isActive = true
    apiKeyField.heightAnchor.constraint(equalToConstant: 28).isActive = true
  }

  private func configureTestConnectionButton() {
    testConnectionButton.target = self
    testConnectionButton.action = #selector(testConnection)
  }

  private func updateConfigurationControls() {
    let provider = SettingsStore.shared.aiProvider
    let models = models(for: provider)
    modelPopup.removeAllItems()
    modelPopup.addItems(withTitles: models.map(\.displayName))
    let selectedModel = selectedModelRawValue(for: provider)
    modelPopup.selectItem(at: models.firstIndex { $0.rawValue == selectedModel } ?? 0)
    apiKeyField.stringValue = apiKey(for: provider) ?? ""
    apiKeyField.isEnabled = provider != .coveLocal
    apiKeyField.placeholderString = provider == .coveLocal
      ? "Not required"
      : "Enter API key"
    updateTestConnectionButton()
  }

  private func saveAPIKey(for provider: AIProvider) {
    switch provider {
    case .coveLocal: break
    case .openAI: SettingsStore.shared.openAIAPIKey = apiKeyField.stringValue
    case .claude: SettingsStore.shared.claudeAPIKey = apiKeyField.stringValue
    case .gemini: SettingsStore.shared.geminiAPIKey = apiKeyField.stringValue
    case .ollama: SettingsStore.shared.ollamaAPIKey = apiKeyField.stringValue
    }
  }

  @objc private func modelChanged() {
    let provider = SettingsStore.shared.aiProvider
    let models = models(for: provider)
    guard models.indices.contains(modelPopup.indexOfSelectedItem) else { return }
    let rawValue = models[modelPopup.indexOfSelectedItem].rawValue
    switch provider {
    case .coveLocal:
      break
    case .openAI:
      if let model = OpenAIModel(rawValue: rawValue) { SettingsStore.shared.openAIModel = model }
    case .claude:
      if let model = ClaudeModel(rawValue: rawValue) { SettingsStore.shared.claudeModel = model }
    case .gemini:
      if let model = GeminiModel(rawValue: rawValue) { SettingsStore.shared.geminiModel = model }
    case .ollama:
      if let model = OllamaModel(rawValue: rawValue) { SettingsStore.shared.ollamaModel = model }
    }
  }

  @objc private func testConnection() {
    guard !isTestingConnection else { return }
    let provider = SettingsStore.shared.aiProvider
    saveAPIKey(for: provider)

    if provider == .gemini, let credentialFailure = geminiCredentialFailure() {
      print("[Gemini][Connection Test] \(credentialFailure)")
      showAlert(
        message: "Connection failed.",
        information: credentialFailure,
        style: .warning
      )
      return
    }

    let selectedModel = provider == .gemini
      ? GeminiClient.apiModelIdentifier(for: SettingsStore.shared.geminiModel)
      : selectedModelDisplayName(for: provider)
    if provider == .gemini {
      print(
        "[Gemini][Connection Test] Settings model selection: "
          + SettingsStore.shared.geminiModel.rawValue
      )
    }
    let frozen = FrozenProviderSettings(SettingsStore.shared)
    let service = AIServiceFactory.makeSelectedService(settingsStore: frozen)
    let request = ModelRequest(message: "Reply with OK.",
      preferences: .init(provider: provider, models: frozen.preferences.models, fallbackEnabled: false),
      privacy: .init(cloudProviders: frozen.authorizedCloudProviders), permittedDestinations: [provider],
      deadline: Date().addingTimeInterval(45))
    if provider == .gemini {
      print("[Gemini][Connection Test] Provider service instantiated")
    }

    startConnectionTest(provider: provider, selectedModel: selectedModel, service: service, request: request)
  }

  // The button and tests use the same task ownership and disappearance path.
  @discardableResult
  func startConnectionTest(provider: AIProvider, selectedModel: String, service: any AIService, request: ModelRequest? = nil,
                           runtime: any LocalInferenceRuntime = CoveLocalRuntime.shared) -> Task<Void, Never>? {
    guard !isTestingConnection else { return nil }
    let testID = UUID()
    connectionTestID = testID
    isTestingConnection = true
    testConnectionButton.title = "Testing..."
    updateTestConnectionButton()
    let deadline = request?.deadline ?? Date().addingTimeInterval(45)
    let generate: () async throws -> String = {
      if let request { return try await service.request(request, onPartialResponse: nil) }
      return try await service.request(input: "Reply with OK.")
    }
    connectionTestTask = Task { [weak self] in
      if provider == .coveLocal {
        let report = await LocalConnectionTester(runtime: runtime).run(deadline: deadline) {
          try await ModelRequestDeadline.run(deadline: deadline, provider: provider) {
            try await generate()
          }
        }
        await MainActor.run {
          guard let self, !Task.isCancelled, self.connectionTestID == testID else { return }
          self.connectionTestID = nil
          self.connectionTestTask = nil
          self.isTestingConnection = false
          self.testConnectionButton.title = "Test Connection"
          self.updateTestConnectionButton()
          self.showAlert(message: report.generationSucceeded ? "Connected successfully." : "Connection failed.",
            information: "Provider: Cove Local\nModel: \(selectedModel)\n\n" + report.userMessage,
            style: report.generationSucceeded ? .informational : .warning)
        }
        return
      }
      do {
        let output = try await ModelRequestDeadline.run(deadline: deadline, provider: provider) {
          try await generate()
        }
        guard !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
          throw AIServiceError.provider(provider: provider, kind: .emptyResponse)
        }
        await MainActor.run {
          guard let self, !Task.isCancelled, self.connectionTestID == testID else { return }
          self.connectionTestID = nil
          self.connectionTestTask = nil
          self.isTestingConnection = false
          self.testConnectionButton.title = "Test Connection"
          self.updateTestConnectionButton()
          self.showAlert(
            message: "Connected successfully.",
            information: "Provider: \(provider.displayName)\nModel: \(selectedModel)",
            style: .informational
          )
        }
      } catch {
        await MainActor.run {
          guard let self, !Task.isCancelled, self.connectionTestID == testID else { return }
          self.connectionTestID = nil
          self.connectionTestTask = nil
          self.isTestingConnection = false
          self.testConnectionButton.title = "Test Connection"
          self.updateTestConnectionButton()
          self.showAlert(
            message: "Connection failed.",
            information: self.connectionFailureDescription(
              for: error,
              provider: provider
            ),
            style: .warning
          )
        }
      }
    }
    return connectionTestTask
  }

  private func geminiCredentialFailure() -> String? {
    let enteredKey = apiKeyField.stringValue
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !enteredKey.isEmpty else {
      return "Missing Gemini API key. Enter a key before testing the connection."
    }

    guard let storedKey = SettingsStore.shared.geminiAPIKey?
      .trimmingCharacters(in: .whitespacesAndNewlines),
      !storedKey.isEmpty else {
      return "The Gemini API key could not be loaded from macOS Keychain."
    }
    guard storedKey == enteredKey else {
      return "The Gemini API key loaded from Keychain does not match the value in Settings."
    }

    print("[Gemini][Connection Test] API key loaded from Keychain and matches Settings (value not logged)")
    return nil
  }

  private func connectionFailureDescription(
    for error: Error,
    provider: AIProvider
  ) -> String {
    guard let serviceError = error as? AIServiceError else {
      return "The selected provider could not complete the connection test. Try again."
    }
    guard provider == .gemini else {
      return serviceError.connectionDescription
    }

    if case .provider(.gemini, _, let reason) = serviceError,
       let reason,
       !reason.isEmpty {
      return reason
    }
    return serviceError.connectionDescription
  }

  private func updateTestConnectionButton() {
    let hasAPIKey = !apiKeyField.stringValue
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .isEmpty
    let doesNotRequireKey: Set<AIProvider> = [.coveLocal, .ollama]
    testConnectionButton.isEnabled = (
      doesNotRequireKey.contains(SettingsStore.shared.aiProvider) || hasAPIKey
    ) && !isTestingConnection
  }

  private func models(for provider: AIProvider) -> [(rawValue: String, displayName: String)] {
    switch provider {
    case .coveLocal:
      let model = CoveLocalModelRegistry.appleSystemModel
      return [(model.id, "Automatic (\(model.displayName))")]
    case .openAI:
      return OpenAIModel.allCases.map { ($0.rawValue, $0.displayName) }
    case .claude:
      return ClaudeModel.allCases.map { ($0.rawValue, $0.displayName) }
    case .gemini:
      return GeminiModel.allCases.map { ($0.rawValue, $0.displayName) }
    case .ollama:
      return OllamaModel.allCases.map { ($0.rawValue, $0.displayName) }
    }
  }

  private func selectedModelRawValue(for provider: AIProvider) -> String {
    switch provider {
    case .coveLocal: return CoveLocalModelRegistry.appleSystemModel.id
    case .openAI: return SettingsStore.shared.openAIModel.rawValue
    case .claude: return SettingsStore.shared.claudeModel.rawValue
    case .gemini: return SettingsStore.shared.geminiModel.rawValue
    case .ollama: return SettingsStore.shared.ollamaModel.rawValue
    }
  }

  private func selectedModelDisplayName(for provider: AIProvider) -> String {
    let selectedRawValue = selectedModelRawValue(for: provider)
    return models(for: provider).first { $0.rawValue == selectedRawValue }?.displayName
      ?? selectedRawValue
  }

  private func apiKey(for provider: AIProvider) -> String? {
    switch provider {
    case .coveLocal: return nil
    case .openAI: return SettingsStore.shared.openAIAPIKey
    case .claude: return SettingsStore.shared.claudeAPIKey
    case .gemini: return SettingsStore.shared.geminiAPIKey
    case .ollama: return SettingsStore.shared.ollamaAPIKey
    }
  }

  private func showAlert(message: String, information: String, style: NSAlert.Style) {
    if let connectionAlertPresenter { connectionAlertPresenter(message, information, style); return }
    let alert = NSAlert()
    alert.messageText = message
    alert.informativeText = information
    alert.alertStyle = style
    alert.addButton(withTitle: "OK")

    if let window = view.window {
      alert.beginSheetModal(for: window)
    } else {
      alert.runModal()
    }
  }

  private var selectedProviderIndex: Int {
    AIProvider.allCases.firstIndex(of: SettingsStore.shared.aiProvider) ?? 0
  }
}
