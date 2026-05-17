import SceneKit
import SwiftUI

struct WaterCupSceneView: UIViewRepresentable {
    let gx: Double
    let gy: Double
    let gz: Double
    let isSpinning: Bool
    let resetSignal: Int
    var onWaterLevelChanged: (Double) -> Void
    var onSpill: (Double) -> Void

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.scene
        view.backgroundColor = .clear
        view.allowsCameraControl = false
        view.antialiasingMode = .multisampling4X
        view.delegate = context.coordinator
        view.isPlaying = true
        view.preferredFramesPerSecond = 60
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        let c = context.coordinator
        c.onWaterLevelChanged = onWaterLevelChanged
        c.onSpill = onSpill
        c.updateTarget(gx: gx, gy: gy, gz: gz)
        c.setSpinEffect(isSpinning)
        if resetSignal != c.lastResetSignal {
            c.resetWater()
            c.lastResetSignal = resetSignal
        }
    }

    func makeCoordinator() -> WaterCupCoordinator { WaterCupCoordinator() }
}

// ---------------------------------------------------------------------------
// Coordinator — analytic liquid simulation (no SceneKit physics)
// Water surface = tilted plane inside cylinder, rebuilt as custom mesh each frame.
// Lateral/longitudinal: spring-damper with G-rate impulse → sloshing.
// Vertical G: converted to a random lateral impulse — bumps make water slosh,
//             NOT change level (vertical G doesn't change water volume).
// ---------------------------------------------------------------------------
final class WaterCupCoordinator: NSObject, SCNSceneRendererDelegate {

    let scene = SCNScene()
    var onWaterLevelChanged: ((Double) -> Void)?
    var onSpill: ((Double) -> Void)?
    var lastResetSignal = 0

    // Cup geometry (metres)
    private let cupInnerR: Float = 0.043
    private let cupFloorY: Float = -0.045
    private let cupRimY:   Float =  0.044

    // Lateral/longitudinal water state
    private var tiltX:   Float = 0
    private var tiltZ:   Float = 0
    private var velX:    Float = 0
    private var velZ:    Float = 0
    private var targetX: Float = 0
    private var targetZ: Float = 0
    private var prevTargetX: Float = 0
    private var prevTargetZ: Float = 0
    private var volFrac: Float = 0.80

    // Lateral dynamics: ω₀≈5.5 rad/s, ζ≈0.23 → heavy sloshing
    private let springK:   Float = 30
    private let damperC:   Float = 2.5
    private let momentumK: Float = 2.5

    // Vertical G input (used only to drive lateral bump impulse)
    private var targetGz:     Float = 0
    private var prevTargetGz: Float = 0
    // Vertical jolt → lateral slosh conversion factor
    // A bump injects random lateral energy; water volume never changes from vertical G
    private let bumpSloshK: Float = 3.5

    private let spillRate: Float = 8.0

    private var lastTime: TimeInterval = 0
    private var lastParticleTime: TimeInterval = 0

    private let waterNode     = SCNNode()
    private let waterMat      = SCNMaterial()
    private var waterLightNode: SCNNode?

    // MARK: - Init

    override init() {
        super.init()
        scene.background.contents = UIColor.clear
        setupWaterMaterial()
        waterNode.castsShadow = false
        waterNode.geometry = buildMesh(cl: centerLevel(), tx: 0, tz: 0)
        scene.rootNode.addChildNode(waterNode)
        addCamera()
        addLights()
        addVisualCup()
    }

    private func setupWaterMaterial() {
        // transparency: 1.0 = opaque, 0.0 = invisible in SceneKit
        // Keep slight transparency (0.85) so specular highlights read as water,
        // but emission makes it bright enough for dark car interiors.
        waterMat.diffuse.contents   = UIColor(red: 0.15, green: 0.50, blue: 1.00, alpha: 1.00)
        waterMat.specular.contents  = UIColor.white
        waterMat.shininess          = 240
        waterMat.emission.contents  = UIColor(red: 0.25, green: 0.65, blue: 1.00, alpha: 1.0)
        waterMat.transparency       = 0.65
        waterMat.isDoubleSided      = true
        waterMat.lightingModel      = .phong
    }

    // MARK: - Camera & Lights

    private func addCamera() {
        let cam = SCNCamera()
        cam.fieldOfView = 40; cam.zNear = 0.001; cam.zFar = 5
        let n = SCNNode(); n.camera = cam
        n.position = SCNVector3(0, 0.11, 0.21)
        n.look(at: SCNVector3(0, -0.01, 0))
        scene.rootNode.addChildNode(n)
    }

    private func addLights() {
        let amb = SCNLight(); amb.type = .ambient; amb.intensity = 1400
        scene.rootNode.addChildNode(SCNNode().then { $0.light = amb })

        let key = SCNLight(); key.type = .directional; key.intensity = 2200
        scene.rootNode.addChildNode(SCNNode().then {
            $0.light = key; $0.eulerAngles = SCNVector3(-1.0, 0.7, 0) })

        let fill = SCNLight(); fill.type = .directional; fill.intensity = 1000
        fill.color = UIColor(red: 0.75, green: 0.88, blue: 1, alpha: 1)
        scene.rootNode.addChildNode(SCNNode().then {
            $0.light = fill; $0.eulerAngles = SCNVector3(-0.4, -1.0, 0) })

        let glow = SCNLight(); glow.type = .omni; glow.intensity = 600
        glow.color = UIColor(red: 0.3, green: 0.6, blue: 1.0, alpha: 1)
        glow.attenuationStartDistance = 0.02; glow.attenuationEndDistance = 0.14
        waterLightNode = SCNNode()
        waterLightNode!.light = glow
        waterLightNode!.position = SCNVector3(0, 0.01, 0)
        scene.rootNode.addChildNode(waterLightNode!)
    }

    // MARK: - Visual Cup

    private func addVisualCup() {
        let glass = SCNMaterial()
        glass.diffuse.contents   = UIColor.white.withAlphaComponent(0.10)
        glass.specular.contents  = UIColor.white
        glass.shininess          = 500
        glass.emission.contents  = UIColor(white: 0.18, alpha: 1.0)
        glass.isDoubleSided      = true
        glass.transparency       = 0.68
        glass.fresnelExponent    = 4

        let tube = SCNTube(innerRadius: 0.043, outerRadius: 0.048, height: 0.090)
        tube.radialSegmentCount = 48; tube.materials = [glass]
        scene.rootNode.addChildNode(SCNNode(geometry: tube))

        let bot = SCNCylinder(radius: 0.048, height: 0.003)
        bot.radialSegmentCount = 48; bot.materials = [glass]
        scene.rootNode.addChildNode(SCNNode(geometry: bot).then {
            $0.position = SCNVector3(0, cupFloorY, 0) })

        let rimMat = SCNMaterial()
        rimMat.diffuse.contents  = UIColor.white.withAlphaComponent(0.70)
        rimMat.specular.contents = UIColor.white
        rimMat.shininess         = 500
        rimMat.emission.contents = UIColor(white: 0.40, alpha: 1.0)
        let rim = SCNTorus(ringRadius: 0.046, pipeRadius: 0.0022)
        rim.ringSegmentCount = 48; rim.pipeSegmentCount = 12; rim.materials = [rimMat]
        scene.rootNode.addChildNode(SCNNode(geometry: rim).then {
            $0.position = SCNVector3(0, cupRimY, 0) })
    }

    // MARK: - Renderer delegate

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        guard lastTime > 0 else { lastTime = time; return }
        let dt = Float(min(time - lastTime, 0.05))
        lastTime = time

        // --- Lateral/longitudinal dynamics ---
        let dGx = targetX - prevTargetX
        let dGz = targetZ - prevTargetZ
        prevTargetX = targetX
        prevTargetZ = targetZ
        velX += dGx * momentumK
        velZ += dGz * momentumK

        velX += (springK * (targetX - tiltX) - damperC * velX) * dt
        velZ += (springK * (targetZ - tiltZ) - damperC * velZ) * dt

        // --- Vertical bump → random lateral slosh ---
        // Gravity does not add or remove water volume; it converts bump energy
        // into lateral sloshing (the cup shakes, water may spill over the rim).
        let dGv = targetGz - prevTargetGz
        prevTargetGz = targetGz
        let bumpImpulse = abs(dGv) * bumpSloshK
        if bumpImpulse > 0.002 {
            let angle = Float.random(in: 0..<(.pi * 2))
            velX += cos(angle) * bumpImpulse
            velZ += sin(angle) * bumpImpulse
        }

        velX = max(-3.0, min(3.0, velX))
        velZ = max(-3.0, min(3.0, velZ))
        tiltX = max(-0.85, min(0.85, tiltX + velX * dt))
        tiltZ = max(-0.85, min(0.85, tiltZ + velZ * dt))

        // --- Analytical spill detection ---
        let cl  = centerLevel()
        let mag = avgExcessHeight(cl: cl)

        if mag > 0 {
            let lost = spillRate * mag * dt
            volFrac  = max(0, volFrac - lost)

            let fraction = Double(lost)
            let level    = Double(volFrac)
            DispatchQueue.main.async { [weak self] in
                self?.onWaterLevelChanged?(level)
                self?.onSpill?(fraction)
            }

            if time - lastParticleTime > 0.25 {
                lastParticleTime = time
                let spillPos = highSideRimPosition()
                DispatchQueue.main.async { [weak self] in
                    self?.emitDroplets(at: spillPos)
                }
            }
        }

        waterNode.geometry = buildMesh(cl: cl, tx: tiltX, tz: tiltZ)
    }

    // MARK: - Water math

    private func centerLevel() -> Float {
        cupFloorY + (cupRimY - cupFloorY) * volFrac
    }

    private func avgExcessHeight(cl: Float) -> Float {
        let n = 32; var total: Float = 0
        for i in 0..<n {
            let a = Float(i) / Float(n) * .pi * 2
            let h = cl + cupInnerR * cos(a) * tiltX + cupInnerR * sin(a) * tiltZ
            if h > cupRimY { total += h - cupRimY }
        }
        return total / Float(n)
    }

    private func highSideRimPosition() -> SCNVector3 {
        let mag = sqrt(tiltX*tiltX + tiltZ*tiltZ)
        guard mag > 0.001 else { return SCNVector3(cupInnerR, cupRimY, 0) }
        return SCNVector3(cupInnerR * tiltX/mag, cupRimY, cupInnerR * tiltZ/mag)
    }

    // MARK: - Mesh builder

    private func buildMesh(cl: Float, tx: Float, tz: Float) -> SCNGeometry {
        let n  = 32
        let R  = cupInnerR - 0.0008
        let yF = cupFloorY
        let yR = cupRimY

        func sy(_ x: Float, _ z: Float) -> Float {
            max(yF + 0.001, min(yR - 0.001, cl + x * tx + z * tz))
        }

        let nLen = sqrt(tx*tx + 1 + tz*tz)
        let sn   = SCNVector3(-tx/nLen, 1/nLen, -tz/nLen)

        var P  = [SCNVector3]()
        var N  = [SCNVector3]()
        var UV = [CGPoint]()
        var I  = [UInt16]()

        func put(_ p: SCNVector3, _ nm: SCNVector3, _ u: CGFloat, _ v: CGFloat) {
            P.append(p); N.append(nm); UV.append(CGPoint(x: u, y: v))
        }

        // Bottom cap
        let b0 = UInt16(P.count)
        put(SCNVector3(0, yF, 0), SCNVector3(0, -1, 0), 0.5, 0.5)
        for i in 0...n {
            let a = Float(i) / Float(n) * .pi * 2
            let (cx, cz) = (R * cos(a), R * sin(a))
            put(SCNVector3(cx, yF, cz), SCNVector3(0, -1, 0),
                CGFloat((cos(a)+1)/2), CGFloat((sin(a)+1)/2))
        }
        for i in 0..<UInt16(n) { I += [b0, b0+i+2, b0+i+1] }

        // Side walls
        let s0 = UInt16(P.count)
        for i in 0...n {
            let a = Float(i) / Float(n) * .pi * 2
            let (cx, cz) = (R * cos(a), R * sin(a))
            let u = CGFloat(i) / CGFloat(n)
            put(SCNVector3(cx, yF,         cz), SCNVector3(cos(a), 0, sin(a)), u, 0)
            put(SCNVector3(cx, sy(cx, cz), cz), SCNVector3(cos(a), 0, sin(a)), u, 1)
        }
        for i in 0..<UInt16(n) {
            let b = s0 + i * 2
            I += [b, b+1, b+2,  b+1, b+3, b+2]
        }

        // Top surface (tilted water plane)
        let t0 = UInt16(P.count)
        put(SCNVector3(0, sy(0, 0), 0), sn, 0.5, 0.5)
        for i in 0...n {
            let a = Float(i) / Float(n) * .pi * 2
            let (cx, cz) = (R * cos(a), R * sin(a))
            put(SCNVector3(cx, sy(cx, cz), cz), sn,
                CGFloat((cos(a)+1)/2), CGFloat((sin(a)+1)/2))
        }
        for i in 0..<UInt16(n) { I += [t0, t0+i+1, t0+i+2] }

        let geom = SCNGeometry(
            sources: [
                SCNGeometrySource(vertices: P),
                SCNGeometrySource(normals: N),
                SCNGeometrySource(textureCoordinates: UV)
            ],
            elements: [SCNGeometryElement(indices: I, primitiveType: .triangles)]
        )
        geom.firstMaterial = waterMat
        return geom
    }

    // MARK: - Spill particles

    private func emitDroplets(at pos: SCNVector3) {
        let ps = SCNParticleSystem()
        ps.birthRate              = 700
        ps.emissionDuration       = 0.12
        ps.particleLifeSpan       = 0.65
        ps.particleLifeSpanVariation = 0.25
        ps.particleVelocity       = 0.13
        ps.particleVelocityVariation = 0.06
        ps.spreadingAngle         = 35
        ps.particleSize           = 0.003
        ps.particleSizeVariation  = 0.0015
        ps.particleColor          = UIColor(red: 0.10, green: 0.40, blue: 0.90, alpha: 0.90)
        ps.isAffectedByGravity    = true

        let node = SCNNode(); node.position = pos

        let outward = SIMD3<Float>(pos.x, 0, pos.z)
        if simd_length(outward) > 0.001 {
            let emitDir = simd_normalize(simd_normalize(outward) * 0.7 + SIMD3<Float>(0, 0.7, 0))
            node.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: emitDir)
        }

        node.addParticleSystem(ps); scene.rootNode.addChildNode(node)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { node.removeFromParentNode() }
    }

    // MARK: - External API

    func updateTarget(gx: Double, gy: Double, gz: Double) {
        targetX  = Float(gx)
        targetZ  = -Float(gy)
        targetGz = Float(gz)
    }

    func setSpinEffect(_ on: Bool) {
        waterLightNode?.light?.intensity = on ? 1200 : 600
        waterLightNode?.light?.color = on ? UIColor.cyan : UIColor(red: 0.3, green: 0.6, blue: 1.0, alpha: 1)
    }

    func resetWater() {
        volFrac = 0.80
        tiltX = 0; tiltZ = 0; velX = 0; velZ = 0
        targetX = 0; targetZ = 0; prevTargetX = 0; prevTargetZ = 0
        targetGz = 0; prevTargetGz = 0
        lastTime = 0; lastParticleTime = 0
        onWaterLevelChanged?(Double(volFrac))
    }
}

// MARK: - SCNNode convenience
private extension SCNNode {
    @discardableResult func then(_ block: (SCNNode) -> Void) -> SCNNode {
        block(self); return self
    }
}
