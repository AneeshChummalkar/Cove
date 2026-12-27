import AppKit
import Combine
import QuartzCore
import SwiftUI

private let compactPanelHeight: CGFloat = 46
private let expandedPanelWidth: CGFloat = 438
private let expandedPanelHeight: CGFloat = 76
private let textModePanelHeight: CGFloat = expandedPanelHeight + 26
private let confirmationPanelWidth: CGFloat = 500
private let confirmationPanelHeight: CGFloat = 112
private let minimumCompactPanelWidth: CGFloat = 188
private let notchHorizontalPadding: CGFloat = 34
private let notchAttachOverlap: CGFloat = 11
private let hoverSlop: CGFloat = 18
private let inactiveAlpha: CGFloat = 0.78
private let activeAlpha: CGFloat = 0.96
private let settingsButtonSize: CGFloat = 30
private let springInterval: TimeInterval = 1.0 / 60.0
private let springStiffness: CGFloat = 520
private let springDamping: CGFloat = 46

enum OverlayState: String {
  case compact
  case expanded
}

final class NotchPanel: NSPanel {
  var allowsKeyInteraction = false
  var onContentMouseDown: ((NSPoint) -> Void)?

  override var canBecomeKey: Bool { allowsKeyInteraction }
  override var canBecomeMain: Bool { false }
  override var acceptsFirstResponder: Bool { allowsKeyInteraction }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    guard
      modifiers.contains(.command),
      let key = event.charactersIgnoringModifiers?.lowercased(),
      let action = editingAction(for: key, modifiers: modifiers),
      let firstResponder,
      firstResponder.tryToPerform(action, with: nil)
    else {
      return super.performKeyEquivalent(with: event)
    }

    return true
  }

  private func editingAction(
    for key: String,
    modifiers: NSEvent.ModifierFlags
  ) -> Selector? {
    switch key {
    case "c":
      return #selector(NSText.copy(_:))
    case "v":
      return #selector(NSText.paste(_:))
    case "x":
      return #selector(NSText.cut(_:))
    case "a":
      return #selector(NSText.selectAll(_:))
    case "z" where modifiers.contains(.shift):
      return Selector(("redo:"))
    case "z":
      return Selector(("undo:"))
    default:
      return nil
    }
  }

  override func performDrag(with event: NSEvent) {}

  override func sendEvent(_ event: NSEvent) {
    if event.type == .leftMouseDown {
      onContentMouseDown?(event.locationInWindow)
    }
    super.sendEvent(event)
  }

  override func mouseDown(with event: NSEvent) {
    super.mouseDown(with: event)
  }
}

private struct NotchMetrics {
  let centerX: CGFloat
  let safeTopInset: CGFloat
  let topSafeBottomY: CGFloat
  let notchWidth: CGFloat
  let notchHeight: CGFloat
  let screenFrame: NSRect
  let visibleFrame: NSRect
  let auxiliaryTopLeftArea: NSRect
  let auxiliaryTopRightArea: NSRect
  let hasHardwareNotch: Bool
}

private struct SpringFrame {
  var x: CGFloat
  var y: CGFloat
  var width: CGFloat
  var height: CGFloat

  init(_ rect: NSRect) {
    x = rect.origin.x
    y = rect.origin.y
    width = rect.width
    height = rect.height
  }

  var rect: NSRect {
    NSRect(x: x, y: y, width: width, height: height)
  }
}

final class CapsuleView: NSView {
  let settingsButton = NSButton()
  var onSettingsPressed: ((NSButton) -> Void)?
  var onTaskPresentationStarted: (() -> Void)?
  var onTaskPresentationFinished: (() -> Void)?
  var onConversationPresentationStarted: (() -> Void)?
  var onConversationPresentationFinished: (() -> Void)?
  var onTextEditingChanged: ((Bool) -> Void)?
  var onDraftHeightChanged: ((CGFloat) -> Void)?
  var onProcessingChanged: ((Bool) -> Void)?
  var onProcessingToneChanged: ((ThinkingBorderTone?) -> Void)?
  var onConfirmationInteractionChanged: ((Bool) -> Void)?

  private let promptDraftLayout = PromptDraftLayout()

  func setMaximumDraftEditorHeight(_ height: CGFloat) {
    guard promptDraftLayout.maximumEditorHeight != height else { return }
    promptDraftLayout.maximumEditorHeight = height
  }

  private let visualEffectView = NSVisualEffectView()
  private let tintView = NSView()
  private let hoverPromptHostingView = NSHostingView(rootView: AnyView(EmptyView()))
  private let conversationViewModel = ConversationViewModel()
  private let taskPresentationViewModel = TaskPresentationViewModel()
  private lazy var promptSubmissionCoordinator = PromptSubmissionCoordinator(
    conversationViewModel: conversationViewModel,
    taskPresentationViewModel: taskPresentationViewModel
  )
  private lazy var responseHostingView = NSHostingView(
    rootView: AnyView(
      ConversationPresentationView(viewModel: conversationViewModel)
    )
  )
  private var taskHostingView: NSHostingView<AnyView>?
  private let compactTitle = NSTextField(labelWithString: "● Cove")
  private let expandedTitle = NSTextField(labelWithString: "Cove")
  private let expandedSubtitle = NSTextField(labelWithString: "Ready near the notch")
  private let statusPill = NSTextField(labelWithString: "idle")
  private var modeCancellable: AnyCancellable?
  private var taskPresentationCancellable: AnyCancellable?
  private var taskActivityCancellable: AnyCancellable?
  private var conversationStateCancellable: AnyCancellable?
  private var taskPresentationState: TaskPresentationState = .idle
  private var taskActivityKind: TaskActivityKind?
  private var conversationPresentationState: ConversationPresentationState = .idle
  private var currentMode: CoveMode = .idle
  private let semanticLighting = SemanticLightingStateResolver()

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    buildView()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    buildView()
  }

  private func buildView() {
    promptSubmissionCoordinator.onLocalActionPresentationStarted = { [weak self] in
      CoveViewModel.shared.returnToIdle()
      self?.onTaskPresentationStarted?()
    }
    taskPresentationViewModel.onPresentationFinished = { [weak self] in
      self?.onTaskPresentationFinished?()
    }
    conversationViewModel.onPresentationFinished = { [weak self] in
      self?.onConversationPresentationFinished?()
    }

    wantsLayer = true
    layer?.cornerRadius = compactPanelHeight / 2
    layer?.cornerCurve = .continuous
    layer?.masksToBounds = true

    visualEffectView.translatesAutoresizingMaskIntoConstraints = false
    visualEffectView.material = .hudWindow
    visualEffectView.blendingMode = .behindWindow
    visualEffectView.state = .active
    visualEffectView.wantsLayer = true
    visualEffectView.layer?.cornerRadius = compactPanelHeight / 2
    visualEffectView.layer?.cornerCurve = .continuous
    visualEffectView.layer?.masksToBounds = true

    tintView.translatesAutoresizingMaskIntoConstraints = false
    tintView.wantsLayer = true
    tintView.layer?.cornerRadius = compactPanelHeight / 2
    tintView.layer?.cornerCurve = .continuous
    tintView.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.24).cgColor
    tintView.layer?.borderWidth = 1
    tintView.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
    tintView.layer?.masksToBounds = true

    hoverPromptHostingView.translatesAutoresizingMaskIntoConstraints = false
    hoverPromptHostingView.isHidden = true
    hoverPromptHostingView.wantsLayer = true
    hoverPromptHostingView.layer?.backgroundColor = NSColor.clear.cgColor
    hoverPromptHostingView.rootView = AnyView(
      HoverPromptModeView(
        viewModel: CoveViewModel.shared,
        draftLayout: promptDraftLayout,
        onHeightChanged: { [weak self] height in self?.onDraftHeightChanged?(height) },
        onSubmit: { [weak self] text in
          self?.submit(text)
        },
        onDismiss: {
          CoveViewModel.shared.returnToIdle()
        },
        onEditingChanged: { [weak self] isEditing in
          self?.onTextEditingChanged?(isEditing)
        }
      )
    )
    responseHostingView.translatesAutoresizingMaskIntoConstraints = false
    responseHostingView.isHidden = true
    compactTitle.translatesAutoresizingMaskIntoConstraints = false
    compactTitle.alignment = .center
    compactTitle.font = .systemFont(ofSize: 16, weight: .semibold)
    compactTitle.textColor = .white

    expandedTitle.translatesAutoresizingMaskIntoConstraints = false
    expandedTitle.font = .systemFont(ofSize: 15, weight: .semibold)
    expandedTitle.textColor = .white
    expandedTitle.alphaValue = 0

    expandedSubtitle.translatesAutoresizingMaskIntoConstraints = false
    expandedSubtitle.font = .systemFont(ofSize: 12, weight: .medium)
    expandedSubtitle.textColor = NSColor.white.withAlphaComponent(0.68)
    expandedSubtitle.alphaValue = 0

    statusPill.translatesAutoresizingMaskIntoConstraints = false
    statusPill.alignment = .center
    statusPill.font = .systemFont(ofSize: 11, weight: .semibold)
    statusPill.textColor = NSColor.white.withAlphaComponent(0.82)
    statusPill.wantsLayer = true
    statusPill.layer?.cornerRadius = 10
    statusPill.layer?.cornerCurve = .continuous
    statusPill.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.12).cgColor

    settingsButton.translatesAutoresizingMaskIntoConstraints = false
    settingsButton.isBordered = false
    settingsButton.bezelStyle = .regularSquare
    settingsButton.image = NSImage(
      systemSymbolName: "gearshape.fill",
      accessibilityDescription: "Settings"
    )
    settingsButton.imagePosition = .imageOnly
    settingsButton.contentTintColor = NSColor.white.withAlphaComponent(0.86)
    settingsButton.target = self
    settingsButton.action = #selector(settingsPressed)
    settingsButton.wantsLayer = true
    settingsButton.layer?.cornerRadius = settingsButtonSize / 2
    settingsButton.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.10).cgColor

    addSubview(visualEffectView)
    addSubview(tintView)
    addSubview(compactTitle)
    addSubview(expandedTitle)
    addSubview(expandedSubtitle)
    addSubview(statusPill)
    addSubview(settingsButton)

    NSLayoutConstraint.activate([
      visualEffectView.leadingAnchor.constraint(equalTo: leadingAnchor),
      visualEffectView.trailingAnchor.constraint(equalTo: trailingAnchor),
      visualEffectView.topAnchor.constraint(equalTo: topAnchor),
      visualEffectView.bottomAnchor.constraint(equalTo: bottomAnchor),

      tintView.leadingAnchor.constraint(equalTo: leadingAnchor),
      tintView.trailingAnchor.constraint(equalTo: trailingAnchor),
      tintView.topAnchor.constraint(equalTo: topAnchor),
      tintView.bottomAnchor.constraint(equalTo: bottomAnchor),

      compactTitle.centerXAnchor.constraint(equalTo: centerXAnchor),
      compactTitle.centerYAnchor.constraint(equalTo: centerYAnchor),

      expandedTitle.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
      expandedTitle.topAnchor.constraint(equalTo: topAnchor, constant: 17),

      expandedSubtitle.leadingAnchor.constraint(equalTo: expandedTitle.leadingAnchor),
      expandedSubtitle.topAnchor.constraint(equalTo: expandedTitle.bottomAnchor, constant: 3),

      statusPill.leadingAnchor.constraint(equalTo: expandedTitle.trailingAnchor, constant: 12),
      statusPill.centerYAnchor.constraint(equalTo: expandedTitle.centerYAnchor),
      statusPill.widthAnchor.constraint(equalToConstant: 46),
      statusPill.heightAnchor.constraint(equalToConstant: 20),

      settingsButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
      settingsButton.centerYAnchor.constraint(equalTo: centerYAnchor),
      settingsButton.widthAnchor.constraint(equalToConstant: settingsButtonSize),
      settingsButton.heightAnchor.constraint(equalToConstant: settingsButtonSize)
    ])

    modeCancellable = CoveViewModel.shared.$currentMode
      .removeDuplicates()
      .sink { [weak self] mode in
        guard let self else { return }
        currentMode = mode
        render(mode: mode, taskState: taskPresentationViewModel.state)
        updateThinkingBorder()
      }

    taskPresentationCancellable = taskPresentationViewModel.$state
      .removeDuplicates()
      .sink { [weak self] taskState in
        self?.taskPresentationState = taskState
        self?.render(
          mode: CoveViewModel.shared.currentMode,
          taskState: taskState
        )
        self?.updateThinkingBorder()
        self?.onConfirmationInteractionChanged?(
          Self.isConfirmationState(taskState)
        )
      }

    taskActivityCancellable = taskPresentationViewModel.$activityKind
      .removeDuplicates()
      .sink { [weak self] activityKind in
        self?.taskActivityKind = activityKind
        self?.updateThinkingBorder()
      }

    conversationStateCancellable = conversationViewModel.$state
      .removeDuplicates()
      .sink { [weak self] state in
        self?.conversationPresentationState = state
        self?.updateThinkingBorder()
      }
  }

  private func updateThinkingBorder() {
    onProcessingToneChanged?(semanticLighting.tone(
      taskState: taskPresentationState,
      activityKind: taskActivityKind,
      conversationState: conversationPresentationState
    ))
    onProcessingChanged?(
      taskPresentationState != .idle || conversationPresentationState != .idle
    )
  }

  private static func isConfirmationState(_ state: TaskPresentationState) -> Bool {
    if case .confirmation = state { return true }
    return false
  }

  private func render(mode: CoveMode, taskState: TaskPresentationState) {
    let isPresentingTask = taskState != .idle
    if isPresentingTask {
      setHoverPromptVisible(false)
      setResponseVisible(false)
      setTaskVisible(true)
      setCapsuleLabelsHidden(true)
      return
    }

    setTaskVisible(false)
    switch mode {
    case .hoverPrompt:
      setResponseVisible(false)
      setHoverPromptVisible(true)
    case .response:
      setHoverPromptVisible(false)
      setResponseVisible(true)
    default:
      setHoverPromptVisible(false)
      setResponseVisible(false)
    }

    setCapsuleLabelsHidden(mode == .hoverPrompt || mode == .response)
  }

  private func submit(_ text: String) {
    switch promptSubmissionCoordinator.submit(text) {
    case .task, .tasks:
      CoveViewModel.shared.returnToIdle()
      onTaskPresentationStarted?()
    case .conversation:
      onConversationPresentationStarted?()
      CoveViewModel.shared.showResponse()
    }
  }

  private func setHoverPromptVisible(_ isVisible: Bool) {
    if isVisible {
      guard hoverPromptHostingView.superview == nil else { return }

      hoverPromptHostingView.isHidden = false
      addSubview(hoverPromptHostingView, positioned: .below, relativeTo: settingsButton)
      NSLayoutConstraint.activate([
        hoverPromptHostingView.leadingAnchor.constraint(equalTo: leadingAnchor),
        hoverPromptHostingView.trailingAnchor.constraint(equalTo: trailingAnchor),
        hoverPromptHostingView.topAnchor.constraint(equalTo: topAnchor),
        hoverPromptHostingView.bottomAnchor.constraint(equalTo: bottomAnchor)
      ])
    } else if hoverPromptHostingView.superview != nil {
      hoverPromptHostingView.removeFromSuperview()
      hoverPromptHostingView.isHidden = true
    }
  }

  private func setCapsuleLabelsHidden(_ isHidden: Bool) {
    compactTitle.isHidden = isHidden
    expandedTitle.isHidden = isHidden
    expandedSubtitle.isHidden = isHidden
    statusPill.isHidden = isHidden
  }

  private func setResponseVisible(_ isVisible: Bool) {
    if isVisible {
      guard responseHostingView.superview == nil else { return }

      responseHostingView.isHidden = false
      addSubview(responseHostingView, positioned: .below, relativeTo: settingsButton)
      NSLayoutConstraint.activate([
        responseHostingView.leadingAnchor.constraint(equalTo: leadingAnchor),
        responseHostingView.trailingAnchor.constraint(equalTo: trailingAnchor),
        responseHostingView.topAnchor.constraint(equalTo: topAnchor),
        responseHostingView.bottomAnchor.constraint(equalTo: bottomAnchor)
      ])
    } else {
      responseHostingView.removeFromSuperview()
      responseHostingView.isHidden = true
    }
  }

  private func setTaskVisible(_ isVisible: Bool) {
    if isVisible {
      guard taskHostingView == nil else { return }

      let taskHostingView = NSHostingView(
        rootView: AnyView(
          TaskPresentationView(viewModel: taskPresentationViewModel)
        )
      )
      taskHostingView.translatesAutoresizingMaskIntoConstraints = false
      addSubview(taskHostingView, positioned: .below, relativeTo: settingsButton)
      NSLayoutConstraint.activate([
        taskHostingView.leadingAnchor.constraint(equalTo: leadingAnchor),
        taskHostingView.trailingAnchor.constraint(equalTo: trailingAnchor),
        taskHostingView.topAnchor.constraint(equalTo: topAnchor),
        taskHostingView.bottomAnchor.constraint(equalTo: bottomAnchor)
      ])
      self.taskHostingView = taskHostingView
    } else {
      taskHostingView?.removeFromSuperview()
      taskHostingView = nil
    }
  }

  func focusPromptEditor(remainingAttempts: Int = 8) {
    if
      let window,
      let textView = nativePromptTextView(in: self),
      textView.window === window,
      window.makeFirstResponder(textView)
    {
      return
    }

    guard remainingAttempts > 0 else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) { [weak self] in
      self?.focusPromptEditor(remainingAttempts: remainingAttempts - 1)
    }
  }

  private func nativePromptTextView(in view: NSView) -> NativePromptTextView? {
    if let textView = view as? NativePromptTextView {
      return textView
    }

    for subview in view.subviews {
      if let textView = nativePromptTextView(in: subview) {
        return textView
      }
    }

    return nil
  }

  @objc private func settingsPressed() {
    print("Settings button pressed")
    let handler = onSettingsPressed
    print("[Settings] CapsuleView forwarding gear action:", [
      "capsule": String(describing: ObjectIdentifier(self)),
      "handlerInstalled": handler != nil
    ])
    handler?(settingsButton)
  }

  func setState(_ state: OverlayState, animated: Bool) {
    let isExpanded = state == .expanded
    let radius = (isExpanded ? expandedPanelHeight : compactPanelHeight) / 2
    let compactAlpha: CGFloat = isExpanded ? 0 : 1
    let expandedAlpha: CGFloat = isExpanded ? 1 : 0
    let tintColor = NSColor.black
      .withAlphaComponent(isExpanded ? 0.20 : 0.24)
      .cgColor

    layer?.cornerRadius = radius
    visualEffectView.layer?.cornerRadius = radius
    tintView.layer?.cornerRadius = radius
    tintView.layer?.backgroundColor = tintColor

    if animated {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.18
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        compactTitle.animator().alphaValue = compactAlpha
        expandedTitle.animator().alphaValue = expandedAlpha
        expandedSubtitle.animator().alphaValue = expandedAlpha
        statusPill.animator().alphaValue = expandedAlpha
      }
    } else {
      compactTitle.alphaValue = compactAlpha
      expandedTitle.alphaValue = expandedAlpha
      expandedSubtitle.alphaValue = expandedAlpha
      statusPill.alphaValue = expandedAlpha
    }
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  private var panel: NotchPanel?
  private var processingBorderView: ThinkingBorderView?
  private var capsuleView: CapsuleView?
  private var mouseTimer: Timer?
  private var animationTimer: Timer?
  private var outsideClickMonitor: Any?
  private var workspaceObserver: NSObjectProtocol?
  private var screenObserver: NSObjectProtocol?
  private var settingsWindowController: SettingsWindowController?
  private var isSettingsPresented = false
  private var promptInteractionCancellable: AnyCancellable?
  private var applicationActiveBeforePrompt: NSRunningApplication?
  private var overlayState: OverlayState = .compact
  private var isHovering = false
  private var isEditingText = false
  private var isAwaitingPromptFocus = false
  private var isProcessing = false
  private var isTextModeActive = false
  private var isDraftComposerActive = false
  private var draftEditorHeight = NativePromptTextView.controlHeight
  private var isPromptInteractionRequested = false
  private var isConfirmationInteractionRequested = false
  private var suppressesHoverUntilExit = false
  private var hoverInteraction = HoverInteractionStateMachine()
  private var lastLoggedNotchDescription = ""
  private var springFrame: SpringFrame?
  private var springVelocity = SpringFrame(NSRect.zero)

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.accessory)
    SettingsStore.shared.applyPersistedAppearance()
    configureApplicationMenu()
    createNotchPanel()
    startOutsideClickMonitor()
    observeActiveApplicationChanges()
    observeScreenChanges()
  }

  private func configureApplicationMenu() {
    let mainMenu = NSMenu()
    let appMenuItem = NSMenuItem()
    mainMenu.addItem(appMenuItem)

    let appMenu = NSMenu(title: "Cove")
    appMenu.addItem(
      withTitle: "Quit Cove",
      action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q"
    )
    appMenuItem.submenu = appMenu

    let editMenuItem = NSMenuItem()
    mainMenu.addItem(editMenuItem)

    let editMenu = NSMenu(title: "Edit")
    editMenu.addItem(
      withTitle: "Undo",
      action: Selector(("undo:")),
      keyEquivalent: "z"
    )

    let redoItem = editMenu.addItem(
      withTitle: "Redo",
      action: Selector(("redo:")),
      keyEquivalent: "z"
    )
    redoItem.keyEquivalentModifierMask = [.command, .shift]

    editMenu.addItem(.separator())
    editMenu.addItem(
      withTitle: "Cut",
      action: #selector(NSText.cut(_:)),
      keyEquivalent: "x"
    )
    editMenu.addItem(
      withTitle: "Copy",
      action: #selector(NSText.copy(_:)),
      keyEquivalent: "c"
    )
    editMenu.addItem(
      withTitle: "Paste",
      action: #selector(NSText.paste(_:)),
      keyEquivalent: "v"
    )
    editMenu.addItem(
      withTitle: "Select All",
      action: #selector(NSText.selectAll(_:)),
      keyEquivalent: "a"
    )
    editMenuItem.submenu = editMenu

    NSApp.mainMenu = mainMenu
  }

  func applicationWillTerminate(_ notification: Notification) {
    mouseTimer?.invalidate()
    animationTimer?.invalidate()

    if let outsideClickMonitor {
      NSEvent.removeMonitor(outsideClickMonitor)
    }

    if let workspaceObserver {
      NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
    }

    if let screenObserver {
      NotificationCenter.default.removeObserver(screenObserver)
    }
  }

  private func createNotchPanel() {
    guard let screen = primaryScreen() else {
      NSApp.terminate(nil)
      return
    }

    let metrics = notchMetrics(for: screen)
    logNotchMetrics(metrics)

    let frame = panelFrame(for: overlayState, metrics: metrics)

    let panel = NotchPanel(
      contentRect: frame,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    let capsuleView = CapsuleView(frame: NSRect(origin: .zero, size: frame.size))
    capsuleView.autoresizingMask = [.width, .height]
    capsuleView.setState(overlayState, animated: false)
    capsuleView.onSettingsPressed = { [weak self] _ in
      guard let self else {
        print("[Settings] Gear handler could not continue: AppDelegate was released")
        return
      }
      print("[Settings] AppDelegate gear handler entered:", String(describing: ObjectIdentifier(self)))
      self.showSettingsWindow()
    }
    capsuleView.onTaskPresentationStarted = { [weak self] in
      guard let self else { return }
      _ = hoverInteraction.forceExpanded()
      isHovering = true
      setTextModeActive(false)
      setOverlayState(.expanded)
    }
    capsuleView.onTaskPresentationFinished = { [weak self] in
      guard let self else { return }
      suppressesHoverUntilExit = true
      collapseHoverImmediately()
      setTextModeActive(false)
      Task { @MainActor in
        CoveViewModel.shared.returnToIdle()
      }
    }
    capsuleView.onConversationPresentationFinished = { [weak self] in
      guard let self else { return }
      suppressesHoverUntilExit = true
      collapseHoverImmediately()
      setTextModeActive(false)
      Task { @MainActor in
        CoveViewModel.shared.returnToIdle()
      }
    }
    capsuleView.onConversationPresentationStarted = { [weak self] in
      guard let self else { return }
      _ = hoverInteraction.forceExpanded()
      isHovering = true
      setTextModeActive(true)
      setOverlayState(.expanded)
    }
    capsuleView.onDraftHeightChanged = { [weak self] height in
      self?.updateDraftEditorHeight(height)
    }
    capsuleView.onTextEditingChanged = { [weak self] isEditing in
      guard let self else { return }
      isEditingText = isEditing
      if isEditing {
        isAwaitingPromptFocus = false
      }
    }
    capsuleView.onProcessingChanged = { [weak self] isProcessing in
      guard let self else { return }
      self.isProcessing = isProcessing
      if isProcessing {
        _ = hoverInteraction.forceExpanded()
        isHovering = true
        setOverlayState(.expanded)
      }
    }
    capsuleView.onProcessingToneChanged = { [weak self] tone in
      self?.processingBorderView?.setTone(tone)
    }
    capsuleView.onConfirmationInteractionChanged = { [weak self] isPending in
      self?.setConfirmationInteractionEnabled(isPending)
    }
    print("[Settings] Gear handler installed on CapsuleView:", [
      "appDelegate": String(describing: ObjectIdentifier(self)),
      "capsule": String(describing: ObjectIdentifier(capsuleView))
    ])

    panel.contentView = capsuleView
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.isMovable = false
    panel.isMovableByWindowBackground = false
    panel.isFloatingPanel = true
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.worksWhenModal = true
    panel.becomesKeyOnlyIfNeeded = true
    panel.acceptsMouseMovedEvents = true
    panel.animationBehavior = .none
    panel.level = .screenSaver
    panel.collectionBehavior = [
      .canJoinAllSpaces,
      .fullScreenAuxiliary,
      .stationary,
      .ignoresCycle
    ]
    panel.titleVisibility = .hidden
    panel.titlebarAppearsTransparent = true
    panel.ignoresMouseEvents = true
    panel.alphaValue = activeAlpha
    panel.onContentMouseDown = { [weak self] location in
      self?.focusPromptForPanelClick(at: location)
    }

    let processingBorderView = ThinkingBorderView(
      frame: capsuleView.bounds
    )
    processingBorderView.autoresizingMask = [.width, .height]
    processingBorderView.updateFromCurrentBounds()
    processingBorderView.setTone(.idle)
    capsuleView.addSubview(processingBorderView, positioned: .above, relativeTo: nil)

    [
      NSWindow.ButtonType.closeButton,
      .miniaturizeButton,
      .zoomButton
    ].forEach { buttonType in
      panel.standardWindowButton(buttonType)?.isHidden = true
    }

    self.panel = panel
    self.capsuleView = capsuleView
    self.processingBorderView = processingBorderView
    updateDraftLimit(metrics: metrics)
    springFrame = SpringFrame(frame)

    Task { @MainActor [weak self] in
      self?.promptInteractionCancellable = CoveViewModel.shared.$currentMode
        .removeDuplicates()
        .sink { [weak self] mode in
          self?.setDraftComposerActive(mode == .hoverPrompt)
          self?.setPromptInteractionEnabled(mode == .hoverPrompt || mode == .response)
        }
    }

    panel.orderFrontRegardless()
    logPanelFrame(frame, reason: "initial")
    startSettingsMouseGate()
    updatePanelTransparency(for: NSWorkspace.shared.frontmostApplication)
  }

  private func primaryScreen() -> NSScreen? {
    NSScreen.screens.first ?? NSScreen.main
  }

  private func notchMetrics(for screen: NSScreen) -> NotchMetrics {
    let frame = screen.frame
    let visibleFrame = screen.visibleFrame
    let safeTopInset = screen.safeAreaInsets.top

    if let leftAuxiliaryArea = screen.auxiliaryTopLeftArea,
      let rightAuxiliaryArea = screen.auxiliaryTopRightArea,
      !leftAuxiliaryArea.isEmpty,
      !rightAuxiliaryArea.isEmpty,
      rightAuxiliaryArea.minX > leftAuxiliaryArea.maxX
    {
      let notchMinX = leftAuxiliaryArea.maxX
      let notchMaxX = rightAuxiliaryArea.minX
      let notchWidth = notchMaxX - notchMinX
      let topSafeBottomY = min(leftAuxiliaryArea.minY, rightAuxiliaryArea.minY)

      return NotchMetrics(
        centerX: notchMinX + notchWidth / 2,
        safeTopInset: safeTopInset,
        topSafeBottomY: topSafeBottomY,
        notchWidth: notchWidth,
        notchHeight: frame.maxY - topSafeBottomY,
        screenFrame: frame,
        visibleFrame: visibleFrame,
        auxiliaryTopLeftArea: leftAuxiliaryArea,
        auxiliaryTopRightArea: rightAuxiliaryArea,
        hasHardwareNotch: true
      )
    }

    let topSafeBottomY: CGFloat
    if safeTopInset > 0 {
      topSafeBottomY = frame.maxY - safeTopInset
    } else {
      topSafeBottomY = visibleFrame.maxY
    }

    return NotchMetrics(
      centerX: frame.midX,
      safeTopInset: safeTopInset,
      topSafeBottomY: topSafeBottomY,
      notchWidth: 0,
      notchHeight: max(0, frame.maxY - topSafeBottomY),
      screenFrame: frame,
      visibleFrame: visibleFrame,
      auxiliaryTopLeftArea: screen.auxiliaryTopLeftArea ?? .zero,
      auxiliaryTopRightArea: screen.auxiliaryTopRightArea ?? .zero,
      hasHardwareNotch: false
    )
  }

  private func panelSize(for state: OverlayState, metrics: NotchMetrics) -> NSSize {
    switch state {
    case .compact:
      return NSSize(
        width: max(metrics.notchWidth + notchHorizontalPadding, minimumCompactPanelWidth),
        height: compactPanelHeight
      )
    case .expanded:
      return NSSize(
        width: isConfirmationInteractionRequested
          ? confirmationPanelWidth
          : expandedPanelWidth,
        height: isConfirmationInteractionRequested
          ? confirmationPanelHeight
          : (isDraftComposerActive
            ? draftSizing(metrics: metrics).panelHeight(for: draftEditorHeight)
            : (isTextModeActive ? textModePanelHeight : expandedPanelHeight))
      )
    }
  }

  private func draftSizing(metrics: NotchMetrics) -> PromptDraftSizing {
    PromptDraftSizing(basePanelHeight: expandedPanelHeight,
      topEdge: metrics.topSafeBottomY + notchAttachOverlap, visibleFrame: metrics.visibleFrame)
  }

  private func updateDraftLimit(metrics: NotchMetrics) {
    let maximum = draftSizing(metrics: metrics).maximumEditorHeight
    capsuleView?.setMaximumDraftEditorHeight(maximum)
    draftEditorHeight = min(draftEditorHeight, maximum)
  }

  private func setDraftComposerActive(_ active: Bool) {
    guard active != isDraftComposerActive else { return }
    isDraftComposerActive = active
    if !active { draftEditorHeight = NativePromptTextView.controlHeight }
    guard let screen = primaryScreen() else { return }
    let metrics = notchMetrics(for: screen)
    updateDraftLimit(metrics: metrics)
    if overlayState == .expanded { animatePanel(to: panelFrame(for: .expanded, metrics: metrics)) }
  }

  private func updateDraftEditorHeight(_ height: CGFloat) {
    guard isDraftComposerActive, height.isFinite, let screen = primaryScreen() else { return }
    let metrics = notchMetrics(for: screen)
    updateDraftLimit(metrics: metrics)
    let bounded = min(draftSizing(metrics: metrics).maximumEditorHeight,
                      max(NativePromptTextView.controlHeight, height))
    guard bounded != draftEditorHeight else { return }
    draftEditorHeight = bounded
    if overlayState == .expanded { animatePanel(to: panelFrame(for: .expanded, metrics: metrics)) }
  }

  private func panelFrame(for state: OverlayState, metrics: NotchMetrics) -> NSRect {
    let size = panelSize(for: state, metrics: metrics)
    let topEdge = metrics.topSafeBottomY + notchAttachOverlap

    return NSRect(
      x: metrics.centerX - size.width / 2,
      y: topEdge - size.height,
      width: size.width,
      height: size.height
    )
  }

  private func hoverRegions(for metrics: NotchMetrics) -> HoverInteractionRegions {
    HoverInteractionRegions(
      compactFrame: panelFrame(for: .compact, metrics: metrics),
      expandedFrame: panelFrame(for: .expanded, metrics: metrics),
      screenFrame: metrics.screenFrame,
      slop: hoverSlop
    )
  }

  private func applyHoverCommand(_ command: HoverInteractionCommand) {
    let wasHovering = isHovering
    isHovering = hoverInteraction.keepsOverlayExpanded
    if wasHovering != isHovering {
      print("Cove hover state:", isHovering ? "hovering" : "not hovering")
    }

    switch command {
    case .none:
      return
    case .expand:
      setOverlayState(.expanded)
      Task { @MainActor in CoveViewModel.shared.showHoverPrompt() }
    case .collapse:
      setOverlayState(.compact)
      Task { @MainActor in CoveViewModel.shared.returnToIdle() }
    }
  }

  private func collapseHoverImmediately() {
    _ = hoverInteraction.forceCollapsed()
    isHovering = false
    setOverlayState(.compact)
  }

  private func startSettingsMouseGate() {
    mouseTimer?.invalidate()

    let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
      guard
        let self,
        let panel = self.panel,
        let capsuleView = self.capsuleView
      else {
        return
      }

      let mouseLocation = NSEvent.mouseLocation
      let settingsFrame = capsuleView.settingsButton.convert(
        capsuleView.settingsButton.bounds,
        to: nil
      )
      let settingsFrameOnScreen = panel.convertToScreen(settingsFrame)
      let isOverSettings = settingsFrameOnScreen.contains(mouseLocation)
      let shouldPreserveCompactSettingsClick = overlayState == .compact && isOverSettings
      guard let screen = primaryScreen() else { return }
      let metrics = notchMetrics(for: screen)
      let regions = hoverRegions(for: metrics)
      let isInsideRetentionRegion = regions.retention.contains(mouseLocation)
      let isTextEditorFocused = panel.firstResponder is NSTextView
      if isEditingText != isTextEditorFocused {
        isEditingText = isTextEditorFocused
      }
      if suppressesHoverUntilExit && !isInsideRetentionRegion {
        suppressesHoverUntilExit = false
      }
      let isPinned = isEditingText || isAwaitingPromptFocus || isProcessing
        || isSettingsPresented
      let hoverCommand = hoverInteraction.update(
        HoverInteractionSample(
          pointer: mouseLocation,
          regions: regions,
          isPinned: isPinned,
          canActivate: !suppressesHoverUntilExit && !shouldPreserveCompactSettingsClick,
          time: ProcessInfo.processInfo.systemUptime
        )
      )
      if !isSettingsPresented {
        applyHoverCommand(hoverCommand)
      }

      let shouldAcceptMouseEvents = isOverSettings || panel.allowsKeyInteraction
      if panel.ignoresMouseEvents == shouldAcceptMouseEvents {
        panel.ignoresMouseEvents = !shouldAcceptMouseEvents
        print("Cove mouse passthrough:", panel.ignoresMouseEvents ? "enabled" : "settings button active")
      }

      if isOverSettings {
        setPanelAlpha(activeAlpha)
      } else {
        updatePanelTransparency(for: NSWorkspace.shared.frontmostApplication)
      }
    }

    mouseTimer = timer
    RunLoop.main.add(timer, forMode: .common)
  }

  private func startOutsideClickMonitor() {
    if let outsideClickMonitor {
      NSEvent.removeMonitor(outsideClickMonitor)
    }

    outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    ) { [weak self] _ in
      DispatchQueue.main.async {
        self?.handleGlobalMouseDown(at: NSEvent.mouseLocation)
      }
    }
  }

  private func handleGlobalMouseDown(at location: NSPoint) {
    guard let panel else { return }

    if panel.frame.contains(location) {
      if overlayState == .compact {
        suppressesHoverUntilExit = false
        applyHoverCommand(hoverInteraction.forceExpanded())
      }
      requestPromptFocus()
      return
    }

    dismissForOutsideClickIfNeeded(at: location)
  }

  private func focusPromptForPanelClick(at location: NSPoint) {
    guard
      overlayState == .expanded,
      !isProcessing,
      let capsuleView,
      !capsuleView.settingsButton.frame.contains(location)
    else { return }

    requestPromptFocus()
  }

  private func requestPromptFocus() {
    guard !isProcessing else { return }
    applyHoverCommand(hoverInteraction.forceExpanded())
    isAwaitingPromptFocus = true
    Task { @MainActor [weak self] in
      CoveViewModel.shared.showHoverPrompt()
      self?.capsuleView?.focusPromptEditor()
    }
  }

  private func dismissForOutsideClickIfNeeded(at location: NSPoint) {
    guard
      let panel,
      overlayState == .expanded,
      !panel.frame.contains(location),
      !isProcessing,
      !isSettingsPresented
    else { return }

    panel.makeFirstResponder(nil)
    isEditingText = false
    isAwaitingPromptFocus = false
    _ = hoverInteraction.forceCollapsed()
    isHovering = false
    suppressesHoverUntilExit = true
    applicationActiveBeforePrompt = nil
    setOverlayState(.compact)
    setTextModeActive(false)

    Task { @MainActor in
      CoveViewModel.shared.returnToIdle()
    }
  }

  private func setPromptInteractionEnabled(_ isEnabled: Bool) {
    isPromptInteractionRequested = isEnabled
    updatePanelInteraction()
  }

  private func setConfirmationInteractionEnabled(_ isEnabled: Bool) {
    isConfirmationInteractionRequested = isEnabled
    if isEnabled {
      _ = hoverInteraction.forceExpanded()
      isHovering = true
      setOverlayState(.expanded)
    }
    if overlayState == .expanded, let screen = primaryScreen() {
      animatePanel(to: panelFrame(for: .expanded, metrics: notchMetrics(for: screen)))
    }
    updatePanelInteraction()
  }

  private func updatePanelInteraction() {
    guard let panel else { return }

    let isEnabled = isPromptInteractionRequested || isConfirmationInteractionRequested
    guard panel.allowsKeyInteraction != isEnabled else {
      if isEnabled { panel.ignoresMouseEvents = false }
      return
    }
    panel.allowsKeyInteraction = isEnabled
    if isEnabled {
      applicationActiveBeforePrompt = NSWorkspace.shared.frontmostApplication
      panel.ignoresMouseEvents = false
      NSApp.activate(ignoringOtherApps: true)
      panel.makeKey()
    } else {
      panel.resignKey()
      panel.ignoresMouseEvents = true
      applicationActiveBeforePrompt?.activate(options: [.activateIgnoringOtherApps])
      applicationActiveBeforePrompt = nil
    }
  }

  private func observeActiveApplicationChanges() {
    workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification,
      object: nil,
      queue: .main
    ) { [weak self] notification in
      let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
      print("Cove active application changed:", [
        "name": app?.localizedName ?? "unknown",
        "bundleIdentifier": app?.bundleIdentifier ?? "unknown",
        "pid": app?.processIdentifier ?? -1
      ])
      self?.updatePanelTransparency(for: app)
    }
  }

  private func observeScreenChanges() {
    screenObserver = NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.repositionPanel()
    }
  }

  private func updatePanelTransparency(for activeApplication: NSRunningApplication?) {
    let isCoveProcess = activeApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier
    let isCoveBundle = activeApplication?.bundleIdentifier == Bundle.main.bundleIdentifier
    let isCoveActive = isCoveProcess || isCoveBundle
    let shouldStayBright = isCoveActive || isHovering || (settingsWindowController?.window?.isVisible ?? false)
    setPanelAlpha(shouldStayBright ? activeAlpha : inactiveAlpha)
  }

  private func repositionPanel() {
    guard
      let panel,
      let screen = primaryScreen()
    else {
      return
    }

    let metrics = notchMetrics(for: screen)
    logNotchMetrics(metrics)
    updateDraftLimit(metrics: metrics)
    let frame = panelFrame(for: overlayState, metrics: metrics)

    panel.setFrame(frame, display: true, animate: false)
    syncProcessingBorderToCurrentBounds()
    springFrame = SpringFrame(frame)
    logPanelFrame(frame, reason: "screen changed")
  }

  private func setPanelAlpha(_ alpha: CGFloat) {
    guard let panel, panel.alphaValue != alpha else {
      return
    }

    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.18
      context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      panel.animator().alphaValue = alpha
    }
  }

  private func setOverlayState(_ nextState: OverlayState) {
    guard overlayState != nextState else {
      return
    }

    overlayState = nextState
    print("Cove expansion state:", nextState.rawValue)
    capsuleView?.setState(nextState, animated: true)

    guard let screen = primaryScreen() else {
      return
    }

    let metrics = notchMetrics(for: screen)
    let targetFrame = panelFrame(for: nextState, metrics: metrics)
    animatePanel(to: targetFrame)
  }

  private func setTextModeActive(_ isActive: Bool) {
    guard isTextModeActive != isActive else { return }
    isTextModeActive = isActive

    guard overlayState == .expanded, let screen = primaryScreen() else { return }
    let metrics = notchMetrics(for: screen)
    animatePanel(to: panelFrame(for: .expanded, metrics: metrics))
  }

  private func animatePanel(to targetFrame: NSRect) {
    guard let panel else {
      return
    }

    animationTimer?.invalidate()

    if springFrame == nil {
      springFrame = SpringFrame(panel.frame)
    }

    let timer = Timer(timeInterval: springInterval, repeats: true) { [weak self] timer in
      guard
        let self,
        let panel = self.panel,
        var frame = self.springFrame
      else {
        timer.invalidate()
        return
      }

      let target = SpringFrame(targetFrame)
      let step = CGFloat(springInterval)

      Self.spring(&frame.x, velocity: &self.springVelocity.x, target: target.x, step: step)
      Self.spring(&frame.y, velocity: &self.springVelocity.y, target: target.y, step: step)
      Self.spring(&frame.width, velocity: &self.springVelocity.width, target: target.width, step: step)
      Self.spring(&frame.height, velocity: &self.springVelocity.height, target: target.height, step: step)

      self.springFrame = frame
      panel.setFrame(frame.rect, display: true, animate: false)
      self.syncProcessingBorderToCurrentBounds()

      let remainingDistance =
        abs(frame.x - target.x) +
        abs(frame.y - target.y) +
        abs(frame.width - target.width) +
        abs(frame.height - target.height)
      let remainingVelocity =
        abs(self.springVelocity.x) +
        abs(self.springVelocity.y) +
        abs(self.springVelocity.width) +
        abs(self.springVelocity.height)

      if remainingDistance < 0.7 && remainingVelocity < 0.7 {
        panel.setFrame(targetFrame, display: true, animate: false)
        self.syncProcessingBorderToCurrentBounds()
        self.springFrame = target
        self.springVelocity = SpringFrame(NSRect.zero)
        self.hoverInteraction.animationDidSettle(
          expanded: self.overlayState == .expanded
        )
        self.logPanelFrame(targetFrame, reason: "spring settled")
        timer.invalidate()
      }
    }

    animationTimer = timer
    RunLoop.main.add(timer, forMode: .common)
  }

  private func syncProcessingBorderToCurrentBounds() {
    guard
      let capsuleView,
      let processingBorderView
    else { return }

    capsuleView.layoutSubtreeIfNeeded()
    let currentBounds = capsuleView.bounds

    CATransaction.begin()
    CATransaction.setDisableActions(true)
    processingBorderView.frame = currentBounds
    processingBorderView.updateFromCurrentBounds()
    CATransaction.commit()
  }

  private static func spring(
    _ value: inout CGFloat,
    velocity: inout CGFloat,
    target: CGFloat,
    step: CGFloat
  ) {
    let displacement = target - value
    let force = displacement * springStiffness
    let dampingForce = velocity * springDamping
    let acceleration = force - dampingForce

    velocity += acceleration * step
    value += velocity * step
  }

  private func showSettingsWindow() {
    print("[Settings] showSettingsWindow() entered:", [
      "hasExistingController": settingsWindowController != nil,
      "appIsActive": NSApp.isActive,
      "appIsHidden": NSApp.isHidden
    ])
    isSettingsPresented = true
    _ = hoverInteraction.forceExpanded()
    isHovering = true
    setOverlayState(.expanded)
    setPanelAlpha(activeAlpha)

    let controller: SettingsWindowController
    if let existingController = settingsWindowController {
      controller = existingController
      print("[Settings] Reusing retained SettingsWindowController:", String(describing: ObjectIdentifier(controller)))
    } else {
      print("[Settings] Instantiating SettingsWindowController")
      controller = SettingsWindowController()
      controller.onClose = { [weak self] in
        self?.settingsDidClose()
      }
      settingsWindowController = controller
      print("[Settings] SettingsWindowController retained by AppDelegate:", [
        "controller": String(describing: ObjectIdentifier(controller)),
        "retained": settingsWindowController === controller
      ])
    }

    print("[Settings] Calling SettingsWindowController.present()")
    controller.present()
  }

  private func settingsDidClose() {
    guard isSettingsPresented else {
      return
    }

    isSettingsPresented = false

    guard panel != nil else {
      return
    }

    guard let screen = primaryScreen() else { return }
    let regions = hoverRegions(for: notchMetrics(for: screen))
    let command = hoverInteraction.update(.init(
      pointer: NSEvent.mouseLocation,
      regions: regions,
      isPinned: false,
      canActivate: true,
      time: ProcessInfo.processInfo.systemUptime
    ))
    applyHoverCommand(command)
  }

  private func logNotchMetrics(_ metrics: NotchMetrics) {
    let description = [
      "centerX": metrics.centerX,
      "safeTopInset": metrics.safeTopInset,
      "topSafeBottomY": metrics.topSafeBottomY,
      "notchWidth": metrics.notchWidth,
      "notchHeight": metrics.notchHeight,
      "hasHardwareNotch": metrics.hasHardwareNotch,
      "screenFrame": NSStringFromRect(metrics.screenFrame),
      "visibleFrame": NSStringFromRect(metrics.visibleFrame),
      "auxiliaryTopLeftArea": NSStringFromRect(metrics.auxiliaryTopLeftArea),
      "auxiliaryTopRightArea": NSStringFromRect(metrics.auxiliaryTopRightArea)
    ] as [String: Any]
    let stringDescription = String(describing: description)

    guard stringDescription != lastLoggedNotchDescription else {
      return
    }

    lastLoggedNotchDescription = stringDescription
    print("Cove notch metrics:", description)
  }

  private func logPanelFrame(_ frame: NSRect, reason: String) {
    print("Cove panel position:", [
      "reason": reason,
      "state": overlayState.rawValue,
      "frame": NSStringFromRect(frame)
    ])
  }
}

let app = NSApplication.shared
let delegate = AppDelegate()

app.delegate = delegate
withExtendedLifetime(delegate) {
  print("[Settings] AppDelegate lifetime pinned for application run loop:", String(describing: ObjectIdentifier(delegate)))
  app.run()
}
