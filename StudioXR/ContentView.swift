import SwiftUI
import UIKit
import ARKit
import SceneKit
import PhotosUI
import AVFoundation
import Photos

// MARK: - 내장 배경 프리셋
enum BackgroundPreset: String, CaseIterable, Identifiable {
    case custom = "내 사진"
    case cloudySky = "맑은 구름"
    case sunsetSky = "노을 하늘"
    case nightSky = "별밤 하늘"
    case studioCeiling = "간접 천장"

    var id: String { rawValue }
}

// MARK: - XR 설정 모델 (301st ㄷ자 실측 + 16:9 정사이즈 + HDMI 클린 피드 + 자체 녹화)
class StudioXRSettings: ObservableObject {
    // 기본값 상수
    static let defaultPanelWidth: Float = 0.50
    static let defaultPosY: Float = 1.50
    static let defaultCeilingHeight: Float = 6.5
    static let defaultDepthOffset: Float = 0.0
    static let defaultYawOffset: Float = 0.0
    static let defaultDomeCurve: Float = 0.0
    static let defaultImageOffsetX: Float = 0.0
    static let defaultImageScaleX: Float = 1.0
    static let defaultCropBottom: Float = 0.22
    static let defaultFeather: Float = 0.08
    static let defaultBrightness: Float = 1.0
    static let defaultWarmth: Float = 0.0
    static let defaultZoomScale: CGFloat = 1.0

    // ㄷ자 실측 비율 설정 (좌연장6 + 좌16 - 곡선9 - 정면14 - 곡선9 - 우33 + 우꺾임9)
    @Published var panelWidth: Float = defaultPanelWidth
    @Published var posY: Float = defaultPosY
    @Published var ceilingHeight: Float = defaultCeilingHeight
    @Published var depthOffset: Float = defaultDepthOffset
    @Published var yawOffset: Float = defaultYawOffset
    @Published var domeCurve: Float = defaultDomeCurve

    // 이미지 정렬(기둥 맞춤) & 경계/색감
    @Published var imageOffsetX: Float = defaultImageOffsetX
    @Published var imageScaleX: Float = defaultImageScaleX
    @Published var cropBottom: Float = defaultCropBottom
    @Published var feather: Float = defaultFeather
    @Published var brightness: Float = defaultBrightness
    @Published var warmth: Float = defaultWarmth

    // 카메라, 가이드, 클린 피드 및 HDMI 상태
    @Published var zoomScale: CGFloat = defaultZoomScale
    @Published var showGuideLine: Bool = true
    @Published var showControls: Bool = true
    @Published var hdmiConnected: Bool = false
    @Published var hdmiRotate180: Bool = false

    // 녹화 상태
    @Published var isRecording: Bool = false
    @Published var recordingSeconds: Int = 0
    @Published var recordToggleTrigger: Int = 0
    @Published var recordingToast: String = ""

    // 배경 프리셋 및 커스텀 이미지
    @Published var backgroundPreset: BackgroundPreset = .custom
    @Published var customImage: UIImage? = nil
    @Published var snapFrontTrigger: Int = 0
    @Published var resetAnchorTrigger: Int = 0
    @Published var statusMessage: String = ""

    init() {
        loadPreset()
    }

    func savePreset() {
        let d = UserDefaults.standard
        d.set(panelWidth, forKey: "sxr_panelWidth")
        d.set(posY, forKey: "sxr_posY")
        d.set(ceilingHeight, forKey: "sxr_ceilingHeight")
        d.set(imageOffsetX, forKey: "sxr_imageOffsetX")
        d.set(imageScaleX, forKey: "sxr_imageScaleX")
        d.set(cropBottom, forKey: "sxr_cropBottom")
        d.set(feather, forKey: "sxr_feather")
        d.set(brightness, forKey: "sxr_brightness")
        d.set(warmth, forKey: "sxr_warmth")
        d.set(domeCurve, forKey: "sxr_domeCurve")
        statusMessage = "현재 스튜디오 치수/정렬 저장 완료"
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
        if d.object(forKey: "sxr_imageScaleX") != nil {
            imageOffsetX = d.float(forKey: "sxr_imageOffsetX")
            imageScaleX = d.float(forKey: "sxr_imageScaleX")
        }
    }
}

// MARK: - 외부 HDMI 디스플레이 연결 매니저
final class ExternalDisplayManager {
    static let shared = ExternalDisplayManager()

    weak var coordinator: ARStudioViewContainer.Coordinator?
    weak var externalARView: ARSCNView?
    weak var externalContainerView: UIView?
    var onConnectionChanged: ((Bool) -> Void)?

    var isConnected: Bool { externalARView != nil }

    func attach(arView: ARSCNView, container: UIView) {
        externalARView = arView
        externalContainerView = container
        coordinator?.bindExternalDisplay(arView: arView, container: container)
        onConnectionChanged?(true)
    }

    func detach() {
        externalARView = nil
        externalContainerView = nil
        coordinator?.unbindExternalDisplay()
        onConnectionChanged?(false)
    }
}

// MARK: - 외부 HDMI 전용 16:9 뷰 컨트롤러 (UI·가이드·여백 없음)
final class ExternalDisplayViewController: UIViewController {
    private let containerView = UIView()
    private let arView = ARSCNView(frame: .zero)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        containerView.backgroundColor = .black
        containerView.clipsToBounds = true
        containerView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(containerView)

        let fillWidth = containerView.widthAnchor.constraint(equalTo: view.widthAnchor)
        fillWidth.priority = .defaultHigh
        let fillHeight = containerView.heightAnchor.constraint(equalTo: view.heightAnchor)
        fillHeight.priority = .defaultHigh

        NSLayoutConstraint.activate([
            containerView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            containerView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            containerView.widthAnchor.constraint(equalTo: containerView.heightAnchor, multiplier: 16.0 / 9.0),
            containerView.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor),
            containerView.heightAnchor.constraint(lessThanOrEqualTo: view.heightAnchor),
            fillWidth,
            fillHeight
        ])

        arView.backgroundColor = .black
        arView.contentMode = .scaleAspectFit
        arView.automaticallyUpdatesLighting = false
        arView.autoenablesDefaultLighting = false
        arView.isPlaying = true
        arView.scene = SCNScene()
        arView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(arView)

        NSLayoutConstraint.activate([
            arView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            arView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            arView.topAnchor.constraint(equalTo: containerView.topAnchor),
            arView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])

        ExternalDisplayManager.shared.attach(arView: arView, container: containerView)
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
            // 1. 전체 화면 기준 16:9 AR 뷰 + 우측 검은 여백 전용 REC 버튼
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
                            withAnimation(.easeInOut(duration: 0.2)) {
                                settings.showControls.toggle()
                            }
                        }

                    // 클린 피드 상태: 오른쪽 검은 여백 안에만 REC 버튼 배치 (영상 침범 방지)
                    if !settings.showControls && sideMargin >= 24 {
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

            // 2. 컨트롤 오버레이 (Safe Area 자동 적용, HDMI 외부 출력에는 절대 나가지 않음)
            if settings.showControls {
                HStack {
                    // 왼쪽 상단: 빠른 액션 & 배경 프리셋
                    VStack(alignment: .leading, spacing: 8) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Label("배경 이미지 불러오기", systemImage: "photo.on.rectangle.angled")
                                .font(.caption.bold())
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(.ultraThinMaterial)
                                .cornerRadius(8)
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

                        // 정면 1초 맞춤 + 위치 초기화 버튼
                        HStack(spacing: 6) {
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
                                settings.resetAnchorTrigger += 1
                            } label: {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(.caption.bold())
                                    .padding(8)
                                    .background(Color.black.opacity(0.65))
                                    .foregroundColor(.white)
                                    .cornerRadius(8)
                            }
                        }

                        Button {
                            withAnimation { settings.showControls = false }
                        } label: {
                            Label("클린 피드 (UI·가이드 숨김)", systemImage: "eye.slash")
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
                            Text("정렬/색감").tag(1)
                            Text("카메라/저장").tag(2)
                        }
                        .pickerStyle(.segmented)

                        ScrollView {
                            VStack(spacing: 12) {
                                if activeTab == 0 {
                                    SliderRow(title: "1칸 폭 (전체 크기)", value: $settings.panelWidth, defaultValue: StudioXRSettings.defaultPanelWidth, range: 0.25...1.00, format: "%.2fm")
                                    SliderRow(title: "경계 높이(Y)", value: $settings.posY, defaultValue: StudioXRSettings.defaultPosY, range: -1.0...4.5, format: "%.2fm")
                                    SliderRow(title: "확장 천장 높이", value: $settings.ceilingHeight, defaultValue: StudioXRSettings.defaultCeilingHeight, range: 2.0...12.0, format: "%.1fm")
                                    SliderRow(title: "앞뒤 미세 이동", value: $settings.depthOffset, defaultValue: StudioXRSettings.defaultDepthOffset, range: -2.0...2.0, format: "%.2fm")
                                    SliderRow(title: "좌우 미세 회전", value: $settings.yawOffset, defaultValue: StudioXRSettings.defaultYawOffset, range: -30...30, format: "%.1f°")
                                    SliderRow(title: "상단 돔 굽힘", value: $settings.domeCurve, defaultValue: StudioXRSettings.defaultDomeCurve, range: 0.0...0.6, format: "%.2f")
                                } else if activeTab == 1 {
                                    SliderRow(title: "이미지 좌우 이동", value: $settings.imageOffsetX, defaultValue: StudioXRSettings.defaultImageOffsetX, range: -0.5...0.5, format: "%.2f")
                                    SliderRow(title: "이미지 가로 폭", value: $settings.imageScaleX, defaultValue: StudioXRSettings.defaultImageScaleX, range: 0.5...2.5, format: "%.2fx")
                                    SliderRow(title: "하단 자르기", value: $settings.cropBottom, defaultValue: StudioXRSettings.defaultCropBottom, range: 0.0...0.7, format: "%.0f%%", multiplier: 100)
                                    SliderRow(title: "경계 페더링", value: $settings.feather, defaultValue: StudioXRSettings.defaultFeather, range: 0.0...0.4, format: "%.0f%%", multiplier: 100)
                                    SliderRow(title: "밝기", value: $settings.brightness, defaultValue: StudioXRSettings.defaultBrightness, range: 0.3...2.0, format: "%.2f")
                                    SliderRow(title: "색온도", value: $settings.warmth, defaultValue: StudioXRSettings.defaultWarmth, range: -1.0...1.0, format: "%.2f")
                                    Toggle("하단 맞춤 가이드선", isOn: $settings.showGuideLine)
                                        .font(.caption)
                                        .tint(.green)
                                } else {
                                    // HDMI 외부 출력 상태 표시
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(settings.hdmiConnected ? Color.green : Color.gray)
                                            .frame(width: 8, height: 8)
                                        Text(settings.hdmiConnected ? "HDMI 출력: 연결됨 (순수 16:9)" : "HDMI 출력: 대기 중")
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

                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Text("디지털 줌 (16:9 정사이즈)")
                                                .font(.caption)
                                            Spacer()
                                            Text(String(format: "%.2fx", settings.zoomScale))
                                                .font(.caption.monospacedDigit())
                                                .foregroundColor(.yellow)
                                            Button {
                                                settings.zoomScale = StudioXRSettings.defaultZoomScale
                                            } label: {
                                                Image(systemName: "arrow.counterclockwise")
                                                    .font(.system(size: 11, weight: .bold))
                                                    .foregroundColor(abs(settings.zoomScale - StudioXRSettings.defaultZoomScale) > 0.001 ? .white : .white.opacity(0.3))
                                                    .padding(4)
                                                    .background(Color.black.opacity(0.35))
                                                    .cornerRadius(4)
                                            }
                                        }
                                        Slider(value: $settings.zoomScale, in: 1.0...2.0)
                                            .tint(.cyan)
                                    }

                                    Button {
                                        settings.savePreset()
                                    } label: {
                                        Label("현재 치수/정렬 저장", systemImage: "square.and.arrow.down.fill")
                                            .font(.caption.bold())
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .background(Color.green.opacity(0.8))
                                            .foregroundColor(.white)
                                            .cornerRadius(8)
                                    }

                                    Text("• HDMI 연결 시 UI·REC 버튼·가이드선·여백이 없는 순수 16:9 영상만 자동 송출됩니다.\n• 클린 피드 상태에서 오른쪽 여백의 REC 버튼으로 아이폰 사진첩에 직접 녹화할 수 있습니다.")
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

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title).font(.caption)
                Spacer()
                Text(String(format: format, value * multiplier))
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.yellow)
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

// MARK: - ARSCNView 래퍼 (16:9 정사이즈 + 외부 HDMI 듀얼 출력 동기화)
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

        let scene = SCNScene()
        arView.scene = scene

        let config = ARWorldTrackingConfiguration()
        config.worldAlignment = .gravity

        // 고해상도 16:9 방송 비율 포맷 우선 선택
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

    // MARK: - 301st ㄷ자 + 좌측 연장 + 우측 4.5m 꺾임 3D 메쉬 엔진
    class Coordinator {
        private var settings: StudioXRSettings

        private weak var mainARView: ARSCNView?
        private weak var extARView: ARSCNView?
        private weak var extContainerView: UIView?

        private let anchorNode = SCNNode()
        private let wallNode = SCNNode()
        private let guideNode = SCNNode()
        private let wallMaterial = SCNMaterial()

        // 외부 HDMI 전용 노드 및 머티리얼 (guideNode 완전 제외)
        private let extAnchorNode = SCNNode()
        private let extWallNode = SCNNode()
        private let extWallMaterial = SCNMaterial()

        private var cachedSources: [SCNGeometrySource] = []
        private var cachedElements: [SCNGeometryElement] = []

        private let recorder = ARVideoRecorder()
        private var recordTimer: Timer?

        private var lastSnapTrigger: Int = 0
        private var lastResetAnchorTrigger: Int = 0
        private var lastRecordToggleTrigger: Int = 0
        private var lastPreset: BackgroundPreset? = nil
        private var lastImageId: ObjectIdentifier? = nil
        private var lastGeomKey: String = ""
        private var presetImageCache: [BackgroundPreset: UIImage] = [:]

        private static let fragmentShader = """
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

        init(settings: StudioXRSettings) {
            self.settings = settings
        }

        private func configureWallMaterial(_ mat: SCNMaterial) {
            mat.lightingModel = .constant
            mat.isDoubleSided = true
            mat.blendMode = .alpha
            mat.writesToDepthBuffer = false
            mat.diffuse.wrapS = .clamp
            mat.diffuse.wrapT = .clamp
            mat.shaderModifiers = [.fragment: Self.fragmentShader]
        }

        func setupScene(in arView: ARSCNView) {
            mainARView = arView

            configureWallMaterial(wallMaterial)
            configureWallMaterial(extWallMaterial)

            anchorNode.position = SCNVector3(0, 0, -6.0)
            anchorNode.addChildNode(wallNode)
            anchorNode.addChildNode(guideNode)
            arView.scene.rootNode.addChildNode(anchorNode)

            extAnchorNode.position = anchorNode.position
            extAnchorNode.eulerAngles = anchorNode.eulerAngles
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
            if let extView = ExternalDisplayManager.shared.externalARView,
               let extContainer = ExternalDisplayManager.shared.externalContainerView {
                bindExternalDisplay(arView: extView, container: extContainer)
            }
        }

        func bindExternalDisplay(arView: ARSCNView, container: UIView) {
            extARView = arView
            extContainerView = container

            extAnchorNode.removeFromParentNode()
            arView.scene.rootNode.addChildNode(extAnchorNode)

            syncTexture(to: extWallMaterial, settings: settings)
            syncExternalGeometry()
            updateMaterialUniforms(settings: settings)

            extAnchorNode.position = anchorNode.position
            extAnchorNode.eulerAngles = anchorNode.eulerAngles
            extWallNode.position = wallNode.position
            extWallNode.eulerAngles = wallNode.eulerAngles

            if let mainSession = mainARView?.session {
                arView.session = mainSession
            }
            arView.isPlaying = true
            applyExternalTransform(settings: settings)
        }

        func unbindExternalDisplay() {
            extAnchorNode.removeFromParentNode()
            extARView = nil
            extContainerView = nil
        }

        private func applyExternalTransform(settings s: StudioXRSettings) {
            let angle: CGFloat = s.hdmiRotate180 ? .pi : 0.0
            let z = s.zoomScale
            extARView?.transform = CGAffineTransform(rotationAngle: angle).scaledBy(x: z, y: z)
        }

        func update(from s: StudioXRSettings, in arView: ARSCNView) {
            if s.snapFrontTrigger != lastSnapTrigger {
                lastSnapTrigger = s.snapFrontTrigger
                snapToFrontWall(in: arView)
            }

            if s.resetAnchorTrigger != lastResetAnchorTrigger {
                lastResetAnchorTrigger = s.resetAnchorTrigger
                resetAnchor(in: arView)
            }

            if s.recordToggleTrigger != lastRecordToggleTrigger {
                lastRecordToggleTrigger = s.recordToggleTrigger
                toggleRecording(in: arView)
            }

            applyTextureIfNeeded(settings: s)

            wallNode.position = SCNVector3(0, s.posY, s.depthOffset)
            wallNode.eulerAngles.y = s.yawOffset * .pi / 180.0
            extWallNode.position = wallNode.position
            extWallNode.eulerAngles = wallNode.eulerAngles

            guideNode.position = wallNode.position
            guideNode.eulerAngles = wallNode.eulerAngles
            guideNode.isHidden = !s.showGuideLine || !s.showControls

            rebuildGeometryIfNeeded(settings: s)
            updateMaterialUniforms(settings: s)
            applyExternalTransform(settings: s)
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

        private func snapToFrontWall(in arView: ARSCNView) {
            guard let frame = arView.session.currentFrame else { return }
            let t = frame.camera.transform
            let camPos = SIMD3<Float>(t.columns.3.x, t.columns.3.y, t.columns.3.z)
            let forward = SIMD3<Float>(-t.columns.2.x, 0, -t.columns.2.z)
            let yaw = atan2(-forward.x, -forward.z)

            anchorNode.position = SCNVector3(camPos.x, camPos.y, camPos.z)
            anchorNode.eulerAngles = SCNVector3(0, yaw, 0)
            extAnchorNode.position = anchorNode.position
            extAnchorNode.eulerAngles = anchorNode.eulerAngles

            DispatchQueue.main.async {
                self.settings.depthOffset = 0.0
                self.settings.yawOffset = 0.0
                self.settings.statusMessage = "정면 벽면 고정 완료! 뒤로 물러나 확인하세요."
            }
        }

        private func resetAnchor(in arView: ARSCNView) {
            guard let frame = arView.session.currentFrame else {
                anchorNode.position = SCNVector3(0, 0, -6.0)
                anchorNode.eulerAngles = SCNVector3(0, 0, 0)
                extAnchorNode.position = anchorNode.position
                extAnchorNode.eulerAngles = anchorNode.eulerAngles
                return
            }
            let t = frame.camera.transform
            let camPos = SIMD3<Float>(t.columns.3.x, t.columns.3.y, t.columns.3.z)
            let forward = SIMD3<Float>(-t.columns.2.x, 0, -t.columns.2.z)
            let len = max(hypot(forward.x, forward.z), 0.001)
            let dirX = forward.x / len
            let dirZ = forward.z / len
            let yaw = atan2(-dirX, -dirZ)

            anchorNode.position = SCNVector3(camPos.x + dirX * 6.0, camPos.y, camPos.z + dirZ * 6.0)
            anchorNode.eulerAngles = SCNVector3(0, yaw, 0)
            extAnchorNode.position = anchorNode.position
            extAnchorNode.eulerAngles = anchorNode.eulerAngles

            DispatchQueue.main.async {
                self.settings.depthOffset = 0.0
                self.settings.yawOffset = 0.0
                self.settings.statusMessage = "정면 위치 기본값으로 초기화됨"
            }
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
                m.setValue(NSNumber(value: s.warmth), forKey: "uWarmth")
            }
        }

        private func syncExternalGeometry() {
            guard !cachedSources.isEmpty, !cachedElements.isEmpty else { return }
            let extGeom = SCNGeometry(sources: cachedSources, elements: cachedElements)
            extGeom.materials = [extWallMaterial]
            extWallNode.geometry = extGeom
        }

        // 도면 비율(좌연장6 + 좌16 - 곡선9 - 정면14 - 곡선9 - 우33 + 우꺾임9) 1:1 3D 메쉬 생성
        private func rebuildGeometryIfNeeded(settings s: StudioXRSettings) {
            let key = String(format: "%.3f_%.2f_%.2f", s.panelWidth, s.ceilingHeight, s.domeCurve)
            guard key != lastGeomKey else { return }
            lastGeomKey = key

            let w = s.panelWidth
            let leftExtLen: Float = 6.0 * w
            let leftLen: Float = 16.0 * w
            let cornerArcLen: Float = 9.0 * w
            let frontLen: Float = 14.0 * w
            let rightLen: Float = 33.0 * w
            let rightReturnLen: Float = 9.0 * w

            let mainTotalLen: Float = leftLen + cornerArcLen + frontLen + cornerArcLen + rightLen
            let R: Float = cornerArcLen / (.pi * 0.5)
            let halfFront = frontLen * 0.5

            struct PathPt {
                let x: Float
                let z: Float
                let nx: Float
                let nz: Float
                let dist: Float
            }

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

        // MARK: - 내장 프리셋 이미지 생성기 (2048x1024)
        private func makePresetImage(_ preset: BackgroundPreset) -> UIImage {
            if let cached = presetImageCache[preset] { return cached }

            let size = CGSize(width: 2048, height: 1024)
            let img = UIGraphicsImageRenderer(size: size).image { ctx in
                let cg = ctx.cgContext
                let space = CGColorSpaceCreateDeviceRGB()

                switch preset {
                case .cloudySky, .custom:
                    let colors = [
                        UIColor(red: 0.16, green: 0.48, blue: 0.86, alpha: 1).cgColor,
                        UIColor(red: 0.45, green: 0.72, blue: 0.95, alpha: 1).cgColor,
                        UIColor(red: 0.78, green: 0.89, blue: 0.98, alpha: 1).cgColor
                    ] as CFArray
                    if let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0.0, 0.55, 1.0]) {
                        cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
                    }
                    drawClouds(in: cg, size: size, tint: UIColor.white, count: 42)

                case .sunsetSky:
                    let colors = [
                        UIColor(red: 0.14, green: 0.18, blue: 0.42, alpha: 1).cgColor,
                        UIColor(red: 0.62, green: 0.34, blue: 0.48, alpha: 1).cgColor,
                        UIColor(red: 0.95, green: 0.54, blue: 0.30, alpha: 1).cgColor,
                        UIColor(red: 0.99, green: 0.78, blue: 0.46, alpha: 1).cgColor
                    ] as CFArray
                    if let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0.0, 0.4, 0.75, 1.0]) {
                        cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
                    }
                    drawClouds(in: cg, size: size, tint: UIColor(red: 1.0, green: 0.86, blue: 0.72, alpha: 1), count: 36)

                case .nightSky:
                    let colors = [
                        UIColor(red: 0.02, green: 0.03, blue: 0.09, alpha: 1).cgColor,
                        UIColor(red: 0.05, green: 0.09, blue: 0.20, alpha: 1).cgColor,
                        UIColor(red: 0.09, green: 0.14, blue: 0.28, alpha: 1).cgColor
                    ] as CFArray
                    if let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0.0, 0.6, 1.0]) {
                        cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
                    }
                    for i in 0..<18 {
                        let x = CGFloat(i) * (size.width / 18.0) + 60
                        let y = size.height * 0.35 + sin(CGFloat(i) * 0.5) * 120
                        let glowColors = [UIColor(red: 0.35, green: 0.50, blue: 0.85, alpha: 0.10).cgColor, UIColor.clear.cgColor] as CFArray
                        if let g = CGGradient(colorsSpace: space, colors: glowColors, locations: [0, 1]) {
                            cg.drawRadialGradient(g, startCenter: CGPoint(x: x, y: y), startRadius: 10, endCenter: CGPoint(x: x, y: y), endRadius: 220, options: [])
                        }
                    }
                    var seed: UInt64 = 424242
                    func nextRand() -> CGFloat {
                        seed = (seed &* 6364136223846793005 &+ 1)
                        return CGFloat((seed >> 33) & 0xFFFF) / 65535.0
                    }
                    for _ in 0..<320 {
                        let x = nextRand() * size.width
                        let y = nextRand() * size.height * 0.85
                        let r = 1.0 + nextRand() * 2.8
                        let alpha = 0.35 + nextRand() * 0.65
                        UIColor.white.withAlphaComponent(alpha).setFill()
                        cg.fillEllipse(in: CGRect(x: x, y: y, width: r, height: r))
                    }

                case .studioCeiling:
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
                            cg.drawLinearGradient(g, start: CGPoint(x: 0, y: lineY - 22), end: CGPoint(x: 0, y: lineY + 22), options: [])
                        }
                    }
                }
            }

            presetImageCache[preset] = img
            return img
        }

        private func drawClouds(in cg: CGContext, size: CGSize, tint: UIColor, count: Int) {
            let space = CGColorSpaceCreateDeviceRGB()
            var seed: UInt64 = 1234567
            func nextRand() -> CGFloat {
                seed = (seed &* 6364136223846793005 &+ 1)
                return CGFloat((seed >> 33) & 0xFFFF) / 65535.0
            }

            for _ in 0..<count {
                let cx = nextRand() * size.width
                let cy = size.height * (0.18 + nextRand() * 0.58)
                let baseR = 90.0 + nextRand() * 140.0
                for p in 0..<5 {
                    let ox = cx + (CGFloat(p) - 2.0) * baseR * 0.55 + (nextRand() - 0.5) * 40
                    let oy = cy + (nextRand() - 0.5) * baseR * 0.35
                    let r = baseR * (0.65 + nextRand() * 0.45)
                    let colors = [
                        tint.withAlphaComponent(0.32).cgColor,
                        tint.withAlphaComponent(0.0).cgColor
                    ] as CFArray
                    if let g = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
                        cg.drawRadialGradient(g, startCenter: CGPoint(x: ox, y: oy), startRadius: r * 0.1, endCenter: CGPoint(x: ox, y: oy), endRadius: r, options: [])
                    }
                }
            }
        }
    }
}
