import SwiftUI
import UIKit

// Pull your newest message down to unsend it; its text returns to the composer.
// Sending flies the bubble back out of the composer. All frames are global.

/// Timings and distances measured from the reference video.
private enum Pull {
    static let armAt: CGFloat = 56
    static let drop = Animation.spring(duration: 0.45, bounce: 0.12)
    static let back = Animation.spring(duration: 0.22, bounce: 0.15)
    static let fly = Animation.spring(duration: 0.45, bounce: 0.18)
    static let sweep = Animation.easeInOut(duration: 0.18)
    static let tail: CGFloat = 5
}

@MainActor
final class UnsendModel: ObservableObject {
    enum Phase { case idle, pulling, dropping, sending }

    @Published var phase = Phase.idle
    @Published var armed = false
    @Published var rect = CGRect.zero      // the flying bubble
    @Published var pale: CGFloat = 0       // 0 = solid accent, 1 = pale
    @Published var stretch: CGFloat = 0    // 0...1 over the drop
    @Published var covering = false        // bubble is over the composer
    @Published var selectRequest = 0
    @Published var text = ""
    @Published var messageID: String?
    var origin = CGRect.zero
    var field = CGRect.zero
    private var generation = 0

    func hides(_ id: String) -> Bool { phase != .idle && messageID == id }

    // MARK: Unsend

    func drag(_ m: Msg, from frame: CGRect, by t: CGSize) {
        // A pull whose row vanished never ended; don't let it block this one.
        if phase == .pulling, messageID != m.id { reset() }
        if phase == .idle {
            guard t.height > 0, t.height > abs(t.width) else { return }
            generation += 1
            origin = body(of: frame)
            rect = origin
            pale = 0; stretch = 0
            text = m.text
            messageID = m.id
            phase = .pulling
        }
        guard phase == .pulling, messageID == m.id else { return }
        rect = origin.offsetBy(dx: min(t.width, 0), dy: max(t.height, 0))
        if pale == 0, t.height > 4 { withAnimation(Pull.sweep) { pale = 1 } }
        let now = t.height >= Pull.armAt
        if now != armed {
            UIImpactFeedbackGenerator(style: now ? .medium : .light).impactOccurred()
            withAnimation(.easeOut(duration: 0.08)) { armed = now }
        }
        let over = rect.maxY > field.minY - 12
        if over != covering { withAnimation(.easeOut(duration: 0.12)) { covering = over } }
    }

    func release(_ unsend: @escaping () -> Void) {
        guard phase == .pulling else { return }
        let run = generation
        if !armed {
            withAnimation(Pull.back) { rect = origin; pale = 0; covering = false }
            after(0.22, run) { $0.reset() }
            return
        }
        if UIAccessibility.isReduceMotionEnabled {
            withAnimation(.easeOut(duration: 0.2)) { reset() }
            unsend()
            selectRequest += 1
            return
        }
        phase = .dropping
        let target = CGRect(x: field.minX + 6, y: field.midY - 15, width: origin.width, height: 30)
        withAnimation(Pull.drop) { rect = target; stretch = 1; armed = false }
        // Not tied to this animation: sending something else must not drop the recall.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: unsend)
        after(0.5, run) { model in
            model.reset()
            model.selectRequest += 1
        }
    }

    func cancel() {
        if phase == .pulling { armed = false; release {} }
    }

    /// The row being pulled left the screen or was replaced.
    func abandon(_ id: String) {
        if phase == .pulling, messageID == id { reset() }
    }

    // MARK: Send

    func beginSend(_ t: String) {
        guard !UIAccessibility.isReduceMotionEnabled, field != .zero else { return }
        generation += 1
        text = t
        messageID = nil
        rect = .zero
        pale = 1; stretch = 0
        phase = .sending
        after(0.8, generation) { $0.reset() }   // the row never appeared (failed, or scrolled away)
    }

    /// The new row has laid out: fly from the composer to it.
    func land(_ id: String, at frame: CGRect) {
        guard phase == .sending else { return }
        let target = body(of: frame)
        if messageID != nil {
            if messageID == id { withAnimation(Pull.fly) { rect = target } }   // the list is still settling
            return
        }
        messageID = id
        rect = CGRect(x: field.minX + 6, y: field.midY - target.height / 2, width: target.width, height: target.height)
        covering = true
        let run = generation
        DispatchQueue.main.async { [weak self] in
            guard let self, self.generation == run else { return }
            withAnimation(Pull.fly) { self.rect = target }
            withAnimation(Pull.sweep.delay(0.22)) { self.pale = 0 }
            withAnimation(.easeOut(duration: 0.15).delay(0.3)) { self.covering = false }
        }
        after(0.48, run) { $0.reset() }
    }

    // MARK: Helpers

    /// The bubble without its tail.
    private func body(of frame: CGRect) -> CGRect {
        CGRect(x: frame.minX, y: frame.minY, width: frame.width - Pull.tail, height: frame.height)
    }

    private func reset() {
        generation += 1
        phase = .idle
        armed = false
        covering = false
        messageID = nil
    }

    private func after(_ seconds: Double, _ run: Int, _ action: @escaping (UnsendModel) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.generation == run else { return }
            action(self)
        }
    }
}

// MARK: - Frame reporting

extension View {
    func onGlobalFrame(_ action: @escaping (CGRect) -> Void) -> some View {
        background {
            GeometryReader { geo in
                Color.clear
                    .onAppear { action(geo.frame(in: .global)) }
                    .onChange(of: geo.frame(in: .global)) { _, f in action(f) }
            }
        }
    }
}

// MARK: - The newest bubble

struct Pullable: ViewModifier {
    @ObservedObject var model: UnsendModel
    let m: Msg
    let unsend: () -> Void
    @State private var frame = CGRect.zero
    @GestureState private var touching = false

    var enabled: Bool { !m.pending && !m.recalled && m.type == "text" && m.url == nil && !m.text.isEmpty }

    func body(content: Content) -> some View {
        content
            .opacity(model.hides(m.id) || (model.phase == .sending && m.pending) ? 0 : 1)
            .onGlobalFrame { f in
                frame = f
                if m.pending || model.messageID == m.id { model.land(m.id, at: f) }
            }
            .highPriorityGesture(
                DragGesture(minimumDistance: 10, coordinateSpace: .global)
                    .updating($touching) { _, state, _ in state = true }
                    .onChanged { model.drag(m, from: frame, by: $0.translation) }
                    .onEnded { _ in model.release(unsend) },
                including: enabled ? .all : .subviews
            )
            .onDisappear { model.abandon(m.id) }
            // A gesture the system cancels never calls onEnded.
            .onChange(of: touching) { _, down in
                if !down { DispatchQueue.main.async { model.cancel() } }
            }
    }
}

/// Fades the "Delivered" line while a bubble is in the air.
struct HiddenWhilePulling: ViewModifier {
    @ObservedObject var model: UnsendModel
    func body(content: Content) -> some View {
        content.opacity(model.phase == .idle ? 1 : 0).animation(.easeOut(duration: 0.12), value: model.phase)
    }
}

// MARK: - Overlay

struct UnsendOverlay: View {
    @ObservedObject var model: UnsendModel
    @Environment(\.themeTint) var tint

    var body: some View {
        GeometryReader { geo in
            let space = geo.frame(in: .global)
            ZStack(alignment: .topLeading) {
                if model.phase == .pulling {
                    hint
                        .position(x: space.width / 2, y: model.origin.midY - space.minY - 4)
                        .transition(.opacity)
                }
                if model.phase != .idle, model.rect != .zero {
                    FlyingBubble(rect: model.rect.offsetBy(dx: -space.minX, dy: -space.minY),
                                 fieldTop: model.field.minY - space.minY,
                                 pale: model.pale,
                                 stretch: model.stretch,
                                 text: model.text,
                                 tint: tint)
                }
            }
            .animation(.easeOut(duration: 0.15), value: model.phase)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    var hint: some View {
        HStack(spacing: 7) {
            Image(systemName: model.armed ? "arrow.uturn.backward.circle.fill" : "arrow.down")
            Text(model.armed ? "Release to unsend" : "Pull to unsend")
        }
        .font(.system(size: 13, weight: model.armed ? .semibold : .medium))
        .foregroundStyle(model.armed ? tint : Theme.Palette.ink2)
        .id(model.armed)
        .transition(.opacity)
    }
}

/// A bubble that joins the composer with a liquid neck (blur + alpha threshold).
private struct FlyingBubble: View, Animatable {
    var rect: CGRect
    let fieldTop: CGFloat
    var pale: CGFloat
    var stretch: CGFloat
    let text: String
    let tint: Color

    var animatableData: AnimatablePair<CGRect.AnimatableData, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(rect.animatableData, AnimatablePair(pale, stretch)) }
        set {
            rect.animatableData = newValue.first
            pale = newValue.second.first
            stretch = newValue.second.second
        }
    }

    var body: some View {
        let bulge = sin(min(max(stretch, 0), 1) * .pi)
        let shape = rect.insetBy(dx: -rect.width * 0.18 * bulge, dy: 2 * bulge)
        let fade = 1 - max(0, min((stretch - 0.6) / 0.4, 1))
        let sweep = pale * 1.25 - 0.25
        let soft = tint.opacity(0.32)

        ZStack(alignment: .topLeading) {
            LinearGradient(stops: [
                .init(color: soft, location: min(max(sweep, 0), 1)),
                .init(color: tint, location: min(max(sweep + 0.25, 0), 1))
            ], startPoint: .leading, endPoint: .trailing)
                // Wider and taller than the bubble, so the neck is coloured too; the mask trims it.
                .frame(width: shape.width + 24, height: shape.height + 36)
                .position(x: shape.midX, y: shape.midY + 10)
                .mask { blob(shape) }
                .blur(radius: 5 * bulge)
                .opacity(fade)

            Text(text)
                .font(.body)
                .foregroundStyle(pale > 0.5 ? Theme.Palette.ink : Theme.Palette.onGlow)
                .frame(width: max(rect.width - 24, 1), height: rect.height, alignment: .leading)
                .position(x: rect.midX, y: rect.midY)
                .opacity(fade)
        }
    }

    func blob(_ shape: CGRect) -> some View {
        Canvas { context, _ in
            context.addFilter(.alphaThreshold(min: 0.5, color: .black))
            context.addFilter(.blur(radius: 6))
            context.drawLayer { layer in
                layer.fill(Path(roundedRect: shape, cornerRadius: min(18, shape.height / 2), style: .continuous),
                           with: .color(.black))
                let gap = fieldTop - shape.maxY
                if gap < 18, shape.minY < fieldTop {
                    let lip = CGRect(x: shape.minX - 8, y: fieldTop - 2, width: shape.width + 16, height: 12)
                    layer.fill(Path(roundedRect: lip, cornerRadius: 6), with: .color(.black))
                }
            }
        }
    }
}
