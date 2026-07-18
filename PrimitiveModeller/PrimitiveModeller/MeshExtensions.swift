//
//  MeshExtensions.swift
//  PrimitiveModeller
//
//  Unit convention: 1 app unit = 1 cm  →  RealityKit uses meters
//  We convert cm → m at mesh construction time.
//  Created by Interactive 3D Design on 2/10/25.
//

import Foundation
import RealityKit
import simd

// cm → m helper
@inline(__always)
private func m(_ cm: Float) -> Float { cm / 100.0 }

// MARK: - Mesh Cache for Performance
private class MeshCache {
    static let shared = MeshCache()
    private var cache: [String: MeshResource] = [:]
    private let queue = DispatchQueue(label: "com.primitivemodeller.meshcache")
    
    func mesh(for key: String, generator: () -> MeshResource) -> MeshResource {
        queue.sync {
            if let cached = cache[key] {
                return cached
            }
            let mesh = generator()
            cache[key] = mesh
            return mesh
        }
    }
    
    func clear() {
        queue.sync {
            cache.removeAll()
        }
    }
}

extension ModelEntity {
    /// Builds a ModelEntity for a PMObject, converting all size params from cm → m.
    static func primitiveEntity(for o: PMObject) -> ModelEntity {
        // Determine material based on whether it's a finalized tube with custom appearance
        let defaultMaterial: SimpleMaterial
        
        if o.kind == .tube && o.isFinalized && o.appearance.color != nil {
            // Use custom appearance for finalized tubes
            let customColor = o.appearance.uiColor(fallback: .systemBlue)
            defaultMaterial = SimpleMaterial(
                color: customColor,
                isMetallic: o.appearance.isMetallic
            )
        } else {
            // Use operation-based color for everything else
            defaultMaterial = SimpleMaterial(
                color: (o.op == .cut) ? .systemRed.withAlphaComponent(0.4) : .systemBlue,
                isMetallic: false
            )
        }
        
        switch o.kind {
        case .cube:
            // expects meters
            let sx = m(o.params["sx", default: 20])
            let sy = m(o.params["sy", default: 20])
            let sz = m(o.params["sz", default: 20])
            return ModelEntity(
                mesh: .generateBox(size: [sx, sy, sz]),
                materials: [defaultMaterial]
            )

        case .sphere:
            let r = m(o.params["r", default: 10])
            return ModelEntity(
                mesh: .generateSphere(radius: r),
                materials: [defaultMaterial]
            )
            
        case .metaball:
            // radius in cm → meters
            let r = m(o.params["r", default: 12])
            let e = ModelEntity(
                mesh: .generateSphere(radius: r),
                materials: [SimpleMaterial(color: .systemTeal.withAlphaComponent(0.85), isMetallic: false)]
            )
            return e

        case .cylinder:
            let r = m(o.params["r", default: 8])
            let h = m(o.params["h", default: 20])
            return ModelEntity(
                mesh: .generateCylinder(height: h, radius: r),
                materials: [defaultMaterial]
            )

        case .cone:
            // Frustum so we can support different top/bottom radii.
            let r1 = m(o.params["r1", default: 10])
            let r2 = m(o.params["r2", default: 2])
            let h  = m(o.params["h",  default: 20])
            // Cache key based on rounded params (reduces cache size)
            let key = "cone_\(Int(r1*1000))_\(Int(r2*1000))_\(Int(h*1000))"
            let mesh = MeshCache.shared.mesh(for: key) {
                .generateConeFrustum(
                    height: h,
                    bottomRadius: r1,
                    topRadius: r2,
                    radialSegments: 64
                )
            }
            return ModelEntity(mesh: mesh, materials: [defaultMaterial])

        case .torus:
            // Custom torus; both radii in meters
            let R = m(o.params["R", default: 12])
            let r = m(o.params["r", default: 4])
            // Cache key based on rounded params
            let key = "torus_\(Int(R*1000))_\(Int(r*1000))"
            let mesh = MeshCache.shared.mesh(for: key) {
                .generateTorus(
                    majorRadius: R,
                    minorRadius: r,
                    ringSegments: 96,
                    pipeSegments: 32
                )
            }
            return ModelEntity(mesh: mesh, materials: [defaultMaterial])
            
        case .tube:
            // Spline-based tube
            let radius = o.params["r", default: 5]
            let segments = Int(o.params["segments", default: 16])
            
            if o.controlPoints.isEmpty {
                // No control points yet - return invisible placeholder
                // This happens when user just created a tube in curve mode
                let r = m(0.001) // Tiny invisible sphere
                var materials = [SimpleMaterial(color: .clear, isMetallic: false)]
                return ModelEntity(
                    mesh: .generateSphere(radius: r),
                    materials: materials
                )
            }
            
            if o.controlPoints.count < 2 {
                // Single control point - show as a small sphere preview
                let r = m(radius)
                var material = SimpleMaterial(color: .systemPurple.withAlphaComponent(0.5), isMetallic: false)
                let entity = ModelEntity(
                    mesh: .generateSphere(radius: r),
                    materials: [material]
                )
                entity.position = o.controlPoints[0] / 100.0 // cm to m
                return entity
            }
            
            // If tube is finalized, render with thick tube mesh centered at local origin
            if o.isFinalized {
                // Calculate center of control points (this should match what's stored in transform.position)
                let center = o.controlPoints.reduce(SIMD3<Float>.zero, +) / Float(o.controlPoints.count)
                
                if let tubeMesh = TubeGenerator.generateTubeMesh(
                    controlPoints: o.controlPoints,
                    radius: radius,  // Already in cm, will be converted inside generateTubeMesh
                    radialSegments: segments,
                    centerOffset: center,  // Offset mesh to be centered at local origin
                    closed: o.isLoop  // Pass loop flag for smooth closed curves
                ) {
                    let entity = ModelEntity(mesh: tubeMesh, materials: [defaultMaterial])
                    // The entity will be positioned via transform.position (set to 'center' during finalization)
                    return entity
                } else {
                    // Fallback to line if mesh generation fails
                    if let lineViz = TubeGenerator.generateLineVisualization(
                        controlPoints: o.controlPoints,
                        thickness: m(radius),  // Use full radius for finalized
                        closed: o.isLoop
                    ) {
                        let container = ModelEntity()
                        container.addChild(lineViz)
                        return container
                    }
                }
            } else {
                // Generate lightweight line visualization for editing mode
                if let lineViz = TubeGenerator.generateLineVisualization(
                    controlPoints: o.controlPoints,
                    thickness: 0.003,  // 3mm thick line for editing
                    closed: o.isLoop  // Pass loop flag for smooth closed curves
                ) {
                    // Wrap Entity in ModelEntity container
                    let container = ModelEntity()
                    container.addChild(lineViz)
                    return container
                }
            }
            
            // Final fallback
            let r = m(radius)
            return ModelEntity(
                mesh: .generateSphere(radius: r),
                materials: [defaultMaterial]
            )
        }
    }
}

// ---- Custom meshes (expect meters) ----

extension MeshResource {
    /// Torus mesh in meters.
    static func generateTorus(
        majorRadius R: Float,
        minorRadius r: Float,
        ringSegments: Int,
        pipeSegments: Int
    ) -> MeshResource {
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []

        for i in 0..<ringSegments {
            let u = Float(i) / Float(ringSegments) * 2 * Float.pi
            let cu = cos(u), su = sin(u)
            for j in 0..<pipeSegments {
                let v = Float(j) / Float(pipeSegments) * 2 * Float.pi
                let cv = cos(v), sv = sin(v)
                let x = (R + r * cv) * cu
                let y = (R + r * cv) * su
                let z = r * sv
                // Keep RealityKit's Y-up (x, y, z)
                positions.append([x, y, z])
                normals.append(simd_normalize([cv*cu, cv*su, sv]))
            }
        }

        let rs = UInt32(ringSegments), ps = UInt32(pipeSegments)
        for i in 0..<rs {
            for j in 0..<ps {
                let a = i*ps + j
                let b = ((i+1) % rs)*ps + j
                let c = ((i+1) % rs)*ps + ((j+1)%ps)
                let d = i*ps + ((j+1)%ps)
                indices += [a,b,d, b,c,d]
            }
        }

        var desc = MeshDescriptor(name: "torus")
        desc.positions  = .init(positions)
        desc.normals    = .init(normals)
        desc.primitives = .triangles(indices)
        return try! .generate(from: [desc])
    }

    /// Cone frustum (supports different top/bottom radii). All inputs in meters.
    static func generateConeFrustum(
        height h: Float,
        bottomRadius r1: Float,
        topRadius r2: Float,
        radialSegments segsIn: Int
    ) -> MeshResource {
        let segs = max(3, segsIn)

        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []

        // Side ring vertices
        for i in 0...segs { // wrap
            let t = Float(i) / Float(segs) * 2 * Float.pi
            let ct = cos(t), st = sin(t)
            // bottom ring (y = -h/2), top ring (y = +h/2)
            positions.append([r1 * ct, -h/2, r1 * st])
            positions.append([r2 * ct,  h/2, r2 * st])
        }

        // Side faces
        for i in 0..<segs {
            let a = UInt32(i*2)
            let b = a + 1
            let c = a + 3
            let d = a + 2
            indices += [a, b, d,  b, c, d]
        }

        // Simple normals placeholder; RealityKit will smooth
        normals = Array(repeating: [0, 1, 0], count: positions.count)

        // Caps (fans)
        let bottomCenterIndex = UInt32(positions.count)
        positions.append([0, -h/2, 0])
        normals.append([0, -1, 0])
        for i in 0..<segs {
            let v0 = UInt32(i*2)
            let v1 = UInt32(((i+1)%segs)*2)
            indices += [bottomCenterIndex, v1, v0]
        }

        let topCenterIndex = UInt32(positions.count)
        positions.append([0, h/2, 0])
        normals.append([0, 1, 0])
        for i in 0..<segs {
            let v0 = UInt32(i*2 + 1)
            let v1 = UInt32(((i+1)%segs)*2 + 1)
            indices += [topCenterIndex, v0, v1]
        }

        var desc = MeshDescriptor(name: "coneFrustum")
        desc.positions  = .init(positions)
        desc.normals    = .init(normals)
        desc.primitives = .triangles(indices)
        return try! .generate(from: [desc])
    }
}
