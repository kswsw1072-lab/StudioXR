import SwiftUI
import ARKit
import SceneKit
import PhotosUI

// MARK: - XR 설정 모델
class StudioXRSettings: ObservableObject {
    // 배치 및 곡면 형태
    @Published var radius: Float = 6.0          // 아이라이트 반지름 (m)
    @Published var posY: Float = 3.2            // 바닥 기준 아이라이트 상단 높이 (m)
    @Published var ceilingHeight: Float = 4.5   // 확장 천장 높이 (m)
    @Published var arcAngle: Float = 160.0      // 좌우 곡면 각도 (도)
    @Published var domeCurve: Float = 0.55      // 상단 돔 굽힘 정도 (0~1)
    @Published var yawOffset: Float = 0.0       // 좌우 미세 회전 (도)

    // 경계선 및 색감
    @Published var cropBottom: Float = 0.25     // 하단 자르기 (0~0.7)
    @Published var feather: Float = 0.12        // 하단 경계 페더링 (0~0.5)
    @Published var brightness: Float = 1.0      // 밝기 (0.3~2.0)
    @Published var warmth: Float = 0.0          // 색온도 (-1.0 차갑게 ~ 1.0 따뜻하게)

    // 카메라 및 가이드
    @Published var zoomScale: CGFloat = 1.0     // 1.0x ~ 2.0x
    @Published var showGuideLine: Bool = true   // 하단 맞춤용 초록 가이드선

    // 3점 공간 캘리브레이션 상태
    @Published var isCalibrating: Bool = false
    @Published var calibrationStep: Int = 0     // 0: 왼쪽, 1: 중앙, 2: 오른쪽
    @Published var calibrationStatus: String = ""

    // 커스텀 이미지 & 리셋 트리거
    @Published var customImage: UIImage? = nil
    @Published var resetTrigger: Int = 0
}

// MARK: - 메인 화면
struct ContentView: View {
    @StateObject private var settings = StudioXRSettings()
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var showControls: Bool = true
    @State private var activeTab: Int = 0

    var body: some View {
        ZStack {
            // 1. ARKit + SceneKit 뷰 (16:9 풀스크린 + 줌)
            ARStudioViewContainer(settings: settings)
                .scaleEffect(settings.zoomScale)
                .clipped()
                .ignoresSafeArea()
                .onTapGesture(count: 2) {
                    if !settings.isCalibrating {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showControls.toggle()
                        }
                    }
                }

            // 2. 3점 캘리브레이션 안내 배너
            if settings.isCalibrating {
                VStack {
                    HStack(spacing: 12) {
                        Image(systemName: "scope")
                            .foregroundColor(.yellow)
                        Text(calibrationPromptText)
                            .font(.subheadline.bold())
                            .foregroundColor(.white)
                        Button("취소") {
                            settings.isCalibrating = false
                            settings.calibrationStep = 0
                        }
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.red.opacity(0.8))
                        .foregroundColor(.white)
                        .cornerRadius(6)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.8))
                    .cornerRadius(12)
                    .padding(.top, 16)
                    Spacer()
                }
            }

            // 3. 컨트롤 오버레이 (클린 피드 또는 캘리브레이션 중 숨김)
            if showControls && !settings.isCalibrating {
                HStack {
                    // 왼쪽 상단: 빠른 액션 버튼
                    VStack(alignment: .leading, spacing: 10) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Label("배경 이미지 불러오기", systemImage: "photo.on.rectangle.angled")
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(.ultraThinMaterial)
                                .cornerRadius(8)
                        }

                        Button {
                            settings.isCalibrating = true
                            settings.calibrationStep = 0
                            settings.calibrationStatus = ""
                        } label: {
                            Label("3점 공간 맞추기 (자동)", systemImage: "viewfinder.circle.fill")
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color.blue.opacity(0.85))
                                .foregroundColor(.white)
                                .cornerRadius(8)
                        }

                        Button {
                            settings.resetTrigger += 1
                        } label: {
                            Label("정면 위치 초기화", systemImage: "arrow.counterclockwise")
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(.ultraThinMaterial)
                                .cornerRadius(8)
                        }

                        Button {
                            withAnimation { showControls = false }
                        } label: {
                            Label("클린 피드 (UI 숨김)", systemImage: "eye.slash")
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color.red.opacity(0.75))
                                .foregroundColor(.white)
                                .cornerRadius(8)
                        }

                        if !settings.calibrationStatus.isEmpty {
                            Text(settings.calibrationStatus)
                                .font(.caption2.bold())
                                .foregroundColor(.green)
                                .padding(6)
                                .background(Color.black.opacity(0.6))
                                .cornerRadius(6)
                        }

                        Spacer()
                        Text("화면 더블탭: UI 숨기기/보이기")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.7))
                            .padding(6)
                            .background(Color.black.opacity(0.4))
                            .cornerRadius(6)
                    }
                    .padding(.leading, 16)
                    .padding(.vertical, 16)

                    Spacer()

                    // 오른쪽 사이드 컨트롤 패널
                    VStack(spacing: 10) {
                        Picker("", selection: $activeTab) {
                            Text("곡면 배치").tag(0)
                            Text("경계/색감").tag(1)
                            Text("카메라").tag(2)
                        }
                        .pickerStyle(.segmented)

                        ScrollView {
                            VStack(spacing: 12) {
                                if activeTab == 0 {
                                    SliderRow(title: "거리(반지름)", value: $settings.radius, range: 2.0...20.0, format: "%.2fm")
                                    SliderRow(title: "경계 높이(Y)", value: $settings.posY, range: 0.0...6.0, format: "%.2fm")
                                    SliderRow(title: "천장 높이", value: $settings.ceilingHeight, range: 1.5...10.0, format: "%.1fm")
                                    SliderRow(title: "좌우 폭(각도)", value: $settings.arcAngle, range: 60...240, format: "%.0f°")
                                    SliderRow(title: "천장 돔 굽힘", value: $settings.domeCurve, range: 0.0...1.0, format: "%.2f")
                                    SliderRow(title: "좌우 회전", value: $settings.yawOffset, range: -90...90, format: "%.1f°")
                                } else if activeTab == 1 {
                                    SliderRow(title: "하단 자르기", value: $settings.cropBottom, range: 0.0...0.7, format: "%.0f%%", multiplier: 100)
                                    SliderRow(title: "경계 페더링", value: $settings.feather, range: 0.0...0.5, format: "%.0f%%", multiplier: 100)
                                    SliderRow(title: "밝기", value: $settings.brightness, range: 0.3...2.0, format: "%.2f")
                                    SliderRow(title: "색온도", value: $settings.warmth, range: -1.0...1.0, format: "%.2f")
                                    Toggle("하단 맞춤 가이드선", isOn: $settings.showGuideLine)
                                        .font(.caption)
                                        .tint(.green)
                                } else {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text("디지털 줌 (16:9 최대 화각 기준)")
                                                .font(.caption)
                                            Spacer()
                                            Text(String(format: "%.2fx", settings.zoomScale))
                                                .font(.caption.monospacedDigit())
                                        }
                                        Slider(value: $settings.zoomScale, in: 1.0...2.0)
                                    }
                                    Text("• [3점 공간 맞추기]로 아이라이트 앞 바닥 3곳을 찍으면 실제 거리와 곡률이 자동 고정됩니다.\n• 경계 높이(Y)를 실제 상단보다 10cm 낮추고 페더링을 주면 스윙 시 틈이 안 보입니다.")
                                        .font(.caption2)
                                        .foregroundColor(.white.opacity(0.75))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(12)
                    .frame(width: 265)
                    .background(.ultraThinMaterial)
                    .cornerRadius(14)
                    .padding(.trailing, 16)
                    .padding(.vertical, 16)
                }
            }
        }
        .onChange(of: selectedPhotoItem) { newItem in
            guard let item = newItem else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await MainActor.run {
                        settings.customImage = image
                    }
                }
            }
        }
    }

    private var calibrationPromptText: String {
        switch settings.calibrationStep {
        case 0: return "1/3: 아이라이트 [왼쪽 끝] 바닥(또는 하단)을 터치하세요"
        case 1: return "2/3: 아이라이트 [정중앙] 바닥(또는 하단)을 터치하세요"
        default: return "3/3: 아이라이트 [오른쪽 끝] 바닥(또는 하단)을 터치하세요"
        }
    }
}

struct SliderRow: View {
    let title: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let format: String
    var multiplier: Float = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.caption)
                Spacer()
                Text(String(format: format, value * multiplier))
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.yellow)
            }
            Slider(value: $value, in: range)
                .tint(.cyan)
        }
    }
}

// MARK: - ARSCNView 래퍼
struct ARStudioViewContainer: UIViewRepresentable {
    @ObservedObject var settings: StudioXRSettings

    func makeCoordinator() -> Coordinator {
        Coordinator(settings: settings)
    }

    func makeUIView(context: Context) -> ARSCNView {
        let arView = ARSCNView(frame: .zero)
        arView.automaticallyUpdatesLighting = false
        arView.autoenablesDefaultLighting = false
        arView.contentMode = .scaleAspectFill

        let scene = SCNScene()
        arView.scene = scene

        // ARKit 16:9 최대 화각 포맷 + 바닥/벽 평면 감지 활성화
        let config = ARWorldTrackingConfiguration()
        config.worldAlignment = .gravity
        config.planeDetection = [.horizontal, .vertical]
        if let wide16x9 = ARWorldTrackingConfiguration.supportedVideoFormats
            .filter({ abs(($0.imageResolution.width / $0.imageResolution.height) - (16.0 / 9.0)) < 0.05 })
            .sorted(by: { $0.imageResolution.width > $1.imageResolution.width })
            .first {
            config.videoFormat = wide16x9
        }
        arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])

        // 3점 캘리브레이션용 탭 제스처
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        arView.addGestureRecognizer(tap)
        context.coordinator.tapGesture = tap
        context.coordinator.arView = arView
        context.coordinator.setupScene(in: arView)

        return arView
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {
        context.coordinator.update(from: settings, in: uiView)
    }

    // MARK: - 3D 곡면 돔 & 3점 캘리브레이션 엔진
    class Coordinator: NSObject {
        private var settings: StudioXRSettings
        weak var arView: ARSCNView?
        weak var tapGesture: UITapGestureRecognizer?

        private let anchorNode = SCNNode()
        private let canopyNode = SCNNode()
        private let guideNode = SCNNode()
        private let canopyMaterial = SCNMaterial()

        private var calibrationPoints: [SIMD3<Float>] = []
        private var markerNodes: [SCNNode] = []

        private var lastResetTrigger: Int = 0
        private var lastImageId: ObjectIdentifier? = nil
        private var lastGeomKey: String = ""
        private var wasCalibrating: Bool = false

        init(settings: StudioXRSettings) {
            self.settings = settings
        }

        func setupScene(in arView: ARSCNView) {
            canopyMaterial.lightingModel = .constant
            canopyMaterial.isDoubleSided = true
            canopyMaterial.blendMode = .alpha
            canopyMaterial.writesToDepthBuffer = false
            canopyMaterial.diffuse.contents = makeDefaultPlaceholderImage()
            canopyMaterial.diffuse.wrapS = .clamp
            canopyMaterial.diffuse.wrapT = .clamp

            let fragmentShader = """
            uniform float uCropBottom;
            uniform float uFeather;
            uniform float uBrightness;
            uniform float uWarmth;

            #pragma body
            float maxV = max(1.0 - uCropBottom, 0.01);
            float bottomDist = clamp((maxV - _surface.diffuseTexcoord.y) / maxV, 0.0, 1.0);
            float alphaFade = 1.0;
            if (uFeather > 0.001) {
                alphaFade = smoothstep(0.0, uFeather, bottomDist);
            }
            vec3 col = _output.color.rgb * uBrightness;
            col.r *= (1.0 + uWarmth * 0.25);
            col.b *= (1.0 - uWarmth * 0.25);
            _output.color = vec4(clamp(col, 0.0, 1.0), _output.color.a * alphaFade);
            """
            canopyMaterial.shaderModifiers = [.fragment: fragmentShader]

            anchorNode.addChildNode(canopyNode)
            anchorNode.addChildNode(guideNode)
            arView.scene.rootNode.addChildNode(anchorNode)

            rebuildGeometryIfNeeded(settings: settings)
            updateMaterialUniforms(settings: settings)
        }

        func update(from s: StudioXRSettings, in arView: ARSCNView) {
            // 캘리브레이션 모드 진입/종료 처리
            tapGesture?.isEnabled = s.isCalibrating
            if s.isCalibrating && !wasCalibrating {
                clearMarkers()
                calibrationPoints.removeAll()
            } else if !s.isCalibrating && wasCalibrating {
                clearMarkers()
            }
            wasCalibrating = s.isCalibrating

            // 정면 위치 초기화
            if s.resetTrigger != lastResetTrigger {
                lastResetTrigger = s.resetTrigger
                recenterAnchor(in: arView)
            }

            // 커스텀 이미지 교체
            if let img = s.customImage {
                let id = ObjectIdentifier(img)
                if id != lastImageId {
                    lastImageId = id
                    canopyMaterial.diffuse.contents = img
                }
            }

            // 위치 및 회전 업데이트
            canopyNode.position = SCNVector3(0, s.posY, 0)
            canopyNode.eulerAngles.y = s.yawOffset * .pi / 180.0
            guideNode.position = canopyNode.position
            guideNode.eulerAngles = canopyNode.eulerAngles
            guideNode.isHidden = !s.showGuideLine

            rebuildGeometryIfNeeded(settings: s)
            updateMaterialUniforms(settings: s)
        }

        // 3점 터치 처리
        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard settings.isCalibrating, let arView = arView else { return }
            let location = gesture.location(in: arView)

            // 1순위: 감지된 평면(바닥/벽), 2순위: 추정 평면
            var hitPos: SIMD3<Float>? = nil
            if let query = arView.raycastQuery(from: location, allowing: .existingPlaneGeometry, alignment: .any),
               let result = arView.session.raycast(query).first {
                let t = result.worldTransform.columns.3
                hitPos = SIMD3<Float>(t.x, t.y, t.z)
            } else if let query = arView.raycastQuery(from: location, allowing: .estimatedPlane, alignment: .any),
                      let result = arView.session.raycast(query).first {
                let t = result.worldTransform.columns.3
                hitPos = SIMD3<Float>(t.x, t.y, t.z)
            }

            guard let point = hitPos else { return }

            calibrationPoints.append(point)
            addMarker(at: point, step: calibrationPoints.count - 1, in: arView)

            if calibrationPoints.count < 3 {
                DispatchQueue.main.async {
                    self.settings.calibrationStep = self.calibrationPoints.count
                }
            } else {
                applyThreePointCalibration(points: calibrationPoints)
            }
        }

        private func addMarker(at pos: SIMD3<Float>, step: Int, in arView: ARSCNView) {
            let sphere = SCNSphere(radius: 0.08)
            let mat = SCNMaterial()
            mat.lightingModel = .constant
            mat.diffuse.contents = [UIColor.red, UIColor.yellow, UIColor.green][min(step, 2)]
            sphere.materials = [mat]

            let node = SCNNode(geometry: sphere)
            node.position = SCNVector3(pos.x, pos.y, pos.z)
            arView.scene.rootNode.addChildNode(node)
            markerNodes.append(node)
        }

        private func clearMarkers() {
            markerNodes.forEach { $0.removeFromParentNode() }
            markerNodes.removeAll()
        }

        // 3개의 실제 공간 좌표로 원의 중심(곡률)과 반지름 자동 계산
        private func applyThreePointCalibration(points: [SIMD3<Float>]) {
            let p1 = points[0], p2 = points[1], p3 = points[2]
            let avgY = (p1.y + p2.y + p3.y) / 3.0

            let x1 = p1.x, z1 = p1.z
            let x2 = p2.x, z2 = p2.z
            let x3 = p3.x, z3 = p3.z

            let d = 2.0 * (x1 * (z2 - z3) + x2 * (z3 - z1) + x3 * (z1 - z2))

            var centerX: Float = 0
            var centerZ: Float = 0
            var calcRadius: Float = 6.0

            if abs(d) > 0.001 {
                let sq1 = x1 * x1 + z1 * z1
                let sq2 = x2 * x2 + z2 * z2
                let sq3 = x3 * x3 + z3 * z3
                centerX = (sq1 * (z2 - z3) + sq2 * (z3 - z1) + sq3 * (z1 - z2)) / d
                centerZ = (sq1 * (x3 - x2) + sq2 * (x1 - x3) + sq3 * (x2 - x1)) / d
                calcRadius = hypot(x2 - centerX, z2 - centerZ)
            } else {
                // 거의 직선인 경우 반지름 15m로 보정
                let dx = x3 - x1
                let dz = z3 - z1
                let len = max(hypot(dx, dz), 0.001)
                let nx = -dz / len
                let nz = dx / len
                calcRadius = 15.0
                centerX = x2 - nx * calcRadius
                centerZ = z2 - nz * calcRadius
            }

            let clampedR = min(max(calcRadius, 2.0), 20.0)
            let dirX = x2 - centerX
            let dirZ = z2 - centerZ
            let yaw = atan2(-dirX, -dirZ)

            // 좌우 폭(각도) 계산
            let a1 = atan2(x1 - centerX, z1 - centerZ)
            let a3 = atan2(x3 - centerX, z3 - centerZ)
            var spanDeg = abs(a3 - a1) * 180.0 / .pi
            if spanDeg > 180 { spanDeg = 360 - spanDeg }
            let clampedArc = min(max(spanDeg + 25.0, 60.0), 240.0)

            anchorNode.position = SCNVector3(centerX, avgY, centerZ)
            anchorNode.eulerAngles = SCNVector3(0, yaw, 0)

            DispatchQueue.main.async {
                self.settings.radius = clampedR
                self.settings.arcAngle = clampedArc
                self.settings.yawOffset = 0.0
                self.settings.isCalibrating = false
                self.settings.calibrationStep = 0
                self.settings.calibrationStatus = String(format: "공간 맞춤 완료 (반지름 %.2fm)", clampedR)
            }
        }

        private func recenterAnchor(in arView: ARSCNView) {
            guard let frame = arView.session.currentFrame else { return }
            let t = frame.camera.transform
            let camPos = SIMD3<Float>(t.columns.3.x, t.columns.3.y, t.columns.3.z)
            let forward = SIMD3<Float>(-t.columns.2.x, 0, -t.columns.2.z)
            let yaw = atan2(-forward.x, -forward.z)

            anchorNode.position = SCNVector3(camPos.x, camPos.y - 1.5, camPos.z)
            anchorNode.eulerAngles = SCNVector3(0, yaw, 0)
        }

        private func updateMaterialUniforms(settings s: StudioXRSettings) {
            let scaleV = max(1.0 - s.cropBottom, 0.05)
            canopyMaterial.diffuse.contentsTransform = SCNMatrix4MakeScale(1.0, scaleV, 1.0)
            canopyMaterial.setValue(NSNumber(value: s.cropBottom), forKey: "uCropBottom")
            canopyMaterial.setValue(NSNumber(value: s.feather), forKey: "uFeather")
            canopyMaterial.setValue(NSNumber(value: s.brightness), forKey: "uBrightness")
            canopyMaterial.setValue(NSNumber(value: s.warmth), forKey: "uWarmth")
        }

        private func rebuildGeometryIfNeeded(settings s: StudioXRSettings) {
            let key = String(format: "%.2f_%.2f_%.1f_%.2f", s.radius, s.ceilingHeight, s.arcAngle, s.domeCurve)
            guard key != lastGeomKey else { return }
            lastGeomKey = key

            let cols = 48
            let rows = 24
            let arcRad = s.arcAngle * .pi / 180.0

            var vertices: [SCNVector3] = []
            var uvs: [CGPoint] = []
            var indices: [UInt32] = []

            for r in 0...rows {
                let t = Float(r) / Float(rows)
                let curR = s.radius * (1.0 - s.domeCurve * 0.72 * (t * t))
                let curY = s.ceilingHeight * (t * (1.0 - 0.25 * s.domeCurve) + sin(t * .pi * 0.5) * 0.25 * s.domeCurve)

                for c in 0...cols {
                    let u = Float(c) / Float(cols)
                    let angle = (u - 0.5) * arcRad
                    let x = curR * sin(angle)
                    let z = -curR * cos(angle)

                    vertices.append(SCNVector3(x, curY, z))
                    uvs.append(CGPoint(x: CGFloat(u), y: CGFloat(1.0 - t)))
                }
            }

            let stride = cols + 1
            for r in 0..<rows {
                for c in 0..<cols {
                    let i0 = UInt32(r * stride + c)
                    let i1 = UInt32(r * stride + c + 1)
                    let i2 = UInt32((r + 1) * stride + c)
                    let i3 = UInt32((r + 1) * stride + c + 1)
                    indices.append(contentsOf: [i0, i1, i2, i1, i3, i2])
                }
            }

            let geom = SCNGeometry(
                sources: [
                    SCNGeometrySource(vertices: vertices),
                    SCNGeometrySource(textureCoordinates: uvs)
                ],
                elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
            )
            geom.materials = [canopyMaterial]
            canopyNode.geometry = geom

            var lineVerts: [SCNVector3] = []
            var lineIndices: [UInt32] = []
            for c in 0...cols {
                let u = Float(c) / Float(cols)
                let angle = (u - 0.5) * arcRad
                lineVerts.append(SCNVector3(s.radius * sin(angle), 0.0, -s.radius * cos(angle)))
                if c < cols {
                    lineIndices.append(contentsOf: [UInt32(c), UInt32(c + 1)])
                }
            }
            let lineGeom = SCNGeometry(
                sources: [SCNGeometrySource(vertices: lineVerts)],
                elements: [SCNGeometryElement(indices: lineIndices, primitiveType: .line)]
            )
            let lineMat = SCNMaterial()
            lineMat.lightingModel = .constant
            lineMat.diffuse.contents = UIColor.green
            lineGeom.materials = [lineMat]
            guideNode.geometry = lineGeom
        }

        private func makeDefaultPlaceholderImage() -> UIImage {
            let size = CGSize(width: 1024, height: 512)
            return UIGraphicsImageRenderer(size: size).image { ctx in
                let colors = [UIColor(red: 0.25, green: 0.55, blue: 0.90, alpha: 1).cgColor,
                              UIColor(red: 0.78, green: 0.66, blue: 0.52, alpha: 1).cgColor] as CFArray
                if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                    ctx.cgContext.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
                }
                UIColor.white.withAlphaComponent(0.35).setStroke()
                let path = UIBezierPath()
                path.lineWidth = 2
                for x in stride(from: 0, through: size.width, by: 64) {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                }
                for y in stride(from: 0, through: size.height, by: 64) {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                }
                path.stroke()
            }
        }
    }
}
