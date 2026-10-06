import SwiftUI

private enum NikiShellSection: String, CaseIterable, Identifiable {
    case home
    case chat

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home:
            return "circle.grid.2x2.fill"
        case .chat:
            return "message.fill"
        }
    }

    var label: String {
        switch self {
        case .home:
            return "Home"
        case .chat:
            return "Chat"
        }
    }
}

private struct NikiShellMessage: Identifiable {
    let id: UUID = UUID()
    let role: String
    let text: String
    let time: String
}

private let shellMessages: [NikiShellMessage] = [
    .init(role: "Agent", text: "I can help you organize work, review context, and keep the desktop flow focused.", time: "14:36"),
    .init(role: "You", text: "Show me the new mac shell.", time: "14:37"),
    .init(role: "Agent", text: "This first pass keeps the orb, dock, and a single chat sidebar without runtime logic.", time: "14:37"),
]

struct NikiNotchShellView: View {
    @State private var activeSection: NikiShellSection = .home
    @State private var isChatSidebarOpen = false
    @State private var chatTitle = "New chat"
    @State private var composerText = ""

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            NikiCanvasBackdrop()
                .ignoresSafeArea()

            HStack(spacing: 18) {
                shellCanvasPane

                if isChatSidebarOpen {
                    shellChatSidebar
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 22)
            .padding(.bottom, 104)

            VStack {
                Spacer()
                shellDock
            }
            .padding(.bottom, 24)
        }
        .preferredColorScheme(.dark)
        .animation(.spring(response: 0.36, dampingFraction: 0.84), value: isChatSidebarOpen)
    }

    private var shellCanvasPane: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.045),
                            Color.white.opacity(0.015)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.5), radius: 32, y: 22)

            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("AGENT")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .tracking(2.6)
                        .foregroundStyle(Color.white.opacity(0.5))
                    Text("macOS shell")
                        .font(.system(size: 42, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.96))
                    Text("Orb in the background, dock as navigation, and a chat sidebar as the first native surface.")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.62))
                        .frame(maxWidth: 480, alignment: .leading)
                }

                Spacer()

                HStack(alignment: .bottom, spacing: 24) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 30, style: .continuous)
                            .fill(Color.white.opacity(0.03))
                            .frame(width: 340, height: 340)
                        NikiOrbView(
                            state: .breathing,
                            accentHex: "#70c9ff",
                            size: 280,
                            speed: 0.72
                        )
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        shellInfoCard(
                            title: "Thinking Orb",
                            body: "One semantic presence shared by shell, chat, and notch."
                        )
                        shellInfoCard(
                            title: "Dock",
                            body: "Compact bottom navigation with Home and Chat."
                        )
                        shellInfoCard(
                            title: "Sidebar",
                            body: "Static chat-only surface for the first native pass."
                        )
                    }
                }
            }
            .padding(30)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func shellInfoCard(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
            Text(body)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(width: 260, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.035))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private var shellChatSidebar: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Chat")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .tracking(2.4)
                    .foregroundStyle(Color.white.opacity(0.5))

                TextField("New chat", text: $chatTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.94))
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 18)

            Divider().overlay(Color.white.opacity(0.08))

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(shellMessages) { message in
                        VStack(alignment: message.role == "You" ? .trailing : .leading, spacing: 6) {
                            Text(message.role)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .tracking(1.6)
                                .foregroundStyle(Color.white.opacity(0.42))

                            Text(message.text)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.white.opacity(0.86))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(message.role == "You" ? Color.white.opacity(0.09) : Color.white.opacity(0.045))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                                .stroke(Color.white.opacity(0.08), lineWidth: 1)
                                        )
                                )

                            Text(message.time)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.34))
                        }
                        .frame(maxWidth: .infinity, alignment: message.role == "You" ? .trailing : .leading)
                    }
                }
                .padding(24)
            }

            Divider().overlay(Color.white.opacity(0.08))

            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    shellComposerIcon("plus")

                    TextField("Ask anything", text: $composerText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))

                    shellComposerIcon("mic.fill")
                    shellComposerIcon("paperclip")
                    shellComposerIcon("sparkles")
                }
                .padding(.horizontal, 16)
                .frame(height: 52)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.white.opacity(0.04))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .stroke(Color.white.opacity(0.08), lineWidth: 1)
                        )
                )
            }
            .padding(18)
        }
        .frame(width: 430)
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Color.black.opacity(0.72))
                .overlay(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.6), radius: 30, y: 20)
        )
    }

    private func shellComposerIcon(_ name: String) -> some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.08))
                .frame(width: 30, height: 30)
            Image(systemName: name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.74))
        }
    }

    private var shellDock: some View {
        HStack(spacing: 6) {
            ForEach(NikiShellSection.allCases) { item in
                Button {
                    activeSection = item
                    if item == .chat {
                        isChatSidebarOpen = true
                    } else {
                        isChatSidebarOpen = false
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(activeSection == item ? Color.white.opacity(0.08) : Color.clear)
                            .frame(width: 40, height: 40)
                        Image(systemName: item.icon)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(activeSection == item ? .white.opacity(0.92) : .white.opacity(0.52))
                    }
                }
                .buttonStyle(.plain)
                .help(item.label)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            ZStack(alignment: .top) {
                Capsule(style: .continuous)
                    .fill(Color.black.opacity(0.68))
                Capsule(style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.08), Color.clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .padding(1)
                    .mask(
                        Rectangle()
                            .frame(height: 30)
                            .offset(y: -8)
                    )
            }
        )
        .shadow(color: .black.opacity(0.55), radius: 24, y: 14)
    }
}

private struct NikiCanvasBackdrop: View {
    var body: some View {
        ZStack {
            RadialGradient(
                colors: [
                    Color(red: 0.06, green: 0.14, blue: 0.24).opacity(0.65),
                    Color.clear
                ],
                center: .topLeading,
                startRadius: 40,
                endRadius: 640
            )

            RadialGradient(
                colors: [
                    Color(red: 0.12, green: 0.22, blue: 0.38).opacity(0.42),
                    Color.clear
                ],
                center: .bottomTrailing,
                startRadius: 40,
                endRadius: 760
            )

            NikiOrbView(
                state: .breathing,
                accentHex: "#70c9ff",
                size: 620,
                speed: 0.42
            )
                .blur(radius: 18)
                .opacity(0.46)
                .offset(x: -220, y: -40)
        }
    }
}
