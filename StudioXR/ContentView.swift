import SwiftUI
import UIKit
import ARKit
import SceneKit
import PhotosUI
import AVFoundation
import Photos
import Metal
import MetalKit
import CoreVideo

// MARK: - 스튜디오 선택 (301st / 303st)
enum StudioType: String, CaseIterable, Identifiable {
    case studio301 = "301st"
    case studio303 = "303st"

    var id: String { rawValue }

    var centerHint: String {
        switch self {
        case .studio301: return "32~33번"
        case .studio303: return "22번"
        }
    }
}

// MARK: - 내장 배경 프리셋
enum BackgroundPreset: String, CaseIterable, Identifiable {
    case custom = "내 사진"
    case cloudySky = "맑은 구름"
    case sunsetSky = "노을 하늘"
    case nightSky = "별밤 하늘"
    case studioCeiling = "간접 천장"

    var id: String { rawValue }
}

// MARK: - XR 설정 모델 (301st/303st 개별 저장 + X/Y/Z 미세이동 + 색보정 + 트래킹 스무딩 + HDMI Metal 직접 알파 합성)
class StudioXRSettings: ObservableObject {
    // 기본값 상수 (301st, 303st 모두 1칸 = 0.50m)
    static let defaultPanelWidth: Float = 0.50
    static let defaultPosY: Float = 1.50
    static let defaultCeilingHeight: Float = 6.5
    static let defaultHorizontalOffset: Float = 0.0
    static let defaultDepthOffset: Float = 0.0
    static let defaultYawOffset: Float = 0.0
    static let defaultDomeCurve: Float = 0.0
    static let defaultImageOffsetX: Float = 0.0
    static let defaultImageScaleX: Float = 1.0
    static let defaultCropBottom: Float = 0.22
    static let defaultFeather: Float = 0.08
    static let defaultBrightness: Float = 1.0
    static let defaultContrast: Float = 1.0
    static let defaultSaturation: Float = 1.0
    static let defaultWarmth: Float = 0.0
    static let defaultTint: Float = 0.0
    static let defaultZoomScale: CGFloat = 1.0
    static let defaultTrackingSmoothing: Float = 0.50

    // 현재 선택된 스튜디오
    @Published var selectedStudio: StudioType = .studio301

    // 스튜디오 치수 및 배치 설정
    @Published var panelWidth: Float = defaultPanelWidth
    @Published var posY: Float = defaultPosY
    @Published var ceilingHeight: Float = defaultCeilingHeight
    @Published var horizontalOffset: Float = defaultHorizontalOffset
    @Published var depthOffset: Float = defaultDepthOffset
    @Published var yawOffset: Float = defaultYawOffset
    @Published var domeCurve: Float = defaultDomeCurve

    // 이미지 정렬 & 경계/색감 보정
    @Published var imageOffsetX: Float = defaultImageOffsetX
    @Published var imageScaleX: Float = defaultImageScaleX
    @Published var cropBottom: Float = defaultCropBottom
    @Published var feather: Float = defaultFeather
    @Published var brightness: Float = defaultBrightness
    @Published var contrast: Float = defaultContrast
    @Published var saturation: Float = defaultSaturation
    @Published var warmth: Float = defaultWarmth
    @Published var tint: Float = defaultTint

    // 카메라, 트래킹 스무딩, 가이드, 클린 피드, AE/AWB/AF 잠금 및 HDMI 상태
    @Published var zoomScale: CGFloat = defaultZoomScale
    @Published var trackingSmoothing: Float = defaultTrackingSmoothing
    @Published var showGuideLine: Bool = true
    @Published var showControls: Bool = true
    @Published var hdmiConnected: Bool = false
    @Published var hdmiRotate180: Bool = false
    @Published var isCameraLocked: Bool = false
    @Published var cameraLockTrigger: Int = 0

    // 녹화 상태
    @Published var isRecording: Bool = false
    @Published var recordingSeconds: Int = 0
    @Published var recordToggleTrigger: Int = 0
    @Published var recordingToast: String = ""

    // 배경 프리셋 및 커스텀 이미지
    @Published var backgroundPreset: BackgroundPreset = .custom
    @Published var customImage: UIImage? = nil

    // 정렬 3종 트리거 (1초 맞춤 / 벽 감지 / 두 점 찍기)
    @Published var snapFrontTrigger: Int = 0
    @Published var wallDetectTrigger: Int = 0
    @Published var twoPointStep: Int = 0 // 0: 대기, 1: 1번점(좌측), 2: 2번점(우측)
    @Published var twoPointCaptureTrigger: Int = 0
    @Published var twoPointCancelTrigger: Int = 0
    @Published var resetAnchorTrigger: Int = 0
    @Published var statusMessage: String = ""

    init() {
        if let saved = UserDefaults.standard.string(forKey: "sxr_selectedStudio"),
           let studio = StudioType(rawValue: saved) {
            selectedStudio = studio
        }
        loadPreset(for: selectedStudio)
    }

    func selectStudio(_ studio: StudioType) {
        guard selectedStudio != studio else { return }
        selectedStudio = studio
        UserDefaults.standard.set(studio.rawValue, forKey: "sxr_selectedStudio")
        loadPreset(for: studio)
        statusMessage = "\(studio.rawValue) 스튜디오로 전환됨 (중앙 \(studio.centerHint))"
    }

    private func key(_ name: String, for studio: StudioType) -> String {
        "sxr_\(studio.rawValue)_\(name)"
    }

    func savePreset() {
        let d = UserDefaults.standard
        let s = selectedStudio
        d.set(panelWidth, forKey: key("panelWidth", for: s))
        d.set(posY, forKey: key("posY", for: s))
        d.set(ceilingHeight, forKey: key("ceilingHeight", for: s))
        d.set(imageOffsetX, forKey: key("imageOffsetX", for: s))
        d.set(imageScaleX, forKey: key("imageScaleX", for: s))
        d.set(cropBottom, forKey: key("cropBottom", for: s))
        d.set(feather, forKey: key("feather", for: s))
        d.set(brightness, forKey: key("brightness", for: s))
        d.set(contrast, forKey: key("contrast", for: s))
        d.set(saturation, forKey: key("saturation", for: s))
        d.set(warmth, forKey: key("warmth", for: s))
        d.set(tint, forKey: key("tint", for: s))
        d.set(domeCurve, forKey: key("domeCurve", for: s))
        d.set(trackingSmoothing, forKey: key("trackingSmoothing", for: s))
        statusMessage = "\(s.rawValue) 치수/색감 저장 완료"
    }

    func loadPreset(for studio: StudioType) {
        let d = UserDefaults.standard
        let kPanel = key("panelWidth", for: studio)

        if d.object(forKey: kPanel) != nil {
            panelWidth = d.float(forKey: kPanel)
            posY = d.float(forKey: key("posY", for: studio))
            ceilingHeight = d.float(forKey: key("ceilingHeight", for: studio))
            imageOffsetX = d.float(forKey: key("imageOffsetX", for: studio))
            imageScaleX = d.float(forKey: key("imageScaleX", for: studio))
            cropBottom = d.float(forKey: key("cropBottom", for: studio))
            feather = d.float(forKey: key("feather", for: studio))
            brightness = d.float(forKey: key("brightness", for: studio))
            contrast = d.object(forKey: key("contrast", for: studio)) != nil ? d.float(forKey: key("contrast", for: studio)) : Self.defaultContrast
            saturation = d.object(forKey: key("saturation", for: studio)) != nil ? d.float(forKey: key("saturation", for: studio)) : Self.defaultSaturation
            warmth = d.float(forKey: key("warmth", for: studio))
            tint = d.object(forKey: key("tint", for: studio)) != nil ? d.float(forKey: key("tint", for: studio)) : Self.defaultTint
            domeCurve = d.float(forKey: key("domeCurve", for: studio))
            trackingSmoothing = d.object(forKey: key("trackingSmoothing", for: studio)) != nil ? d.float(forKey: key("trackingSmoothing", for: studio)) : Self.defaultTrackingSmoothing
        } else if studio == .studio301 && d.object(forKey: "sxr_panelWidth") != nil {
            panelWidth = d.float(forKey: "sxr_panelWidth")
            posY = d.float(forKey: "sxr_posY")
            ceilingHeight = d.float(forKey: "sxr_ceilingHeight")
            cropBottom = d.float(forKey: "sxr_cropBottom")
            feather = d.float(forKey: "sxr_feather")
            brightness = d.float(forKey: "sxr_brightness")
            contrast = Self.defaultContrast
            saturation = Self.defaultSaturation
            warmth = d.float(forKey: "sxr_warmth")
            tint = Self.defaultTint
            domeCurve = d.float(forKey: "sxr_domeCurve")
            trackingSmoothing = Self.defaultTrackingSmoothing
            if d.object(forKey: "sxr_imageScaleX") != nil {
                imageOffsetX = d.float(forKey: "sxr_imageOffsetX")
                imageScaleX = d.float(forKey: "sxr_imageScaleX")
            }
        } else {
            panelWidth = Self.defaultPanelWidth
            posY = Self.defaultPosY
            ceilingHeight = Self.defaultCeilingHeight
            imageOffsetX = Self.defaultImageOffsetX
            imageScaleX = Self.defaultImageScaleX
            cropBottom = Self.defaultCropBottom
            feather = Self.defaultFeather
            brightness = Self.defaultBrightness
            contrast = Self.defaultContrast
            saturation = Self.defaultSaturation
            warmth = Self.defaultWarmth
            tint = Self.defaultTint
            domeCurve = Self.defaultDomeCurve
            trackingSmoothing = Self.defaultTrackingSmoothing
        }
        horizontalOffset = Self.defaultHorizontalOffset
        depthOffset = Self.defaultDepthOffset
        yawOffset = Self.defaultYawOffset
    }
}

// MARK: - 외부 HDMI 디스플레이 연결 매니저
final class ExternalDisplayManager {
    static let shared = ExternalDisplayManager()

    weak var coordinator: ARStudioViewContainer.Coordinator?
    weak var externalVC: ExternalDisplayViewController?
    var onConnectionChanged: ((Bool) -> Void)?

    var isConnected: Bool { externalVC != nil }

    func attach(vc: ExternalDisplayViewController) {
        externalVC = vc
        coordinator?.bindExternalDisplay(vc: vc)
        onConnectionChanged?(true)
    }

    func detach() {
        externalVC = nil
        coordinator?.unbindExternalDisplay()
        onConnectionChanged?(false)
    }
}

// MARK: - 외부 HDMI 전용 무손실 16:9 sRGB Metal 오프스크린 직접 알파 합성 뷰 컨트롤러
final class ExternalDisplayViewController: UIViewController, MTKViewDelegate {
    private let mtkView = MTKView(frame: .zero)
    private var device: MTLDevice?
    private var commandQueue: MTLCommandQueue?
    private var pipelineState: MTLRenderPipelineState?
    private var textureCache: CVMetalTextureCache?

    // 3D 천장 전용 오프스크린 텍스처 (SceneKit 블렌딩 버그 완전 우회)
    private var overlayColorTex: MTLTexture?
    private var overlayDepthTex: MTLTexture?

    private var scnRenderer: SCNRenderer?
    let extScene = SCNScene()
    private let extCameraNode = SCNNode()

    weak var arSession: ARSession?
    var zoomScale: Float = 1.0
    var rotate180: Bool = false

    private struct CameraUniforms {
        var zoomScale: Float
        var rotate180: Float
    }

    private static let metalShaderSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct VertexOut {
        float4 position [[position]];
        float2 camUV;
        float2 screenUV;
    };

    struct CameraUniforms {
        float zoomScale;
        float rotate180;
    };

    vertex VertexOut compositeVertex(uint vertexID [[vertex_id]],
                                     constant CameraUniforms &u [[buffer(0)]]) {
        const float2 positions[4] = {
            float2(-1.0, -1.0),
            float2( 1.0, -1.0),
            float2(-1.0,  1.0),
            float2( 1.0,  1.0)
        };
        const float2 texCoords[4] = {
            float2(0.0, 1.0),
            float2(1.0, 1.0),
            float2(0.0, 0.0),
            float2(1.0, 0.0)
        };

        float2 rawUV = texCoords[vertexID];
        float2 uv = rawUV;
        if (u.rotate180 > 0.5) {
            uv = float2(1.0 - uv.x, 1.0 - uv.y);
        }
        float invZoom = 1.0 / max(u.zoomScale, 1.0);
        uv = (uv - 0.5) * invZoom + 0.5;

        VertexOut out;
        out.position = float4(positions[vertexID], 0.0, 1.0);
        out.camUV = uv;
        out.screenUV = rawUV;
        return out;
    }

    float3 srgbToLinear(float3 c) {
        return pow(clamp(c, 0.0, 1.0), float3(2.2));
    }

    fragment float4 compositeFragment(VertexOut in [[stage_in]],
                                      texture2d<float, access::sample> texY [[texture(0)]],
                                      texture2d<float, access::sample> texCbCr [[texture(1)]],
                                      texture2d<float, access::sample> texOverlay [[texture(2)]]) {
        constexpr sampler s(mag_filter::linear, min_filter::linear, address::clamp_to_edge);

        float y = texY.sample(s, in.camUV).r;
        float2 cbcr = texCbCr.sample(s, in.camUV).rg - float2(0.5, 0.5);

        // BT.709 Full-Range YCbCr -> sRGB -> Linear
        float r = y + 1.5748 * cbcr.y;
        float g = y - 0.1873 * cbcr.x - 0.4681 * cbcr.y;
        float b = y + 1.8556 * cbcr.x;
        float3 camLinear = srgbToLinear(float3(r, g, b));

        // 3D 가상 천장 오프스크린 텍스처와 직접 알파 합성 (검은 띠 없이 100% 페더링)
        float4 ov = texOverlay.sample(s, in.screenUV);
        float3 finalLinear = mix(camLinear, ov.rgb, clamp(ov.a, 0.0, 1.0));
        return float4(finalLinear, 1.0);
    }
    """

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        guard let dev = MTLCreateSystemDefaultDevice() else { return }
        device = dev
        commandQueue = dev.makeCommandQueue()
        CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, dev, nil, &textureCache)

        if let library = try? dev.makeLibrary(source: Self.metalShaderSource, options: nil),
           let vFunc = library.makeFunction(name: "compositeVertex"),
           let fFunc = library.makeFunction(name: "compositeFragment") {
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = vFunc
            desc.fragmentFunction = fFunc
            desc.colorAttachments[0].pixelFormat = .bgra8Unorm_srgb
            pipelineState = try? dev.makeRenderPipelineState(descriptor: desc)
        }

        // 16:9 비율 유지 + sRGB 픽셀 포맷으로 아이폰 ARSCNView와 밝기/색감 완전 일치
        mtkView.device = dev
        mtkView.colorPixelFormat = .bgra8Unorm_srgb
        mtkView.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        mtkView.preferredFramesPerSecond = 60
        mtkView.framebufferOnly = true
        mtkView.delegate = self
        mtkView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(mtkView)

        let fillW = mtkView.widthAnchor.constraint(equalTo: view.widthAnchor)
        fillW.priority = .defaultHigh
        let fillH = mtkView.heightAnchor.constraint(equalTo: view.heightAnchor)
        fillH.priority = .defaultHigh

        NSLayoutConstraint.activate([
            mtkView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            mtkView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            mtkView.widthAnchor.constraint(equalTo: mtkView.heightAnchor, multiplier: 16.0 / 9.0),
            mtkView.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor),
            mtkView.heightAnchor.constraint(lessThanOrEqualTo: view.heightAnchor),
            fillW,
            fillH
        ])

        // SceneKit 오프스크린 렌더러 (투명 배경 고정)
        extScene.background.contents = UIColor.clear
        let cam = SCNCamera()
        cam.zNear = 0.05
        cam.zFar = 100.0
        extCameraNode.camera = cam
        extScene.rootNode.addChildNode(extCameraNode)

        let renderer = SCNRenderer(device: dev, options: nil)
        renderer.scene = extScene
        renderer.pointOfView = extCameraNode
        renderer.autoenablesDefaultLighting = false
        scnRenderer = renderer

        ExternalDisplayManager.shared.attach(vc: self)
    }

    private func ensureOverlayTextures(size: CGSize) {
        let w = Int(size.width)
        let h = Int(size.height)
        guard w > 0, h > 0, let dev = device else { return }
        if overlayColorTex?.width == w && overlayColorTex?.height == h { return }

        let colorDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm_srgb,
            width: w,
            height: h,
            mipmapped: false
        )
        colorDesc.usage = [.renderTarget, .shaderRead]
        colorDesc.storageMode = .private
        overlayColorTex = dev.makeTexture(descriptor: colorDesc)

        let depthDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float,
            width: w,
            height: h,
            mipmapped: false
        )
        depthDesc.usage = .renderTarget
        depthDesc.storageMode = .private
        overlayDepthTex = dev.makeTexture(descriptor: depthDesc)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        ensureOverlayTextures(size: size)
    }

    func draw(in view: MTKView) {
        guard let session = arSession,
              let frame = session.currentFrame,
              let commandQueue = commandQueue,
              let pipelineState = pipelineState,
              let textureCache = textureCache,
              let renderer = scnRenderer,
              let drawable = view.currentDrawable,
              let passDescriptor = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue.makeCommandBuffer() else { return }

        let drawableSize = view.drawableSize
        ensureOverlayTextures(size: drawableSize)
        guard let ovColor = overlayColorTex, let ovDepth = overlayDepthTex else { return }

        let pixelBuffer = frame.capturedImage
        let yW = CVPixelBufferGetWidthOfPlane(pixelBuffer, 0)
        let yH = CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
        let cbW = CVPixelBufferGetWidthOfPlane(pixelBuffer, 1)
        let cbH = CVPixelBufferGetHeightOfPlane(pixelBuffer, 1)

        var cvTexY: CVMetalTexture?
        var cvTexCbCr: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(kCFAllocatorDefault, textureCache, pixelBuffer, nil, .r8Unorm, yW, yH, 0, &cvTexY)
        CVMetalTextureCacheCreateTextureFromImage(kCFAllocatorDefault, textureCache, pixelBuffer, nil, .rg8Unorm, cbW, cbH, 1, &cvTexCbCr)

        guard let texY = cvTexY.flatMap({ CVMetalTextureGetTexture($0) }),
              let texCbCr = cvTexCbCr.flatMap({ CVMetalTextureGetTexture($0) }) else { return }

        // Pass 1: 3D 가상 천장만 투명 배경 오프스크린 텍스처(ovColor)에 순수 RGB + Alpha로 렌더링
        let orientation: UIInterfaceOrientation = rotate180 ? .landscapeLeft : .landscapeRight
        var proj = frame.camera.projectionMatrix(
            for: orientation,
            viewportSize: drawableSize,
            zNear: 0.05,
            zFar: 100.0
        )
        proj.columns.0.x *= zoomScale
        proj.columns.1.y *= zoomScale

        let viewMat = frame.camera.viewMatrix(for: orientation)
        extCameraNode.camera?.projectionTransform = SCNMatrix4(proj)
        extCameraNode.simdTransform = simd_inverse(viewMat)

        let scnPass = MTLRenderPassDescriptor()
        scnPass.colorAttachments[0].texture = ovColor
        scnPass.colorAttachments[0].loadAction = .clear
        scnPass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        scnPass.colorAttachments[0].storeAction = .store
        scnPass.depthAttachment.texture = ovDepth
        scnPass.depthAttachment.loadAction = .clear
        scnPass.depthAttachment.clearDepth = 1.0
        scnPass.depthAttachment.storeAction = .dontCare

        let viewport = CGRect(origin: .zero, size: drawableSize)
        renderer.render(atTime: CACurrentMediaTime(), viewport: viewport, commandBuffer: commandBuffer, passDescriptor: scnPass)

        // Pass 2: 원본 16:9 카메라 영상 + 오프스크린 3D 천장을 Metal 셰이더에서 직접 알파 합성
        if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDescriptor) {
            encoder.setRenderPipelineState(pipelineState)
            var uniforms = CameraUniforms(zoomScale: zoomScale, rotate180: rotate180 ? 1.0 : 0.0)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<CameraUniforms>.stride, index: 0)
            encoder.setFragmentTexture(texY, index: 0)
            encoder.setFragmentTexture(texCbCr, index: 1)
            encoder.setFragmentTexture(ovColor, index: 2)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            encoder.endEncoding()
        }

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}

// MARK: - 외부 HDMI 씬 델리게이트 (Info.plist 매니페스트와 연결)
@objc(ExternalDisplaySceneDelegate)
final class ExternalDisplaySceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = ExternalDisplayViewController()
        window.isHidden = false
        self.window = window
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        ExternalDisplayManager.shared.detach()
        window?.isHidden = true
        window = nil
    }
}

// MARK: - 메인 화면
struct ContentView: View {
    @StateObject private var settings = StudioXRSettings()
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var activeTab: Int = 0

    private func formatTime(_ sec: Int) -> String {
        String(format: "%02d:%02d", sec / 60, sec % 60)
    }

    var body: some View {
        ZStack {
            // 1. 전체 화면 기준 16:9 AR 뷰 + 십자 조준선(두 점 찍기용) + 우측 검은 여백 REC 버튼
            GeometryReader { geo in
                let screenW = geo.size.width
                let screenH = max(geo.size.height, 1)
                let targetAspect: CGFloat = 16.0 / 9.0
                let videoW: CGFloat = (screenW / screenH > targetAspect) ? (screenH * targetAspect) : screenW
                let videoH: CGFloat = (screenW / screenH > targetAspect) ? screenH : (screenW / targetAspect)
                let sideMargin: CGFloat = max((screenW - videoW) * 0.5, 0)

                ZStack {
                    Color.black

                    // ARKit + SceneKit 뷰 (정확한 16:9 고정)
                    ARStudioViewContainer(settings: settings)
                        .frame(width: videoW, height: videoH)
                        .scaleEffect(settings.zoomScale)
                        .clipped()
                        .position(x: screenW * 0.5, y: screenH * 0.5)
                        .onTapGesture(count: 2) {
                            guard settings.twoPointStep == 0 else { return }
                            withAnimation(.easeInOut(duration: 0.2)) {
                                settings.showControls.toggle()
                            }
                        }

                    // 두 점 찍기 모드: 중앙 십자 조준선 (아이폰 화면에만 표시, HDMI에는 안 나감)
                    if settings.twoPointStep > 0 {
                        ZStack {
                            Circle()
                                .stroke(Color.yellow, lineWidth: 2)
                                .frame(width: 44, height: 44)
                            Rectangle()
                                .fill(Color.yellow)
                                .frame(width: 58, height: 2)
                            Rectangle()
                                .fill(Color.yellow)
                                .frame(width: 2, height: 58)
                            Circle()
                                .fill(Color.red)
                                .frame(width: 6, height: 6)
                        }
                        .allowsHitTesting(false)
                        .position(x: screenW * 0.5, y: screenH * 0.5)
                    }

                    // 클린 피드 상태: 오른쪽 검은 여백 안에만 REC 버튼 배치 (영상 침범 방지)
                    if !settings.showControls && settings.twoPointStep == 0 && sideMargin >= 24 {
                        let btnOuter = min(max(sideMargin - 20, 24), 44)
                        let btnInnerCircle = btnOuter * 0.72
                        let btnInnerSquare = btnOuter * 0.40

                        VStack(spacing: 6) {
                            if settings.isRecording {
                                HStack(spacing: 3) {
                                    Circle()
                                        .fill(Color.red)
                                        .frame(width: 5, height: 5)
                                    Text(formatTime(settings.recordingSeconds))
                                        .font(.system(size: 9, weight: .bold).monospacedDigit())
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.65)
                                }
                                .padding(.horizontal, 5)
                                .padding(.vertical, 3)
                                .frame(maxWidth: max(sideMargin - 8, 20))
                                .background(Color.black.opacity(0.7))
                                .cornerRadius(4)
                            }

                            Button {
                                settings.recordToggleTrigger += 1
                            } label: {
                                ZStack {
                                    Circle()
                                        .stroke(Color.white, lineWidth: 2.2)
                                        .frame(width: btnOuter, height: btnOuter)
                                    if settings.isRecording {
                                        RoundedRectangle(cornerRadius: 3.5)
                                            .fill(Color.red)
                                            .frame(width: btnInnerSquare, height: btnInnerSquare)
                                    } else {
                                        Circle()
                                            .fill(Color.red)
                                            .frame(width: btnInnerCircle, height: btnInnerCircle)
                                    }
                                }
                            }

                            Text(settings.isRecording ? "중지" : "REC")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.white.opacity(0.85))
                                .lineLimit(1)

                            if !settings.recordingToast.isEmpty {
                                Text(settings.recordingToast)
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.green)
                                    .multilineTextAlignment(.center)
                                    .frame(maxWidth: max(sideMargin - 8, 20))
                                    .padding(3)
                                    .background(Color.black.opacity(0.75))
                                    .cornerRadius(4)
                            }
                        }
                        .frame(width: sideMargin)
                        .position(x: screenW - sideMargin * 0.5, y: screenH * 0.5)
                    }
                }
            }
            .ignoresSafeArea()

            // 2. 두 점 찍기 전용 하단 가이드 & 찍기 버튼
            if settings.twoPointStep > 0 {
                VStack {
                    Text(settings.twoPointStep == 1
                         ? "STEP 1: 정면 평면 벽의 [좌측 지점]에 십자(+)를 맞추고 아래 버튼을 누르세요"
                         : "STEP 2: 정면 평면 벽의 [우측 지점]에 십자(+)를 맞추고 아래 버튼을 누르세요")
                        .font(.caption.bold())
                        .foregroundColor(.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.yellow.opacity(0.95))
                        .cornerRadius(8)
                        .padding(.top, 16)

                    Spacer()

                    HStack(spacing: 12) {
                        Button {
                            settings.twoPointCancelTrigger += 1
                        } label: {
                            Text("취소")
                                .font(.subheadline.bold())
                                .padding(.horizontal, 18)
                                .padding(.vertical, 12)
                                .background(Color.black.opacity(0.75))
                                .foregroundColor(.white)
                                .cornerRadius(10)
                        }

                        Button {
                            settings.twoPointCaptureTrigger += 1
                        } label: {
                            Label(settings.twoPointStep == 1 ? "1번 점(좌측) 찍기" : "2번 점(우측) 찍기", systemImage: "plus.viewfinder")
                                .font(.subheadline.bold())
                                .padding(.horizontal, 22)
                                .padding(.vertical, 12)
                                .background(Color.orange)
                                .foregroundColor(.white)
                                .cornerRadius(10)
                        }
                    }
                    .padding(.bottom, 22)
                }
            }

            // 3. 컨트롤 오버레이 (Safe Area 자동 적용, HDMI 외부 출력에는 절대 나가지 않음)
            if settings.showControls && settings.twoPointStep == 0 {
                HStack {
                    // 왼쪽 상단: 스튜디오 선택, 배경 프리셋, 정렬 3종 세트, AE/AWB/AF 고정, 클린 피드
                    VStack(alignment: .leading, spacing: 8) {
                        // 스튜디오 전환 스위치 (301st / 303st)
                        HStack(spacing: 6) {
                            ForEach(StudioType.allCases) { studio in
                                Button {
                                    settings.selectStudio(studio)
                                } label: {
                                    Text(studio.rawValue)
                                        .font(.caption.bold())
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(settings.selectedStudio == studio ? Color.orange : Color.black.opacity(0.6))
                                        .foregroundColor(.white)
                                        .cornerRadius(7)
                                }
                            }

                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                Label("내 사진", systemImage: "photo.on.rectangle.angled")
                                    .font(.caption.bold())
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(.ultraThinMaterial)
                                    .cornerRadius(7)
                            }
                        }

                        // 내장 배경 프리셋 선택
                        HStack(spacing: 5) {
                            ForEach(BackgroundPreset.allCases) { preset in
                                Button {
                                    settings.backgroundPreset = preset
                                } label: {
                                    Text(preset.rawValue)
                                        .font(.system(size: 10, weight: .bold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 6)
                                        .background(settings.backgroundPreset == preset ? Color.cyan.opacity(0.85) : Color.black.opacity(0.55))
                                        .foregroundColor(settings.backgroundPreset == preset ? .black : .white)
                                        .cornerRadius(6)
                                }
                            }
                        }

                        // 정렬 3종 세트 (1초 맞춤 / 벽 감지 / 두 점 찍기) + 초기화
                        HStack(spacing: 5) {
                            Button {
                                settings.snapFrontTrigger += 1
                            } label: {
                                Label("1초 맞춤", systemImage: "scope")
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 7)
                                    .background(Color.blue.opacity(0.88))
                                    .foregroundColor(.white)
                                    .cornerRadius(7)
                            }

                            Button {
                                settings.wallDetectTrigger += 1
                            } label: {
                                Label("벽 감지", systemImage: "viewfinder")
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 7)
                                    .background(Color.teal.opacity(0.88))
                                    .foregroundColor(.white)
                                    .cornerRadius(7)
                            }

                            Button {
                                settings.twoPointStep = 1
                                settings.statusMessage = ""
                            } label: {
                                Label("두 점 찍기", systemImage: "line.diagonal")
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 7)
                                    .background(Color.purple.opacity(0.88))
                                    .foregroundColor(.white)
                                    .cornerRadius(7)
                            }

                            Button {
                                settings.resetAnchorTrigger += 1
                            } label: {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(7)
                                    .background(Color.black.opacity(0.65))
                                    .foregroundColor(.white)
                                    .cornerRadius(7)
                            }
                        }

                        // 노출/화이트밸런스/초점 고정 + 클린 피드
                        HStack(spacing: 6) {
                            Button {
                                settings.cameraLockTrigger += 1
                            } label: {
                                Label(settings.isCameraLocked ? "노출/WB/AF 고정됨" : "노출/WB/AF 고정",
                                      systemImage: settings.isCameraLocked ? "lock.fill" : "lock.open")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(settings.isCameraLocked ? Color.yellow : Color.black.opacity(0.65))
                                    .foregroundColor(settings.isCameraLocked ? .black : .white)
                                    .cornerRadius(8)
                            }

                            Button {
                                withAnimation { settings.showControls = false }
                            } label: {
                                Label("클린 피드", systemImage: "eye.slash")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(Color.red.opacity(0.8))
                                    .foregroundColor(.white)
                                    .cornerRadius(8)
                            }
                        }

                        if !settings.statusMessage.isEmpty {
                            Text(settings.statusMessage)
                                .font(.caption2.bold())
                                .foregroundColor(.green)
                                .padding(6)
                                .background(Color.black.opacity(0.7))
                                .cornerRadius(6)
                        }

                        Spacer()
                        Text("화면 더블탭: UI 숨기기/보이기 · 숫자 탭: 키보드 입력")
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
                            Text("\(settings.selectedStudio.rawValue) 배치").tag(0)
                            Text("정렬/색감").tag(1)
                            Text("카메라/저장").tag(2)
                        }
                        .pickerStyle(.segmented)

                        ScrollView {
                            VStack(spacing: 11) {
                                if activeTab == 0 {
                                    SliderRow(title: "1칸 폭 (전체 크기)", value: $settings.panelWidth, defaultValue: StudioXRSettings.defaultPanelWidth, range: 0.25...1.00, format: "%.2fm")
                                    SliderRow(title: "경계 높이(Y)", value: $settings.posY, defaultValue: StudioXRSettings.defaultPosY, range: -1.0...4.5, format: "%.2fm")
                                    SliderRow(title: "확장 천장 높이", value: $settings.ceilingHeight, defaultValue: StudioXRSettings.defaultCeilingHeight, range: 2.0...12.0, format: "%.1fm")
                                    SliderRow(title: "좌우 미세 이동(X)", value: $settings.horizontalOffset, defaultValue: StudioXRSettings.defaultHorizontalOffset, range: -3.0...3.0, format: "%.2fm")
                                    SliderRow(title: "앞뒤 미세 이동(Z)", value: $settings.depthOffset, defaultValue: StudioXRSettings.defaultDepthOffset, range: -2.0...2.0, format: "%.2fm")
                                    SliderRow(title: "좌우 미세 회전", value: $settings.yawOffset, defaultValue: StudioXRSettings.defaultYawOffset, range: -30...30, format: "%.1f°")
                                    SliderRow(title: "상단 돔 굽힘", value: $settings.domeCurve, defaultValue: StudioXRSettings.defaultDomeCurve, range: 0.0...0.6, format: "%.2f")
                                } else if activeTab == 1 {
                                    Group {
                                        SliderRow(title: "이미지 좌우 이동", value: $settings.imageOffsetX, defaultValue: StudioXRSettings.defaultImageOffsetX, range: -0.5...0.5, format: "%.2f")
                                        SliderRow(title: "이미지 가로 폭", value: $settings.imageScaleX, defaultValue: StudioXRSettings.defaultImageScaleX, range: 0.5...2.5, format: "%.2fx")
                                        SliderRow(title: "하단 자르기", value: $settings.cropBottom, defaultValue: StudioXRSettings.defaultCropBottom, range: 0.0...0.7, format: "%.0f%%", multiplier: 100)
                                        SliderRow(title: "경계 페더링", value: $settings.feather, defaultValue: StudioXRSettings.defaultFeather, range: 0.0...0.4, format: "%.0f%%", multiplier: 100)
                                        Divider().background(Color.white.opacity(0.25))
                                    }
                                    Group {
                                        SliderRow(title: "밝기", value: $settings.brightness, defaultValue: StudioXRSettings.defaultBrightness, range: 0.3...2.0, format: "%.2f")
                                        SliderRow(title: "대비 (Contrast)", value: $settings.contrast, defaultValue: StudioXRSettings.defaultContrast, range: 0.5...1.8, format: "%.2f")
                                        SliderRow(title: "채도 (Saturation)", value: $settings.saturation, defaultValue: StudioXRSettings.defaultSaturation, range: 0.0...2.0, format: "%.2f")
                                        SliderRow(title: "색온도 (파랑↔노랑)", value: $settings.warmth, defaultValue: StudioXRSettings.defaultWarmth, range: -1.0...1.0, format: "%.2f")
                                        SliderRow(title: "틴트 (초록↔마젠타)", value: $settings.tint, defaultValue: StudioXRSettings.defaultTint, range: -1.0...1.0, format: "%.2f")
                                        Toggle("하단 맞춤 가이드선", isOn: $settings.showGuideLine)
                                            .font(.caption)
                                            .tint(.green)
                                    }
                                } else {
                                    // HDMI 외부 출력 상태 표시
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(settings.hdmiConnected ? Color.green : Color.gray)
                                            .frame(width: 8, height: 8)
                                        Text(settings.hdmiConnected ? "HDMI 출력: 연결됨 (sRGB 16:9)" : "HDMI 출력: 대기 중")
                                            .font(.caption.bold())
                                            .foregroundColor(settings.hdmiConnected ? .green : .white.opacity(0.7))
                                        Spacer()
                                    }
                                    .padding(8)
                                    .background(Color.black.opacity(0.35))
                                    .cornerRadius(8)

                                    Toggle("HDMI 화면 180° 회전", isOn: $settings.hdmiRotate180)
                                        .font(.caption)
                                        .tint(.cyan)

                                    SliderRow(
                                        title: "디지털 줌 (16:9 정사이즈)",
                                        value: Binding(
                                            get: { Float(settings.zoomScale) },
                                            set: { settings.zoomScale = CGFloat($0) }
                                        ),
                                        defaultValue: Float(StudioXRSettings.defaultZoomScale),
                                        range: 1.0...2.0,
                                        format: "%.2fx"
                                    )

                                    SliderRow(
                                        title: "트래킹 튐 방지 (스무딩)",
                                        value: $settings.trackingSmoothing,
                                        defaultValue: StudioXRSettings.defaultTrackingSmoothing,
                                        range: 0.0...1.0,
                                        format: "%.0f%%",
                                        multiplier: 100
                                    )

                                    Button {
                                        settings.savePreset()
                                    } label: {
                                        Label("\(settings.selectedStudio.rawValue) 치수/색감 저장", systemImage: "square.and.arrow.down.fill")
                                            .font(.caption.bold())
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .background(Color.green.opacity(0.8))
                                            .foregroundColor(.white)
                                            .cornerRadius(8)
                                    }

                                    Text("• 노란색 수치를 터치하면 키보드로 직접 값을 입력할 수 있습니다.\n• 트래킹 튐 방지를 올리면 ARKit 좌표 점프가 부드럽게 억제됩니다.")
                                        .font(.caption2)
                                        .foregroundColor(.white.opacity(0.75))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(12)
                    .frame(width: 275)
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
                        settings.backgroundPreset = .custom
                    }
                }
            }
        }
    }
}

struct SliderRow: View {
    let title: String
    @Binding var value: Float
    let defaultValue: Float
    let range: ClosedRange<Float>
    let format: String
    var multiplier: Float = 1.0

    @State private var isEditingNumber = false
    @State private var inputText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title).font(.caption)
                Spacer()
                Button {
                    let displayVal = value * multiplier
                    inputText = String(format: multiplier > 1 ? "%.0f" : "%.2f", displayVal)
                    isEditingNumber = true
                } label: {
                    Text(String(format: format, value * multiplier))
                        .font(.caption.monospacedDigit().bold())
                        .foregroundColor(.yellow)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.45))
                        .cornerRadius(4)
                }
                .alert("\(title) 수치 입력", isPresented: $isEditingNumber) {
                    TextField("숫자 입력", text: $inputText)
                        .keyboardType(.numbersAndPunctuation)
                    Button("적용") {
                        let cleaned = inputText
                            .replacingOccurrences(of: ",", with: ".")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        if let parsed = Float(cleaned) {
                            let rawVal = parsed / multiplier
                            value = min(max(rawVal, range.lowerBound), range.upperBound)
                        }
                    }
                    Button("취소", role: .cancel) {}
                } message: {
                    Text(String(format: "입력 범위: \(format) ~ \(format)", range.lowerBound * multiplier, range.upperBound * multiplier))
                }

                Button {
                    value = defaultValue
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(abs(value - defaultValue) > 0.001 ? .white : .white.opacity(0.3))
                        .padding(4)
                        .background(Color.black.opacity(0.35))
                        .cornerRadius(4)
                }
            }
            Slider(value: $value, in: range)
                .tint(.cyan)
        }
    }
}

// MARK: - ARSCNView 전용 클린 피드 동영상 녹화기 (순수 16:9 MP4 → 사진첩)
class ARVideoRecorder {
    private var assetWriter: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var pixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var displayLink: CADisplayLink?
    private weak var targetView: ARSCNView?

    private let recordingQueue = DispatchQueue(label: "studioxr.video.recorder")
    private var isWritingFrame = false
    private var startTime: CFTimeInterval = 0
    private var outputURL: URL?
    private var videoWidth: Int = 0
    private var videoHeight: Int = 0

    func start(view: ARSCNView) -> Bool {
        let scale = min(view.window?.windowScene?.screen.scale ?? 2.0, 2.0)
        let w = Int(view.bounds.width * scale) & ~1
        let h = Int(view.bounds.height * scale) & ~1
        guard w > 0, h > 0 else { return false }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("StudioXR_\(Int(Date().timeIntervalSince1970)).mp4")
        try? FileManager.default.removeItem(at: url)

        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return false }

        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: w,
            AVVideoHeightKey: h,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 10_000_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ]
        ]

        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = true

        let bufferAttrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: w,
            kCVPixelBufferHeightKey as String: h
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: bufferAttrs
        )

        guard writer.canAdd(input) else { return false }
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        self.assetWriter = writer
        self.videoInput = input
        self.pixelBufferAdaptor = adaptor
        self.outputURL = url
        self.videoWidth = w
        self.videoHeight = h
        self.targetView = view
        self.startTime = CACurrentMediaTime()
        self.isWritingFrame = false

        let link = CADisplayLink(target: self, selector: #selector(captureFrame))
        link.preferredFramesPerSecond = 30
        link.add(to: .main, forMode: .common)
        self.displayLink = link
        return true
    }

    @objc private func captureFrame() {
        guard !isWritingFrame,
              let view = targetView,
              let input = videoInput,
              input.isReadyForMoreMediaData else { return }

        isWritingFrame = true
        let elapsed = CACurrentMediaTime() - startTime
        let pts = CMTime(seconds: elapsed, preferredTimescale: 600)
        let image = view.snapshot()

        recordingQueue.async { [weak self] in
            defer { self?.isWritingFrame = false }
            guard let self = self,
                  let cgImage = image.cgImage,
                  let adaptor = self.pixelBufferAdaptor,
                  let pool = adaptor.pixelBufferPool,
                  let input = self.videoInput,
                  input.isReadyForMoreMediaData else { return }

            var pixelBuffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer) == kCVReturnSuccess,
                  let pb = pixelBuffer else { return }

            CVPixelBufferLockBaseAddress(pb, [])
            if let ctx = CGContext(
                data: CVPixelBufferGetBaseAddress(pb),
                width: self.videoWidth,
                height: self.videoHeight,
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            ) {
                ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: self.videoWidth, height: self.videoHeight))
            }
            CVPixelBufferUnlockBaseAddress(pb, [])

            adaptor.append(pb, withPresentationTime: pts)
        }
    }

    func stop(completion: @escaping (Bool, String) -> Void) {
        displayLink?.invalidate()
        displayLink = nil

        recordingQueue.async { [weak self] in
            guard let self = self,
                  let writer = self.assetWriter,
                  let input = self.videoInput,
                  let url = self.outputURL else {
                DispatchQueue.main.async { completion(false, "녹화 오류") }
                return
            }

            input.markAsFinished()
            writer.finishWriting {
                self.assetWriter = nil
                self.videoInput = nil
                self.pixelBufferAdaptor = nil

                PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                    guard status == .authorized || status == .limited else {
                        DispatchQueue.main.async { completion(false, "사진 권한 필요") }
                        return
                    }
                    PHPhotoLibrary.shared().performChanges({
                        PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
                    }) { success, _ in
                        try? FileManager.default.removeItem(at: url)
                        DispatchQueue.main.async {
                            completion(success, success ? "저장 완료!" : "저장 실패")
                        }
                    }
                }
            }
        }
    }
}

// MARK: - ARSCNView 래퍼 (16:9 정사이즈 + HDMI Metal 직접 알파 합성 + 트래킹 스무딩 + 정렬 3종)
struct ARStudioViewContainer: UIViewRepresentable {
    @ObservedObject var settings: StudioXRSettings

    func makeCoordinator() -> Coordinator {
        Coordinator(settings: settings)
    }

    func makeUIView(context: Context) -> ARSCNView {
        let arView = ARSCNView(frame: .zero)
        arView.automaticallyUpdatesLighting = false
        arView.autoenablesDefaultLighting = false
        arView.contentMode = .scaleAspectFit
        arView.delegate = context.coordinator

        let scene = SCNScene()
        arView.scene = scene

        let config = context.coordinator.makeARConfig(detectVerticalPlane: true)
        arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])

        context.coordinator.setupScene(in: arView)
        return arView
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {
        context.coordinator.update(from: settings, in: uiView)
    }

    // MARK: - 301st / 303st 3D 메쉬 & 정렬 & 색보정 & 실시간 트래킹 스무딩 엔진
    class Coordinator: NSObject, ARSCNViewDelegate {
        private var settings: StudioXRSettings

        private weak var mainARView: ARSCNView?
        private weak var extVC: ExternalDisplayViewController?

        private let anchorNode = SCNNode()
        private let wallNode = SCNNode()
        private let guideNode = SCNNode()
        private let wallMaterial = SCNMaterial()

        // 외부 HDMI 전용 노드 및 머티리얼 (guideNode·마커 완전 제외)
        private let extAnchorNode = SCNNode()
        private let extWallNode = SCNNode()
        private let extWallMaterial = SCNMaterial()

        // 트래킹 튐 방지(스무딩) 기준 앵커 및 필터 상태
        private var baseAnchorTransform: simd_float4x4 = {
            var m = matrix_identity_float4x4
            m.columns.3 = SIMD4<Float>(0, 0, -6.0, 1.0)
            return m
        }()
        private var currentSmoothing: Float = StudioXRSettings.defaultTrackingSmoothing
        private var hasSmoothedPose: Bool = false
        private var smoothedPos: SIMD3<Float> = .zero
        private var smoothedQuat: simd_quatf = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)

        // 두 점 찍기 임시 포인트 & 마커 (아이폰 화면 전용)
        private var twoPointFirst: SIMD3<Float>? = nil
        private var markerNode1: SCNNode? = nil

        // 1초 맞춤(0.3초 평균화) 샘플링용
        private var snapSamplesPos: [SIMD3<Float>] = []
        private var snapSamplesSin: [Float] = []
        private var snapSamplesCos: [Float] = []
        private var snapTimer: Timer? = nil

        private var cachedSources: [SCNGeometrySource] = []
        private var cachedElements: [SCNGeometryElement] = []

        private let recorder = ARVideoRecorder()
        private var recordTimer: Timer?

        private var lastSnapTrigger: Int = 0
        private var lastWallDetectTrigger: Int = 0
        private var lastTwoPointCaptureTrigger: Int = 0
        private var lastTwoPointCancelTrigger: Int = 0
        private var lastResetAnchorTrigger: Int = 0
        private var lastRecordToggleTrigger: Int = 0
        private var lastCameraLockTrigger: Int = 0
        private var lastPreset: BackgroundPreset? = nil
        private var lastImageId: ObjectIdentifier? = nil
        private var lastGeomKey: String = ""
        private var presetImageCache: [BackgroundPreset: UIImage] = [:]

        // 표준 스트레이트 알파 + 틴트/대비/채도 포함 프래그먼트 셰이더
        private static let fragmentShader = """
        uniform float uCropBottom;
        uniform float uFeather;
        uniform float uBrightness;
        uniform float uContrast;
        uniform float uSaturation;
        uniform float uWarmth;
        uniform float uTint;

        #pragma body
        float maxV = max(1.0 - uCropBottom, 0.01);
        float bottomDist = clamp((maxV - _surface.diffuseTexcoord.y) / maxV, 0.0, 1.0);
        float alphaFade = 1.0;
        if (uFeather > 0.001) {
            alphaFade = smoothstep(0.0, uFeather, bottomDist);
        }

        vec3 col = _output.color.rgb;
        col *= uBrightness;
        col = (col - 0.5) * uContrast + 0.5;
        float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
        col = mix(vec3(luma), col, uSaturation);

        // 색온도 (파랑 <-> 노랑)
        col.r *= (1.0 + uWarmth * 0.25);
        col.b *= (1.0 - uWarmth * 0.25);

        // 틴트 (초록 <-> 마젠타: LED 월 핑크/마젠타 보정)
        col.g *= (1.0 - uTint * 0.28);
        col.r *= (1.0 + uTint * 0.14);
        col.b *= (1.0 + uTint * 0.14);

        float finalAlpha = clamp(_output.color.a * alphaFade, 0.0, 1.0);
        _output.color = vec4(clamp(col, 0.0, 1.0), finalAlpha);
        """

        init(settings: StudioXRSettings) {
            self.settings = settings
            self.currentSmoothing = settings.trackingSmoothing
            super.init()
        }

        // MARK: - 매 프레임 트래킹 튐 방지 필터 (iPhone & HDMI 동시 적용)
        func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
            guard let frame = mainARView?.session.currentFrame else { return }
            let s = currentSmoothing

            if s <= 0.001 {
                hasSmoothedPose = false
                anchorNode.simdTransform = baseAnchorTransform
                extAnchorNode.simdTransform = baseAnchorTransform
                return
            }

            let rawCam = frame.camera.transform
            let rawPos = SIMD3<Float>(rawCam.columns.3.x, rawCam.columns.3.y, rawCam.columns.3.z)
            let rawQuat = simd_quatf(rawCam)

            if !hasSmoothedPose {
                smoothedPos = rawPos
                smoothedQuat = rawQuat
                hasSmoothedPose = true
            } else {
                // ARKit VIO 순간 점프(스파이크) 감지 시 이동 속도를 더 부드럽게 억제
                let posDelta = simd_length(rawPos - smoothedPos)
                if posDelta > 1.5 {
                    // 세션 리셋 등 아주 큰 이동은 즉시 추종
                    smoothedPos = rawPos
                    smoothedQuat = rawQuat
                } else {
                    var posAlpha = max(0.05, 1.0 - s * 0.88)
                    if posDelta > 0.025 {
                        // 1프레임 내 2.5cm 이상 튀는 VIO 점프를 강하게 눌러줌
                        posAlpha *= 0.45
                    }
                    // 회전(자이로)은 팬 반응성을 유지하면서 미세 흔들림만 정돈
                    let rotAlpha = max(0.30, 1.0 - s * 0.60)

                    smoothedPos = simd_mix(smoothedPos, rawPos, SIMD3<Float>(repeating: posAlpha))
                    smoothedQuat = simd_slerp(smoothedQuat, rawQuat, rotAlpha)
                }
            }

            var smoothCam = simd_matrix4x4(smoothedQuat)
            smoothCam.columns.3 = SIMD4<Float>(smoothedPos.x, smoothedPos.y, smoothedPos.z, 1.0)

            let compensatedAnchor = rawCam * simd_inverse(smoothCam) * baseAnchorTransform
            anchorNode.simdTransform = compensatedAnchor
            extAnchorNode.simdTransform = compensatedAnchor
        }

        func makeARConfig(detectVerticalPlane: Bool) -> ARWorldTrackingConfiguration {
            let config = ARWorldTrackingConfiguration()
            config.worldAlignment = .gravity
            config.planeDetection = detectVerticalPlane ? [.vertical] : []
            config.isAutoFocusEnabled = false // LED 월 초점 흔들림(튐) 방지

            if let wide16x9 = ARWorldTrackingConfiguration.supportedVideoFormats
                .filter({ abs(($0.imageResolution.width / $0.imageResolution.height) - (16.0 / 9.0)) < 0.05 })
                .sorted(by: { $0.imageResolution.width > $1.imageResolution.width })
                .first {
                config.videoFormat = wide16x9
            }
            return config
        }

        private func setPlaneDetection(enabled: Bool, in arView: ARSCNView) {
            let config = makeARConfig(detectVerticalPlane: enabled)
            arView.session.run(config) // 트래킹 리셋 없이 평면 감지만 ON/OFF
        }

        private func configureMainWallMaterial(_ mat: SCNMaterial) {
            mat.lightingModel = .constant
            mat.isDoubleSided = true
            mat.blendMode = .alpha
            mat.transparencyMode = .aOne
            mat.transparency = 0.999
            mat.writesToDepthBuffer = false
            mat.diffuse.wrapS = .clamp
            mat.diffuse.wrapT = .clamp
            mat.shaderModifiers = [.fragment: Self.fragmentShader]
        }

        private func configureExternalWallMaterial(_ mat: SCNMaterial) {
            // 오프스크린 텍스처에 순수 RGB + Alpha를 그대로 기록 (.replace) -> Metal 셰이더에서 직접 mix
            mat.lightingModel = .constant
            mat.isDoubleSided = true
            mat.blendMode = .replace
            mat.transparencyMode = .aOne
            mat.transparency = 1.0
            mat.writesToDepthBuffer = true
            mat.diffuse.wrapS = .clamp
            mat.diffuse.wrapT = .clamp
            mat.shaderModifiers = [.fragment: Self.fragmentShader]
        }

        func setupScene(in arView: ARSCNView) {
            mainARView = arView

            configureMainWallMaterial(wallMaterial)
            configureExternalWallMaterial(extWallMaterial)

            anchorNode.simdTransform = baseAnchorTransform
            anchorNode.addChildNode(wallNode)
            anchorNode.addChildNode(guideNode)
            arView.scene.rootNode.addChildNode(anchorNode)

            extAnchorNode.simdTransform = baseAnchorTransform
            extAnchorNode.addChildNode(extWallNode)

            applyTextureIfNeeded(settings: settings)
            rebuildGeometryIfNeeded(settings: settings)
            updateMaterialUniforms(settings: settings)

            ExternalDisplayManager.shared.coordinator = self
            ExternalDisplayManager.shared.onConnectionChanged = { [weak self] connected in
                DispatchQueue.main.async {
                    self?.settings.hdmiConnected = connected
                }
            }
            let alreadyConnected = ExternalDisplayManager.shared.isConnected
            DispatchQueue.main.async {
                self.settings.hdmiConnected = alreadyConnected
            }
            if let vc = ExternalDisplayManager.shared.externalVC {
                bindExternalDisplay(vc: vc)
            }
        }

        func bindExternalDisplay(vc: ExternalDisplayViewController) {
            extVC = vc

            extAnchorNode.removeFromParentNode()
            vc.extScene.rootNode.addChildNode(extAnchorNode)

            syncTexture(to: extWallMaterial, settings: settings)
            syncExternalGeometry()
            updateMaterialUniforms(settings: settings)

            extAnchorNode.simdTransform = anchorNode.simdTransform
            extWallNode.position = wallNode.position
            extWallNode.eulerAngles = wallNode.eulerAngles

            vc.arSession = mainARView?.session
            vc.zoomScale = Float(settings.zoomScale)
            vc.rotate180 = settings.hdmiRotate180
        }

        func unbindExternalDisplay() {
            extAnchorNode.removeFromParentNode()
            extVC?.arSession = nil
            extVC = nil
        }

        func update(from s: StudioXRSettings, in arView: ARSCNView) {
            currentSmoothing = s.trackingSmoothing

            if s.snapFrontTrigger != lastSnapTrigger {
                lastSnapTrigger = s.snapFrontTrigger
                startAveragedSnapToFrontWall(in: arView)
            }

            if s.wallDetectTrigger != lastWallDetectTrigger {
                lastWallDetectTrigger = s.wallDetectTrigger
                setPlaneDetection(enabled: true, in: arView)
                detectAndSnapVerticalWall(in: arView)
            }

            if s.twoPointCaptureTrigger != lastTwoPointCaptureTrigger {
                lastTwoPointCaptureTrigger = s.twoPointCaptureTrigger
                setPlaneDetection(enabled: true, in: arView)
                captureTwoPointStep(in: arView)
            }

            if s.twoPointCancelTrigger != lastTwoPointCancelTrigger {
                lastTwoPointCancelTrigger = s.twoPointCancelTrigger
                cancelTwoPointMode()
            }

            if s.resetAnchorTrigger != lastResetAnchorTrigger {
                lastResetAnchorTrigger = s.resetAnchorTrigger
                resetAnchor(in: arView)
            }

            if s.recordToggleTrigger != lastRecordToggleTrigger {
                lastRecordToggleTrigger = s.recordToggleTrigger
                toggleRecording(in: arView)
            }

            if s.cameraLockTrigger != lastCameraLockTrigger {
                lastCameraLockTrigger = s.cameraLockTrigger
                toggleCameraExposureAndWhiteBalanceLock()
            }

            applyTextureIfNeeded(settings: s)

            wallNode.position = SCNVector3(s.horizontalOffset, s.posY, s.depthOffset)
            wallNode.eulerAngles.y = s.yawOffset * .pi / 180.0
            extWallNode.position = wallNode.position
            extWallNode.eulerAngles = wallNode.eulerAngles

            guideNode.position = wallNode.position
            guideNode.eulerAngles = wallNode.eulerAngles
            guideNode.isHidden = !s.showGuideLine || !s.showControls || s.twoPointStep > 0

            rebuildGeometryIfNeeded(settings: s)
            updateMaterialUniforms(settings: s)

            extVC?.zoomScale = Float(s.zoomScale)
            extVC?.rotate180 = s.hdmiRotate180
        }

        // MARK: - 카메라 노출(AE) & 화이트밸런스(AWB) & 초점(AF) 잠금/해제
        private func toggleCameraExposureAndWhiteBalanceLock() {
            guard let device = ARWorldTrackingConfiguration.configurableCaptureDeviceForPrimaryCamera else {
                DispatchQueue.main.async {
                    self.settings.statusMessage = "카메라 제어를 지원하지 않는 기기입니다."
                }
                return
            }

            let targetLock = !settings.isCameraLocked
            do {
                try device.lockForConfiguration()
                if targetLock {
                    if device.isExposureModeSupported(.locked) {
                        device.exposureMode = .locked
                    }
                    if device.isWhiteBalanceModeSupported(.locked) {
                        device.whiteBalanceMode = .locked
                    }
                    if device.isFocusModeSupported(.locked) {
                        device.focusMode = .locked
                    }
                } else {
                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    }
                    if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                        device.whiteBalanceMode = .continuousAutoWhiteBalance
                    }
                    if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                }
                device.unlockForConfiguration()

                DispatchQueue.main.async {
                    self.settings.isCameraLocked = targetLock
                    self.settings.statusMessage = targetLock
                        ? "노출·화이트밸런스·초점 고정됨 (색·튐 방지)"
                        : "카메라 노출·화이트밸런스·초점 자동 복귀됨"
                }
            } catch {
                DispatchQueue.main.async {
                    self.settings.statusMessage = "카메라 잠금 설정 실패"
                }
            }
        }

        private func applyAnchorTransform(position: SIMD3<Float>, yaw: Float, message: String, lockPlanesIn arView: ARSCNView? = nil) {
            let rot = simd_quatf(angle: yaw, axis: SIMD3<Float>(0, 1, 0))
            var mat = simd_matrix4x4(rot)
            mat.columns.3 = SIMD4<Float>(position.x, position.y, position.z, 1.0)

            baseAnchorTransform = mat
            hasSmoothedPose = false
            anchorNode.simdTransform = mat
            extAnchorNode.simdTransform = mat

            if let view = arView {
                setPlaneDetection(enabled: false, in: view)
            }

            DispatchQueue.main.async {
                self.settings.horizontalOffset = 0.0
                self.settings.depthOffset = 0.0
                self.settings.yawOffset = 0.0
                self.settings.statusMessage = message
            }
        }

        // MARK: - 정렬 1: 1초 맞춤 (0.3초 동안 카메라 각도 평균 보정)
        private func startAveragedSnapToFrontWall(in arView: ARSCNView) {
            snapTimer?.invalidate()
            snapSamplesPos.removeAll()
            snapSamplesSin.removeAll()
            snapSamplesCos.removeAll()

            DispatchQueue.main.async {
                self.settings.statusMessage = "정면 각도 안정화 측정 중..."
            }

            var ticks = 0
            snapTimer = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { [weak self, weak arView] timer in
                guard let self = self, let arView = arView else {
                    timer.invalidate()
                    return
                }
                if let frame = arView.session.currentFrame {
                    let t = frame.camera.transform
                    let pos = SIMD3<Float>(t.columns.3.x, t.columns.3.y, t.columns.3.z)
                    let forward = SIMD3<Float>(-t.columns.2.x, 0, -t.columns.2.z)
                    let yaw = atan2(-forward.x, -forward.z)
                    self.snapSamplesPos.append(pos)
                    self.snapSamplesSin.append(sin(yaw))
                    self.snapSamplesCos.append(cos(yaw))
                }
                ticks += 1
                if ticks >= 10 {
                    timer.invalidate()
                    self.snapTimer = nil
                    guard !self.snapSamplesPos.isEmpty else { return }
                    let count = Float(self.snapSamplesPos.count)
                    let avgPos = self.snapSamplesPos.reduce(SIMD3<Float>(0, 0, 0), +) / count
                    let avgSin = self.snapSamplesSin.reduce(0, +) / count
                    let avgCos = self.snapSamplesCos.reduce(0, +) / count
                    let avgYaw = atan2(avgSin, avgCos)
                    self.applyAnchorTransform(
                        position: avgPos,
                        yaw: avgYaw,
                        message: "1초 맞춤 완료 (트래킹 안정화 적용)",
                        lockPlanesIn: arView
                    )
                }
            }
        }

        // MARK: - 정렬 2: 자동 벽 감지 (1회 탭 Raycast)
        private func detectAndSnapVerticalWall(in arView: ARSCNView) {
            guard let frame = arView.session.currentFrame else { return }
            let center = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
            let camT = frame.camera.transform
            let camPos = SIMD3<Float>(camT.columns.3.x, camT.columns.3.y, camT.columns.3.z)

            let queryExisting = arView.raycastQuery(from: center, allowing: .existingPlaneGeometry, alignment: .vertical)
            let queryEstimated = arView.raycastQuery(from: center, allowing: .estimatedPlane, alignment: .vertical)

            let hit = queryExisting.flatMap { arView.session.raycast($0).first }
                ?? queryEstimated.flatMap { arView.session.raycast($0).first }

            guard let result = hit else {
                DispatchQueue.main.async {
                    self.settings.statusMessage = "벽 감지 실패: 벽을 좌우로 살짝 비춘 뒤 다시 시도하거나 [두 점 찍기]를 사용하세요."
                }
                return
            }

            let hitT = result.worldTransform
            let hitPos = SIMD3<Float>(hitT.columns.3.x, camPos.y, hitT.columns.3.z)

            var nx = hitT.columns.1.x
            var nz = hitT.columns.1.z
            let len = hypot(nx, nz)
            if len < 0.1 {
                nx = camPos.x - hitPos.x
                nz = camPos.z - hitPos.z
            }
            let toCamX = camPos.x - hitPos.x
            let toCamZ = camPos.z - hitPos.z
            if (nx * toCamX + nz * toCamZ) < 0 {
                nx = -nx
                nz = -nz
            }

            let yaw = atan2(nx, nz)
            applyAnchorTransform(position: hitPos, yaw: yaw, message: "자동 벽 감지 정렬 완료!", lockPlanesIn: arView)
        }

        // MARK: - 정렬 3: 두 점 찍기 (좌측 → 우측)
        private func sampleCenterWorldPoint(in arView: ARSCNView) -> SIMD3<Float>? {
            let center = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)

            if let q = arView.raycastQuery(from: center, allowing: .existingPlaneGeometry, alignment: .vertical),
               let r = arView.session.raycast(q).first {
                return SIMD3<Float>(r.worldTransform.columns.3.x, r.worldTransform.columns.3.y, r.worldTransform.columns.3.z)
            }
            if let q = arView.raycastQuery(from: center, allowing: .estimatedPlane, alignment: .vertical),
               let r = arView.session.raycast(q).first {
                return SIMD3<Float>(r.worldTransform.columns.3.x, r.worldTransform.columns.3.y, r.worldTransform.columns.3.z)
            }
            if let q = arView.raycastQuery(from: center, allowing: .estimatedPlane, alignment: .any),
               let r = arView.session.raycast(q).first {
                return SIMD3<Float>(r.worldTransform.columns.3.x, r.worldTransform.columns.3.y, r.worldTransform.columns.3.z)
            }
            if let frame = arView.session.currentFrame,
               let points = frame.rawFeaturePoints?.points,
               !points.isEmpty {
                let camT = frame.camera.transform
                let camPos = SIMD3<Float>(camT.columns.3.x, camT.columns.3.y, camT.columns.3.z)
                let camFwd = simd_normalize(SIMD3<Float>(-camT.columns.2.x, -camT.columns.2.y, -camT.columns.2.z))

                var bestPt: SIMD3<Float>? = nil
                var bestAngle: Float = 0.08
                for pt in points {
                    let v = pt - camPos
                    let d = simd_length(v)
                    guard d > 0.6 && d < 25.0 else { continue }
                    let dir = v / d
                    let dotVal = simd_dot(dir, camFwd)
                    let angle = acos(min(max(dotVal, -1.0), 1.0))
                    if angle < bestAngle {
                        bestAngle = angle
                        bestPt = pt
                    }
                }
                return bestPt
            }
            return nil
        }

        private func captureTwoPointStep(in arView: ARSCNView) {
            guard let frame = arView.session.currentFrame else { return }
            guard let pt = sampleCenterWorldPoint(in: arView) else {
                DispatchQueue.main.async {
                    self.settings.statusMessage = "점 인식 실패: 벽을 1~2초 비춘 뒤 다시 눌러주세요."
                }
                return
            }

            if settings.twoPointStep == 1 {
                twoPointFirst = pt
                markerNode1?.removeFromParentNode()

                let sphere = SCNSphere(radius: 0.08)
                let mat = SCNMaterial()
                mat.lightingModel = .constant
                mat.diffuse.contents = UIColor.systemYellow
                sphere.materials = [mat]

                let node = SCNNode(geometry: sphere)
                node.position = SCNVector3(pt.x, pt.y, pt.z)
                arView.scene.rootNode.addChildNode(node)
                markerNode1 = node

                DispatchQueue.main.async {
                    self.settings.twoPointStep = 2
                    self.settings.statusMessage = "1번 점 저장됨! 이제 우측 지점을 찍으세요."
                }
            } else if settings.twoPointStep == 2, let p1 = twoPointFirst {
                let dx = pt.x - p1.x
                let dz = pt.z - p1.z
                let dist = hypot(dx, dz)

                guard dist >= 0.4 else {
                    DispatchQueue.main.async {
                        self.settings.statusMessage = "두 점이 너무 가깝습니다. 더 넓게 찍어주세요."
                    }
                    return
                }

                let camT = frame.camera.transform
                let camPos = SIMD3<Float>(camT.columns.3.x, camT.columns.3.y, camT.columns.3.z)
                let mid = SIMD3<Float>((p1.x + pt.x) * 0.5, camPos.y, (p1.z + pt.z) * 0.5)

                var nx = -dz
                var nz = dx
                let toCamX = camPos.x - mid.x
                let toCamZ = camPos.z - mid.z
                if (nx * toCamX + nz * toCamZ) < 0 {
                    nx = -nx
                    nz = -nz
                }
                let yaw = atan2(nx, nz)

                markerNode1?.removeFromParentNode()
                markerNode1 = nil
                twoPointFirst = nil

                DispatchQueue.main.async {
                    self.settings.twoPointStep = 0
                }
                applyAnchorTransform(
                    position: mid,
                    yaw: yaw,
                    message: String(format: "두 점 정렬 완료! (간격 %.1fm · 평면감지 잠금)", dist),
                    lockPlanesIn: arView
                )
            }
        }

        private func cancelTwoPointMode() {
            markerNode1?.removeFromParentNode()
            markerNode1 = nil
            twoPointFirst = nil
            DispatchQueue.main.async {
                self.settings.twoPointStep = 0
                self.settings.statusMessage = "두 점 찍기 취소됨"
            }
        }

        private func resetAnchor(in arView: ARSCNView) {
            setPlaneDetection(enabled: true, in: arView)
            guard let frame = arView.session.currentFrame else {
                applyAnchorTransform(position: SIMD3<Float>(0, 0, -6.0), yaw: 0, message: "정면 위치 기본값으로 초기화됨")
                return
            }
            let t = frame.camera.transform
            let camPos = SIMD3<Float>(t.columns.3.x, t.columns.3.y, t.columns.3.z)
            let forward = SIMD3<Float>(-t.columns.2.x, 0, -t.columns.2.z)
            let len = max(hypot(forward.x, forward.z), 0.001)
            let dirX = forward.x / len
            let dirZ = forward.z / len
            let yaw = atan2(-dirX, -dirZ)

            applyAnchorTransform(
                position: SIMD3<Float>(camPos.x + dirX * 6.0, camPos.y, camPos.z + dirZ * 6.0),
                yaw: yaw,
                message: "정면 위치 기본값으로 초기화됨"
            )
        }

        private func toggleRecording(in arView: ARSCNView) {
            if !settings.isRecording {
                if recorder.start(view: arView) {
                    DispatchQueue.main.async {
                        self.settings.isRecording = true
                        self.settings.recordingSeconds = 0
                        self.settings.recordingToast = ""
                        self.recordTimer?.invalidate()
                        self.recordTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
                            self.settings.recordingSeconds += 1
                        }
                    }
                }
            } else {
                recordTimer?.invalidate()
                recordTimer = nil
                DispatchQueue.main.async {
                    self.settings.isRecording = false
                    self.settings.recordingToast = "저장 중..."
                }
                recorder.stop { _, message in
                    self.settings.recordingToast = message
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                        if !self.settings.isRecording {
                            self.settings.recordingToast = ""
                        }
                    }
                }
            }
        }

        private func syncTexture(to material: SCNMaterial, settings s: StudioXRSettings) {
            switch s.backgroundPreset {
            case .custom:
                material.diffuse.wrapS = .clamp
                material.diffuse.contents = s.customImage ?? makePresetImage(.cloudySky)
            default:
                material.diffuse.wrapS = .repeat
                material.diffuse.contents = makePresetImage(s.backgroundPreset)
            }
        }

        private func applyTextureIfNeeded(settings s: StudioXRSettings) {
            let curId = s.customImage.map { ObjectIdentifier($0) }
            if s.backgroundPreset == lastPreset && curId == lastImageId {
                return
            }
            lastPreset = s.backgroundPreset
            lastImageId = curId

            syncTexture(to: wallMaterial, settings: s)
            syncTexture(to: extWallMaterial, settings: s)
        }

        private func updateMaterialUniforms(settings s: StudioXRSettings) {
            let scaleU = 1.0 / max(s.imageScaleX, 0.2)
            let offsetU = (1.0 - scaleU) * 0.5 - s.imageOffsetX
            let scaleV = max(1.0 - s.cropBottom, 0.05)

            var mat = SCNMatrix4Identity
            mat.m11 = scaleU
            mat.m22 = scaleV
            mat.m41 = offsetU

            for m in [wallMaterial, extWallMaterial] {
                m.diffuse.contentsTransform = mat
                m.setValue(NSNumber(value: s.cropBottom), forKey: "uCropBottom")
                m.setValue(NSNumber(value: s.feather), forKey: "uFeather")
                m.setValue(NSNumber(value: s.brightness), forKey: "uBrightness")
                m.setValue(NSNumber(value: s.contrast), forKey: "uContrast")
                m.setValue(NSNumber(value: s.saturation), forKey: "uSaturation")
                m.setValue(NSNumber(value: s.warmth), forKey: "uWarmth")
                m.setValue(NSNumber(value: s.tint), forKey: "uTint")
            }
        }

        private func syncExternalGeometry() {
            guard !cachedSources.isEmpty, !cachedElements.isEmpty else { return }
            let extGeom = SCNGeometry(sources: cachedSources, elements: cachedElements)
            extGeom.materials = [extWallMaterial]
            extWallNode.geometry = extGeom
        }

        // MARK: - 301st / 303st 스튜디오별 3D 메쉬 생성
        private struct PathPt {
            let x: Float
            let z: Float
            let nx: Float
            let nz: Float
            let dist: Float
        }

        private func buildStudio301Path(w: Float) -> (path: [PathPt], mainTotalLen: Float) {
            let leftExtLen: Float = 6.0 * w
            let leftLen: Float = 16.0 * w
            let cornerArcLen: Float = 9.0 * w
            let frontLen: Float = 14.0 * w
            let rightLen: Float = 33.0 * w
            let rightReturnLen: Float = 9.0 * w

            let mainTotalLen: Float = leftLen + cornerArcLen + frontLen + cornerArcLen + rightLen
            let R: Float = cornerArcLen / (.pi * 0.5)
            let halfFront = frontLen * 0.5

            var path: [PathPt] = []

            let leftExtSteps = 6
            for i in 0..<leftExtSteps {
                let f = Float(i) / Float(leftExtSteps)
                let z = (R + leftLen + leftExtLen) - f * leftExtLen
                let d = -leftExtLen + f * leftExtLen
                path.append(PathPt(x: -halfFront - R, z: z, nx: 1, nz: 0, dist: d))
            }

            var curDist: Float = 0.0

            let leftSteps = 16
            for i in 0..<leftSteps {
                let f = Float(i) / Float(leftSteps)
                let z = (R + leftLen) - f * leftLen
                path.append(PathPt(x: -halfFront - R, z: z, nx: 1, nz: 0, dist: curDist + f * leftLen))
            }
            curDist += leftLen

            let cornerSteps = 18
            for i in 0..<cornerSteps {
                let f = Float(i) / Float(cornerSteps)
                let a = Float.pi + f * (Float.pi * 0.5)
                let x = -halfFront + R * cos(a)
                let z = R + R * sin(a)
                path.append(PathPt(x: x, z: z, nx: -cos(a), nz: -sin(a), dist: curDist + f * cornerArcLen))
            }
            curDist += cornerArcLen

            let frontSteps = 14
            for i in 0..<frontSteps {
                let f = Float(i) / Float(frontSteps)
                let x = -halfFront + f * frontLen
                path.append(PathPt(x: x, z: 0, nx: 0, nz: 1, dist: curDist + f * frontLen))
            }
            curDist += frontLen

            for i in 0..<cornerSteps {
                let f = Float(i) / Float(cornerSteps)
                let a = -(Float.pi * 0.5) + f * (Float.pi * 0.5)
                let x = halfFront + R * cos(a)
                let z = R + R * sin(a)
                path.append(PathPt(x: x, z: z, nx: -cos(a), nz: -sin(a), dist: curDist + f * cornerArcLen))
            }
            curDist += cornerArcLen

            let rightSteps = 33
            for i in 0..<rightSteps {
                let f = Float(i) / Float(rightSteps)
                let z = R + f * rightLen
                path.append(PathPt(x: halfFront + R, z: z, nx: -1, nz: 0, dist: curDist + f * rightLen))
            }
            curDist += rightLen

            let returnSteps = 9
            for i in 0...returnSteps {
                let f = Float(i) / Float(returnSteps)
                let x = (halfFront + R) - f * rightReturnLen
                let nx: Float = (i == 0) ? -0.707 : 0.0
                let nz: Float = (i == 0) ? -0.707 : -1.0
                path.append(PathPt(x: x, z: R + rightLen, nx: nx, nz: nz, dist: curDist + f * rightReturnLen))
            }

            return (path, mainTotalLen)
        }

        private func buildStudio303Path(w: Float) -> (path: [PathPt], mainTotalLen: Float) {
            let leftExtLen: Float = 4.0 * w
            let leftLen: Float = 10.0 * w
            let topCornerLen: Float = 5.0 * w
            let frontLen: Float = 13.0 * w
            let rightLen: Float = 25.0 * w
            let bottomCornerLen: Float = 4.0 * w
            let rightExtLen: Float = 4.0 * w

            let mainTotalLen: Float = leftLen + topCornerLen + frontLen + topCornerLen + rightLen + bottomCornerLen
            let R1: Float = topCornerLen / (.pi * 0.5)
            let R2: Float = bottomCornerLen / (.pi * 0.5)
            let halfFront = frontLen * 0.5

            var path: [PathPt] = []

            let leftExtSteps = 4
            for i in 0..<leftExtSteps {
                let f = Float(i) / Float(leftExtSteps)
                let z = (R1 + leftLen + leftExtLen) - f * leftExtLen
                let d = -leftExtLen + f * leftExtLen
                path.append(PathPt(x: -halfFront - R1, z: z, nx: 1, nz: 0, dist: d))
            }

            var curDist: Float = 0.0

            let leftSteps = 10
            for i in 0..<leftSteps {
                let f = Float(i) / Float(leftSteps)
                let z = (R1 + leftLen) - f * leftLen
                path.append(PathPt(x: -halfFront - R1, z: z, nx: 1, nz: 0, dist: curDist + f * leftLen))
            }
            curDist += leftLen

            let cornerSteps = 14
            for i in 0..<cornerSteps {
                let f = Float(i) / Float(cornerSteps)
                let a = Float.pi + f * (Float.pi * 0.5)
                let x = -halfFront + R1 * cos(a)
                let z = R1 + R1 * sin(a)
                path.append(PathPt(x: x, z: z, nx: -cos(a), nz: -sin(a), dist: curDist + f * topCornerLen))
            }
            curDist += topCornerLen

            let frontSteps = 13
            for i in 0..<frontSteps {
                let f = Float(i) / Float(frontSteps)
                let x = -halfFront + f * frontLen
                path.append(PathPt(x: x, z: 0, nx: 0, nz: 1, dist: curDist + f * frontLen))
            }
            curDist += frontLen

            for i in 0..<cornerSteps {
                let f = Float(i) / Float(cornerSteps)
                let a = -(Float.pi * 0.5) + f * (Float.pi * 0.5)
                let x = halfFront + R1 * cos(a)
                let z = R1 + R1 * sin(a)
                path.append(PathPt(x: x, z: z, nx: -cos(a), nz: -sin(a), dist: curDist + f * topCornerLen))
            }
            curDist += topCornerLen

            let rightSteps = 25
            for i in 0..<rightSteps {
                let f = Float(i) / Float(rightSteps)
                let z = R1 + f * rightLen
                path.append(PathPt(x: halfFront + R1, z: z, nx: -1, nz: 0, dist: curDist + f * rightLen))
            }
            curDist += rightLen

            let bottomCornerSteps = 12
            let cx2 = halfFront + R1 - R2
            let cz2 = R1 + rightLen
            for i in 0..<bottomCornerSteps {
                let f = Float(i) / Float(bottomCornerSteps)
                let a = f * (Float.pi * 0.5)
                let x = cx2 + R2 * cos(a)
                let z = cz2 + R2 * sin(a)
                path.append(PathPt(x: x, z: z, nx: -cos(a), nz: -sin(a), dist: curDist + f * bottomCornerLen))
            }
            curDist += bottomCornerLen

            let rightExtSteps = 4
            for i in 0...rightExtSteps {
                let f = Float(i) / Float(rightExtSteps)
                let x = cx2 - f * rightExtLen
                let z = cz2 + R2
                path.append(PathPt(x: x, z: z, nx: 0, nz: -1, dist: curDist + f * rightExtLen))
            }

            return (path, mainTotalLen)
        }

        private func rebuildGeometryIfNeeded(settings s: StudioXRSettings) {
            let key = String(format: "%@_%.3f_%.2f_%.2f", s.selectedStudio.rawValue, s.panelWidth, s.ceilingHeight, s.domeCurve)
            guard key != lastGeomKey else { return }
            lastGeomKey = key

            let built = (s.selectedStudio == .studio301)
                ? buildStudio301Path(w: s.panelWidth)
                : buildStudio303Path(w: s.panelWidth)
            let path = built.path
            let mainTotalLen = built.mainTotalLen

            let rows = 16
            let cols = path.count - 1
            var vertices: [SCNVector3] = []
            var uvs: [CGPoint] = []
            var indices: [UInt32] = []

            for r in 0...rows {
                let t = Float(r) / Float(rows)
                let inward = s.domeCurve * s.ceilingHeight * 0.55 * (t * t)
                let curY = s.ceilingHeight * t

                for pt in path {
                    let vx = pt.x + pt.nx * inward
                    let vz = pt.z + pt.nz * inward
                    let u = pt.dist / mainTotalLen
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

            cachedSources = [
                SCNGeometrySource(vertices: vertices),
                SCNGeometrySource(textureCoordinates: uvs)
            ]
            cachedElements = [SCNGeometryElement(indices: indices, primitiveType: .triangles)]

            let geom = SCNGeometry(sources: cachedSources, elements: cachedElements)
            geom.materials = [wallMaterial]
            wallNode.geometry = geom

            syncExternalGeometry()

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

        // MARK: - 자연스러운 프랙탈 노이즈(fBM) 기반 하늘/구름 프리셋 생성기
        private func hash2D(_ x: Int, _ y: Int, _ seed: UInt32) -> Float {
            var h = UInt32(bitPattern: Int32(x)) &* 374761393
            h = h &+ UInt32(bitPattern: Int32(y)) &* 668265263
            h = h ^ seed
            h = (h ^ (h >> 13)) &* 1274126177
            h = h ^ (h >> 16)
            return Float(h & 0x00FFFFFF) / Float(0x00FFFFFF)
        }

        private func tileableValueNoise(x: Float, y: Float, periodX: Int, seed: UInt32) -> Float {
            let xi = Int(floor(x))
            let yi = Int(floor(y))
            let fx = x - floor(x)
            let fy = y - floor(y)
            let u = fx * fx * (3.0 - 2.0 * fx)
            let v = fy * fy * (3.0 - 2.0 * fy)

            let x0 = ((xi % periodX) + periodX) % periodX
            let x1 = (x0 + 1) % periodX
            let y0 = yi
            let y1 = yi + 1

            let n00 = hash2D(x0, y0, seed)
            let n10 = hash2D(x1, y0, seed)
            let n01 = hash2D(x0, y1, seed)
            let n11 = hash2D(x1, y1, seed)

            let nx0 = n00 + (n10 - n00) * u
            let nx1 = n01 + (n11 - n01) * u
            return nx0 + (nx1 - nx0) * v
        }

        private func fbmCloud(u: Float, v: Float, baseFreqX: Int, baseFreqY: Float, seed: UInt32) -> Float {
            var total: Float = 0.0
            var amp: Float = 0.5
            var freqMult: Int = 1
            var norm: Float = 0.0

            for oct in 0..<5 {
                let px = baseFreqX * freqMult
                let x = u * Float(px)
                let y = v * baseFreqY * Float(freqMult)
                total += tileableValueNoise(x: x, y: y, periodX: px, seed: seed &+ UInt32(oct * 1013)) * amp
                norm += amp
                amp *= 0.5
                freqMult *= 2
            }
            return total / norm
        }

        private func makeFractalSkyImage(isSunset: Bool) -> UIImage {
            let width = 768
            let height = 384
            var pixels = [UInt8](repeating: 255, count: width * height * 4)

            func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float {
                a + (b - a) * min(max(t, 0.0), 1.0)
            }
            func smoothstep(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
                let t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
                return t * t * (3.0 - 2.0 * t)
            }

            let seed: UInt32 = isSunset ? 98765 : 13579

            for y in 0..<height {
                let v = Float(y) / Float(height - 1)

                let skyR: Float
                let skyG: Float
                let skyB: Float

                if isSunset {
                    if v < 0.45 {
                        let t = v / 0.45
                        skyR = lerp(0.16, 0.48, t)
                        skyG = lerp(0.20, 0.34, t)
                        skyB = lerp(0.42, 0.52, t)
                    } else if v < 0.78 {
                        let t = (v - 0.45) / 0.33
                        skyR = lerp(0.48, 0.92, t)
                        skyG = lerp(0.34, 0.52, t)
                        skyB = lerp(0.52, 0.38, t)
                    } else {
                        let t = (v - 0.78) / 0.22
                        skyR = lerp(0.92, 0.99, t)
                        skyG = lerp(0.52, 0.76, t)
                        skyB = lerp(0.38, 0.50, t)
                    }
                } else {
                    if v < 0.55 {
                        let t = v / 0.55
                        skyR = lerp(0.18, 0.42, t)
                        skyG = lerp(0.46, 0.68, t)
                        skyB = lerp(0.84, 0.94, t)
                    } else {
                        let t = (v - 0.55) / 0.45
                        skyR = lerp(0.42, 0.76, t)
                        skyG = lerp(0.68, 0.87, t)
                        skyB = lerp(0.94, 0.98, t)
                    }
                }

                let bandMask = smoothstep(0.05, 0.28, v) * (1.0 - smoothstep(0.82, 0.99, v))

                for x in 0..<width {
                    let u = Float(x) / Float(width)

                    let warp = fbmCloud(u: u + 0.17, v: v * 0.9, baseFreqX: 4, baseFreqY: 2.5, seed: seed &+ 77)
                    let baseNoise = fbmCloud(u: u + (warp - 0.5) * 0.06, v: v + (warp - 0.5) * 0.05, baseFreqX: 6, baseFreqY: 4.0, seed: seed)
                    let wispNoise = fbmCloud(u: u * 1.0, v: v * 1.2 + 0.31, baseFreqX: 12, baseFreqY: 7.0, seed: seed &+ 333)

                    let combined = baseNoise * 0.72 + wispNoise * 0.28
                    let density = smoothstep(0.46, 0.76, combined) * bandMask

                    let shadeNoise = fbmCloud(u: u, v: max(v - 0.02, 0.0), baseFreqX: 6, baseFreqY: 4.0, seed: seed)
                    let lit = smoothstep(0.42, 0.72, shadeNoise)

                    let cloudR: Float
                    let cloudG: Float
                    let cloudB: Float
                    if isSunset {
                        cloudR = lerp(0.55, 1.00, lit)
                        cloudG = lerp(0.36, 0.82, lit)
                        cloudB = lerp(0.44, 0.66, lit)
                    } else {
                        cloudR = lerp(0.84, 1.00, lit)
                        cloudG = lerp(0.89, 1.00, lit)
                        cloudB = lerp(0.95, 1.00, lit)
                    }

                    let outR = lerp(skyR, cloudR, density * 0.88)
                    let outG = lerp(skyG, cloudG, density * 0.88)
                    let outB = lerp(skyB, cloudB, density * 0.88)

                    let idx = (y * width + x) * 4
                    pixels[idx]     = UInt8(min(max(outR * 255.0, 0), 255))
                    pixels[idx + 1] = UInt8(min(max(outG * 255.0, 0), 255))
                    pixels[idx + 2] = UInt8(min(max(outB * 255.0, 0), 255))
                    pixels[idx + 3] = 255
                }
            }

            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
            guard let provider = CGDataProvider(data: Data(pixels) as CFData),
                  let cgImage = CGImage(
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bitsPerPixel: 32,
                    bytesPerRow: width * 4,
                    space: colorSpace,
                    bitmapInfo: bitmapInfo,
                    provider: provider,
                    decode: nil,
                    shouldInterpolate: true,
                    intent: .defaultIntent
                  ) else {
                return UIImage()
            }
            return UIImage(cgImage: cgImage)
        }

        private func makePresetImage(_ preset: BackgroundPreset) -> UIImage {
            if let cached = presetImageCache[preset] { return cached }

            let img: UIImage
            switch preset {
            case .cloudySky, .custom:
                img = makeFractalSkyImage(isSunset: false)
            case .sunsetSky:
                img = makeFractalSkyImage(isSunset: true)
            case .nightSky:
                let size = CGSize(width: 1024, height: 512)
                img = UIGraphicsImageRenderer(size: size).image { ctx in
                    let cg = ctx.cgContext
                    let space = CGColorSpaceCreateDeviceRGB()
                    let colors = [
                        UIColor(red: 0.02, green: 0.03, blue: 0.09, alpha: 1).cgColor,
                        UIColor(red: 0.05, green: 0.09, blue: 0.20, alpha: 1).cgColor,
                        UIColor(red: 0.09, green: 0.14, blue: 0.28, alpha: 1).cgColor
                    ] as CFArray
                    if let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0.0, 0.6, 1.0]) {
                        cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
                    }
                    var seed: UInt64 = 424242
                    func nextRand() -> CGFloat {
                        seed = (seed &* 6364136223846793005 &+ 1)
                        return CGFloat((seed >> 33) & 0xFFFF) / 65535.0
                    }
                    for _ in 0..<260 {
                        let x = nextRand() * size.width
                        let y = nextRand() * size.height * 0.85
                        let r = 0.8 + nextRand() * 2.0
                        let alpha = 0.35 + nextRand() * 0.65
                        UIColor.white.withAlphaComponent(alpha).setFill()
                        cg.fillEllipse(in: CGRect(x: x, y: y, width: r, height: r))
                    }
                }
            case .studioCeiling:
                let size = CGSize(width: 1024, height: 512)
                img = UIGraphicsImageRenderer(size: size).image { ctx in
                    let cg = ctx.cgContext
                    let space = CGColorSpaceCreateDeviceRGB()
                    let colors = [
                        UIColor(red: 0.52, green: 0.44, blue: 0.36, alpha: 1).cgColor,
                        UIColor(red: 0.68, green: 0.58, blue: 0.48, alpha: 1).cgColor,
                        UIColor(red: 0.78, green: 0.68, blue: 0.56, alpha: 1).cgColor
                    ] as CFArray
                    if let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0.0, 0.6, 1.0]) {
                        cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
                    }
                    for lineY in [size.height * 0.32, size.height * 0.72] {
                        let stripColors = [
                            UIColor.clear.cgColor,
                            UIColor(red: 1.0, green: 0.96, blue: 0.85, alpha: 0.85).cgColor,
                            UIColor.clear.cgColor
                        ] as CFArray
                        if let g = CGGradient(colorsSpace: space, colors: stripColors, locations: [0.0, 0.5, 1.0]) {
                            cg.drawLinearGradient(g, start: CGPoint(x: 0, y: lineY - 14), end: CGPoint(x: 0, y: lineY + 14), options: [])
                        }
                    }
                }
            }

            presetImageCache[preset] = img
            return img
        }
    }
}
