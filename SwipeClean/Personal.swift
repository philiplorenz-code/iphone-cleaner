import Photos
import SwiftUI

struct SuggestionDeck {
  let title: String
  let ids: [String]
}

extension Library {
  var inboxMarks: [Mark] { pending.filter { $0.inbox == true } }
  var learningEnabled: Bool {
    UserDefaults.standard.object(forKey: "personalHints") as? Bool ?? true
  }

  func category(_ item: PHAsset) -> String {
    if item.mediaSubtypes.contains(.videoScreenRecording) { return "Bildschirmvideos" }
    if item.mediaSubtypes.contains(.photoScreenshot) {
      if let hint = cache?.rows[item.localIdentifier]?.hint, hint.document {
        return "Screenshots · " + hint.tag
      }
      return "Screenshots"
    }
    if messengerIDs.contains(item.localIdentifier) { return "Messenger" }
    if item.mediaType == .video { return item.duration >= 60 ? "Lange Videos" : "Kurze Videos" }
    if blurry.contains(item.localIdentifier) { return "Unscharfe Fotos" }
    return item.live ? "Live Photos" : "Fotos"
  }

  func manualMark(_ item: PHAsset, _ choice: Choice, inbox: Bool = false) -> Mark {
    Mark(
      id: item.localIdentifier, choice: choice, edited: item.modificationDate,
      inbox: inbox, training: learningEnabled ? category(item) : nil,
      signals: learningEnabled ? signals(item) : nil, decided: Date())
  }

  func signals(_ item: PHAsset) -> [String] {
    guard let row = cache?.rows[item.localIdentifier] else { return [] }
    var features = (row.subjects ?? []).prefix(3).map { "Motiv · " + $0 }
    if let hint = row.hint, hint.document { features.append("Dokument · " + hint.tag) }
    return features
  }
  func prediction(_ item: PHAsset) -> Prediction? {
    guard learningEnabled, !item.isFavorite else { return nil }
    return Prediction.predict([category(item)] + signals(item), counts: model.counts)
  }

  func refreshModel() {
    var next = historyModel
    for mark in marks {
      if let group = mark.training {
        next.record(group, mark.choice.rawValue)
        for signal in mark.signals ?? [] { next.record(signal, mark.choice.rawValue) }
      }
    }
    model = next
  }

  func commitLearning(_ selection: [Mark]) {
    for mark in selection {
      if let group = mark.training {
        historyModel.record(group, mark.choice.rawValue)
        for signal in mark.signals ?? [] { historyModel.record(signal, mark.choice.rawValue) }
      }
    }
    UserDefaults.standard.set(try? JSONEncoder().encode(historyModel), forKey: "pastChoices")
  }

  func forgetLearning() {
    historyModel = PreferencesModel()
    UserDefaults.standard.removeObject(forKey: "pastChoices")
    marks = marks.map { mark in
      var copy = mark
      copy.training = nil
      copy.signals = nil
      return copy
    }
  }

  func hint(_ item: PHAsset) -> String? {
    guard learningEnabled, !item.isFavorite else { return nil }
    if let tip = prediction(item), let action = Choice(rawValue: tip.choice) {
      return
        "\(action.title) · Modellwert \(tip.percent) % · \(tip.evidence) (\(tip.count) Entscheidungen)"
    }
    let group = category(item)
    guard let tip = model.suggestion(group), let action = Choice(rawValue: tip.choice) else {
      return nil
    }
    return "\(action.title) · \(tip.percent) % deiner \(tip.total) Entscheidungen für \(group)"
  }
}
