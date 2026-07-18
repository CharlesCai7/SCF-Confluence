//
//  DimensionVisualizer.swift
//  PrimitiveModeller
//
//  Visualizes dimensional information for selected primitives
//

import RealityKit
import SwiftUI

/// Creates dimensional visualization overlays for primitives
struct DimensionVisualizer {
    
    /// Create dimension lines and labels for a primitive
    static func createDimensionOverlay(for object: PMObject) -> Entity {
        let container = Entity()
        container.name = "DimensionOverlay_\(object.id)"
        
        // Get bounding box dimensions in meters
        let dimensions = getDimensions(for: object)
        
        // Create dimension lines and labels
        if dimensions.x > 0 {
            // X dimension (width)
            let xDim = createDimensionLine(
                length: dimensions.x,
                label: formatDimension(dimensions.x),
                axis: .x,
                offset: SIMD3<Float>(0, -dimensions.y/2 - 0.05, 0)
            )
            container.addChild(xDim)
        }
        
        if dimensions.y > 0 {
            // Y dimension (height)
            let yDim = createDimensionLine(
                length: dimensions.y,
                label: formatDimension(dimensions.y),
                axis: .y,
                offset: SIMD3<Float>(dimensions.x/2 + 0.05, 0, 0)
            )
            container.addChild(yDim)
        }
        
        if dimensions.z > 0 {
            // Z dimension (depth)
            let zDim = createDimensionLine(
                length: dimensions.z,
                label: formatDimension(dimensions.z),
                axis: .z,
                offset: SIMD3<Float>(0, -dimensions.y/2 - 0.05, 0)
            )
            container.addChild(zDim)
        }
        
        return container
    }
    
    /// Get dimensions of a primitive in meters
    private static func getDimensions(for object: PMObject) -> SIMD3<Float> {
        let scale = object.transform.scale
        
        switch object.kind {
        case .cube:
            let sx = (object.params["sx"] ?? 20) / 100.0 * scale.x // cm to m
            let sy = (object.params["sy"] ?? 20) / 100.0 * scale.y
            let sz = (object.params["sz"] ?? 20) / 100.0 * scale.z
            return SIMD3<Float>(sx, sy, sz)
            
        case .sphere:
            let r = (object.params["r"] ?? 10) / 100.0 * scale.x
            let diameter = r * 2
            return SIMD3<Float>(diameter, diameter, diameter)
            
        case .cylinder:
            let r = (object.params["r"] ?? 8) / 100.0 * scale.x
            let h = (object.params["h"] ?? 20) / 100.0 * scale.y
            let diameter = r * 2
            return SIMD3<Float>(diameter, h, diameter)
            
        case .cone:
            let r1 = (object.params["r1"] ?? 10) / 100.0 * scale.x
            let h = (object.params["h"] ?? 20) / 100.0 * scale.y
            let diameter = r1 * 2
            return SIMD3<Float>(diameter, h, diameter)
            
        case .torus:
            let R = (object.params["R"] ?? 12) / 100.0 * scale.x
            let r = (object.params["r"] ?? 4) / 100.0
            let outerDiameter = (R + r) * 2
            let minorDiameter = r * 2
            return SIMD3<Float>(outerDiameter, minorDiameter, outerDiameter)
            
        case .metaball:
            let r = (object.params["r"] ?? 12) / 100.0 * scale.x
            let diameter = r * 2
            return SIMD3<Float>(diameter, diameter, diameter)
            
        case .tube:
            // Calculate bounding box of control points
            if object.controlPoints.isEmpty {
                let r = (object.params["r"] ?? 5) / 100.0
                let diameter = r * 2
                return SIMD3<Float>(diameter, diameter, diameter)
            }
            
            var minP = object.controlPoints[0]
            var maxP = object.controlPoints[0]
            
            for point in object.controlPoints {
                minP = SIMD3<Float>(
                    min(minP.x, point.x),
                    min(minP.y, point.y),
                    min(minP.z, point.z)
                )
                maxP = SIMD3<Float>(
                    max(maxP.x, point.x),
                    max(maxP.y, point.y),
                    max(maxP.z, point.z)
                )
            }
            
            let size = (maxP - minP) / 100.0 // cm to m
            return size
        }
    }
    
    /// Create a dimension line with arrows and label
    private static func createDimensionLine(
        length: Float,
        label: String,
        axis: Axis,
        offset: SIMD3<Float>
    ) -> Entity {
        let container = Entity()
        container.position = offset
        
        // Main line
        let lineThickness: Float = 0.001
        let lineMesh: MeshResource
        var linePos = SIMD3<Float>.zero
        
        switch axis {
        case .x:
            lineMesh = MeshResource.generateBox(width: length, height: lineThickness, depth: lineThickness)
        case .y:
            lineMesh = MeshResource.generateBox(width: lineThickness, height: length, depth: lineThickness)
        case .z:
            lineMesh = MeshResource.generateBox(width: lineThickness, height: lineThickness, depth: length)
        }
        
        var lineMaterial = UnlitMaterial()
        lineMaterial.color = .init(tint: UIColor.systemGreen.withAlphaComponent(0.8))
        
        let line = ModelEntity(mesh: lineMesh, materials: [lineMaterial])
        line.position = linePos
        container.addChild(line)
        
        // Arrow caps
        let arrowSize: Float = 0.01
        let arrowMesh = MeshResource.generateCone(height: arrowSize, radius: arrowSize/2)
        
        var arrowMaterial = UnlitMaterial()
        arrowMaterial.color = .init(tint: .systemGreen)
        
        // Start arrow
        let startArrow = ModelEntity(mesh: arrowMesh, materials: [arrowMaterial])
        switch axis {
        case .x:
            startArrow.position = [-length/2, 0, 0]
            startArrow.orientation = simd_quatf(angle: .pi/2, axis: [0, 0, 1])
        case .y:
            startArrow.position = [0, -length/2, 0]
            startArrow.orientation = simd_quatf(angle: .pi, axis: [1, 0, 0])
        case .z:
            startArrow.position = [0, 0, -length/2]
            startArrow.orientation = simd_quatf(angle: -.pi/2, axis: [1, 0, 0])
        }
        container.addChild(startArrow)
        
        // End arrow
        let endArrow = ModelEntity(mesh: arrowMesh, materials: [arrowMaterial])
        switch axis {
        case .x:
            endArrow.position = [length/2, 0, 0]
            endArrow.orientation = simd_quatf(angle: -.pi/2, axis: [0, 0, 1])
        case .y:
            endArrow.position = [0, length/2, 0]
        case .z:
            endArrow.position = [0, 0, length/2]
            endArrow.orientation = simd_quatf(angle: .pi/2, axis: [1, 0, 0])
        }
        container.addChild(endArrow)
        
        // Label
        if let textEntity = createDimensionLabel(text: label) {
            switch axis {
            case .x:
                textEntity.position = [0, -0.02, 0]
            case .y:
                textEntity.position = [0.02, 0, 0]
            case .z:
                textEntity.position = [0, -0.02, 0]
            }
            container.addChild(textEntity)
        }
        
        return container
    }
    
    /// Create a text label for dimensions
    private static func createDimensionLabel(text: String) -> ModelEntity? {
        let mesh = MeshResource.generateText(
            text,
            extrusionDepth: 0.0005,
            font: .systemFont(ofSize: 0.02, weight: .medium),
            containerFrame: .zero,
            alignment: .center,
            lineBreakMode: .byWordWrapping
        )
        
        var material = UnlitMaterial()
        material.color = .init(tint: .white)
        
        let textEntity = ModelEntity(mesh: mesh, materials: [material])
        textEntity.scale = [1, 1, 1]
        return textEntity
    }
    
    /// Format dimension as string with appropriate unit
    private static func formatDimension(_ meters: Float) -> String {
        let cm = meters * 100
        let mm = meters * 1000
        
        if cm >= 10 {
            return String(format: "%.1f cm", cm)
        } else if cm >= 1 {
            return String(format: "%.2f cm", cm)
        } else {
            return String(format: "%.0f mm", mm)
        }
    }
    
    enum Axis {
        case x, y, z
    }
}
