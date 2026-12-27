import SwiftUI

enum ControlTab: String, CaseIterable, Identifiable {
    case position = "위치/배치"
    case theme = "천장 테마"
    case color = "색감/카메라"

    var id: String { rawValue }
}

struct ContentView: View {
    @EnvironmentObject var settings: XRSettings
    @State private var selectedTab: ControlTab = .position

    var body: some View {
        ZStack {
            // 1. 풀스크린 AR 카메라 + 가상 천장 뷰
            ARStudioView()
                .ignoresSafeArea()
                .onTapGesture(count: 2) {
                    // 클린 HDMI 모드일 때 화면을 두 번 탭하면 컨트롤 복귀
                    if settings.isCleanHDMI {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            settings.isCleanHDMI = false
                        }
                    }
                }

            // 2. 방송 컨트롤 UI (클린 HDMI 모드가 꺼져 있을 때만 표시)
            if !settings.isCleanHDMI {
                VStack {
                    // 상단 상태 바
                    HStack {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(settings.isTrackingNormal ? Color.green : Color.orange)
                                .frame(width: 10, height: 10)
                            Text(settings.trackingStatus)
                                .font(.caption.bold())
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.65))
                        .cornerRadius(20)

                        Spacer()

                        Button(action: {
                            settings.triggerResetOrigin()
                        }) {
                            Label("원점 리셋", systemImage: "arrow.counterclockwise")
                                .font(.caption.bold())
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.red.opacity(0.75))
                                .cornerRadius(20)
                        }

                        Button(action: {
                            withAnimation {
                                settings.showControlPanel.toggle()
                            }
                        }) {
                            Image(systemName: settings.showControlPanel ? "sidebar.right" : "slider.horizontal.3")
                                .foregroundColor(.white)
                                .padding(8)
                                .background(Color.black.opacity(0.65))
                                .clipShape(Circle())
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    Spacer()

                    HStack(alignment: .bottom) {
                        // 좌측 하단: 클린 HDMI 모드 전환 버튼
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                settings.isCleanHDMI = true
                            }
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: "tv")
                                Text("클린 HDMI 송출 (UI 숨김)")
                                    .font(.caption.bold())
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Color.blue.opacity(0.85))
                            .cornerRadius(12)
                        }
                        .padding(.leading, 16)
                        .padding(.bottom, 16)

                        Spacer()

                        // 우측 컨트롤 패널
                        if settings.showControlPanel {
                            controlPanel
                                .frame(width: 310)
                                .padding(.trailing, 16)
                                .padding(.bottom, 16)
                        }
                    }
                }
            }
        }
    }

    private var controlPanel: some View {
        VStack(spacing: 12) {
            Picker("탭", selection: $selectedTab) {
                ForEach(ControlTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch selectedTab {
                    case .position:
                        sliderRow(title: "천장 높이 (Y)", value: $settings.heightY, range: 1.0...6.0, unit: "m")
                        sliderRow(title: "앞뒤 거리 (Z)", value: $settings.offsetZ, range: -8.0...2.0, unit: "m")
                        sliderRow(title: "좌우 이동 (X)", value: $settings.offsetX, range: -4.0...4.0, unit: "m")
                        sliderRow(title: "좌우 회전 (Yaw)", value: $settings.rotationYaw, range: -180...180, unit: "°")
                        sliderRow(title: "전체 크기 (Scale)", value: $settings.scale, range: 0.5...2.5, unit: "x")

                    case .theme:
                        ForEach(CeilingTheme.allCases) { theme in
                            Button(action: {
                                settings.theme = theme
                            }) {
                                HStack {
                                    Text(theme.rawValue)
                                        .font(.subheadline.bold())
                                    Spacer()
                                    if settings.theme == theme {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(.green)
                                    }
                                }
                                .foregroundColor(.white)
                                .padding(10)
                                .background(settings.theme == theme ? Color.blue.opacity(0.6) : Color.white.opacity(0.12))
                                .cornerRadius(8)
                            }
                        }

                    case .color:
                        sliderRow(title: "가상 천장 밝기", value: $settings.ceilingBrightness, range: 0.2...2.5, unit: "")
                        sliderRow(title: "가상 천장 색온도", value: $settings.colorTemperature, range: 3200...6500, unit: "K")
                        Divider().background(Color.white.opacity(0.3))
                        sliderRow(title: "카메라 노출 보정", value: $settings.exposureBias, range: -2.0...2.0, unit: "EV")
                        Toggle(isOn: $settings.lockWhiteBalance) {
                            Text("카메라 화이트밸런스 고정 (WB Lock)")
                                .font(.caption.bold())
                                .foregroundColor(.white)
                        }
                        .tint(.blue)
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(maxHeight: 220)
        }
        .padding(14)
        .background(Color.black.opacity(0.75))
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.15), lineWidth: 1)
        )
    }

    private func sliderRow(title: String, value: Binding<Float>, range: ClosedRange<Float>, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                    .font(.caption.bold())
                    .foregroundColor(.white)
                Spacer()
                Text(String(format: "%.2f%@", value.wrappedValue, unit))
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.cyan)
            }
            Slider(value: value, in: range)
                .tint(.cyan)
        }
    }
}
