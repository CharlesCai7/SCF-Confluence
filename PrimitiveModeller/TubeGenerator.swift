//
//  TubeGenerator.swift
//  PrimitiveModeller
//
//  Generates watertight tube meshes along spline curves
//

import Foundation
import RealityKit
import simd

struct TubeGenerator {
    
    /// Generate a smooth cubic B-spline approximating control points
    /// B-spline: curve does NOT pass through control points (they form a control cage)
    /// - Parameters:
    ///   - controlPoints: Control points defining the spline
    ///   - segmentsPerSpan: Number of segments between each pair of control points
    ///   - closed: If true, creates a closed loop (smooth connection from end to start)
    static func generateSpline(controlPoints: [SIMD3<Float>], segmentsPerSpan: Int = 10, closed: Bool = false) -> [SIMD3<Float>] {
        guard controlPoints.count >= 2 else { return controlPoints }
        
        // For fewer than 4 points, fall back to linear interpolation
        if controlPoints.count < 4 {
            var result: [SIMD3<Float>] = []
            let pointCount = closed ? controlPoints.count : controlPoints.count - 1
            for i in 0..<pointCount {
                let nextIndex = (i + 1) % controlPoints.count
                for j in 0...segmentsPerSpan {
                    let t = Float(j) / Float(segmentsPerSpan)
                    let point = mix(controlPoints[i], controlPoints[nextIndex], t: t)
                    result.append(point)
                }
            }
            return result
        }
        
        var splinePoints: [SIMD3<Float>] = []
        
        if closed {
            // Closed B-spline: wrap around for smooth loop
            // Use modulo indexing to wrap the control points
            let n = controlPoints.count
            
            for i in 0..<n {
                let p0 = controlPoints[(i - 1 + n) % n]
                let p1 = controlPoints[i]
                let p2 = controlPoints[(i + 1) % n]
                let p3 = controlPoints[(i + 2) % n]
                
                for j in 0...segmentsPerSpan {
                    let t = Float(j) / Float(segmentsPerSpan)
                    let point = cubicBSpline(p0: p0, p1: p1, p2: p2, p3: p3, t: t)
                    splinePoints.append(point)
                }
            }
        } else {
            // Open B-spline: add phantom control points at start/end
            var extendedPoints = controlPoints
            extendedPoints.insert(controlPoints[0], at: 0)
            extendedPoints.append(controlPoints[controlPoints.count - 1])
            
            // Generate spline segments using De Boor-Cox formula (cubic)
            for i in 0..<(extendedPoints.count - 3) {
                let p0 = extendedPoints[i]
                let p1 = extendedPoints[i + 1]
                let p2 = extendedPoints[i + 2]
                let p3 = extendedPoints[i + 3]
                
                for j in 0...segmentsPerSpan {
                    let t = Float(j) / Float(segmentsPerSpan)
                    let point = cubicBSpline(p0: p0, p1: p1, p2: p2, p3: p3, t: t)
                    splinePoints.append(point)
                }
            }
        }
        
        return splinePoints
    }
    
    /// Cubic B-spline basis function
    /// The curve approximates but does NOT pass through control points
    private static func cubicBSpline(p0: SIMD3<Float>, p1: SIMD3<Float>, p2: SIMD3<Float>, p3: SIMD3<Float>, t: Float) -> SIMD3<Float> {
        let t2 = t * t
        let t3 = t2 * t
        
        // B-spline basis matrix (1/6 factor)
        let b0 = (1 - t) * (1 - t) * (1 - t) / 6.0
        let b1 = (3 * t3 - 6 * t2 + 4) / 6.0
        let b2 = (-3 * t3 + 3 * t2 + 3 * t + 1) / 6.0
        let b3 = t3 / 6.0
        
        return p0 * b0 + p1 * b1 + p2 * b2 + p3 * b3
    }
    
    /// Generate simple line visualization (lightweight, fast)
    static func generateLineVisualization(controlPoints: [SIMD3<Float>], thickness: Float = 0.003, closed: Bool = false) -> Entity? {
        guard controlPoints.count >= 2 else { return nil }

        let container = Entity()
        container.name = "LineVisualization"

        // Generate spline points
        let splinePoints = generateSpline(controlPoints: controlPoints, segmentsPerSpan: 6, closed: closed)

        // Connect points with thin cylinders
        for i in 0..<(splinePoints.count - 1) {
            let start = splinePoints[i] / 100.0  // cm to m
            let end = splinePoints[i + 1] / 100.0

            let distance = simd_distance(start, end)
            guard distance > 0.0001 else { continue }

            let midpoint = (start + end) / 2

            let cylinder = ModelEntity(
                mesh: .generateCylinder(height: distance, radius: thickness),
                materials: [SimpleMaterial(color: .systemBlue, isMetallic: false)]
            )

            // Orient cylinder along line
            let direction = normalize(end - start)
            let up = SIMD3<Float>(0, 1, 0)
            if abs(dot(direction, up)) < 0.999 {
                let axis = normalize(cross(up, direction))
                let angle = acos(dot(up, direction))
                cylinder.orientation = simd_quatf(angle: angle, axis: axis)
            } else if dot(direction, up) < 0 {
                // Pointing down - flip 180 degrees
                cylinder.orientation = simd_quatf(angle: .pi, axis: SIMD3<Float>(1, 0, 0))
            }

            cylinder.position = midpoint
            container.addChild(cylinder)
        }

        return container
    }

    /// Generate watertight tube mesh along spline (DEPRECATED - use generateLineVisualization for better performance)
    /// - Parameters:
    ///   - controlPoints: Control points defining the spline (in cm)
    ///   - radius: Tube radius (in cm)
    ///   - radialSegments: Number of segments around the tube
    ///   - centerOffset: Optional offset to subtract from all vertices (for centering mesh at local origin)
    ///   - closed: If true, creates a closed loop tube
    /// - Returns: Tube mesh resource (in meters)
    static func generateTubeMesh(controlPoints: [SIMD3<Float>], radius: Float, radialSegments: Int = 12, centerOffset: SIMD3<Float> = .zero, closed: Bool = false) -> MeshResource? {
        guard controlPoints.count >= 2 else { return nil }
        
        // Generate smooth spline with reduced density for performance
        let splinePoints = generateSpline(controlPoints: controlPoints, segmentsPerSpan: 4, closed: closed)
        
        var meshDescriptor = MeshDescriptor()
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        
        // Generate tube body using Parallel Transport Frame to prevent twisting
        var previousRight = SIMD3<Float>.zero
        var previousUp = SIMD3<Float>.zero
        
        for (i, point) in splinePoints.enumerated() {
            // Calculate tangent (direction along curve)
            let tangent: SIMD3<Float>
            if i == 0 {
                tangent = normalize(splinePoints[1] - point)
            } else if i == splinePoints.count - 1 {
                tangent = normalize(point - splinePoints[i - 1])
            } else {
                tangent = normalize(splinePoints[i + 1] - splinePoints[i - 1])
            }
            
            // Create perpendicular frame using Parallel Transport
            let right: SIMD3<Float>
            let actualUp: SIMD3<Float>
            
            if i == 0 {
                // Initialize first frame
                let up = abs(tangent.y) < 0.99 ? SIMD3<Float>(0, 1, 0) : SIMD3<Float>(1, 0, 0)
                right = normalize(cross(tangent, up))
                actualUp = normalize(cross(right, tangent))
            } else {
                // Parallel transport: rotate previous frame to align with new tangent
                let prevTangent: SIMD3<Float>
                if i == 1 {
                    prevTangent = normalize(splinePoints[1] - splinePoints[0])
                } else {
                    prevTangent = normalize(splinePoints[i] - splinePoints[i - 2])
                }
                
                // Rotate previous frame using minimal rotation
                let rotationAxis = cross(prevTangent, tangent)
                let rotationAxisLength = length(rotationAxis)
                
                if rotationAxisLength > 0.0001 {
                    // There is a rotation between frames
                    let normalizedAxis = rotationAxis / rotationAxisLength
                    let angle = acos(max(-1.0, min(1.0, dot(prevTangent, tangent))))
                    let rotation = simd_quatf(angle: angle, axis: normalizedAxis)
                    
                    right = normalize(rotation.act(previousRight))
                    actualUp = normalize(rotation.act(previousUp))
                } else {
                    // Tangents are parallel, keep previous frame
                    right = previousRight
                    actualUp = previousUp
                }
            }
            
            // Store frame for next iteration
            previousRight = right
            previousUp = actualUp
            
            // Generate ring of vertices
            for j in 0..<radialSegments {
                let angle = Float(j) * 2.0 * .pi / Float(radialSegments)
                let offset = (right * cos(angle) + actualUp * sin(angle)) * radius
                // Apply center offset before converting to meters
                let vertexPos = (point - centerOffset) / 100.0 + offset / 100.0
                positions.append(vertexPos)
                normals.append(normalize(offset))
            }
        }
        
        // Generate indices for tube body
        for i in 0..<(splinePoints.count - 1) {
            for j in 0..<radialSegments {
                let current = UInt32(i * radialSegments + j)
                let next = UInt32(i * radialSegments + (j + 1) % radialSegments)
                let currentNext = UInt32((i + 1) * radialSegments + j)
                let nextNext = UInt32((i + 1) * radialSegments + (j + 1) % radialSegments)
                
                // Two triangles per quad
                indices.append(contentsOf: [current, currentNext, next])
                indices.append(contentsOf: [next, currentNext, nextNext])
            }
        }
        
        // Add end caps for watertight mesh
        let startCapCenter = UInt32(positions.count)
        positions.append((splinePoints[0] - centerOffset) / 100.0)
        normals.append(normalize(splinePoints[0] - splinePoints[1]))
        
        for j in 0..<radialSegments {
            let current = UInt32(j)
            let next = UInt32((j + 1) % radialSegments)
            indices.append(contentsOf: [startCapCenter, next, current])
        }
        
        let endCapCenter = UInt32(positions.count)
        let lastIdx = splinePoints.count - 1
        positions.append((splinePoints[lastIdx] - centerOffset) / 100.0)
        normals.append(normalize(splinePoints[lastIdx] - splinePoints[lastIdx - 1]))
        
        for j in 0..<radialSegments {
            let current = UInt32(lastIdx * radialSegments + j)
            let next = UInt32(lastIdx * radialSegments + (j + 1) % radialSegments)
            indices.append(contentsOf: [endCapCenter, current, next])
        }
        
        // Validate mesh data
        guard !positions.isEmpty, !indices.isEmpty else {
            return nil
        }
        
        // Create mesh descriptor
        meshDescriptor.positions = MeshBuffer(positions)
        meshDescriptor.normals = MeshBuffer(normals)
        meshDescriptor.primitives = .triangles(indices)
        
        return try? MeshResource.generate(from: [meshDescriptor])
    }
}
