//
//  HandMeasurementManager.swift
//  PrimitiveModeller
//
//  Manages two-hand pinch measurement using hand tracking
//

import ARKit
import RealityKit
import SwiftUI

/// Manages hand-based distance measurement between two pinched fingers
@MainActor
class HandMeasurementManager: ObservableObject {
    @Published var isActive = false
    @Published var measuredDistance: Float = 0.0
    @Published var leftPinchPosition: SIMD3<Float>?
    @Published var rightPinchPosition: SIMD3<Float>?
    
    private var arkitSession: ARKitSession?
    private var handTrackingProvider: HandTrackingProvider?
    private var handTrackingTask: Task<Void, Never>?
    
    private var measurementLineEntity: Entity?
    private var measurementTextEntity: ModelEntity?
    private var lastTextValue: String = ""
    
    // Persistent rulers that have been "frozen" in place
    private var frozenRulers: [Entity] = []
    private var wasMeasuring = false
    
    /// Start hand tracking for measurement
    func startHandTracking() async {
        guard !isActive else { 
            print("⚠️ Hand tracking already active")
            return 
        }
        
        print("🚀 Starting hand tracking...")
        
        // Create ARKit session
        let session = ARKitSession()
        
        // Request hand tracking authorization
        print("🔐 Requesting hand tracking authorization...")
        let authStatus = await session.requestAuthorization(for: [.handTracking])
        
        print("🔐 Hand tracking auth status: \(authStatus[.handTracking])")
        
        guard authStatus[.handTracking] == .allowed else {
            print("❌ Hand tracking authorization denied")
            return
        }
        
        // Create hand tracking provider
        let handProvider = HandTrackingProvider()
        
        self.arkitSession = session
        self.handTrackingProvider = handProvider
        
        do {
            print("▶️ Running ARKit session with hand tracking...")
            try await session.run([handProvider])
            isActive = true
            
            // Start monitoring hand updates
            handTrackingTask = Task {
                print("👀 Monitoring hand updates...")
                await monitorHandUpdates(provider: handProvider)
            }
            
            print("✅ Hand tracking started successfully!")
        } catch {
            print("❌ Failed to start hand tracking: \(error)")
        }
    }
    
    /// Stop hand tracking
    func stopHandTracking() {
        handTrackingTask?.cancel()
        handTrackingTask = nil
        arkitSession?.stop()
        arkitSession = nil
        handTrackingProvider = nil
        isActive = false
        
        leftPinchPosition = nil
        rightPinchPosition = nil
        measuredDistance = 0.0
        
        print("🛑 Hand tracking stopped")
    }
    
    /// Monitor hand anchor updates
    private func monitorHandUpdates(provider: HandTrackingProvider) async {
        for await update in provider.anchorUpdates {
            let anchor = update.anchor
            
            guard anchor.isTracked else { 
                continue 
            }
            
            // Get thumb tip and index finger tip positions
            guard let handSkeleton = anchor.handSkeleton else {
                continue
            }
            
            let thumbTip = handSkeleton.joint(.thumbTip)
            let indexTip = handSkeleton.joint(.indexFingerTip)
            
            guard thumbTip.isTracked, indexTip.isTracked else {
                continue
            }
            
            // Get joint positions in hand anchor space
            let thumbTransform = thumbTip.anchorFromJointTransform
            let indexTransform = indexTip.anchorFromJointTransform
            
            let thumbPosLocal = SIMD3<Float>(thumbTransform.columns.3.x, 
                                            thumbTransform.columns.3.y, 
                                            thumbTransform.columns.3.z)
            let indexPosLocal = SIMD3<Float>(indexTransform.columns.3.x,
                                            indexTransform.columns.3.y,
                                            indexTransform.columns.3.z)
            
            // Transform to world space using hand anchor's origin transform
            let anchorTransform = anchor.originFromAnchorTransform
            let thumbPosWorld = transformPoint(thumbPosLocal, by: anchorTransform)
            let indexPosWorld = transformPoint(indexPosLocal, by: anchorTransform)
            
            // Calculate pinch position (midpoint between thumb and index) in world space
            let pinchPos = (thumbPosWorld + indexPosWorld) / 2.0
            
            // Detect if fingers are pinched (distance < 2cm)
            let pinchDistance = distance(thumbPosWorld, indexPosWorld)
            let isPinched = pinchDistance < 0.02
            
            // Update pinch positions for left and right hands
            switch anchor.chirality {
            case .left:
                leftPinchPosition = isPinched ? pinchPos : nil
            case .right:
                rightPinchPosition = isPinched ? pinchPos : nil
            }
            
            // Calculate distance between both pinches
            if let leftPos = leftPinchPosition, let rightPos = rightPinchPosition {
                measuredDistance = distance(leftPos, rightPos)
            } else {
                measuredDistance = 0.0
            }
        }
    }
    
    /// Create or update measurement visualization
    func updateMeasurementVisualization(in parent: Entity) {
        guard let leftPos = leftPinchPosition,
              let rightPos = rightPinchPosition else {
            // User released pinch - freeze the current ruler if we were measuring
            if wasMeasuring, let lineEntity = measurementLineEntity, let textEntity = measurementTextEntity {
                // Create a frozen copy of the current measurement
                freezeCurrentRuler(parent: parent, lineEntity: lineEntity, textEntity: textEntity)
            }
            
            // Remove active visualization
            measurementLineEntity?.removeFromParent()
            measurementTextEntity?.removeFromParent()
            measurementLineEntity = nil
            measurementTextEntity = nil
            wasMeasuring = false
            lastTextValue = ""
            return
        }
        
        wasMeasuring = true
        
        // Create entities only once if they don't exist
        if measurementLineEntity == nil {
            let lineEntity = createMeasurementLine()
            parent.addChild(lineEntity)
            measurementLineEntity = lineEntity
        }
        
        if measurementTextEntity == nil {
            let textEntity = createMeasurementText()
            parent.addChild(textEntity)
            measurementTextEntity = textEntity
        }
        
        // Update positions efficiently without recreating
        updateMeasurementLine(from: leftPos, to: rightPos)
        updateMeasurementText(at: (leftPos + rightPos) / 2, distance: measuredDistance)
    }
    
    /// Freeze the current measurement as a persistent ruler
    private func freezeCurrentRuler(parent: Entity, lineEntity: Entity, textEntity: ModelEntity) {
        // Create a container for the frozen ruler
        let frozenRuler = Entity()
        frozenRuler.name = "FrozenRuler"
        
        // Clone the line and text entities
        let lineClone = lineEntity.clone(recursive: true)
        let textClone = textEntity.clone(recursive: true)
        
        frozenRuler.addChild(lineClone)
        frozenRuler.addChild(textClone)
        
        // Add gestures for interaction
        frozenRuler.components.set(InputTargetComponent())
        frozenRuler.components.set(CollisionComponent(shapes: [.generateBox(size: [0.1, 0.1, 0.1])]))
        
        parent.addChild(frozenRuler)
        frozenRulers.append(frozenRuler)
    }
    
    /// Create a line entity for visualization
    private func createMeasurementLine() -> Entity {
        let line = Entity()
        line.name = "MeasurementLine"
        return line
    }
    
    /// Update the measurement line
    private func updateMeasurementLine(from start: SIMD3<Float>, to end: SIMD3<Float>) {
        guard let line = measurementLineEntity else { return }
        
        // Calculate line parameters
        let dist = distance(start, end)
        let midpoint = (start + end) / 2
        
        // Position the line parent at midpoint
        line.position = midpoint
        
        // Get or create line model
        var lineModel = line.children.first(where: { $0.name == "LineBox" }) as? ModelEntity
        if lineModel == nil {
            let box = MeshResource.generateBox(width: 0.005, height: 1.0, depth: 0.005)
            var material = UnlitMaterial()
            material.color = .init(tint: UIColor.yellow)
            lineModel = ModelEntity(mesh: box, materials: [material])
            lineModel?.name = "LineBox"
            if let model = lineModel {
                line.addChild(model)
            }
        }
        
        // Update scale to match distance (more efficient than recreating mesh)
        lineModel?.scale = SIMD3<Float>(1, dist, 1)
        
        // Calculate direction and rotation
        let direction = normalize(end - start)
        let defaultUp = SIMD3<Float>(0, 1, 0)
        let rotationAxis = cross(defaultUp, direction)
        let rotationAngle = acos(dot(defaultUp, direction))
        
        if length(rotationAxis) > 0.001 {
            let normalizedAxis = normalize(rotationAxis)
            lineModel?.orientation = simd_quatf(angle: rotationAngle, axis: normalizedAxis)
        }
        
        lineModel?.position = .zero
        
        // Get or create spheres
        var startSphere = line.children.first(where: { $0.name == "StartSphere" }) as? ModelEntity
        if startSphere == nil {
            let sphereMesh = MeshResource.generateSphere(radius: 0.015)
            var sphereMaterial = UnlitMaterial()
            sphereMaterial.color = .init(tint: UIColor.orange)
            startSphere = ModelEntity(mesh: sphereMesh, materials: [sphereMaterial])
            startSphere?.name = "StartSphere"
            if let sphere = startSphere {
                line.addChild(sphere)
            }
        }
        startSphere?.position = start - midpoint
        
        var endSphere = line.children.first(where: { $0.name == "EndSphere" }) as? ModelEntity
        if endSphere == nil {
            let sphereMesh = MeshResource.generateSphere(radius: 0.015)
            var sphereMaterial = UnlitMaterial()
            sphereMaterial.color = .init(tint: UIColor.orange)
            endSphere = ModelEntity(mesh: sphereMesh, materials: [sphereMaterial])
            endSphere?.name = "EndSphere"
            if let sphere = endSphere {
                line.addChild(sphere)
            }
        }
        endSphere?.position = end - midpoint
    }
    
    /// Create measurement text entity
    private func createMeasurementText() -> ModelEntity {
        // Create a container for text with background
        let container = ModelEntity()
        container.name = "MeasurementTextContainer"
        
        // Add a background plane for contrast
        let backgroundMesh = MeshResource.generatePlane(width: 0.15, depth: 0.05)
        var bgMaterial = UnlitMaterial()
        bgMaterial.color = .init(tint: UIColor.black.withAlphaComponent(0.7))
        let background = ModelEntity(mesh: backgroundMesh, materials: [bgMaterial])
        container.addChild(background)
        
        return container
    }
    
    /// Update measurement text
    private func updateMeasurementText(at position: SIMD3<Float>, distance: Float) {
        guard let textEntity = measurementTextEntity else { return }
        
        // Update text with distance in cm and mm
        let distanceCm = distance * 100
        let distanceMm = distance * 1000
        
        // Round to reduce update frequency and flickering
        let text: String
        if distanceCm >= 1.0 {
            // Round to nearest 0.5 cm for smoother updates
            let rounded = round(distanceCm * 2) / 2
            text = String(format: "%.1f cm", rounded)
        } else {
            // Round to nearest 5mm for smoother updates
            let rounded = round(distanceMm / 5) * 5
            text = String(format: "%.0f mm", rounded)
        }
        
        // Only recreate text mesh if the value changed significantly
        if text != lastTextValue {
            lastTextValue = text
            
            // Remove old text model
            textEntity.children.first(where: { $0.name == "TextModel" })?.removeFromParent()
            
            // Create text mesh - make it VERY large and simple
            let newMesh = MeshResource.generateText(
                text,
                extrusionDepth: 0.01,
                font: .systemFont(ofSize: 0.08, weight: .black), // Much larger, bolder
                containerFrame: .zero,
                alignment: .center,
                lineBreakMode: .byWordWrapping
            )
            
            var material = UnlitMaterial()
            material.color = .init(tint: UIColor.yellow) // Bright yellow like the line
            
            let textModel = ModelEntity(mesh: newMesh, materials: [material])
            textModel.name = "TextModel"
            textEntity.addChild(textModel)
            
            // Add billboard component so text always faces the user
            if textEntity.components[BillboardComponent.self] == nil {
                textEntity.components.set(BillboardComponent())
            }
        }
        
        // Always update position
        let textPos = position + SIMD3<Float>(0, 0.1, 0)
        textEntity.position = textPos
    }
    
    /// Transform a point from local space to world space using a transform matrix
    private func transformPoint(_ point: SIMD3<Float>, by matrix: simd_float4x4) -> SIMD3<Float> {
        let point4 = SIMD4<Float>(point.x, point.y, point.z, 1.0)
        let transformed = matrix * point4
        return SIMD3<Float>(transformed.x, transformed.y, transformed.z)
    }
}
