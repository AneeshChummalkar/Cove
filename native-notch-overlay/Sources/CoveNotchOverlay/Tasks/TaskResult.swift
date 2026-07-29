enum TaskResult: Equatable {
  case status(String)
  case nativeCard(NativeCard)
  case conversation(String)
  case error(String)
}

struct NativeCard: Equatable {
  struct Item: Equatable {
    let label: String
    let value: String
  }

  let title: String
  let subtitle: String?
  let items: [Item]

  init(title: String, subtitle: String? = nil, items: [Item] = []) {
    self.title = title
    self.subtitle = subtitle
    self.items = items
  }
}
