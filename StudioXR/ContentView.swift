import SwiftUI
import ARKit
import SceneKit
import PhotosUI

// MARK: - XR 설정 모델 (ㄷ자 스튜디오 전용 + 설정 저장)
class StudioXRSettings: ObservableObject {
    // ㄷ자 실측 비율 설정 (좌16 - 곡선9 - 정면14 - 곡선9 - 우33)
    @Published var panelWidth: Float = 0.50     // 1칸 가로 폭 (m)
    @Published var posY: Float = 1.50           // 맞춤 위치 기준 상단 경계 높이 (m)
    @Published var ceilingHeight: Float = 6.5   // 확장 천장 높이 (m)
    @Published var depthOffset: Float = 0.0     // 앞뒤 미세 이동 (m)
    @Published var yawOffset: Float = 0.0       // 좌우 미세 회전 (도)
    @Published var domeCurve: Float = 0.0       // 상단 돔 굽힘 (2D 확장 이미지는 0.0 권장)

    // 경계선 및 색감
    @Published var cropBottom: Float = 0.22     // 하단 자르기 (0~0.7)
    @Published var feather: Float = 0.08        // 하단 경계 페더링 (0~0.4)
    @Published var brightness: Float = 1.0      // 밝기 (0.3~2.0)
    @Published var warmth: Float = 0.0          // 색온도 (-1.0~1.0)

    // 카메라 및 가이드
    @Published var zoomScale: CGFloat = 1.0     // 1.0x ~ 2.0x
    @Published var showGuideLine: Bool = true   // 하단 맞춤용 초록 가이드선

    // 상태 및 트리거
    @Published var customImage: UIImage? = nil
    @Published var snapFrontTrigger: Int = 0
    @Published var statusMessage: String = ""

    init() {
        loadPreset()
    }

    func savePreset() {
        let d = UserDefaults.standard
        d.set(panelWidth, forKey: "sxr_panelWidth")
        d.set(posY, forKey: "sxr_posY")
        d.set(ceilingHeight, forKey: "sxr_ceilingHeight")
        d.set(cropBottom, forKey: "sxr_cropBottom")
        d.set(feather, forKey: "sxr_feather")
        d.set(brightness, forKey: "sxr_brightness")
        d.set(warmth, forKey: "sxr_warmth")
        d.set(domeCurve, forKey: "sxr_domeCurve")
        statusMessage = "현재 스튜디오 치수 저장 완료"
    }

    func loadPreset() {
        let d = UserDefaults.standard
        if d.object(forKey: "sxr_panelWidth") != nil {
            panelWidth = d.float(forKey: "sxr_panelWidth")
            posY = d.float(forKey: "sxr_posY")
            ceilingHeight = d.float(forKey: "sxr_ceilingHeight")
            cropBottom = d.float(forKey: "sxr_cropBottom")
            feather = d.float(forKey: "sxr_feather")
            brightness = d.float(forKey: "sxr_brightness")
            warmth = d.float(forKey: "sxr_warmth")
            domeCurve = d.float(forKey: "sxr_domeCurve")
        }
    }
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
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showControls.toggle()
                    }
                }

            // 2. 컨트롤 오버레이 (클린 피드 시 완전 숨김)
            if showControls {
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
                            settings.snapFrontTrigger += 1
                        } label: {
                            Label("정면 중앙(32~33번) 1초 맞춤", systemImage: "scope")
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color.blue.opacity(0.85))
                                .foregroundColor(.white)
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

                        if !settings.statusMessage.isEmpty {
                            Text(settings.statusMessage)
                                .font(.caption2.bold())
                                .foregroundColor(.green)
                                .padding(6)
                                .background(Color.black.opacity(0.65))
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
                            Text("ㄷ자 배치").tag(0)
                            Text("경계/색감").tag(1)
                            Text("카메라/저장").tag(2)
                        }
                        .pickerStyle(.segmented)

                        ScrollView {
                            VStack(spacing: 12) {
                                if activeTab == 0 {
                                    SliderRow(title: "1칸 폭 (전체 크기)", value: $settings.panelWidth, range: 0.25...1.00, format: "%.2fm")
                                    SliderRow(title: "경계 높이(Y)", value: $settings.posY, range: -1.0...4.5, format: "%.2fm")
                                    SliderRow(title: "확장 천장 높이", value: $settings.ceilingHeight, range: 2.0...12.0, format: "%.1fm")
                                    SliderRow(title: "앞뒤 미세 이동", value: $settings.depthOffset, range: -2.0...2.0, format: "%.2fm")
                                    SliderRow(title: "좌우 미세 회전", value: $settings.yawOffset, range: -30...30, format: "%.1f°")
                                    SliderRow(title: "상단 돔 굽힘", value: $settings.domeCurve, range: 0.0...0.6, format: "%.2f")
                                } else if activeTab == 1 {
                                    SliderRow(title: "하단 자르기", value: $settings.cropBottom, range: 0.0...0.7, format: "%.0f%%", multiplier: 100)
                                    SliderRow(title: "경계 페더링", value: $settings.feather, range: 0.0...0.4, format: "%.0f%%", multiplier: 100)
                                    SliderRow(title: "밝기", value: $settings.brightness, range: 0.3...2.0, format: "%.2f")
                                    SliderRow(title: "색온도", value: $settings.warmth, range: -1.0...1.0, format: "%.2f")
                                    Toggle("하단 맞춤 가이드선", isOn: $settings.showGuideLine)
                                        .font(.caption)
                                        .tint(.green)
                                } else {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text("디지털 줌 (16:9 최대 화각)")
                                                .font(.caption)
                                            Spacer()
                                            Text(String(format: "%.2fx", settings.zoomScale))
                                                .font(.caption.monospacedDigit())
                                        }
                                        Slider(value: $settings.zoomScale, in: 1.0...2.0)
                                    }

                                    Button {
                                        settings.savePreset()
                                    } label: {
                                        Label("현재 치수/색감 저장", systemImage: "square.and.arrow.down.fill")
                                            .font(.caption.bold())
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .background(Color.green.opacity(0.8))
                                            .foregroundColor(.white)
                                            .cornerRadius(8)
                                    }

                                    Text("• 정면 벽면(32~33번 사이)에 바짝 다가가 정면을 보고 [정면 중앙 1초 맞춤]을 누르세요.\n• 뒤로 물러나 초록 가이드선이 아이라이트 상단과 좌우 모서리에 맞도록 [1칸 폭]과 [경계 높이]를 조절한 뒤 저장하세요.")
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

        let config = ARWorldTrackingConfiguration()
        config.worldAlignment = .gravity
        if let wide16x9 = ARWorldTrackingConfiguration.supportedVideoFormats
            .filter({ abs(($0.imageResolution.width / $0.imageResolution.height) - (16.0 / 9.0)) < 0.05 })
            .sorted(by: { $0.imageResolution.width > $1.imageResolution.width })
            .first {
            config.videoFormat = wide16x9
        }
        arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])

        context.coordinator.setupScene(in: arView)
        return arView
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {
        context.coordinator.update(from: settings, in: uiView)
    }

    // MARK: - ㄷ자 라운드 코너 3D 메쉬 엔진
    class Coordinator {
        private var settings: StudioXRSettings
        private let anchorNode = SCNNode()
        private let wallNode = SCNNode()
        private let guideNode = SCNNode()
        private let wallMaterial = SCNMaterial()

        private var lastSnapTrigger: Int = 0
        private var lastImageId: ObjectIdentifier? = nil
        private var lastGeomKey: String = ""

        init(settings: StudioXRSettings) {
            self.settings = settings
        }

        func setupScene(in arView: ARSCNView) {
            wallMaterial.lightingModel = .constant
            wallMaterial.isDoubleSided = true
            wallMaterial.blendMode = .alpha
            wallMaterial.writesToDepthBuffer = false
            wallMaterial.diffuse.contents = makeDefaultPlaceholderImage()
            wallMaterial.diffuse.wrapS = .clamp
            wallMaterial.diffuse.wrapT = .clamp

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
            wallMaterial.shaderModifiers = [.fragment: fragmentShader]

            // 초기 위치: 카메라 앞 6m
            anchorNode.position = SCNVector3(0, 0, -6.0)
            anchorNode.addChildNode(wallNode)
            anchorNode.addChildNode(guideNode)
            arView.scene.rootNode.addChildNode(anchorNode)

            rebuildGeometryIfNeeded(settings: settings)
            updateMaterialUniforms(settings: settings)
        }

        func update(from s: StudioXRSettings, in arView: ARSCNView) {
            // 정면 중앙(32~33번) 1초 맞춤
            if s.snapFrontTrigger != lastSnapTrigger {
                lastSnapTrigger = s.snapFrontTrigger
                snapToFrontWall(in: arView)
            }

            // 커스텀 이미지 교체
            if let img = s.customImage {
                let id = ObjectIdentifier(img)
                if id != lastImageId {
                    lastImageId = id
                    wallMaterial.diffuse.contents = img
                }
            }

            // 미세 위치/회전 적용
            wallNode.position = SCNVector3(0, s.posY, s.depthOffset)
            wallNode.eulerAngles.y = s.yawOffset * .pi / 180.0
            guideNode.position = wallNode.position
            guideNode.eulerAngles = wallNode.eulerAngles
            guideNode.isHidden = !s.showGuideLine

            rebuildGeometryIfNeeded(settings: s)
            updateMaterialUniforms(settings: s)
        }

        // 아이폰이 서 있는 현재 위치와 정면 방향을 32~33번 벽면 중앙(0,0,0)으로 고정
        private func snapToFrontWall(in arView: ARSCNView) {
            guard let frame = arView.session.currentFrame else { return }
            let t = frame.camera.transform
            let camPos = SIMD3<Float>(t.columns.3.x, t.columns.3.y, t.columns.3.z)
            let forward = SIMD3<Float>(-t.columns.2.x, 0, -t.columns.2.z)
            let yaw = atan2(-forward.x, -forward.z)

            anchorNode.position = SCNVector3(camPos.x, camPos.y, camPos.z)
            anchorNode.eulerAngles = SCNVector3(0, yaw, 0)

            DispatchQueue.main.async {
                self.settings.depthOffset = 0.0
                self.settings.yawOffset = 0.0
                self.settings.statusMessage = "정면 벽면 고정 완료! 뒤로 물러나 확인하세요."
            }
        }

        private func updateMaterialUniforms(settings s: StudioXRSettings) {
            let scaleV = max(1.0 - s.cropBottom, 0.05)
            wallMaterial.diffuse.contentsTransform = SCNMatrix4MakeScale(1.0, scaleV, 1.0)
            wallMaterial.setValue(NSNumber(value: s.cropBottom), forKey: "uCropBottom")
            wallMaterial.setValue(NSNumber(value: s.feather), forKey: "uFeather")
            wallMaterial.setValue(NSNumber(value: s.brightness), forKey: "uBrightness")
            wallMaterial.setValue(NSNumber(value: s.warmth), forKey: "uWarmth")
        }

        // 도면 비율(좌16 - 곡선9 - 정면14 - 곡선9 - 우33) 1:1 ㄷ자 3D 메쉬 생성
        private func rebuildGeometryIfNeeded(settings s: StudioXRSettings) {
            let key = String(format: "%.3f_%.2f_%.2f", s.panelWidth, s.ceilingHeight, s.domeCurve)
            guard key != lastGeomKey else { return }
            lastGeomKey = key

            let w = s.panelWidth
            let leftLen: Float = 16.0 * w
            let cornerArcLen: Float = 9.0 * w
            let frontLen: Float = 14.0 * w
            let rightLen: Float = 33.0 * w
            let R: Float = cornerArcLen / (.pi * 0.5) // 90도 라운드 코너 반지름

            let halfFront = frontLen * 0.5

            // 경로 포인트 생성 (위치 x, z 및 안쪽 법선 nx, nz, 누적 길이 dist)
            struct PathPt {
                let x: Float
                let z: Float
                let nx: Float
                let nz: Float
                let dist: Float
            }

            var path: [PathPt] = []
            var curDist: Float = 0.0

            // 1. 좌측 평면 (1~16번): z = R + leftLen -> R
            let leftSteps = 16
            for i in 0..<leftSteps {
                let f = Float(i) / Float(leftSteps)
                let z = (R + leftLen) - f * leftLen
                path.append(PathPt(x: -halfFront - R, z: z, nx: 1, nz: 0, dist: curDist + f * leftLen))
            }
            curDist += leftLen

            // 2. 좌측 90도 코너 (17~25번): angle pi -> 1.5*pi
            let cornerSteps = 18
            for i in 0..<cornerSteps {
                let f = Float(i) / Float(cornerSteps)
                let a = Float.pi + f * (Float.pi * 0.5)
                let x = -halfFront + R * cos(a)
                let z = R + R * sin(a)
                path.append(PathPt(x: x, z: z, nx: -cos(a), nz: -sin(a), dist: curDist + f * cornerArcLen))
            }
            curDist += cornerArcLen

            // 3. 정면 평면 (26~39번): x = -halfFront -> +halfFront, z = 0
            let frontSteps = 14
            for i in 0..<frontSteps {
                let f = Float(i) / Float(frontSteps)
                let x = -halfFront + f * frontLen
                path.append(PathPt(x: x, z: 0, nx: 0, nz: 1, dist: curDist + f * frontLen))
            }
            curDist += frontLen

            // 4. 우측 90도 코너 (40~48번): angle -0.5*pi -> 0
            for i in 0..<cornerSteps {
                let f = Float(i) / Float(cornerSteps)
                let a = -(Float.pi * 0.5) + f * (Float.pi * 0.5)
                let x = halfFront + R * cos(a)
                let z = R + R * sin(a)
                path.append(PathPt(x: x, z: z, nx: -cos(a), nz: -sin(a), dist: curDist + f * cornerArcLen))
            }
            curDist += cornerArcLen

            // 5. 우측 평면 (49~81번): z = R -> R + rightLen
            let rightSteps = 33
            for i in 0...rightSteps {
                let f = Float(i) / Float(rightSteps)
                let z = R + f * rightLen
                path.append(PathPt(x: halfFront + R, z: z, nx: -1, nz: 0, dist: curDist + f * rightLen))
            }
            let totalLen = curDist + rightLen

            // 3D 메쉬 버텍스 & UV 생성
            let rows = 16
            let cols = path.count - 1
            var vertices: [SCNVector3] = []
            var uvs: [CGPoint] = []
            var indices: [UInt32] = []

            for r in 0...rows {
                let t = Float(r) / Float(rows) // 0 = 하단 경계, 1 = 천장 상단
                let inward = s.domeCurve * s.ceilingHeight * 0.55 * (t * t)
                let curY = s.ceilingHeight * t

                for pt in path {
                    let vx = pt.x + pt.nx * inward
                    let vz = pt.z + pt.nz * inward
                    let u = pt.dist / totalLen
                    vertices.append(SCNVector3(vx, curY, vz))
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
            geom.materials = [wallMaterial]
            wallNode.geometry = geom

            // 하단 경계선 맞춤용 초록색 ㄷ자 가이드 라인
            var lineVerts: [SCNVector3] = []
            var lineIndices: [UInt32] = []
            for (idx, pt) in path.enumerated() {
                lineVerts.append(SCNVector3(pt.x, 0.0, pt.z))
                if idx < path.count - 1 {
                    lineIndices.append(contentsOf: [UInt32(idx), UInt32(idx + 1)])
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
