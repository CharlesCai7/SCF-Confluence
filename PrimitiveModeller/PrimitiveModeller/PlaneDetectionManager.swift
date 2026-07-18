//
//  PlaneDetectionManager.swift
//  PrimitiveModeller
//
//  Manages ARKit plane detection and grid visualization for detected surfaces
//

import ARKit
import RealityKit
import SwiftUI

/// Manages plane detection using ARKit and creates measurement grids on detected surfaces
@MainActor
class PlaneDetectionManager: ObservableObject {
    @Published var isRunning = false
    @Published var detectedPlanes: [UUID: DetectedPlane] = [:]
    
    private var arkitSession: ARKitSession?
    private var planeDetectionProvider: PlaneDetectionProvider?
    private var planeDetectionTask: Task<Void, Never>?
    
    struct DetectedPlane {
        let id: UUID
        var anchor: PlaneAnchor
        var gridEntity: Entity?
        var isVisible: Bool = true
    }
    
    /// Start plane detection for horizontal surfaces (tables, floors)
    func startPlaneDetection() async {
        guard !isRunning else { return }
        
        // Create session first
        let session = ARKitSession()
        
        // Request ARKit authorization
        let authStatus = await session.requestAuthorization(for: [.worldSensing])
        
        guard authStatus[.worldSensing] == .allowed else {
            print("World sensing authorization denied")
            return
        }
        
        // Create plane detection provider
        let planeProvider = PlaneDetectionProvider(alignments: [.horizontal])
        
        self.arkitSession = session
        self.planeDetectionProvider = planeProvider
        
        do {
            try await session.run([planeProvider])
            isRunning = true
            
            // Start monitoring plane updates
            planeDetectionTask = Task {
                await monitorPlaneUpdates(provider: planeProvider)
            }
            
            print("✅ Plane detection started")
        } catch {
            print("❌ Failed to start plane detection: \(error)")
        }
    }
    
    /// Stop plane detection
    func stopPlaneDetection() {
        planeDetectionTask?.cancel()
        planeDetectionTask = nil
        arkitSession?.stop()
        arkitSession = nil
        planeDetectionProvider = nil
        isRunning = false
        
        print("🛑 Plane detection stopped")
    }
    
    /// Monitor plane anchor updates
    private func monitorPlaneUpdates(provider: PlaneDetectionProvider) async {
        for await update in provider.anchorUpdates {
            switch update.event {
            case .added:
                await handlePlaneAdded(update.anchor)
            case .updated:
                await handlePlaneUpdated(update.anchor)
            case .removed:
                await handlePlaneRemoved(update.anchor)
            }
        }
    }
    
    private func handlePlaneAdded(_ anchor: PlaneAnchor) async {
        print("🟢 Plane added: \(anchor.id) - alignment: \(anchor.alignment)")
        
        let plane = DetectedPlane(
            id: anchor.id,
            anchor: anchor,
            gridEntity: nil,
            isVisible: true
        )
        
        detectedPlanes[anchor.id] = plane
    }
    
    private func handlePlaneUpdated(_ anchor: PlaneAnchor) async {
        guard var plane = detectedPlanes[anchor.id] else { return }
        
        plane.anchor = anchor
        detectedPlanes[anchor.id] = plane
    }
    
    private func handlePlaneRemoved(_ anchor: PlaneAnchor) async {
        print("🔴 Plane removed: \(anchor.id)")
        
        if let plane = detectedPlanes[anchor.id] {
            plane.gridEntity?.removeFromParent()
        }
        
        detectedPlanes.removeValue(forKey: anchor.id)
    }
    
    /// Create or update grid entity for a detected plane
    func createOrUpdateGrid(for planeID: UUID, in rootEntity: Entity, isLocked: Bool) -> Entity? {
        guard let plane = detectedPlanes[planeID] else { return nil }
        
        let anchor = plane.anchor
        
        // Create grid if it doesn't exist
        if plane.gridEntity == nil {
            let gridEntity = createMeasurementGrid(for: anchor)
            
            // Make grid interactive - always add collision for gestures
            gridEntity.components.set(InputTargetComponent())
            
            // Add a collision shape for the entire grid plane
            let collisionShape = ShapeResource.generateBox(width: 2.0, height: 0.01, depth: 2.0)
            gridEntity.components.set(CollisionComponent(shapes: [collisionShape]))
            
            detectedPlanes[planeID]?.gridEntity = gridEntity
            rootEntity.addChild(gridEntity)
            return gridEntity
        } else if let gridEntity = plane.gridEntity {
            // Grid gestures work regardless of lock state
            // Lock only prevents automatic position updates from plane detection
            
            // Ensure collision components are present for gestures
            if !gridEntity.components.has(InputTargetComponent.self) {
                gridEntity.components.set(InputTargetComponent())
            }
            if !gridEntity.components.has(CollisionComponent.self) {
                let collisionShape = ShapeResource.generateBox(width: 2.0, height: 0.01, depth: 2.0)
                gridEntity.components.set(CollisionComponent(shapes: [collisionShape]))
            }
            
            // Only update position if locked (follow plane detection)
            if isLocked {
                updateMeasurementGrid(gridEntity, for: anchor)
            }
            return gridEntity
        }
        
        return nil
    }
    
    /// Create a measurement grid entity with scale markings
    private func createMeasurementGrid(for anchor: PlaneAnchor) -> Entity {
        let gridContainer = Entity()
        gridContainer.name = "PlaneGrid_\(anchor.id)"
        
        // Position the grid at the plane's location, but without the plane's rotation
        // Extract just the position from the anchor transform
        let anchorTransform = Transform(matrix: anchor.originFromAnchorTransform)
        gridContainer.position = anchorTransform.translation
        
        // Keep grid flat (no rotation from plane detection)
        // User can rotate it manually if needed
        
        // Create grid mesh
        let gridEntity = createGridMesh(width: 2.0, height: 2.0, divisions: 20)
        gridContainer.addChild(gridEntity)
        
        return gridContainer
    }
    
    /// Create a grid mesh with measurement markings
    private func createGridMesh(width: Float, height: Float, divisions: Int) -> ModelEntity {
        // Create a thin box to represent the grid plane - fully transparent base
        let mesh = MeshResource.generatePlane(width: width, depth: height)
        
        // Create a fully transparent material for the base plane
        var material = UnlitMaterial()
        material.color = .init(tint: UIColor.clear)
        
        let gridEntity = ModelEntity(mesh: mesh, materials: [material])
        gridEntity.name = "GridMesh"
        
        // Add grid lines as separate entities
        addGridLines(to: gridEntity, width: width, height: height, divisions: divisions)
        
        // Add measurement labels
        addMeasurementLabels(to: gridEntity, width: width, height: height, divisions: divisions)
        
        return gridEntity
    }
    
    /// Add grid lines to show measurements
    private func addGridLines(to parent: Entity, width: Float, height: Float, divisions: Int) {
        let step = width / Float(divisions)
        let lineThickness: Float = 0.002
        
        // Create material for grid lines - white with slight transparency
        var lineMaterial = UnlitMaterial()
        lineMaterial.color = .init(tint: UIColor.white.withAlphaComponent(0.8))
        
        // Vertical lines (parallel to Z axis)
        for i in 0...divisions {
            let x = -width / 2 + Float(i) * step
            let lineMesh = MeshResource.generateBox(
                width: lineThickness,
                height: lineThickness,
                depth: height
            )
            let lineEntity = ModelEntity(mesh: lineMesh, materials: [lineMaterial])
            lineEntity.position = [x, 0.001, 0] // Slightly above the plane
            
            // Make every 10cm line thicker
            if i % 2 == 0 {
                lineEntity.scale = [2, 2, 1]
            }
            
            parent.addChild(lineEntity)
        }
        
        // Horizontal lines (parallel to X axis)
        for i in 0...divisions {
            let z = -height / 2 + Float(i) * step
            let lineMesh = MeshResource.generateBox(
                width: width,
                height: lineThickness,
                depth: lineThickness
            )
            let lineEntity = ModelEntity(mesh: lineMesh, materials: [lineMaterial])
            lineEntity.position = [0, 0.001, z] // Slightly above the plane
            
            // Make every 10cm line thicker
            if i % 2 == 0 {
                lineEntity.scale = [1, 2, 2]
            }
            
            parent.addChild(lineEntity)
        }
    }
    
    /// Add measurement labels to the grid
    private func addMeasurementLabels(to parent: Entity, width: Float, height: Float, divisions: Int) {
        let step = width / Float(divisions)
        
        // Add labels every 20cm (every 2 divisions, since each division is 10cm)
        for i in stride(from: 0, through: divisions, by: 2) {
            let distanceCm = Float(i) * (step * 100) // Convert meters to cm
            
            // Skip the zero label at center
            if i == divisions / 2 {
                continue
            }
            
            // X-axis labels (along the width)
            let xPos = -width / 2 + Float(i) * step
            if let xLabel = createTextEntity(text: "\(Int(distanceCm))cm") {
                xLabel.position = [xPos, 0.002, -height / 2 - 0.05] // Below the grid
                xLabel.orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0]) // Lay flat
                parent.addChild(xLabel)
            }
            
            // Z-axis labels (along the depth)
            let zPos = -height / 2 + Float(i) * step
            if let zLabel = createTextEntity(text: "\(Int(distanceCm))cm") {
                zLabel.position = [-width / 2 - 0.05, 0.002, zPos] // Left of the grid
                zLabel.orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0]) * 
                                     simd_quatf(angle: .pi / 2, axis: [0, 1, 0]) // Rotate and lay flat
                parent.addChild(zLabel)
            }
        }
    }
    
    /// Create a text entity for measurements
    private func createTextEntity(text: String) -> ModelEntity? {
        let mesh = MeshResource.generateText(
            text,
            extrusionDepth: 0.001,
            font: .systemFont(ofSize: 0.03),
            containerFrame: .zero,
            alignment: .center,
            lineBreakMode: .byWordWrapping
        )
        
        var material = UnlitMaterial()
        material.color = .init(tint: .white)
        
        let textEntity = ModelEntity(mesh: mesh, materials: [material])
        return textEntity
    }
    
    /// Update grid for plane size changes
    private func updateMeasurementGrid(_ gridEntity: Entity, for anchor: PlaneAnchor) {
        // Update transform to match plane position/orientation
        gridEntity.transform = Transform(matrix: anchor.originFromAnchorTransform)
        
        // Note: In a production app, you might want to dynamically resize the grid
        // based on the plane's extent. For now, we use a fixed size.
    }
    
    /// Toggle visibility of all grids
    func setGridVisibility(_ visible: Bool) {
        for (id, var plane) in detectedPlanes {
            plane.isVisible = visible
            plane.gridEntity?.isEnabled = visible
            detectedPlanes[id] = plane
        }
    }
    
    /// Get all grid entities for rendering
    func getAllGridEntities() -> [Entity] {
        return detectedPlanes.values.compactMap { $0.gridEntity }
    }
}
