//
//  ModifierGizmo.swift
//  PrimitiveModeller
//
//  Visual controls for intuitive modifier adjustment in immersive space
//

import RealityKit
import SwiftUI

/// Creates visual gizmos for modifier parameters
struct ModifierGizmo {
    
    /// Create a visual guide for a linear array modifier
    static func createLinearArrayGizmo(spacing: SIMD3<Float>, count: Int) -> Entity {
        let container = Entity()
        container.name = "LinearArrayGizmo"
        
        // Create arrow showing direction and spacing
        let arrowLength = length(spacing)
        let direction = normalize(spacing)
        
        // Arrow line
        let lineMesh = MeshResource.generateBox(width: 0.01, height: arrowLength / 100.0, depth: 0.01)
        var lineMaterial = UnlitMaterial()
        lineMaterial.color = .init(tint: .cyan.withAlphaComponent(0.6))
        let line = ModelEntity(mesh: lineMesh, materials: [lineMaterial])
        
        // Orient line along spacing direction
        let angle = acos(dot(SIMD3<Float>(0, 1, 0), direction))
        let axis = cross(SIMD3<Float>(0, 1, 0), direction)
        if length(axis) > 0.001 {
            line.orientation = simd_quatf(angle: angle, axis: normalize(axis))
        }
        line.position = spacing / 200.0 // Halfway point
        
        container.addChild(line)
        
        // Arrow tip
        let tipMesh = MeshResource.generateCone(height: 0.03, radius: 0.015)
        var tipMaterial = UnlitMaterial()
        tipMaterial.color = .init(tint: .cyan)
        let tip = ModelEntity(mesh: tipMesh, materials: [tipMaterial])
        tip.position = spacing / 100.0
        tip.orientation = line.orientation
        
        container.addChild(tip)
        
        // Count indicators (small spheres)
        for i in 0..<min(count, 10) { // Limit visual count
            let sphereMesh = MeshResource.generateSphere(radius: 0.008)
            var sphereMaterial = UnlitMaterial()
            sphereMaterial.color = .init(tint: .cyan.withAlphaComponent(0.4))
            let sphere = ModelEntity(mesh: sphereMesh, materials: [sphereMaterial])
            sphere.position = spacing / 100.0 * Float(i)
            container.addChild(sphere)
        }
        
        return container
    }
    
    /// Create a visual guide for a circular array modifier
    static func createCircularArrayGizmo(radius: Float, count: Int, axis: SIMD3<Float>) -> Entity {
        let container = Entity()
        container.name = "CircularArrayGizmo"
        
        let angleStep = (2.0 * Float.pi) / Float(count)
        
        // Create circle outline
        let segments = 32
        for i in 0..<segments {
            let angle1 = Float(i) * (2.0 * Float.pi) / Float(segments)
            let angle2 = Float(i + 1) * (2.0 * Float.pi) / Float(segments)
            
            let p1 = SIMD3<Float>(cos(angle1) * radius / 100.0, 0, sin(angle1) * radius / 100.0)
            let p2 = SIMD3<Float>(cos(angle2) * radius / 100.0, 0, sin(angle2) * radius / 100.0)
            
            let segmentLength = distance(p1, p2)
            let midpoint = (p1 + p2) / 2
            
            let lineMesh = MeshResource.generateBox(width: 0.005, height: segmentLength, depth: 0.005)
            var lineMaterial = UnlitMaterial()
            lineMaterial.color = .init(tint: .orange.withAlphaComponent(0.5))
            let line = ModelEntity(mesh: lineMesh, materials: [lineMaterial])
            line.position = midpoint
            
            // Orient line segment
            let dir = normalize(p2 - p1)
            let angle = acos(dot(SIMD3<Float>(0, 1, 0), dir))
            let rotAxis = cross(SIMD3<Float>(0, 1, 0), dir)
            if length(rotAxis) > 0.001 {
                line.orientation = simd_quatf(angle: angle, axis: normalize(rotAxis))
            }
            
            container.addChild(line)
        }
        
        // Position indicators
        for i in 0..<count {
            let angle = angleStep * Float(i)
            let pos = SIMD3<Float>(cos(angle) * radius / 100.0, 0, sin(angle) * radius / 100.0)
            
            let sphereMesh = MeshResource.generateSphere(radius: 0.012)
            var sphereMaterial = UnlitMaterial()
            sphereMaterial.color = .init(tint: .orange)
            let sphere = ModelEntity(mesh: sphereMesh, materials: [sphereMaterial])
            sphere.position = pos
            container.addChild(sphere)
        }
        
        return container
    }
    
    /// Create a visual guide for a grid array modifier
    static func createGridArrayGizmo(gridSize: SIMD3<Int>, spacing: SIMD3<Float>) -> Entity {
        let container = Entity()
        container.name = "GridArrayGizmo"
        
        // Show grid outline with lines
        let xSize = Float(gridSize.x - 1) * spacing.x / 100.0
        let ySize = Float(gridSize.y - 1) * spacing.y / 100.0
        let zSize = Float(gridSize.z - 1) * spacing.z / 100.0
        
        // Only show a subset if grid is large
        let maxShow = 5
        let xCount = min(gridSize.x, maxShow)
        let yCount = min(gridSize.y, maxShow)
        let zCount = min(gridSize.z, maxShow)
        
        // Create grid points
        for x in 0..<xCount {
            for y in 0..<yCount {
                for z in 0..<zCount {
                    let pos = SIMD3<Float>(
                        Float(x) * spacing.x / 100.0,
                        Float(y) * spacing.y / 100.0,
                        Float(z) * spacing.z / 100.0
                    )
                    
                    let sphereMesh = MeshResource.generateSphere(radius: 0.008)
                    var sphereMaterial = UnlitMaterial()
                    sphereMaterial.color = .init(tint: .green.withAlphaComponent(0.5))
                    let sphere = ModelEntity(mesh: sphereMesh, materials: [sphereMaterial])
                    sphere.position = pos
                    container.addChild(sphere)
                }
            }
        }
        
        return container
    }
    
    /// Update or create gizmos for an object's modifiers
    static func updateGizmosForObject(_ object: PMObject, in parent: Entity) {
        // Remove old gizmos
        parent.children.filter { $0.name.hasSuffix("Gizmo") }.forEach { $0.removeFromParent() }
        
        guard !object.modifiers.isEmpty else { return }
        
        // Create gizmos for each modifier
        for (index, modifier) in object.modifiers.enumerated() {
            let gizmo: Entity?
            
            switch modifier {
            case .array(let arrayMod):
                switch arrayMod.type {
                case .linearArray:
                    gizmo = createLinearArrayGizmo(spacing: arrayMod.spacing, count: arrayMod.count)
                case .circularArray:
                    gizmo = createCircularArrayGizmo(radius: arrayMod.radius, count: arrayMod.count, axis: arrayMod.axis)
                case .gridArray:
                    gizmo = createGridArrayGizmo(gridSize: arrayMod.gridSize, spacing: arrayMod.spacing)
                default:
                    gizmo = nil
                }
                
            case .deform(_):
                // Deform gizmos could show bend curves, twist indicators, etc.
                gizmo = nil
            }
            
            if let gizmo = gizmo {
                // Position gizmo at object's transform
                gizmo.position = object.transform.position / 100.0
                parent.addChild(gizmo)
            }
        }
    }
}
