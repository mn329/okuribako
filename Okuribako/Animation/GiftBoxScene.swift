import RealityKit
import SwiftUI

/// RealityKit で描く贈り物の箱。進行は `phase` と `holdProgress` だけで決まる
struct GiftBoxScene: View {
    let color: BoxColor
    let phase: OpeningPhase
    let holdProgress: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rig = GiftBoxRig()
    @State private var frames: EventSubscription?

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            rig.reduceMotion = reduceMotion
            rig.build(color: color)
            content.add(rig.root)
            frames = content.subscribe(to: SceneEvents.Update.self) { event in
                rig.advance(by: event.deltaTime)
            }
        } update: { _ in
            rig.reduceMotion = reduceMotion
            rig.phase = phase
            rig.holdProgress = Float(holdProgress)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 箱・ふた・リボンの部品と、時刻ごとの姿勢
@MainActor
final class GiftBoxRig {
    let root = Entity()
    var holdProgress: Float = 0
    /// 「視差効果を減らす」がオンのとき。揺れ・震え・光を省く
    var reduceMotion = false
    var phase = OpeningPhase.idle {
        didSet {
            guard phase != oldValue else { return }
            if phase == .lift && oldValue <= .charging { elapsed = RibbonPath.end }
            if phase == .hinge { sparkle() }
        }
    }

    private static let size = SIMD3<Float>(1.7, 1.28, 1.7)
    private static let ribbonWidth: Float = 0.24
    private static let lidHeight: Float = 0.3

    private var clock: Float = 0
    private var elapsed: Float = 0
    private var yaw: Float = -0.49

    private let turntable = Entity()
    private let hinge = Entity()
    private var knot = Entity()
    /// 左右の輪、左右の帯、前後の帯
    private var loops: [RibbonMesh] = []
    private var arms: [RibbonMesh] = []
    private var band: RibbonMesh?
    /// 最後に形を作ったときの値。変わらなければ作り直さない
    private var drawn: (untied: Float, slipped: Float)?
    private let glow = PointLight()
    private var glowPlate = ModelEntity()
    private let sparkles = Entity()

    // MARK: - 組み立て

    func build(color: BoxColor) {
        guard root.children.isEmpty else { return }
        root.addChild(turntable)
        addCameraAndLights()
        addBody(paper(UIColor(color.base)))
        addLid(paper(UIColor(color.base)))
        addRibbon()
        addGlow()
        pose()
    }

    private func paper(_ color: UIColor) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.roughness = 0.42
        material.metallic = 0.0
        material.clearcoat = 0.35
        material.clearcoatRoughness = 0.3
        return material
    }

    private var satin: PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: UIColor(Color(hex: 0xFFEFC4)))
        material.roughness = 0.5
        // 影の面でも灰色に沈まないよう、わずかに光らせる
        material.emissiveColor = .init(color: UIColor(Color(hex: 0xE9CF8E)))
        material.emissiveIntensity = 0.45
        return material
    }

    private func addCameraAndLights() {
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 40.3
        camera.look(at: [0, 0.15, 0], from: [0, 4.3, 9.2], relativeTo: nil)
        root.addChild(camera)

        let key = DirectionalLight()
        key.light.intensity = 2600
        key.light.color = UIColor(Color(hex: 0xFFF3E0))
        key.shadow = .init(maximumDistance: 14, depthBias: 2)
        key.look(at: .zero, from: [-3, 6, 5], relativeTo: nil)
        root.addChild(key)

        let fill = DirectionalLight()
        fill.light.intensity = 900
        fill.look(at: .zero, from: [0.5, 1, 8], relativeTo: nil)
        root.addChild(fill)

        let rim = DirectionalLight()
        rim.light.intensity = 1400
        rim.light.color = UIColor(Color(hex: 0xC9B8FF))
        rim.look(at: .zero, from: [5, 2, -1], relativeTo: nil)
        root.addChild(rim)
    }

    private func addBody(_ material: PhysicallyBasedMaterial) {
        let s = Self.size, wall: Float = 0.05
        let body = Entity()
        turntable.addChild(body)
        func add(_ size: SIMD3<Float>, _ position: SIMD3<Float>, _ material: any RealityKit.Material) -> ModelEntity {
            let entity = ModelEntity(mesh: .generateBox(size: size, cornerRadius: 0.015), materials: [material])
            entity.position = position
            body.addChild(entity)
            return entity
        }
        _ = add([s.x, wall, s.z], [0, -s.y / 2, 0], material)
        for side: Float in [-1, 1] {
            _ = add([s.x, s.y, wall], [0, 0, side * (s.z - wall) / 2], material)
            _ = add([wall, s.y, s.z], [side * (s.x - wall) / 2, 0, 0], material)
        }
    }

    private func addLid(_ material: PhysicallyBasedMaterial) {
        let w = Self.size.x + 0.14, d = Self.size.z + 0.14, h = Self.lidHeight
        turntable.addChild(hinge)
        // 奥の辺を軸にして開くよう、ふたの中身を手前にずらす
        let lid = Entity()
        lid.position = [0, 0, d / 2]
        hinge.addChild(lid)

        let shell = ModelEntity(mesh: .generateBox(size: [w, h, d], cornerRadius: 0.035), materials: [material])
        let lining = ModelEntity(mesh: .generateBox(size: [w - 0.1, 0.01, d - 0.1]), materials: [paper(UIColor(Color(hex: 0xFFF3D8)))])
        lining.position.y = -h / 2 - 0.004
        lid.addChild(shell)
        lid.addChild(lining)
    }

    private func addRibbon() {
        // 動きの途中で裏側が見えても、影で黒く沈まないようにする
        loops = (0..<2).map { _ in RibbonMesh(width: Self.ribbonWidth * 0.85, material: satin) }
        arms = (0..<2).map { _ in RibbonMesh(width: Self.ribbonWidth, material: satin) }
        let band = RibbonMesh(width: Self.ribbonWidth, material: satin)
        self.band = band
        // ふたが開く前に落ちきるので、ふたではなく台に付ける
        for ribbon in loops + arms + [band] { turntable.addChild(ribbon.entity) }
        knot = ModelEntity(mesh: .generateBox(size: [0.24, 0.2, 0.24], cornerRadius: 0.08), materials: [satin])
        turntable.addChild(knot)
    }

    private func addGlow() {
        glow.light.color = UIColor(Color(hex: 0xFFD98A))
        glow.light.attenuationRadius = 5
        glow.light.intensity = 0
        glow.position = [0, 0.35, 0]
        turntable.addChild(glow)

        glowPlate = ModelEntity(
            mesh: .generateBox(size: [Self.size.x - 0.12, 0.01, Self.size.z - 0.12]),
            materials: [UnlitMaterial(color: UIColor(Color(hex: 0xFFE9B0)))]
        )
        glowPlate.position.y = 0.2
        glowPlate.components.set(OpacityComponent(opacity: 0))
        turntable.addChild(glowPlate)
        sparkles.position = [0, 0.5, 0]
        turntable.addChild(sparkles)
    }

    private func sparkle() {
        var emitter = ParticleEmitterComponent()
        emitter.timing = .once(warmUp: 0, emit: .init(duration: 0.35))
        emitter.emitterShape = .box
        emitter.emitterShapeSize = [1.2, 0.1, 1.2]
        emitter.birthDirection = .local
        emitter.emissionDirection = [0, 1, 0]
        emitter.speed = 3.4
        emitter.speedVariation = 1.6
        emitter.mainEmitter.birthRate = 520
        emitter.mainEmitter.lifeSpan = 1.7
        emitter.mainEmitter.lifeSpanVariation = 0.5
        emitter.mainEmitter.size = 0.045
        emitter.mainEmitter.sizeVariation = 0.03
        emitter.mainEmitter.spreadingAngle = 0.55
        emitter.mainEmitter.acceleration = [0, -2.6, 0]
        emitter.mainEmitter.color = .evolving(
            start: .random(a: UIColor(Color(hex: 0xFFF2B3)), b: UIColor(Color(hex: 0xFFC83D))),
            end: .single(UIColor(Color(hex: 0xF5C542)).withAlphaComponent(0))
        )
        emitter.mainEmitter.blendMode = .additive
        sparkles.components.set(emitter)
    }

    // MARK: - 毎フレームの動き

    func advance(by delta: TimeInterval) {
        clock += Float(delta)
        if phase >= .untie { elapsed += Float(delta) }
        pose()
    }

    private func pose() {
        poseTurntable()
        poseRibbon()
        poseLid()
    }

    private func poseTurntable() {
        // 待っている間はゆっくり左右に揺れ、触れたら正面寄りで止まる
        let target: Float = phase == .idle && !reduceMotion ? -0.47 + sin(clock * 1.05) * 0.12 : -0.49
        yaw += (target - yaw) * 0.12
        let strength = phase == .charging && !reduceMotion ? holdProgress * holdProgress : 0
        let jitter = { Float.random(in: -1...1) * strength }
        turntable.position = [jitter() * 0.03, jitter() * 0.015, 0]
        turntable.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: jitter() * 0.02, axis: [0, 0, 1])
        let light = max(strength * 0.5, progress(from: RibbonPath.end + 0.26, duration: 0.6))
        glow.light.intensity = 60_000 * light
        glowPlate.components.set(OpacityComponent(opacity: light))
    }

    /// 輪が結び目に吸い込まれて端が伸び、結び目がゆるんで、帯ごと滑り落ちる
    private func poseRibbon() {
        let hold = phase == .idle ? 0 : holdProgress
        let untied = RibbonPath.untied(at: elapsed, hold: hold), slipped = RibbonPath.slipped(at: elapsed)
        guard drawn == nil || drawn! != (untied, slipped) else { return }
        drawn = (untied, slipped)
        for (index, side) in [Float(-1), 1].enumerated() {
            loops[index].entity.isEnabled = untied < 0.99
            loops[index].update(RibbonPath.loop(side: side, untied: untied))
            arms[index].update(RibbonPath.arm(side: side, untied: untied, slipped: slipped))
        }
        band?.update(RibbonPath.band(slipped: slipped))
        // 結び目は、帯の厚みになるまで平たくほどける
        let loosen = easeInOut(progress(from: 0.45, duration: 0.45))
        knot.isEnabled = loosen < 1
        knot.scale = [1 - loosen * 0.1, 1 - loosen * 0.92, 1 - loosen * 0.1]
        knot.position = [0, RibbonPath.lidTop + 0.1 - loosen * 0.075, 0]
    }

    private func poseLid() {
        let lift = easeOut(progress(from: RibbonPath.end, duration: 0.4))
        let open = easeInOut(progress(from: RibbonPath.end + 0.26, duration: 0.8))
        hinge.position = [0, Self.size.y / 2 + lift * 0.3, -(Self.size.z + 0.14) / 2]
        hinge.orientation = simd_quatf(angle: -open * 118 * .pi / 180, axis: [1, 0, 0])
    }

    private func progress(from start: Float, duration: Float) -> Float {
        min(1, max(0, (elapsed - start) / duration))
    }

    private func easeOut(_ t: Float) -> Float { 1 - (1 - t) * (1 - t) }
    private func easeInOut(_ t: Float) -> Float { t * t * (3 - 2 * t) }
}
