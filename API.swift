import Foundation
import UIKit

/// Represents an in-app notification banner shown when a message arrives while the app is active.
struct IncomingBanner: Identifiable, Equatable {
    let id: String
    let chat: Chat
    let title: String
    let preview: String
}

/// Extension providing the `notify(_:)` method on `Store`.
/// Integrate these stored properties (`primed`, `seen`, `current`, `incomingBanner`) into your `Store` class.
extension Store {
    private func notify(_ list: [Chat]) {
        if primed {
            for c in list {
                guard !c.lastOut,
                      !c.lastID.isEmpty,
                      seen[c.id] != c.lastID,
                      !c.muted else {
                    continue
                }

                let isViewingChat =
                    current?.id == c.id &&
                    UIApplication.shared.applicationState == .active

                guard !isViewingChat else {
                    continue
                }

                let who = Local.shared.name(c.id, c.name)

                let preview = c.isGroup && !c.lastFrom.isEmpty
                    ? "\(c.lastFrom): \(c.last)"
                    : c.last

                if UIApplication.shared.applicationState == .active {
                    incomingBanner = IncomingBanner(
                        id: c.lastID,
                        chat: c,
                        title: who,
                        preview: preview
                    )
                } else {
                    Notifier.shared.post(
                        title: who,
                        body: preview,
                        thread: c.id,
                        kind: c.kind
                    )
                }
            }
        }

        for c in list {
            seen[c.id] = c.lastID
        }

        primed = true

        let unread = list
            .filter { !$0.muted }
            .reduce(0) { $0 + $1.unread }

        Notifier.shared.badge(unread)
    }
}
