import SwiftUI
import ARKit
import SceneKit
import AVFoundation

struct ARStudioView: UIViewRepresentable {
    @EnvironmentObject var settings: XRSettings

    func makeCoordinator() -> Coordinator {
        Coordinator(settings: settings)
    }

    func makeUIView(context: Context) -> ARSCNView {
        let view = ARSCNView(frame: .zero)
        view.delegate = context.coordinator
        view.session.delegate = context.coordinator
        view.automaticallyUpdatesLighting = false
        view.antialiasingMode = .multisampling4X
        view.contentScaleFactor = UIScreen.main.scale

        let scene = SCNScene()
        view.scene = scene

        context.coordinator.arView = view
        context.coordinator.startSession()
        context.coordinator.setupCeiling(in: scene)

        return view
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {
        context.coordinator.applySettings(settings)
    }

    final class Coordinator: NSObject, ARSCNViewDelegate, ARSessionDelegate {
        let settings: XRSettings
        weak var arView: ARSCNView?
        private var ceilingRootNode: SCNNode?
        private var lastResetID: UUID
        private var lastRebuildID: UUID
        private var lastTheme: CeilingTheme

        init(settings: XRSettings) {
            self.settings = settings
            self.lastResetID = settings.resetOriginTrigger
            self.lastRebuildID = settings.rebuildCeilingTrigger
            self.lastTheme = settings.theme
            super.init()
        }

        func startSession() {
            guard let arView = arView else { return }
            let config = ARWorldTrackingConfiguration()
            config.worldAlignment = .gravity
            config.planeDetection = [.horizontal]
            config.isAutoFocusEnabled = false
            arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
        }

        func setupCeiling(in scene: SCNScene) {
            ceilingRootNode?.removeFromParentNode()
            let node = CeilingBuilder.buildCeiling(
                theme: settings.theme,
                brightness: settings.ceilingBrightness,
                temperatureK: settings.colorTemperature
            )
            scene.rootNode.addChildNode(node)
            ceilingRootNode = node
            updateCeilingTransform()
        }

        func applySettings(_ newSettings: XRSettings) {
            // 원점 리셋 요청 처리
            if newSettings.resetOriginTrigger != lastResetID {
                lastResetID = newSettings.resetOriginTrigger
                startSession()
            }

            // 테마 변경 시 천장 재구성
            if newSettings.theme != lastTheme || newSettings.rebuildCeilingTrigger != lastRebuildID {
                lastTheme = newSettings.theme
                lastRebuildID = newSettings.rebuildCeilingTrigger
                if let scene = arView?.scene {
                    setupCeiling(in: scene)
                }
            }

            // 위치/회전/스케일 실시간 반영
            updateCeilingTransform()

            // 조명/색온도 실시간 반영
            if let root = ceilingRootNode {
                CeilingBuilder.updateLighting(
                    in: root,
                    brightness: newSettings.ceilingBrightness,
                    temperatureK: newSettings.colorTemperature
                )
            }

            // 카메라 노출/화이트밸런스 적용
            applyCameraToneSettings(
                exposureBias: newSettings.exposureBias,
                lockWB: newSettings.lockWhiteBalance
            )
        }

        private func updateCeilingTransform() {
            guard let node = ceilingRootNode else { return }
            node.position = SCNVector3(settings.offsetX, settings.heightY, settings.offsetZ)
            let radians = settings.rotationYaw * .pi / 180.0
            node.eulerAngles = SCNVector3(0, radians, 0)
            node.scale = SCNVector3(settings.scale, settings.scale, settings.scale)
        }

        private func applyCameraToneSettings(exposureBias: Float, lockWB: Bool) {
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                return
            }
            do {
                try device.lockForConfiguration()
                let clampedBias = max(device.minExposureTargetBias, min(device.maxExposureTargetBias, exposureBias))
                if abs(device.exposureTargetBias - clampedBias) > 0.05 {
                    device.setExposureTargetBias(clampedBias, completionHandler: nil)
                }
                let targetWB: AVCaptureDevice.WhiteBalanceMode = lockWB ? .locked : .continuousAutoWhiteBalance
                if device.whiteBalanceMode != targetWB && device.isWhiteBalanceModeSupported(targetWB) {
                    device.whiteBalanceMode = targetWB
                }
                device.unlockForConfiguration()
            } catch {
                // ARKit 세션 전환 중 잠금 실패 시 무시
            }
        }

        // MARK: - ARSessionDelegate
        func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
            DispatchQueue.main.async {
                switch camera.trackingState {
                case .normal:
                    self.settings.trackingStatus = "트래킹 정상 (LOCKED)"
                    self.settings.isTrackingNormal = true
                case .notAvailable:
                    self.settings.trackingStatus = "트래킹 불가"
                    self.settings.isTrackingNormal = false
                case .limited(let reason):
                    self.settings.isTrackingNormal = false
                    switch reason {
                    case .initializing:
                        self.settings.trackingStatus = "스튜디오 공간 스캔 중..."
                    case .excessiveMotion:
                        self.settings.trackingStatus = "주의: 지미집 이동이 너무 빠름"
                    case .insufficientFeatures:
                        self.settings.trackingStatus = "주의: 주변 특징점 부족"
                    case .relocalizing:
                        self.settings.trackingStatus = "위치 재인식 중..."
                    @unknown default:
                        self.settings.trackingStatus = "트래킹 제한됨"
                    }
                }
            }
        }
    }
}
