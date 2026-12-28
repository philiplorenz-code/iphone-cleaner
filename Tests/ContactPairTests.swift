import Contacts
import Foundation

@main struct ContactPairTests {
  static func main() throws {
    // All cards are in memory. No permission request or contact store.
    func card(_ name: String, _ phone: String, _ mail: String) -> CNMutableContact {
      let c = CNMutableContact()
      c.givenName = name
      c.phoneNumbers = [
        CNLabeledValue(label: CNLabelWork, value: CNPhoneNumber(stringValue: phone))
      ]
      c.emailAddresses = [CNLabeledValue(label: CNLabelHome, value: mail as NSString)]
      return c
    }
    let a = card("A", "030 12345678", "a@example.org")
    let b = card("B", "+49 30 12345678", "b@example.org")
    let c = card("C", "123", "B@EXAMPLE.ORG")
    b.organizationName = "Studio"
    b.urlAddresses = [CNLabeledValue(label: CNLabelWork, value: "https://example.org")]
    let pairs = ContactPair.pairs([a, b, c])
    precondition(
      pairs.count == 2 && pairs[0].id == [a.identifier, b.identifier]
        && pairs[1].id == [b.identifier, c.identifier])
    let pair = pairs[0]
    let left = try pair.ordered(keeping: a.identifier)
    let right = try pair.ordered(keeping: b.identifier)
    precondition(left.remove.identifier == b.identifier && right.remove.identifier == a.identifier)
    do {
      _ = try pair.ordered(keeping: c.identifier)
      fatalError("unexpected selection")
    } catch PairFailure.changed {}
    let supplemented = ContactPair.supplement(left.keep, from: left.remove)
    precondition(
      supplemented.card.givenName == "A" && supplemented.card.organizationName == "Studio")
    precondition(
      supplemented.card.phoneNumbers.count == 1 && supplemented.card.emailAddresses.count == 2)
    precondition(supplemented.card.urlAddresses.count == 1 && supplemented.changes.count == 3)
    precondition(a.organizationName.isEmpty && a.emailAddresses.count == 1)
    b.emailAddresses = a.emailAddresses
    precondition(ContactPair.pairs([a, b]).count == 1)
    precondition(ContactPair.supplement(a, from: b).card.emailAddresses.count == 1)
    print("Contact pairing, selection and non-overwriting merge passed")
  }
}
