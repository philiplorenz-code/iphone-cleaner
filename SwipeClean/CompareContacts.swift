import Contacts
import ContactsUI
import SwiftUI

struct CompareContacts: View {
  let pair: ContactPair
  let store: CNContactStore
  let onSaved: (String) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var selected: String?
  @State private var copy = true
  @State private var confirm = false
  @State private var busy = false
  @State private var error = ""
  @State private var accounts = [String: String]()
  @State private var inspection: CNContact?

  private func label(_ c: CNContact) -> String {
    (c.identifier == pair.a.identifier ? "A · " : "B · ") + People.title(c)
  }
  private func card(_ c: CNContact) -> some View {
    let chosen = selected == c.identifier
    return Section {
      Button {
        selected = c.identifier
        copy = true
      } label: {
        HStack {
          Image(systemName: chosen ? "checkmark.circle.fill" : "circle").font(.title2)
          Text(label(c)).font(.headline).foregroundStyle(.primary)
          Spacer()
          Text(chosen ? "Bleibt" : "Behalten").font(.subheadline.bold())
        }.foregroundStyle(chosen ? Color.green : Color.accentColor)
      }.accessibilityValue(chosen ? "Ausgewählt" : "Nicht ausgewählt")
      if let account = accounts[c.identifier], !account.isEmpty {
        Label(account, systemImage: "person.crop.square").foregroundStyle(.secondary)
      }
      if !c.organizationName.isEmpty { Text(c.organizationName) }
      if !c.jobTitle.isEmpty { Text(c.jobTitle) }
      ForEach(c.phoneNumbers, id: \.identifier) {
        Label($0.value.stringValue, systemImage: "phone")
      }
      ForEach(c.emailAddresses, id: \.identifier) {
        Label($0.value as String, systemImage: "envelope")
      }
      ForEach(c.urlAddresses, id: \.identifier) { Label($0.value as String, systemImage: "link") }
      Button("Ganze Kontaktkarte ansehen") {
        do {
          inspection = try store.unifiedContact(
            withIdentifier: c.identifier,
            keysToFetch: [CNContactViewController.descriptorForRequiredKeys()])
        } catch { self.error = error.localizedDescription }
      }.font(.subheadline)
    }
  }

  var body: some View {
    ScrollViewReader { reader in
      List {
        Section {
          Text("Welche Karte möchtest du behalten?").font(.headline)
          Text("Gemeinsam · " + pair.shared.joined(separator: " · ")).font(.subheadline)
          Text(
            "Auch verschiedene Personen können eine Nummer oder Adresse teilen. Wähle A oder B und prüfe beide Karten."
          ).font(.footnote).foregroundStyle(.secondary)
        }
        card(pair.a)
        card(pair.b)
        if let selected, let choice = try? pair.ordered(keeping: selected) {
          let changes = ContactPair.supplement(choice.keep, from: choice.remove).changes
          Text("Auswahl prüfen").font(.headline).id("review")
          if !changes.isEmpty {
            Section {
              Toggle("Fehlende Angaben übernehmen", isOn: $copy)
              if copy {
                ForEach(changes.indices, id: \.self) { i in
                  Label(changes[i], systemImage: "plus.circle").font(.subheadline)
                }
                Button("Nur ergänzen und beide behalten") {
                  save(id: selected, copy: true, delete: false)
                }
              }
            } header: {
              Text("Ergänzungen für " + label(choice.keep))
            } footer: {
              Text(
                "Vorhandene Angaben bleiben unverändert. Nur die angezeigten Ergänzungen werden kopiert."
              )
            }
          }
          Section {
            Label("Bleibt · " + label(choice.keep), systemImage: "checkmark.circle.fill")
              .foregroundStyle(.green)
            Label("Wird gelöscht · " + label(choice.remove), systemImage: "trash").foregroundStyle(
              .red)
            Text(
              "Nicht übernommene Daten wie Adressen, Fotos, Geburtstage und Notizen gehen mit der Karte verloren. Das Löschen kann sich auf andere Geräte synchronisieren."
            ).font(.footnote)
            Button(
              "Karte \(choice.remove.identifier == pair.a.identifier ? "A":"B") löschen …",
              role: .destructive
            ) { confirm = true }
            .confirmationDialog(
              "Nur \(label(choice.remove)) löschen?", isPresented: $confirm,
              titleVisibility: .visible
            ) {
              Button(
                "Karte \(choice.remove.identifier == pair.a.identifier ? "A":"B") löschen",
                role: .destructive
              ) {
                save(id: selected, copy: copy && !changes.isEmpty, delete: true)
              }
              Button("Abbrechen", role: .cancel) {}
            } message: {
              Text(
                "\(label(choice.keep)) bleibt erhalten. "
                  + (copy && !changes.isEmpty
                    ? "Die angezeigten Ergänzungen werden übernommen."
                    : "Es werden keine Angaben kopiert.")
                  + " Dies kann auch synchronisierte Geräte betreffen.")
            }
          }
        }
        if !error.isEmpty { Text(error).foregroundStyle(.red) }
        Button("Beide unverändert behalten") { dismiss() }
      }.navigationTitle("Dubletten vergleichen").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
          if let selected, let keep = try? pair.ordered(keeping: selected) {
            Button {
              withAnimation { reader.scrollTo("review", anchor: .top) }
            } label: {
              Label(
                "Karte " + (keep.keep.identifier == pair.a.identifier ? "A" : "B")
                  + " behalten · Auswahl prüfen", systemImage: "arrow.down.circle"
              )
              .frame(maxWidth: .infinity).padding(.vertical, 4)
            }.buttonStyle(.borderedProminent).padding().background(.bar)
          }
        }
        .disabled(busy).interactiveDismissDisabled(busy).navigationBarBackButtonHidden(busy)
        .overlay {
          if busy {
            ProgressView("Kontakte prüfen …").padding().background(
              .regularMaterial, in: RoundedRectangle(cornerRadius: 16))
          }
        }
        .sheet(
          isPresented: Binding(get: { inspection != nil }, set: { if !$0 { inspection = nil } })
        ) {
          if let inspection {
            NavigationStack {
              ReadOnlyCard(contact: inspection, store: store)
                .toolbar { Button("Fertig") { self.inspection = nil } }
            }
          }
        }
        .task {
          let ids = pair.id
          accounts = await Task.detached {
            let source = CNContactStore()
            var names = [String: String]()
            for id in ids {
              let predicate = CNContainer.predicateForContainerOfContact(withIdentifier: id)
              names[id] = try? source.containers(matching: predicate).map(\.name).joined(
                separator: ", ")
            }
            return names
          }.value
        }
    }
  }
  private func save(id: String, copy: Bool, delete: Bool) {
    guard !busy else { return }
    busy = true
    error = ""
    Task {
      defer { busy = false }
      do {
        try await Task.detached { [pair] in
          try pair.save(in: CNContactStore(), keeping: id, copy: copy, delete: delete)
        }.value
        onSaved(
          delete
            ? "Eine Dublette wurde gelöscht. Die gewählte Karte bleibt erhalten."
            : "Angaben ergänzt. Beide Kontakte bleiben erhalten.")
        dismiss()
      } catch { self.error = error.localizedDescription }
    }
  }
}

private struct ReadOnlyCard: UIViewControllerRepresentable {
  let contact: CNContact
  let store: CNContactStore
  func makeUIViewController(context: Context) -> CNContactViewController {
    let view = CNContactViewController(for: contact)
    view.contactStore = store
    view.allowsEditing = false
    view.allowsActions = false
    return view
  }
  func updateUIViewController(_ view: CNContactViewController, context: Context) {}
}
