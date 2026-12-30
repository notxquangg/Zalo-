import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// FusionModels.swift — the data layer the new UI renders.
// Self-contained on purpose: the new interface compiles and runs on its own,
// then you swap `FusionStore.sample` for your real API data.
// ─────────────────────────────────────────────────────────────────────────────

struct FusionMessage: Identifiable, Hashable {
    let id = UUID()
    var text: String
    var isMe: Bool
    var time: String
    var event: FusionEvent? = nil
}

enum FusionEvent: Hashable {
    case reminder, pin, friend, group, notice
}

struct FusionThread: Identifiable, Hashable {
    let id = UUID()
    var name: String
    var initials: String
    var pigment: Color
    var lastMessage: String
    var time: String
    var unread: Int = 0
    var messages: [FusionMessage] = []
}

struct FusionContact: Identifiable, Hashable {
    let id = UUID()
    var name: String
    var initials: String
    var pigment: Color
    var status: String
}

struct FusionDiscoverTile: Identifiable {
    let id = UUID()
    var title: String
    var subtitle: String
    var symbol: String
    var pigment: Color
}

// MARK: - Sample store

enum FusionStore {
    static let threads: [FusionThread] = [
        FusionThread(
            name: "Minh Anh", initials: "MA", pigment: Fx.violet,
            lastMessage: "Gửi mình ảnh mới nhất nhé!", time: "12:04", unread: 2,
            messages: [
                FusionMessage(text: "Bạn đã ghim một tin nhắn", isMe: false, time: "11:40", event: .pin),
                FusionMessage(text: "Hôm nay đi cà phê không?", isMe: false, time: "11:42"),
                FusionMessage(text: "Được đó, 3 giờ chiều nhé ☕️", isMe: true, time: "11:43"),
                FusionMessage(text: "Nhắc hẹn: 15:00 — Quán The Roast", isMe: false, time: "11:45", event: .reminder),
                FusionMessage(text: "Gửi mình ảnh mới nhất nhé!", isMe: false, time: "12:04")
            ]
        ),
        FusionThread(
            name: "Team Design", initials: "TD", pigment: Fx.mint,
            lastMessage: "Bản mới trông ổn hơn nhiều rồi", time: "11:20", unread: 5,
            messages: [
                FusionMessage(text: "Minh đã tham gia nhóm", isMe: false, time: "10:02", event: .group),
                FusionMessage(text: "Bản mới trông ổn hơn nhiều rồi", isMe: false, time: "11:20")
            ]
        ),
        FusionThread(
            name: "Bảo Trâm", initials: "BT", pigment: Fx.rose,
            lastMessage: "Ok, hẹn gặp lại nha", time: "Hôm qua",
            messages: [
                FusionMessage(text: "Ok, hẹn gặp lại nha", isMe: false, time: "21:10")
            ]
        ),
        FusionThread(
            name: "Gia đình", initials: "GĐ", pigment: Fx.sky,
            lastMessage: "Mẹ: Về ăn cơm nhé con", time: "Hôm qua",
            messages: [
                FusionMessage(text: "Mẹ: Về ăn cơm nhé con", isMe: false, time: "18:30")
            ]
        ),
        FusionThread(
            name: "Hoàng Nam", initials: "HN", pigment: Fx.amber,
            lastMessage: "Đã kết bạn với bạn", time: "T2",
            messages: [
                FusionMessage(text: "Hoàng Nam đã kết bạn với bạn", isMe: false, time: "09:00", event: .friend)
            ]
        )
    ]

    static let contacts: [FusionContact] = [
        FusionContact(name: "Minh Anh", initials: "MA", pigment: Fx.violet, status: "Đang hoạt động"),
        FusionContact(name: "Bảo Trâm", initials: "BT", pigment: Fx.rose, status: "Vừa xong"),
        FusionContact(name: "Hoàng Nam", initials: "HN", pigment: Fx.amber, status: "2 giờ trước"),
        FusionContact(name: "Thu Hà", initials: "TH", pigment: Fx.mint, status: "Đang hoạt động"),
        FusionContact(name: "Đức Anh", initials: "ĐA", pigment: Fx.sky, status: "Hôm qua"),
        FusionContact(name: "Lan Chi", initials: "LC", pigment: Fx.violet, status: "3 giờ trước")
    ]

    static let discover: [FusionDiscoverTile] = [
        FusionDiscoverTile(title: "Zalo Pay", subtitle: "Thanh toán nhanh", symbol: "creditcard.fill", pigment: Fx.sky),
        FusionDiscoverTile(title: "Nhắc hẹn", subtitle: "3 việc hôm nay", symbol: "bell.fill", pigment: Fx.amber),
        FusionDiscoverTile(title: "Kho ảnh", subtitle: "1.284 ảnh", symbol: "photo.on.rectangle.angled", pigment: Fx.violet),
        FusionDiscoverTile(title: "Nhóm", subtitle: "8 nhóm đang hoạt động", symbol: "person.3.fill", pigment: Fx.mint)
    ]
}
