import AppKit
import EverOSMemoryCore
import SceneKit
import SwiftUI

/// 3D neural-network visualization of memory keywords.
///
/// Rendering approach (the "premium" stack):
/// - HDR camera with bloom: emissive materials become real light sources
///   instead of fuzzy halo-sphere fakes.
/// - PBR orbs (dark glossy cores) lit by a procedural lighting environment,
///   plus a fresnel rim shader so每个球有霓虹描边.
/// - Edges are additive-blended filaments with traveling signal pulses.
/// - Ambient dust via SCNParticleSystem (soft sprites), not sphere nodes.
/// - Labels are crisp texture billboards, not extruded SCNText.
struct MemoryBrainSceneView: NSViewRepresentable {
    let graph: MemoryBrainGraph
    @Binding var selectedKeywordID: MemoryKeyword.ID?
    let activateKeyword: (MemoryKeyword) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            selectedKeywordID: $selectedKeywordID,
            activateKeyword: activateKeyword,
            keywords: graph.nodes.map(\.keyword)
        )
    }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.scene = makeScene(coordinator: context.coordinator)
        view.backgroundColor = .clear
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.rendersContinuously = true
        view.defaultCameraController.interactionMode = .orbitTurntable
        view.defaultCameraController.inertiaEnabled = true
        view.defaultCameraController.target = SCNVector3(0, 0, 0)

        let singleClick = NSClickGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.selectNode(_:)))
        singleClick.numberOfClicksRequired = 1
        let doubleClick = NSClickGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.activateNode(_:)))
        doubleClick.numberOfClicksRequired = 2
        singleClick.shouldBeRequiredToFail(by: doubleClick)
        view.addGestureRecognizer(singleClick)
        view.addGestureRecognizer(doubleClick)
        context.coordinator.view = view
        context.coordinator.updateSelection(selectedKeywordID)
        return view
    }

    func updateNSView(_ nsView: SCNView, context: Context) {
        context.coordinator.selectedKeywordID = $selectedKeywordID
        context.coordinator.activateKeyword = activateKeyword
        context.coordinator.updateSelection(selectedKeywordID)
    }

    // MARK: - Scene assembly

    private func makeScene(coordinator: Coordinator) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = NSColor.clear
        scene.lightingEnvironment.contents = Self.environmentImage
        scene.lightingEnvironment.intensity = 1.35

        let cameraNode = SCNNode()
        let camera = SCNCamera()
        camera.fieldOfView = 40
        camera.zNear = 0.1
        camera.zFar = 80
        // HDR + bloom is what turns "emissive color" into actual glow.
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.exposureOffset = -0.35
        camera.bloomIntensity = 1.05
        camera.bloomThreshold = 0.62
        camera.bloomBlurRadius = 12
        camera.vignettingPower = 0.8
        camera.vignettingIntensity = 0.55
        camera.saturation = 1.08
        camera.contrast = 1.05
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 0.22, 5.8)
        scene.rootNode.addChildNode(cameraNode)

        let keyLight = SCNNode()
        keyLight.light = SCNLight()
        keyLight.light?.type = .omni
        keyLight.light?.intensity = 420
        keyLight.light?.temperature = 6800
        keyLight.position = SCNVector3(-2.6, 3.2, 4.0)
        scene.rootNode.addChildNode(keyLight)

        let rimLight = SCNNode()
        rimLight.light = SCNLight()
        rimLight.light?.type = .omni
        rimLight.light?.intensity = 220
        rimLight.light?.color = NSColor(calibratedRed: 0.35, green: 0.55, blue: 1.0, alpha: 1)
        rimLight.position = SCNVector3(3.0, -1.6, -3.4)
        scene.rootNode.addChildNode(rimLight)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 90
        ambient.light?.color = NSColor(calibratedRed: 0.55, green: 0.66, blue: 0.95, alpha: 1)
        scene.rootNode.addChildNode(ambient)

        let graphRoot = SCNNode()
        graphRoot.name = "brain-root"
        graphRoot.scale = SCNVector3(1.08, 1.08, 1.08)
        scene.rootNode.addChildNode(graphRoot)
        coordinator.graphRoot = graphRoot

        addAmbientDust(to: graphRoot)
        addEdges(to: graphRoot)
        addSignalPulses(to: graphRoot)
        addKeywordNodes(to: graphRoot, coordinator: coordinator)

        graphRoot.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 110)))
        return scene
    }

    // MARK: - Keyword orbs

    private func addKeywordNodes(to root: SCNNode, coordinator: Coordinator) {
        for (index, brainNode) in graph.nodes.enumerated() {
            let colors = palette(for: brainNode.keyword.category)
            let orbRadius = CGFloat(brainNode.radius * Self.orbScale)

            let container = SCNNode()
            container.name = keywordName(brainNode.id)
            container.simdPosition = brainNode.position * Self.spread
            root.addChildNode(container)

            // Frosted-glass core with an emissive fresnel rim: matte diffuse
            // scattering instead of a hard glossy highlight, while bloom
            // still picks up the neon edge.
            let sphere = SCNSphere(radius: orbRadius)
            sphere.segmentCount = 36
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.diffuse.contents = colors.diffuse.blended(withFraction: 0.55, of: .black) ?? colors.diffuse
            material.metalness.contents = 0.12
            material.roughness.contents = 0.62
            material.emission.contents = colors.emission
            material.emission.intensity = Self.baseEmission
            material.shaderModifiers = [
                .fragment: Self.rimShader
            ]
            material.setValue(colors.emission, forKey: "rimColor")
            sphere.firstMaterial = material

            let sphereNode = SCNNode(geometry: sphere)
            sphereNode.name = keywordName(brainNode.id)
            sphereNode.castsShadow = false
            container.addChildNode(sphereNode)
            coordinator.keywordNodes[brainNode.id] = container
            coordinator.orbMaterials[brainNode.id] = material

            // Soft glow sprite behind the orb. Alpha-blended, NOT additive:
            // SCNMaterial.blendMode = .add silently falls back to normal
            // alpha compositing here, which rendered the plane's black
            // background as a dark square behind every node. A texture whose
            // alpha genuinely fades to zero needs no additive trickery, and
            // the emission channel still feeds the bloom pass.
            let glowSize = orbRadius * 6.4
            let glowPlane = SCNPlane(width: glowSize, height: glowSize)
            let glowMaterial = SCNMaterial()
            glowMaterial.lightingModel = .constant
            let glowSprite = Self.softDotImage(color: colors.emission)
            glowMaterial.diffuse.contents = glowSprite
            glowMaterial.emission.contents = glowSprite
            glowMaterial.emission.intensity = 0.55
            glowMaterial.writesToDepthBuffer = false
            glowMaterial.isDoubleSided = true
            glowPlane.firstMaterial = glowMaterial
            let glowNode = SCNNode(geometry: glowPlane)
            glowNode.name = keywordName(brainNode.id)
            glowNode.constraints = [SCNBillboardConstraint()]
            glowNode.opacity = 0.20
            glowNode.renderingOrder = -4
            container.addChildNode(glowNode)
            coordinator.haloNodes[brainNode.id] = glowNode

            let label = makeLabel(brainNode.keyword.title, tint: colors.emission)
            label.name = keywordName(brainNode.id)
            label.position = SCNVector3(0, orbRadius + 0.10, 0)
            label.opacity = brainNode.keyword.weight > 0.80 ? 1.0 : 0.82
            container.addChildNode(label)
            coordinator.labelNodes[brainNode.id] = label
            coordinator.labelBaseOpacity[brainNode.id] = label.opacity

            // Gentle bob on the container; breathing scale only on the orb so
            // the label doesn't pump with it.
            let bobDuration = 3.2 + Double(index % 7) * 0.35
            let bob = SCNAction.sequence([
                .moveBy(x: 0, y: 0.035, z: 0, duration: bobDuration),
                .moveBy(x: 0, y: -0.035, z: 0, duration: bobDuration)
            ])
            bob.timingMode = .easeInEaseOut
            container.runAction(.repeatForever(bob), forKey: "bob")

            let breatheDuration = 2.6 + Double(index % 5) * 0.3
            let breathe = SCNAction.sequence([
                .scale(to: 1.10, duration: breatheDuration),
                .scale(to: 0.97, duration: breatheDuration)
            ])
            breathe.timingMode = .easeInEaseOut
            sphereNode.runAction(.repeatForever(breathe), forKey: "breathe")
        }
    }

    // MARK: - Edges + neural signals

    private func addEdges(to root: SCNNode) {
        let nodeByID = Dictionary(uniqueKeysWithValues: graph.nodes.map { ($0.id, $0) })
        for (index, edge) in graph.edges.enumerated() {
            guard let from = nodeByID[edge.fromID], let to = nodeByID[edge.toID] else { continue }
            let colors = palette(for: from.keyword.category)
            let fromPosition = from.position * Self.spread
            let toPosition = to.position * Self.spread
            let path = curvedPath(from: fromPosition, to: toPosition, edge: edge)

            let edgeNode = curveTube(
                points: path,
                radius: 0.0028 + CGFloat(edge.weight) * 0.0032
            )
            edgeNode.name = "edge:\(edge.fromID):\(edge.toID)"
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = NSColor.black
            material.emission.contents = colors.emission
            material.blendMode = .add
            material.writesToDepthBuffer = false
            applyMaterial(material, to: edgeNode)
            edgeNode.opacity = 0.16 + CGFloat(edge.weight) * 0.14
            root.addChildNode(edgeNode)

            let duration = 3.4 + Double(index % 9) * 0.22
            let shimmer = SCNAction.sequence([
                .fadeOpacity(to: 0.10, duration: duration / 2),
                .fadeOpacity(to: 0.16 + Double(edge.weight) * 0.22, duration: duration / 2)
            ])
            shimmer.timingMode = .easeInEaseOut
            edgeNode.runAction(.repeatForever(shimmer))
        }
    }

    /// Small bright dots that travel along random edges — the "neural
    /// firing" motion that makes the graph read as alive rather than static.
    private func addSignalPulses(to root: SCNNode) {
        let nodeByID = Dictionary(uniqueKeysWithValues: graph.nodes.map { ($0.id, $0) })
        let candidates = graph.edges.filter { $0.weight >= 0.4 }
        let pulseEdges = candidates.isEmpty ? graph.edges : candidates
        guard !pulseEdges.isEmpty else { return }

        for lane in 0..<min(16, pulseEdges.count) {
            let edge = pulseEdges[(lane * 5) % pulseEdges.count]
            guard let fromNode = nodeByID[edge.fromID], let toNode = nodeByID[edge.toID] else { continue }
            let colors = palette(for: fromNode.keyword.category)
            let fromPosition = fromNode.position * Self.spread
            let toPosition = toNode.position * Self.spread
            let path = curvedPath(from: fromPosition, to: toPosition, edge: edge)
            guard let start = path.first else { continue }

            let dot = SCNSphere(radius: 0.016)
            dot.segmentCount = 10
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = NSColor.black
            // Emission > 1 so bloom latches onto the pulse.
            material.emission.contents = colors.emission
            material.emission.intensity = 2.6
            material.blendMode = .add
            material.writesToDepthBuffer = false
            dot.firstMaterial = material

            let pulse = SCNNode(geometry: dot)
            pulse.simdPosition = start
            pulse.opacity = 0
            root.addChildNode(pulse)

            let travel = 1.3 + Double(lane % 5) * 0.28
            let initialDelay = Double(lane) * 0.45
            let stepDuration = travel / Double(max(1, path.count - 1))
            let travelActions = path.dropFirst().map { point in
                SCNAction.move(to: SCNVector3(point), duration: stepDuration)
            }
            let run = SCNAction.sequence([
                .wait(duration: initialDelay),
                .repeatForever(.sequence([
                    .run { node in node.simdPosition = start },
                    .fadeOpacity(to: 1, duration: 0.12),
                    .sequence(travelActions),
                    .fadeOpacity(to: 0, duration: 0.18),
                    .wait(duration: 0.8 + Double((lane * 3) % 4) * 0.5)
                ]))
            ])
            pulse.runAction(run)
        }
    }

    // MARK: - Ambient dust

    private func addAmbientDust(to root: SCNNode) {
        let dust = SCNParticleSystem()
        dust.birthRate = 24
        dust.particleLifeSpan = 7
        dust.particleLifeSpanVariation = 2.5
        dust.particleSize = 0.030
        dust.particleSizeVariation = 0.020
        dust.particleVelocity = 0.035
        dust.particleVelocityVariation = 0.03
        dust.spreadingAngle = 180
        dust.emitterShape = SCNSphere(radius: 1.25 * CGFloat(Self.spread))
        dust.birthLocation = .volume
        dust.particleImage = Self.softDotImage(color: .white)
        dust.particleColor = NSColor(calibratedRed: 0.45, green: 0.72, blue: 1.0, alpha: 1)
        dust.particleColorVariation = SCNVector4(0.12, 0.10, 0.05, 0)
        dust.blendMode = .additive
        dust.isLightingEnabled = false
        dust.particleIntensity = 0.5
        dust.particleIntensityVariation = 0.3

        let dustNode = SCNNode()
        dustNode.scale = SCNVector3(1.55, 1.1, 0.95)
        dustNode.addParticleSystem(dust)
        root.addChildNode(dustNode)
    }

    // MARK: - Labels

    private func makeLabel(_ text: String, tint: NSColor) -> SCNNode {
        let (image, aspect) = Self.labelImage(text, tint: tint)
        let height: CGFloat = 0.13
        let plane = SCNPlane(width: height * aspect, height: height)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = image
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        material.readsFromDepthBuffer = false
        plane.firstMaterial = material

        let node = SCNNode(geometry: plane)
        node.constraints = [SCNBillboardConstraint()]
        node.renderingOrder = 40
        return node
    }

    // MARK: - Geometry helpers

    private func curvedPath(
        from: SIMD3<Float>,
        to: SIMD3<Float>,
        edge: MemoryBrainEdge
    ) -> [SIMD3<Float>] {
        let distance = simd_length(to - from)
        let segments = max(10, min(24, Int(distance * 7)))
        return MemoryBrainCurvePath.sample(
            from: from,
            to: to,
            seed: "\(edge.fromID)|\(edge.toID)",
            weight: edge.weight,
            segments: segments
        )
    }

    private func curveTube(points: [SIMD3<Float>], radius: CGFloat) -> SCNNode {
        let root = SCNNode()
        guard points.count >= 2 else { return root }
        for index in 0..<(points.count - 1) {
            let segment = cylinder(from: points[index], to: points[index + 1], radius: radius)
            segment.name = "edge-segment"
            segment.renderingOrder = -6
            root.addChildNode(segment)
        }
        return root
    }

    private func applyMaterial(_ material: SCNMaterial, to node: SCNNode) {
        node.enumerateChildNodes { child, _ in
            child.geometry?.firstMaterial = material
        }
    }

    private func cylinder(from: SIMD3<Float>, to: SIMD3<Float>, radius: CGFloat) -> SCNNode {
        let start = SCNVector3(from)
        let end = SCNVector3(to)
        let vector = to - from
        let distance = simd_length(vector)
        let geometry = SCNCylinder(radius: radius, height: CGFloat(distance))
        geometry.radialSegmentCount = 8
        let node = SCNNode(geometry: geometry)
        node.position = SCNVector3(
            (start.x + end.x) / 2,
            (start.y + end.y) / 2,
            (start.z + end.z) / 2
        )
        node.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: simd_normalize(vector))
        return node
    }

    private func palette(for category: MemoryKeywordCategory) -> (diffuse: NSColor, emission: NSColor) {
        switch category {
        case .investing:
            return (
                NSColor(calibratedRed: 0.15, green: 0.45, blue: 0.95, alpha: 1),
                NSColor(calibratedRed: 0.20, green: 0.66, blue: 1.0, alpha: 1)
            )
        case .company:
            return (
                NSColor(calibratedRed: 0.14, green: 0.67, blue: 0.54, alpha: 1),
                NSColor(calibratedRed: 0.16, green: 0.94, blue: 0.72, alpha: 1)
            )
        case .risk:
            return (
                NSColor(calibratedRed: 0.94, green: 0.45, blue: 0.18, alpha: 1),
                NSColor(calibratedRed: 1.0, green: 0.62, blue: 0.24, alpha: 1)
            )
        case .agent:
            return (
                NSColor(calibratedRed: 0.50, green: 0.36, blue: 0.90, alpha: 1),
                NSColor(calibratedRed: 0.66, green: 0.50, blue: 1.0, alpha: 1)
            )
        case .model:
            return (
                NSColor(calibratedRed: 0.86, green: 0.36, blue: 0.62, alpha: 1),
                NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.72, alpha: 1)
            )
        case .memory:
            return (
                NSColor(calibratedRed: 0.18, green: 0.60, blue: 0.82, alpha: 1),
                NSColor(calibratedRed: 0.24, green: 0.85, blue: 1.0, alpha: 1)
            )
        }
    }

    private func keywordName(_ id: String) -> String {
        "keyword:\(id)"
    }

    // MARK: - Shared rendering assets

    static let baseEmission: CGFloat = 0.7
    static let selectedEmission: CGFloat = 2.4

    /// Orbs 30% smaller and positions spread out so the graph reads as a
    /// constellation of small frosted beads rather than tightly packed balls.
    static let orbScale: Float = 0.7
    static let spread: Float = 1.30

    /// Fresnel rim: brightens the orb edge with its category color so bloom
    /// picks it up as a neon outline.
    static let rimShader = """
    #pragma arguments
    float4 rimColor;
    #pragma body
    float rim = pow(1.0 - saturate(dot(normalize(_surface.view), _surface.normal)), 2.4);
    _output.color.rgb += rimColor.rgb * rim * 1.5;
    """

    /// Vertical-gradient equirect used as the PBR lighting environment; a
    /// cool sky above / dark below gives the glossy orbs something to reflect.
    static let environmentImage: NSImage = {
        let size = NSSize(width: 64, height: 32)
        let image = NSImage(size: size)
        image.lockFocus()
        let gradient = NSGradient(colors: [
            NSColor(calibratedRed: 0.42, green: 0.56, blue: 0.92, alpha: 1),
            NSColor(calibratedRed: 0.10, green: 0.14, blue: 0.30, alpha: 1),
            NSColor(calibratedRed: 0.02, green: 0.03, blue: 0.08, alpha: 1)
        ])
        gradient?.draw(in: NSRect(origin: .zero, size: size), angle: -90)
        image.unlockFocus()
        return image
    }()

    private static var dotImageCache: [String: NSImage] = [:]

    /// Soft radial dot sprite (white core fading out) tinted with `color`.
    ///
    /// Rendered through CGContext instead of NSGradient/lockFocus so every
    /// pixel outside the radial falloff is exactly (0,0,0,0): with additive
    /// blending + bloom, even slightly non-zero corner pixels show up as a
    /// bright square frame around each particle.
    static func softDotImage(color: NSColor) -> NSImage {
        let key = color.description
        if let cached = dotImageCache[key] { return cached }

        let dimension = 128
        let fallback = NSImage(size: NSSize(width: dimension, height: dimension))
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: dimension,
            height: dimension,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return fallback }

        let rgb = color.usingColorSpace(.deviceRGB) ?? color
        var red: CGFloat = 1, green: CGFloat = 1, blue: CGFloat = 1, alpha: CGFloat = 1
        rgb.getRed(&red, green: &green, blue: &blue, alpha: &alpha)

        let components: [CGFloat] = [
            1, 1, 1, 0.9,
            red, green, blue, 0.5,
            red, green, blue, 0.14,
            red, green, blue, 0.0
        ]
        let locations: [CGFloat] = [0.0, 0.25, 0.6, 1.0]
        guard let gradient = CGGradient(
            colorSpace: colorSpace,
            colorComponents: components,
            locations: locations,
            count: locations.count
        ) else { return fallback }

        let center = CGPoint(x: CGFloat(dimension) / 2, y: CGFloat(dimension) / 2)
        // No drawsAfterEndLocation: pixels beyond endRadius stay untouched,
        // i.e. fully transparent black.
        context.drawRadialGradient(
            gradient,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: CGFloat(dimension) / 2,
            options: []
        )

        guard let cgImage = context.makeImage() else { return fallback }
        let image = NSImage(cgImage: cgImage, size: NSSize(width: dimension, height: dimension))
        dotImageCache[key] = image
        return image
    }

    /// Crisp text rendered to a texture (drawn at 3x for retina) with a soft
    /// tinted glow — replaces extruded SCNText, which aliased badly.
    static func labelImage(_ text: String, tint: NSColor) -> (NSImage, CGFloat) {
        let scale: CGFloat = 3
        let font = NSFont.systemFont(ofSize: 14 * scale, weight: .bold)
        let shadow = NSShadow()
        shadow.shadowColor = tint.withAlphaComponent(0.9)
        shadow.shadowBlurRadius = 3.5 * scale
        shadow.shadowOffset = .zero
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
            .shadow: shadow
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let textSize = attributed.size()
        let padding = 8 * scale
        let size = NSSize(width: ceil(textSize.width) + padding * 2, height: ceil(textSize.height) + padding * 2)

        let image = NSImage(size: size)
        image.lockFocus()
        attributed.draw(at: NSPoint(x: padding, y: padding))
        image.unlockFocus()
        return (image, size.width / size.height)
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject {
        var selectedKeywordID: Binding<MemoryKeyword.ID?>
        var activateKeyword: (MemoryKeyword) -> Void
        let keywordsByID: [MemoryKeyword.ID: MemoryKeyword]
        weak var view: SCNView?
        weak var graphRoot: SCNNode?
        var keywordNodes: [MemoryKeyword.ID: SCNNode] = [:]
        var haloNodes: [MemoryKeyword.ID: SCNNode] = [:]
        var labelNodes: [MemoryKeyword.ID: SCNNode] = [:]
        var labelBaseOpacity: [MemoryKeyword.ID: CGFloat] = [:]
        var orbMaterials: [MemoryKeyword.ID: SCNMaterial] = [:]

        init(
            selectedKeywordID: Binding<MemoryKeyword.ID?>,
            activateKeyword: @escaping (MemoryKeyword) -> Void,
            keywords: [MemoryKeyword]
        ) {
            self.selectedKeywordID = selectedKeywordID
            self.activateKeyword = activateKeyword
            self.keywordsByID = Dictionary(uniqueKeysWithValues: keywords.map { ($0.id, $0) })
        }

        @objc func selectNode(_ recognizer: NSClickGestureRecognizer) {
            handleClick(recognizer, activate: false)
        }

        @objc func activateNode(_ recognizer: NSClickGestureRecognizer) {
            handleClick(recognizer, activate: true)
        }

        func updateSelection(_ selectedID: MemoryKeyword.ID?) {
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.28
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeOut)
            for (id, node) in keywordNodes {
                let isSelected = id == selectedID
                node.scale = isSelected ? SCNVector3(1.32, 1.32, 1.32) : SCNVector3(1, 1, 1)
                haloNodes[id]?.opacity = isSelected ? 0.65 : 0.20
                labelNodes[id]?.opacity = isSelected ? 1.0 : (labelBaseOpacity[id] ?? 0.6)
                orbMaterials[id]?.emission.intensity = isSelected
                    ? MemoryBrainSceneView.selectedEmission
                    : MemoryBrainSceneView.baseEmission
            }
            SCNTransaction.commit()
        }

        private func handleClick(_ recognizer: NSClickGestureRecognizer, activate: Bool) {
            guard let view else { return }
            let location = recognizer.location(in: view)
            let hits = view.hitTest(location, options: [
                .boundingBoxOnly: false,
                .firstFoundOnly: false,
                .ignoreHiddenNodes: true
            ])
            guard let keywordID = hits.compactMap({ keywordID(from: $0.node) }).first else { return }
            selectedKeywordID.wrappedValue = keywordID
            updateSelection(keywordID)
            if activate, let keyword = keywordsByID[keywordID] {
                activateKeyword(keyword)
            }
        }

        private func keywordID(from node: SCNNode?) -> MemoryKeyword.ID? {
            var current = node
            while let candidate = current {
                if let name = candidate.name, name.hasPrefix("keyword:") {
                    return String(name.dropFirst("keyword:".count))
                }
                current = candidate.parent
            }
            return nil
        }
    }
}

private extension SCNVector3 {
    init(_ vector: SIMD3<Float>) {
        self.init(vector.x, vector.y, vector.z)
    }
}
