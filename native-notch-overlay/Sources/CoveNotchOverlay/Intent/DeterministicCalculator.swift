import Foundation

enum DeterministicCalculationError: LocalizedError, Equatable {
  case invalidExpression
  case divisionByZero
  case nonFiniteResult

  var errorDescription: String? {
    switch self {
    case .invalidExpression:
      return "I couldn't calculate that expression."
    case .divisionByZero:
      return "That calculation divides by zero."
    case .nonFiniteResult:
      return "That calculation doesn't have a finite result."
    }
  }
}

/// A small arithmetic parser used before any model. It accepts only numbers,
/// parentheses, +, -, *, /, ^, and percentage-of expressions.
struct DeterministicCalculator {
  func isCalculationRequest(_ input: String) -> Bool {
    guard let candidate = candidate(in: input) else { return false }
    do {
      var parser = try Parser(candidate.expression)
      _ = try parser.parse()
      return true
    } catch DeterministicCalculationError.divisionByZero {
      return true
    } catch DeterministicCalculationError.nonFiniteResult {
      return true
    } catch {
      return false
    }
  }

  func calculate(_ input: String) -> Result<String, DeterministicCalculationError> {
    guard let candidate = candidate(in: input) else {
      return .failure(.invalidExpression)
    }

    do {
      var parser = try Parser(candidate.expression)
      let value = try parser.parse()
      guard value.isFinite else { return .failure(.nonFiniteResult) }
      return .success(format(value))
    } catch let error as DeterministicCalculationError {
      return .failure(error)
    } catch {
      return .failure(.invalidExpression)
    }
  }

  private func candidate(in input: String) -> (expression: String, explicit: Bool)? {
    var expression = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !expression.isEmpty else { return nil }

    while expression.last == "?" || expression.last == "." {
      expression.removeLast()
      expression = expression.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    let prefixes = [
      "what is ",
      "what's ",
      "calculate ",
      "compute ",
      "evaluate "
    ]
    let normalized = expression.lowercased()
    let matchedPrefix = prefixes.first(where: normalized.hasPrefix)
    if let matchedPrefix {
      expression = String(expression.dropFirst(matchedPrefix.count))
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    guard !expression.isEmpty else { return nil }
    let explicit = matchedPrefix != nil
    guard explicit || expression.rangeOfCharacter(
      from: CharacterSet(charactersIn: "+-*/^×÷%")
    ) != nil else {
      return nil
    }

    return (expression, explicit)
  }

  private func format(_ value: Double) -> String {
    let rounded = value.rounded()
    if abs(value - rounded) < 1e-12,
       rounded >= Double(Int64.min),
       rounded <= Double(Int64.max) {
      return String(Int64(rounded))
    }

    return String(format: "%.12g", locale: Locale(identifier: "en_US_POSIX"), value)
  }
}

private extension DeterministicCalculator {
  struct Parser {
    private enum Token: Equatable {
      case number(Double)
      case plus
      case minus
      case multiply
      case divide
      case power
      case percent
      case of
      case leftParenthesis
      case rightParenthesis
      case end
    }

    private let tokens: [Token]
    private var index = 0

    init(_ expression: String) throws {
      tokens = try Self.tokenize(expression) + [.end]
    }

    mutating func parse() throws -> Double {
      let value = try parseAddition()
      guard current == .end else {
        throw DeterministicCalculationError.invalidExpression
      }
      return value
    }

    private mutating func parseAddition() throws -> Double {
      var value = try parseMultiplication()
      while true {
        switch current {
        case .plus:
          advance()
          value += try parseMultiplication()
        case .minus:
          advance()
          value -= try parseMultiplication()
        default:
          return value
        }
      }
    }

    private mutating func parseMultiplication() throws -> Double {
      var value = try parseUnary()
      while true {
        switch current {
        case .multiply:
          advance()
          value *= try parseUnary()
        case .divide:
          advance()
          let divisor = try parseUnary()
          guard divisor != 0 else {
            throw DeterministicCalculationError.divisionByZero
          }
          value /= divisor
        case .of:
          advance()
          value *= try parseUnary()
        default:
          return value
        }
      }
    }

    private mutating func parseUnary() throws -> Double {
      switch current {
      case .plus:
        advance()
        return try parseUnary()
      case .minus:
        advance()
        return -(try parseUnary())
      default:
        return try parsePower()
      }
    }

    private mutating func parsePower() throws -> Double {
      var value = try parsePercentage()
      if current == .power {
        advance()
        value = Foundation.pow(value, try parseUnary())
      }
      return value
    }

    private mutating func parsePercentage() throws -> Double {
      var value = try parsePrimary()
      while current == .percent {
        advance()
        value /= 100
      }
      return value
    }

    private mutating func parsePrimary() throws -> Double {
      switch current {
      case .number(let value):
        advance()
        return value
      case .leftParenthesis:
        advance()
        let value = try parseAddition()
        guard current == .rightParenthesis else {
          throw DeterministicCalculationError.invalidExpression
        }
        advance()
        return value
      default:
        throw DeterministicCalculationError.invalidExpression
      }
    }

    private var current: Token { tokens[index] }

    private mutating func advance() {
      index += 1
    }

    private static func tokenize(_ expression: String) throws -> [Token] {
      var tokens: [Token] = []
      var index = expression.startIndex

      while index < expression.endIndex {
        let character = expression[index]
        if character.isWhitespace {
          index = expression.index(after: index)
          continue
        }

        if character.isNumber || character == "." {
          let start = index
          var hasDecimalPoint = character == "."
          index = expression.index(after: index)
          while index < expression.endIndex {
            let next = expression[index]
            if next.isNumber {
              index = expression.index(after: index)
            } else if next == ".", !hasDecimalPoint {
              hasDecimalPoint = true
              index = expression.index(after: index)
            } else {
              break
            }
          }
          guard let value = Double(expression[start..<index]) else {
            throw DeterministicCalculationError.invalidExpression
          }
          tokens.append(.number(value))
          continue
        }

        if character.isLetter {
          let start = index
          index = expression.index(after: index)
          while index < expression.endIndex, expression[index].isLetter {
            index = expression.index(after: index)
          }
          guard expression[start..<index].lowercased() == "of" else {
            throw DeterministicCalculationError.invalidExpression
          }
          tokens.append(.of)
          continue
        }

        let token: Token
        switch character {
        case "+": token = .plus
        case "-", "−": token = .minus
        case "*", "×": token = .multiply
        case "/", "÷": token = .divide
        case "^": token = .power
        case "%": token = .percent
        case "(": token = .leftParenthesis
        case ")": token = .rightParenthesis
        default: throw DeterministicCalculationError.invalidExpression
        }
        tokens.append(token)
        index = expression.index(after: index)
      }

      guard !tokens.isEmpty else {
        throw DeterministicCalculationError.invalidExpression
      }
      return tokens
    }
  }
}
