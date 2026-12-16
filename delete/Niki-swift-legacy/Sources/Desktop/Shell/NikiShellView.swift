import SwiftUI

struct NikiShellView: View {
    @EnvironmentObject private var appModel: NikiAppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dockVisible = false

    var body: some View {
        ZStack {
            companionBackground

            jarvisWorkspace

            if let selection = appModel.selection, selection == .settings {
                Color.black.opacity(0.46)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { appModel.selection = nil }

                NikiSidebarPanels(selection: selection)
                    .frame(width: min(NikiSidebarLayout.width, 620))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .padding(20)
                    .padding(.bottom, 70)
                    .transition(.scale(scale: 0.98).combined(with: .opacity))
            }

            VStack {
                Spacer()
                HStack(spacing: 10) {
                    Spacer()
                    NikiDockView(
                        selection: Binding(
                            get: { appModel.selection },
                            set: { appModel.selection = $0 }
                        )
                    )
                }
                .padding(.trailing, 14)
                .padding(.bottom, 10)
                .offset(x: dockVisible ? 0 : 28, y: dockVisible ? 0 : 20)
                .scaleEffect(dockVisible ? 1 : 0.94, anchor: .bottomTrailing)
                .opacity(dockVisible ? 1 : 0)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.9), value: appModel.selection)
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.88).delay(0.04)) {
                dockVisible = true
            }
        }
    }

    private var jarvisWorkspace: some View {
        VStack(spacing: 12) {
            workspaceHeader
            if !appModel.runtimeConnected { connectionCard }
            NikiChatSidebar().frame(maxWidth: 920, maxHeight: .infinity)
        }
        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 82)
    }

    private var workspaceHeader: some View {
        HStack(spacing: 12) {
            NikiOrbView(state: appModel.orbState, accentHex: appModel.orbAccentHex, size: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text("NIKI").font(.system(size: 11, weight: .bold, design: .rounded)).tracking(2.1)
                Text(appModel.runtimeConnected ? "PRESENTE · HERMES" : "BUSCANDO A HERMES")
                    .font(.system(size: 9, weight: .semibold, design: .rounded)).foregroundStyle(Color.white.opacity(0.40)).tracking(1.0)
            }
            Spacer()
            Text(appModel.runtimeConnected ? "Aquí" : "Sin conexión")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(appModel.runtimeConnected ? Color.mint.opacity(0.9) : Color.orange.opacity(0.9))
                .padding(.horizontal, 10).frame(height: 26).background(Capsule().fill(Color.white.opacity(0.05)))
        }
        .padding(.horizontal, 16).frame(height: 52)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.028)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.07)))
    }

    private var connectionCard: some View {
        let status = NikiConnectionPresentation.offline(backendURL: appModel.backendBaseURL)
        return HStack(spacing: 14) {
            Image(systemName: "bolt.horizontal.circle.fill").font(.system(size: 24)).foregroundStyle(Color.orange.opacity(0.9))
            VStack(alignment: .leading, spacing: 4) {
                Text(status.title).font(.system(size: 14, weight: .semibold))
                Text(status.detail).font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.52)).lineLimit(2)
            }
            Spacer(minLength: 12)
            Button(appModel.checkingConnection ? "Conectando…" : status.action ?? "Reintentar") { Task { await appModel.retryRuntimeConnection() } }
                .disabled(appModel.checkingConnection).buttonStyle(.plain).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.black.opacity(0.85)).padding(.horizontal, 13).frame(height: 32)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.92)))
        }
        .padding(14).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.orange.opacity(0.065)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.orange.opacity(0.14)))
    }

    private var companionBackground: some View {
        ZStack {
            Color(red: 0.027, green: 0.029, blue: 0.039)
            RadialGradient(
                colors: [Color(hex: appModel.orbAccentHex).opacity(0.12), .clear],
                center: .top,
                startRadius: 12,
                endRadius: 560
            )
        }
        .ignoresSafeArea()
    }
}
