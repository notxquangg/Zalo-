import SwiftUI

struct IncomingBannerView: View {
    let banner: IncomingBanner
    let open: () -> Void
    let dismiss: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {

                Portrait(
                    id: banner.chat.id,
                    name: banner.title,
                    url: banner.chat.avatar,
                    size: 46
                )

                VStack(
                    alignment: .leading,
                    spacing: 4
                ) {
                    HStack {
                        Text(banner.title)
                            .font(.system(
                                size: 15,
                                weight: .semibold
                            ))
                            .lineLimit(1)

                        Spacer()

                        Text("now")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Text(banner.preview)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(
                .regularMaterial,
                in: RoundedRectangle(
                    cornerRadius: 22,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: 22,
                    style: .continuous
                )
                .strokeBorder(
                    .white.opacity(0.18),
                    lineWidth: 0.5
                )
            }
            .shadow(
                color: .black.opacity(0.12),
                radius: 16,
                y: 7
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            "New message from \(banner.title): \(banner.preview)"
        )
        .accessibilityHint("Double tap to open conversation")
        .padding(.horizontal, 14)
        .transition(
            .move(edge: .top)
                .combined(with: .opacity)
        )
    }
}
