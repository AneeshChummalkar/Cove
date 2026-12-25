import AppKit
import ApplicationServices
import CoreAudio
import CoreWLAN
import IOKit
import IOKit.graphics

struct TaskExecutor {
  private var recordFailure: (ExecutionFailureCategory) -> Void = { _ in }
  private var recordEvidence: (ActionEvidence) -> Void = { _ in }
  private let log: (String) -> Void
  private let openResolver: (String) -> TaskResult
  private let quitResolver: (String) -> TaskResult
  private let fileOperationExecutor: FileOperationExecutor
  private let systemControlResolver: ((SystemControlCommand) -> TaskResult)?
  private let coveLifecycleResolver: (CoveLifecycleAction) async -> TaskResult
  private let macLifecycleResolver: (MacLifecycleAction) async -> TaskResult
  private let calculator: DeterministicCalculator
  private let liveInformationProvider: any LiveInformationProviding
  private let safetyPolicy: ActionSafetyPolicy
  private let clock: () -> UInt64

  init(
    log: @escaping (String) -> Void = { print($0) },
    openResolver: @escaping (String) -> TaskResult = {
      UniversalOpenResolver.live().resolveAndOpen($0)
    },
    quitResolver: @escaping (String) -> TaskResult = {
      ApplicationQuitResolver().resolveAndQuit($0)
    },
    fileOperationExecutor: FileOperationExecutor = FileOperationExecutor(),
    systemControlResolver: ((SystemControlCommand) -> TaskResult)? = nil,
    coveLifecycleResolver: @escaping (CoveLifecycleAction) async -> TaskResult = {
      await NativeCoveLifecycleExecutor().execute($0)
    },
    macLifecycleResolver: @escaping (MacLifecycleAction) async -> TaskResult = {
      await NativeMacLifecycleExecutor().execute($0)
    },
    calculator: DeterministicCalculator = DeterministicCalculator(),
    liveInformationProvider: any LiveInformationProviding = DefaultLiveInformationProvider(),
    safetyPolicy: ActionSafetyPolicy = ActionSafetyPolicy(),
    clock: @escaping () -> UInt64 = { DispatchTime.now().uptimeNanoseconds }
  ) {
    self.log = log
    self.openResolver = openResolver
    self.quitResolver = quitResolver
    self.fileOperationExecutor = fileOperationExecutor
    self.systemControlResolver = systemControlResolver
    self.coveLifecycleResolver = coveLifecycleResolver
    self.macLifecycleResolver = macLifecycleResolver
    self.calculator = calculator
    self.liveInformationProvider = liveInformationProvider
    self.safetyPolicy = safetyPolicy
    self.clock = clock
  }

  func executeReport(_ task: TaskType) async -> ActionExecutionReport {
    var evidence: ActionEvidence?
    var failure: ExecutionFailureCategory?
    var executor = self
    executor.recordEvidence = { evidence = $0 }
    executor.recordFailure = { failure = $0 }
    let result = await executor.execute(task)
    return .init(result: result, evidence: evidence, failure: failure)
  }

  func executeReport(_ approved: ApprovedAction) async -> ActionExecutionReport {
    var evidence: ActionEvidence?
    var failure: ExecutionFailureCategory?
    var executor = self
    executor.recordEvidence = { evidence = $0 }
    executor.recordFailure = { failure = $0 }
    let result = await executor.execute(approved)
    return .init(result: result, evidence: evidence, failure: failure)
  }

  func execute(_ task: TaskType) async -> TaskResult {
    switch safetyPolicy.evaluate(task) {
    case .deny(let message):
      log("[Diagnostics] capability=macAction tool=\(task.diagnosticToolName) blocked=safetyPolicy")
      return .error(message)
    case .requireConfirmation:
      log("[Diagnostics] capability=macAction tool=\(task.diagnosticToolName) blocked=confirmationRequired")
      return .error("Confirmation is required before this action can run.")
    case .allow:
      return await executeAuthorized(task, confirmed: false)
    }
  }

  func execute(_ approvedAction: ApprovedAction) async -> TaskResult {
    if case .deny(let message) = safetyPolicy.evaluate(approvedAction.task) {
      log("[Diagnostics] capability=macAction tool=\(approvedAction.task.diagnosticToolName) blocked=safetyPolicy")
      return .error(message)
    }
    return await executeAuthorized(approvedAction.task, confirmed: true)
  }

  private func executeAuthorized(_ task: TaskType, confirmed: Bool) async -> TaskResult {
    let startedAt = clock()
    let result = await performAuthorized(task, confirmed: confirmed)
    let elapsed = clock() - startedAt
    let milliseconds = Double(elapsed) / 1_000_000
    log(String(
      format: "[Diagnostics] tool=%@ toolLatencyMs=%.2f totalLatencyMs=%.2f",
      task.diagnosticToolName,
      milliseconds,
      milliseconds
    ))
    return result
  }

  private func performAuthorized(_ task: TaskType, confirmed: Bool) async -> TaskResult {
    switch task {
    case .calculation(let expression):
      switch calculator.calculate(expression) {
      case .success(let result):
        recordEvidence(.calculation(expression: expression, value: result))
        return .status(result)
      case .failure(let error):
        recordFailure(.invalidArguments)
        return .error(error.localizedDescription)
      }
    case .openApp(let appName):
      return openResolver(appName)
    case .quitApp(let appName):
      if appName.trimmingCharacters(in: .whitespacesAndNewlines)
        .caseInsensitiveCompare("Cove") == .orderedSame {
        return await coveLifecycleResolver(.quit)
      }
      return quitResolver(appName)
    case .restartCove:
      return await coveLifecycleResolver(.restart)
    case .restartMac:
      return await macLifecycleResolver(.restart)
    case .shutdownMac:
      return await macLifecycleResolver(.shutdown)
    case .sleepMac:
      return await macLifecycleResolver(.sleep)
    case .logOutMac:
      return await macLifecycleResolver(.logOut)
    case .lockMac:
      return await macLifecycleResolver(.lock)
    case .clarification(let clarification):
      return .conversation(clarification.question)
    case .fileOperation(let operation):
      return fileOperationExecutor.execute(operation, confirmed: confirmed, evidence: recordEvidence, failure: recordFailure)
    case .confirmFileOperation:
      return fileOperationExecutor.confirmPendingOperation()
    case .systemControl(let command):
      return systemControlResolver?(command)
        ?? NativeSystemControlExecutor(recordEvidence: recordEvidence).execute(command)
    case .liveInformation(let request):
      switch await liveInformationProvider.fetch(request) {
      case .success(let result):
        recordEvidence(.information(request: request, result: result))
        return .status(result.responseText)
      case .failure(let error):
        recordFailure(.providerFailure)
        return .error(error.userMessage)
      }
    }
  }

  func executeGrounded(_ task: TaskType) async -> GroundedActionOutcome {
    GroundedActionOutcome(task: task, executorResult: await execute(task))
  }
}

private extension TaskType {
  var diagnosticToolName: String {
    switch self {
    case .calculation: return "calculation"
    case .openApp: return "openApplication"
    case .quitApp: return "quitApplication"
    case .restartCove: return "restartCove"
    case .restartMac: return "restartMac"
    case .shutdownMac: return "shutdownMac"
    case .sleepMac: return "sleepMac"
    case .logOutMac: return "logOutMac"
    case .lockMac: return "lockMac"
    case .clarification: return "clarification"
    case .fileOperation(let operation): return operation.diagnosticToolName
    case .confirmFileOperation: return "confirmFileOperation"
    case .systemControl(let command): return "systemControl.\(command.diagnosticName)"
    case .liveInformation(let request): return "liveInformation.\(request.logDescription)"
    }
  }
}

private extension FileOperation {
  var diagnosticToolName: String {
    switch self {
    case .createFolder: return "createFolder"
    case .createFile: return "createFile"
    case .rename: return "renameItem"
    case .move: return "moveItem"
    case .copy: return "copyItem"
    case .duplicate: return "duplicateItem"
    case .delete: return "deleteItem"
    case .compress: return "compressItem"
    }
  }
}

private extension SystemControlCommand {
  var diagnosticName: String {
    switch self {
    case .brightness: return "brightness"
    case .volume: return "volume"
    case .mute: return "mute"
    case .wifi: return "wifi"
    case .bluetooth: return "bluetooth"
    case .darkMode: return "darkMode"
    case .nightShift: return "nightShift"
    case .focus: return "focus"
    }
  }
}

private struct NativeSystemControlExecutor {
  var recordEvidence: (ActionEvidence) -> Void = { _ in }
  private static var didRequestAccessibility = false

  func execute(_ command: SystemControlCommand) -> TaskResult {
    do {
      let feedback: String
      switch command {
      case .brightness(let adjustment):
        feedback = try setBrightness(adjustment)
      case .volume(let adjustment):
        feedback = try setVolume(adjustment)
      case .mute(let shouldMute):
        try setMuted(shouldMute)
        feedback = shouldMute ? "Muted." : "Unmuted."
      case .wifi(let enabled):
        try setWiFiEnabled(enabled)
        feedback = enabled ? "Wi-Fi enabled." : "Wi-Fi disabled."
      case .bluetooth(let enabled):
        try setControlCenterToggle(
          identifier: "controlcenter-bluetooth",
          enabled: enabled
        )
        feedback = enabled ? "Bluetooth enabled." : "Bluetooth disabled."
      case .darkMode(let enabled):
        try setControlCenterToggle(
          identifier: "display-setting-dark-mode",
          enabled: enabled,
          opening: "controlcenter-display"
        )
        feedback = enabled ? "Dark Mode enabled." : "Dark Mode disabled."
      case .nightShift(let enabled):
        try setControlCenterToggle(
          identifier: "display-setting-night-shift",
          enabled: enabled,
          opening: "controlcenter-display"
        )
        feedback = enabled ? "Night Shift enabled." : "Night Shift disabled."
      case .focus(let enabled):
        try setControlCenterToggle(
          identifier: "focus-mode-activity-com.apple.donotdisturb.mode.default",
          enabled: enabled,
          opening: "controlcenter-focus-modes"
        )
        feedback = enabled ? "Focus enabled." : "Focus disabled."
      }
      return .status(feedback)
    } catch let error as NativeSystemControlError {
      return .error(error.message)
    } catch {
      return .error("The system control couldn’t be changed.")
    }
  }

  private func setBrightness(_ adjustment: LevelAdjustment) throws -> String {
    if AXIsProcessTrusted() {
      let value = try setControlCenterSlider(
        identifier: "controlcenter-display-brightness-slider",
        adjustment: adjustment,
        opening: "controlcenter-display"
      )
      return "Brightness \(percentage(value))%."
    }

    #if !arch(arm64)
    if let current = try brightnessValueUsingIOKit() {
      let target = targetLevel(for: adjustment, current: current)
      try setBrightnessUsingIOKit(target)
      if let observed = try brightnessValueUsingIOKit() {
        recordEvidence(.control(command: .brightness(adjustment), expected: Double(target), observed: Double(observed)))
      }
      return "Brightness \(percentage(target))%."
    }
    #endif

    requestAccessibilityIfNeeded()
    throw NativeSystemControlError(
      "Allow Accessibility for Cove to control brightness."
    )
  }

  private func brightnessValueUsingIOKit() throws -> Float? {
    var iterator: io_iterator_t = 0
    let result = IOServiceGetMatchingServices(
      kIOMainPortDefault,
      IOServiceMatching("IODisplayConnect"),
      &iterator
    )
    guard result == KERN_SUCCESS else {
      throw NativeSystemControlError("Brightness control is unavailable.")
    }
    defer { IOObjectRelease(iterator) }

    while true {
      let service = IOIteratorNext(iterator)
      guard service != 0 else { return nil }
      defer { IOObjectRelease(service) }

      var value: Float = 0
      if IODisplayGetFloatParameter(
        service,
        0,
        kIODisplayBrightnessKey as CFString,
        &value
      ) == KERN_SUCCESS {
        return min(1, max(0, value))
      }
    }
  }

  private func setBrightnessUsingIOKit(_ value: Float) throws {
    var iterator: io_iterator_t = 0
    let result = IOServiceGetMatchingServices(
      kIOMainPortDefault,
      IOServiceMatching("IODisplayConnect"),
      &iterator
    )
    guard result == KERN_SUCCESS else {
      throw NativeSystemControlError("Brightness control is unavailable.")
    }
    defer { IOObjectRelease(iterator) }

    while true {
      let service = IOIteratorNext(iterator)
      guard service != 0 else { break }
      defer { IOObjectRelease(service) }

      var current: Float = 0
      guard IODisplayGetFloatParameter(
        service,
        0,
        kIODisplayBrightnessKey as CFString,
        &current
      ) == KERN_SUCCESS else {
        continue
      }
      guard IODisplaySetFloatParameter(
        service,
        0,
        kIODisplayBrightnessKey as CFString,
        value
      ) == KERN_SUCCESS else {
        throw NativeSystemControlError("Brightness couldn’t be changed.")
      }
      return
    }
    throw NativeSystemControlError("Brightness control is unavailable.")
  }

  private func setVolume(_ adjustment: LevelAdjustment) throws -> String {
    if AXIsProcessTrusted() {
      do {
        let value = try setControlCenterSlider(
          identifier: "controlcenter-volume-slider",
          adjustment: adjustment
        )
        try? setMuted(false)
        return "Volume \(percentage(value))%."
      } catch {
        // Core Audio remains available when Control Centre has no volume slider.
      }
    }

    let device = try defaultOutputDevice()
    let current = try audioFloatProperty(
      kAudioDevicePropertyVolumeScalar,
      on: device
    )
    let target = targetLevel(for: adjustment, current: current)
    try setAudioFloatProperty(
      kAudioDevicePropertyVolumeScalar,
      value: target,
      on: device
    )
    try? setAudioUInt32Property(
      kAudioDevicePropertyMute,
      value: 0,
      on: device
    )
    let observed = try audioFloatProperty(kAudioDevicePropertyVolumeScalar, on: device)
    recordEvidence(.control(command: .volume(adjustment), expected: Double(target), observed: Double(observed)))
    return "Volume \(percentage(target))%."
  }

  private func setMuted(_ muted: Bool) throws {
    try setAudioUInt32Property(
      kAudioDevicePropertyMute,
      value: muted ? 1 : 0,
      on: defaultOutputDevice()
    )
  }

  private func defaultOutputDevice() throws -> AudioDeviceID {
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDefaultOutputDevice,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain
    )
    var device = AudioDeviceID(0)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    guard AudioObjectGetPropertyData(
      AudioObjectID(kAudioObjectSystemObject),
      &address,
      0,
      nil,
      &size,
      &device
    ) == noErr, device != kAudioObjectUnknown else {
      throw NativeSystemControlError("Audio output is unavailable.")
    }
    return device
  }

  private func audioFloatProperty(
    _ selector: AudioObjectPropertySelector,
    on device: AudioDeviceID
  ) throws -> Float {
    for element in [kAudioObjectPropertyElementMain, 1, 2] {
      var address = audioAddress(selector: selector, element: element)
      guard AudioObjectHasProperty(device, &address) else { continue }
      var value: Float = 0
      var size = UInt32(MemoryLayout<Float>.size)
      if AudioObjectGetPropertyData(
        device,
        &address,
        0,
        nil,
        &size,
        &value
      ) == noErr {
        return min(1, max(0, value))
      }
    }
    throw NativeSystemControlError("Volume control is unavailable.")
  }

  private func setAudioFloatProperty(
    _ selector: AudioObjectPropertySelector,
    value: Float,
    on device: AudioDeviceID
  ) throws {
    var didSetValue = false
    for element in [kAudioObjectPropertyElementMain, 1, 2] {
      var address = audioAddress(selector: selector, element: element)
      guard AudioObjectHasProperty(device, &address) else { continue }
      var settable = DarwinBoolean(false)
      guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr,
            settable.boolValue else {
        continue
      }
      var value = value
      let size = UInt32(MemoryLayout<Float>.size)
      if AudioObjectSetPropertyData(
        device,
        &address,
        0,
        nil,
        size,
        &value
      ) == noErr {
        didSetValue = true
        if element == kAudioObjectPropertyElementMain { break }
      }
    }
    guard didSetValue else {
      throw NativeSystemControlError("Volume couldn’t be changed.")
    }
  }

  private func setAudioUInt32Property(
    _ selector: AudioObjectPropertySelector,
    value: UInt32,
    on device: AudioDeviceID
  ) throws {
    var didSetValue = false
    for element in [kAudioObjectPropertyElementMain, 1, 2] {
      var address = audioAddress(selector: selector, element: element)
      guard AudioObjectHasProperty(device, &address) else { continue }
      var settable = DarwinBoolean(false)
      guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr,
            settable.boolValue else {
        continue
      }
      var value = value
      let size = UInt32(MemoryLayout<UInt32>.size)
      if AudioObjectSetPropertyData(
        device,
        &address,
        0,
        nil,
        size,
        &value
      ) == noErr {
        didSetValue = true
        if element == kAudioObjectPropertyElementMain { break }
      }
    }
    guard didSetValue else {
      throw NativeSystemControlError("Mute control is unavailable.")
    }
  }

  private func audioAddress(
    selector: AudioObjectPropertySelector,
    element: AudioObjectPropertyElement
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
      mSelector: selector,
      mScope: kAudioDevicePropertyScopeOutput,
      mElement: element
    )
  }

  private func setWiFiEnabled(_ enabled: Bool) throws {
    guard let interface = CWWiFiClient.shared().interface() else {
      throw NativeSystemControlError("Wi-Fi is unavailable.")
    }
    do {
      try interface.setPower(enabled)
      let observed = interface.powerOn()
      recordEvidence(.control(command: .wifi(enabled), expected: enabled ? 1 : 0, observed: observed ? 1 : 0))
      guard observed == enabled else {
        throw NativeSystemControlError("Wi-Fi didn’t change state.")
      }
    } catch let error as NativeSystemControlError {
      throw error
    } catch {
      throw NativeSystemControlError(
        "Wi-Fi couldn’t be changed. Administrator approval may be required."
      )
    }
  }

  private func setControlCenterToggle(
    identifier: String,
    enabled: Bool,
    opening parentIdentifier: String? = nil
  ) throws {
    try withControlCenter { application in
      if let parentIdentifier {
        guard let parent = firstElement(
          in: application,
          identifier: parentIdentifier
        ), AXUIElementPerformAction(
          parent,
          kAXPressAction as CFString
        ) == .success else {
          throw NativeSystemControlError("The system control is unavailable.")
        }
        waitForSystemUI(0.3)
      }

      guard let control = firstElement(
        in: application,
        identifier: identifier
      ), let current = boolValue(of: control) else {
        throw NativeSystemControlError("The system control is unavailable.")
      }
      guard current != enabled else { return }
      guard AXUIElementPerformAction(
        control,
        kAXPressAction as CFString
      ) == .success else {
        throw NativeSystemControlError("The system control couldn’t be changed.")
      }
      waitForSystemUI(0.2)
      let updatedValues = elements(
        in: application,
        identifier: identifier
      ).compactMap(boolValue)
      guard updatedValues.contains(enabled) else {
        throw NativeSystemControlError("The system control didn’t change state.")
      }
    }
  }

  private func setControlCenterSlider(
    identifier: String,
    adjustment: LevelAdjustment,
    opening parentIdentifier: String? = nil
  ) throws -> Float {
    try withControlCenter { application in
      if let parentIdentifier {
        guard let parent = firstElement(
          in: application,
          identifier: parentIdentifier
        ), AXUIElementPerformAction(
          parent,
          kAXPressAction as CFString
        ) == .success else {
          throw NativeSystemControlError("The system control is unavailable.")
        }
        waitForSystemUI(0.3)
      }

      let sliders = elements(in: application, identifier: identifier)
      guard !sliders.isEmpty else {
        throw NativeSystemControlError("The system control is unavailable.")
      }

      var reportedValue: Float?
      for slider in sliders {
        guard let current = floatValue(of: slider) else { continue }
        let target = targetLevel(for: adjustment, current: current)
        try clickSlider(slider, at: target)
        reportedValue = reportedValue ?? target
        waitForSystemUI(0.04)
      }
      guard let reportedValue else {
        throw NativeSystemControlError("The system control couldn’t be changed.")
      }
      waitForSystemUI(0.08)
      let updatedSliders = elements(in: application, identifier: identifier)
      guard !updatedSliders.isEmpty, updatedSliders.allSatisfy({
        guard let value = floatValue(of: $0) else { return false }
        return abs(value - reportedValue) < 0.03
      }) else {
        throw NativeSystemControlError("The system control didn’t change state.")
      }
      if let observed = updatedSliders.first.flatMap({ floatValue(of: $0) }) {
        let command: SystemControlCommand = identifier == "controlcenter-volume-slider" ? .volume(adjustment) : .brightness(adjustment)
        recordEvidence(.control(command: command, expected: Double(reportedValue), observed: Double(observed)))
      }
      return reportedValue
    }
  }

  private func clickSlider(_ slider: AXUIElement, at value: Float) throws {
    guard let positionReference = attribute(
      kAXPositionAttribute as CFString,
      of: slider
    ), let sizeReference = attribute(
      kAXSizeAttribute as CFString,
      of: slider
    ), CFGetTypeID(positionReference) == AXValueGetTypeID(),
       CFGetTypeID(sizeReference) == AXValueGetTypeID() else {
      throw NativeSystemControlError("The system control is unavailable.")
    }

    let positionValue = unsafeBitCast(positionReference, to: AXValue.self)
    let sizeValue = unsafeBitCast(sizeReference, to: AXValue.self)
    var position = CGPoint.zero
    var size = CGSize.zero
    guard AXValueGetValue(positionValue, .cgPoint, &position),
          AXValueGetValue(sizeValue, .cgSize, &size),
          size.width > 2, size.height > 0 else {
      throw NativeSystemControlError("The system control is unavailable.")
    }

    let fraction = min(1, max(0, CGFloat(value)))
    let point = CGPoint(
      x: position.x + max(1, min(size.width - 1, size.width * fraction)),
      y: position.y + size.height / 2
    )
    for eventType in [CGEventType.leftMouseDown, .leftMouseUp] {
      guard let event = CGEvent(
        mouseEventSource: nil,
        mouseType: eventType,
        mouseCursorPosition: point,
        mouseButton: .left
      ) else {
        throw NativeSystemControlError("The system control couldn’t be changed.")
      }
      event.post(tap: .cghidEventTap)
    }
  }

  private func withControlCenter<Result>(
    _ operation: (AXUIElement) throws -> Result
  ) throws -> Result {
    guard AXIsProcessTrusted() else {
      requestAccessibilityIfNeeded()
      throw NativeSystemControlError(
        "Allow Accessibility for Cove in System Settings."
      )
    }
    guard let runningApplication = NSRunningApplication.runningApplications(
      withBundleIdentifier: "com.apple.controlcenter"
    ).first else {
      throw NativeSystemControlError("Control Centre is unavailable.")
    }

    let application = AXUIElementCreateApplication(runningApplication.processIdentifier)
    guard let menuItem = firstElement(
      in: application,
      identifier: "com.apple.menuextra.controlcenter"
    ) else {
      throw NativeSystemControlError("Control Centre is unavailable.")
    }

    for _ in 0..<3 where containsWindow(in: application) {
      _ = AXUIElementPerformAction(menuItem, kAXPressAction as CFString)
      waitForSystemUI(0.2)
    }
    guard !containsWindow(in: application) else {
      throw NativeSystemControlError("Control Centre couldn’t be reset.")
    }
    guard AXUIElementPerformAction(
      menuItem,
      kAXPressAction as CFString
    ) == .success else {
      throw NativeSystemControlError("Control Centre couldn’t be opened.")
    }
    waitForSystemUI(0.35)
    guard containsWindow(in: application) else {
      throw NativeSystemControlError("Control Centre couldn’t be opened.")
    }
    defer {
      for _ in 0..<3 where containsWindow(in: application) {
        _ = AXUIElementPerformAction(menuItem, kAXPressAction as CFString)
        waitForSystemUI(0.15)
      }
    }
    return try operation(application)
  }

  private func requestAccessibilityIfNeeded() {
    guard !Self.didRequestAccessibility else { return }
    Self.didRequestAccessibility = true
    let options = [
      kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
    ] as CFDictionary
    _ = AXIsProcessTrustedWithOptions(options)
  }

  private func containsWindow(in root: AXUIElement) -> Bool {
    allElements(in: root).contains {
      stringAttribute(kAXRoleAttribute as CFString, of: $0) == kAXWindowRole
    }
  }

  private func firstElement(
    in root: AXUIElement,
    identifier: String
  ) -> AXUIElement? {
    elements(in: root, identifier: identifier).first
  }

  private func elements(
    in root: AXUIElement,
    identifier: String
  ) -> [AXUIElement] {
    allElements(in: root).filter {
      stringAttribute(kAXIdentifierAttribute as CFString, of: $0) == identifier
    }
  }

  private func allElements(in root: AXUIElement) -> [AXUIElement] {
    var result = [root]
    var index = 0
    while index < result.count {
      let element = result[index]
      index += 1
      guard let children = attribute(
        kAXChildrenAttribute as CFString,
        of: element
      ) as? [AXUIElement] else {
        continue
      }
      result.append(contentsOf: children)
    }
    return result
  }

  private func stringAttribute(
    _ name: CFString,
    of element: AXUIElement
  ) -> String? {
    attribute(name, of: element) as? String
  }

  private func floatValue(of element: AXUIElement) -> Float? {
    (attribute(kAXValueAttribute as CFString, of: element) as? NSNumber)?.floatValue
  }

  private func boolValue(of element: AXUIElement) -> Bool? {
    (attribute(kAXValueAttribute as CFString, of: element) as? NSNumber)?.boolValue
  }

  private func attribute(
    _ name: CFString,
    of element: AXUIElement
  ) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name, &value) == .success else {
      return nil
    }
    return value
  }

  private func targetLevel(
    for adjustment: LevelAdjustment,
    current: Float
  ) -> Float {
    switch adjustment {
    case .increase:
      return min(1, current + 0.1)
    case .decrease:
      return max(0, current - 0.1)
    case .set(let value):
      return Float(value) / 100
    case .maximum:
      return 1
    case .minimum:
      return 0
    }
  }

  private func percentage(_ value: Float) -> Int {
    Int((min(1, max(0, value)) * 100).rounded())
  }

  private func waitForSystemUI(_ interval: TimeInterval) {
    guard Thread.isMainThread else {
      Thread.sleep(forTimeInterval: interval)
      return
    }
    let deadline = Date(timeIntervalSinceNow: interval)
    while Date() < deadline {
      _ = RunLoop.current.run(
        mode: .default,
        before: min(deadline, Date(timeIntervalSinceNow: 0.02))
      )
    }
  }
}

private struct NativeSystemControlError: Error {
  let message: String

  init(_ message: String) {
    self.message = message
  }
}
