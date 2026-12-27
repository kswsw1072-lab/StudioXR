import Foundation
import Combine

enum CeilingTheme: String, CaseIterable, Identifiable {
    case modernDome = "모던 아치 돔"
    case glassSkylight = "글래스 스카이라이트"
    case broadcastLED = "방송용 LED 리브"

    var id: String { rawValue }
}

final class XRSettings: ObservableObject {
    // 천장 위치 및 크기 (미터 / 도 단위)
    @Published var heightY: Float = 2.6        // 바닥/기준점 대비 천장 높이
    @Published var offsetZ: Float = -3.0       // 카메라 앞쪽 거리
    @Published var offsetX: Float = 0.0        // 좌우 이동
    @Published var rotationYaw: Float = 0.0    // 좌우 회전 (-180 ~ 180)
    @Published var scale: Float = 1.0          // 전체 스케일

    // 테마
    @Published var theme: CeilingTheme = .modernDome

    // 색감 / 톤 매칭
    @Published var ceilingBrightness: Float = 1.0   // 0.2 ~ 2.5
    @Published var colorTemperature: Float = 5600.0 // 3200K ~ 6500K
    @Published var exposureBias: Float = 0.0        // -2.0 ~ +2.0
    @Published var lockWhiteBalance: Bool = false

    // UI 및 방송 상태
    @Published var isCleanHDMI: Bool = false
    @Published var showControlPanel: Bool = true
    @Published var trackingStatus: String = "트래킹 초기화 중..."
    @Published var isTrackingNormal: Bool = false

    // 트리거 신호 (원점 재설정)
    @Published var resetOriginTrigger: UUID = UUID()
    @Published var rebuildCeilingTrigger: UUID = UUID()

    func triggerResetOrigin() {
        resetOriginTrigger = UUID()
    }

    func triggerRebuildCeiling() {
        rebuildCeilingTrigger = UUID()
    }
}
