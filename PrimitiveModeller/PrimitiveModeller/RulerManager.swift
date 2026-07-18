//
//  RulerManager.swift
//  PrimitiveModeller
//
//  Manages floating measurement rulers in 3D space
//

import RealityKit
import SwiftUI

/// Manages measurement rulers that float in 3D space
@MainActor
class RulerManager: ObservableObject {
    @Published var rulers: [MeasurementRuler] = []
    @Published var selectedRulerID: UUID?
    
    struct MeasurementRuler: Identifiable {
        let id = UUID()
        var entity: Entity?
        var position: SIMD3<Float> = .zero
        var orientation: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0])
        var length: Float = 1.0 // meters
        var isLocked: Bool = false
    }
    
    /// Create a new ruler at the specified position
    func createRuler(at position: SIMD3<Float>, in parent: Entity) -> UUID {
        var ruler = MeasurementRuler()
        ruler.position = position
        
        let entity = createRulerEntity(length: ruler.length)
        entity.name = "Ruler_\(ruler.id)"
        entity.position = position
        
        // Make interactive
        entity.components.set(InputTargetComponent())
        let collisionShape = ShapeResource.generateBox(width: ruler.length, height: 0.02, depth: 0.1)
        entity.components.set(CollisionComponent(shapes: [collisionShape]))
        
        parent.addChild(entity)
        ruler.entity = entity
        
        rulers.append(ruler)
        return ruler.id
    }
    
    /// Create a ruler entity with measurement markings
    private func createRulerEntity(length: Float) -> Entity {
        let container = Entity()
        
        // Base ruler body - semi-transparent white
        let bodyMesh = MeshResource.generateBox(width: length, height: 0.01, depth: 0.05)
        var bodyMaterial = UnlitMaterial()
        bodyMaterial.color = .init(tint: UIColor.white.withAlphaComponent(0.9))
        let body = ModelEntity(mesh: bodyMesh, materials: [bodyMaterial])
        container.addChild(body)
        
        // Add measurement markings
        let divisions = Int(length * 10) // Every 10cm
        let step = length / Float(divisions)
        
        for i in 0...divisions {
            let x = -length / 2 + Float(i) * step
            let distanceCm = Float(i) * 10
            
            // Tick marks
            let tickHeight: Float = (i % 5 == 0) ? 0.03 : 0.015 // Larger every 50cm
            let tickMesh = MeshResource.generateBox(width: 0.002, height: tickHeight, depth: 0.001)
            var tickMaterial = UnlitMaterial()
            tickMaterial.color = .init(tint: .black)
            let tick = ModelEntity(mesh: tickMesh, materials: [tickMaterial])
            tick.position = [x, 0.006, 0]
            container.addChild(tick)
            
            // Labels every 10cm
            if i % 1 == 0 {
                if let label = createLabelEntity(text: "\(Int(distanceCm))") {
                    label.position = [x, 0.02, 0]
                    label.scale = [0.3, 0.3, 0.3]
                    container.addChild(label)
                }
            }
        }
        
        return container
    }
    
    /// Create a text label for measurements
    private func createLabelEntity(text: String) -> ModelEntity? {
        let mesh = MeshResource.generateText(
            text,
            extrusionDepth: 0.001,
            font: .systemFont(ofSize: 0.04),
            containerFrame: .zero,
            alignment: .center,
            lineBreakMode: .byWordWrapping
        )
        
        var material = UnlitMaterial()
        material.color = .init(tint: .black)
        
        let textEntity = ModelEntity(mesh: mesh, materials: [material])
        // Rotate to face up
        textEntity.orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
        return textEntity
    }
    
    /// Update ruler position
    func updateRulerPosition(_ id: UUID, position: SIMD3<Float>) {
        guard let index = rulers.firstIndex(where: { $0.id == id }) else { return }
        rulers[index].position = position
        rulers[index].entity?.position = position
    }
    
    /// Update ruler orientation
    func updateRulerOrientation(_ id: UUID, orientation: simd_quatf) {
        guard let index = rulers.firstIndex(where: { $0.id == id }) else { return }
        rulers[index].orientation = orientation
        rulers[index].entity?.orientation = orientation
    }
    
    /// Toggle ruler lock
    func toggleLock(_ id: UUID) {
        guard let index = rulers.firstIndex(where: { $0.id == id }) else { return }
        rulers[index].isLocked.toggle()
    }
    
    /// Remove a ruler
    func removeRuler(_ id: UUID) {
        guard let index = rulers.firstIndex(where: { $0.id == id }) else { return }
        rulers[index].entity?.removeFromParent()
        rulers.remove(at: index)
    }
    
    /// Remove all rulers
    func removeAllRulers() {
        rulers.forEach { $0.entity?.removeFromParent() }
        rulers.removeAll()
    }
    
    /// Get ruler by ID
    func getRuler(_ id: UUID) -> MeasurementRuler? {
        rulers.first(where: { $0.id == id })
    }
}
