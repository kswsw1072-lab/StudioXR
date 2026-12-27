import SceneKit
import UIKit

struct CeilingBuilder {

    /// 스튜디오 천장 확장(Set Extension) 3D 노드 생성
    static func buildCeiling(theme: CeilingTheme, brightness: Float, temperatureK: Float) -> SCNNode {
        let rootNode = SCNNode()
        rootNode.name = "VirtualCeilingRoot"

        // 1. 공통 하단 경계 몰딩 (물리 세트/미디어월 상단과 가상 천장을 자연스럽게 분리)
        let corniceNode = buildCorniceFrame()
        rootNode.addChildNode(corniceNode)

        // 2. 테마별 천장 구조물
        switch theme {
        case .modernDome:
            rootNode.addChildNode(buildModernDome())
        case .glassSkylight:
            rootNode.addChildNode(buildGlassSkylight())
        case .broadcastLED:
            rootNode.addChildNode(buildBroadcastLED())
        }

        // 3. 전용 조명 추가 (스튜디오 톤 매칭용)
        let ambientLight = SCNLight()
        ambientLight.type = .ambient
        ambientLight.name = "CeilingAmbientLight"
        ambientLight.intensity = CGFloat(600 * brightness)
        ambientLight.temperature = CGFloat(temperatureK)
        let ambientNode = SCNNode()
        ambientNode.light = ambientLight
        rootNode.addChildNode(ambientNode)

        let directionalLight = SCNLight()
        directionalLight.type = .directional
        directionalLight.name = "CeilingKeyLight"
        directionalLight.intensity = CGFloat(1000 * brightness)
        directionalLight.temperature = CGFloat(temperatureK)
        let dirNode = SCNNode()
        dirNode.light = directionalLight
        dirNode.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 6, 0)
        rootNode.addChildNode(dirNode)

        return rootNode
    }

    /// 실시간 밝기 / 색온도 업데이트
    static func updateLighting(in rootNode: SCNNode, brightness: Float, temperatureK: Float) {
        rootNode.enumerateChildNodes { node, _ in
            if let light = node.light {
                if light.type == .ambient {
                    light.intensity = CGFloat(600 * brightness)
                } else {
                    light.intensity = CGFloat(1000 * brightness)
                }
                light.temperature = CGFloat(temperatureK)
            }
        }
    }

    // MARK: - 하단 경계 몰딩 (Cove Light 포함)
    private static func buildCorniceFrame() -> SCNNode {
        let group = SCNNode()

        // 가로 10m x 깊이 8m 스튜디오 상단 프레임
        let width: CGFloat = 10.0
        let depth: CGFloat = 8.0
        let beamHeight: CGFloat = 0.25
        let beamThick: CGFloat = 0.35

        let beamMat = SCNMaterial()
        beamMat.diffuse.contents = UIColor(white: 0.18, alpha: 1.0)
        beamMat.metalness.contents = 0.4
        beamMat.roughness.contents = 0.5

        let glowMat = SCNMaterial()
        glowMat.diffuse.contents = UIColor.white
        glowMat.emission.contents = UIColor(red: 0.85, green: 0.92, blue: 1.0, alpha: 1.0)

        // 앞/뒤/좌/우 보
        let frontBeam = SCNBox(width: width, height: beamHeight, length: beamThick, chamferRadius: 0.02)
        frontBeam.materials = [beamMat]
        let frontNode = SCNNode(geometry: frontBeam)
        frontNode.position = SCNVector3(0, 0, -Float(depth / 2))
        group.addChildNode(frontNode)

        let backNode = frontNode.clone()
        backNode.position = SCNVector3(0, 0, Float(depth / 2))
        group.addChildNode(backNode)

        let sideBeam = SCNBox(width: beamThick, height: beamHeight, length: depth, chamferRadius: 0.02)
        sideBeam.materials = [beamMat]
        let leftNode = SCNNode(geometry: sideBeam)
        leftNode.position = SCNVector3(-Float(width / 2), 0, 0)
        group.addChildNode(leftNode)

        let rightNode = leftNode.clone()
        rightNode.position = SCNVector3(Float(width / 2), 0, 0)
        group.addChildNode(rightNode)

        // 간접조명(Cove Light) 라인
        let ledStrip = SCNBox(width: width - 0.4, height: 0.04, length: 0.06, chamferRadius: 0.01)
        ledStrip.materials = [glowMat]
        let ledFront = SCNNode(geometry: ledStrip)
        ledFront.position = SCNVector3(0, Float(beamHeight / 2 + 0.02), -Float(depth / 2) + 0.15)
        group.addChildNode(ledFront)

        return group
    }

    // MARK: - 테마 1: 모던 아치 돔
    private static func buildModernDome() -> SCNNode {
        let group = SCNNode()

        // 상단 돔 쉘 (내부면이 보이도록 isDoubleSided = true)
        let domeGeo = SCNSphere(radius: 6.5)
        let domeMat = SCNMaterial()
        domeMat.diffuse.contents = UIColor(red: 0.12, green: 0.15, blue: 0.22, alpha: 1.0)
        domeMat.roughness.contents = 0.6
        domeMat.isDoubleSided = true
        domeGeo.materials = [domeMat]

        let domeNode = SCNNode(geometry: domeGeo)
        domeNode.scale = SCNVector3(1.1, 0.55, 0.9)
        domeNode.position = SCNVector3(0, 0.2, 0)
        group.addChildNode(domeNode)

        // 아치형 구조 리브 + 간접 라인
        let ribMat = SCNMaterial()
        ribMat.diffuse.contents = UIColor(white: 0.25, alpha: 1.0)
        ribMat.metalness.contents = 0.6
        ribMat.roughness.contents = 0.35

        let accentMat = SCNMaterial()
        accentMat.diffuse.contents = UIColor.white
        accentMat.emission.contents = UIColor(red: 0.55, green: 0.78, blue: 1.0, alpha: 1.0)

        for i in -2...2 {
            let zPos = Float(i) * 1.4
            let arch = SCNTorus(ringRadius: 4.8, pipeRadius: 0.09)
            arch.materials = [ribMat]
            let archNode = SCNNode(geometry: arch)
            archNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            archNode.scale = SCNVector3(1.05, 1.0, 0.55)
            archNode.position = SCNVector3(0, 0.0, zPos)
            group.addChildNode(archNode)

            let lightRing = SCNTorus(ringRadius: 4.7, pipeRadius: 0.025)
            lightRing.materials = [accentMat]
            let lightNode = SCNNode(geometry: lightRing)
            lightNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            lightNode.scale = SCNVector3(1.05, 1.0, 0.55)
            lightNode.position = SCNVector3(0, 0.0, zPos)
            group.addChildNode(lightNode)
        }

        return group
    }

    // MARK: - 테마 2: 글래스 스카이라이트
    private static func buildGlassSkylight() -> SCNNode {
        let group = SCNNode()

        // 하늘 배경 판 (상단)
        let skyPlane = SCNPlane(width: 12.0, height: 10.0)
        let skyMat = SCNMaterial()
        skyMat.diffuse.contents = UIColor(red: 0.35, green: 0.58, blue: 0.85, alpha: 1.0)
        skyMat.emission.contents = UIColor(red: 0.25, green: 0.42, blue: 0.65, alpha: 1.0)
        skyMat.isDoubleSided = true
        skyPlane.materials = [skyMat]

        let skyNode = SCNNode(geometry: skyPlane)
        skyNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        skyNode.position = SCNVector3(0, 2.2, 0)
        group.addChildNode(skyNode)

        // 철골 격자 프레임
        let frameMat = SCNMaterial()
        frameMat.diffuse.contents = UIColor(white: 0.14, alpha: 1.0)
        frameMat.metalness.contents = 0.7
        frameMat.roughness.contents = 0.3

        for i in -4...4 {
            let barX = SCNBox(width: 0.12, height: 0.18, length: 9.0, chamferRadius: 0.01)
            barX.materials = [frameMat]
            let nodeX = SCNNode(geometry: barX)
            nodeX.position = SCNVector3(Float(i) * 1.2, 1.9, 0)
            group.addChildNode(nodeX)
        }

        for j in -3...3 {
            let barZ = SCNBox(width: 10.5, height: 0.18, length: 0.12, chamferRadius: 0.01)
            barZ.materials = [frameMat]
            let nodeZ = SCNNode(geometry: barZ)
            nodeZ.position = SCNVector3(0, 1.9, Float(j) * 1.2)
            group.addChildNode(nodeZ)
        }

        return group
    }

    // MARK: - 테마 3: 방송용 LED 리브
    private static func buildBroadcastLED() -> SCNNode {
        let group = SCNNode()

        // 블랙 베이스 천장 (실제 조명 그리드 완전 차폐)
        let baseCeiling = SCNPlane(width: 12.0, height: 10.0)
        let baseMat = SCNMaterial()
        baseMat.diffuse.contents = UIColor(white: 0.06, alpha: 1.0)
        baseMat.isDoubleSided = true
        baseCeiling.materials = [baseMat]
        let baseNode = SCNNode(geometry: baseCeiling)
        baseNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        baseNode.position = SCNVector3(0, 1.8, 0)
        group.addChildNode(baseNode)

        // 빛나는 방송용 LED 패널 스트립
        let ledMat = SCNMaterial()
        ledMat.diffuse.contents = UIColor.white
        ledMat.emission.contents = UIColor(red: 0.25, green: 0.65, blue: 1.0, alpha: 1.0)

        let bodyMat = SCNMaterial()
        bodyMat.diffuse.contents = UIColor(white: 0.15, alpha: 1.0)
        bodyMat.metalness.contents = 0.5

        for i in -3...3 {
            let xPos = Float(i) * 1.35
            let housing = SCNBox(width: 0.28, height: 0.22, length: 7.5, chamferRadius: 0.02)
            housing.materials = [bodyMat]
            let housingNode = SCNNode(geometry: housing)
            housingNode.position = SCNVector3(xPos, 1.5, 0)
            group.addChildNode(housingNode)

            let strip = SCNBox(width: 0.14, height: 0.03, length: 7.3, chamferRadius: 0.01)
            strip.materials = [ledMat]
            let stripNode = SCNNode(geometry: strip)
            stripNode.position = SCNVector3(xPos, 1.38, 0)
            group.addChildNode(stripNode)
        }

        return group
    }
}
