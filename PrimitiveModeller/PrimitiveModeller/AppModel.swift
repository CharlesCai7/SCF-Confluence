//
//  AppModel.swift
//  PrimitiveModeller
//
//  Created by Interactive 3D Design on 2/10/25.
//

import Foundation
import SwiftUI
import RealityKit
import UniformTypeIdentifiers

// MARK: - Core Types

enum PrimitiveKind: String, Codable, CaseIterable, Identifiable { 
    case cube, sphere, cylinder, cone, torus, metaball, tube
    var id: String { rawValue } 
}
enum BooleanOp: String, Codable, CaseIterable { case add, cut, intersection }

// MARK: - Appearance

struct Appearance: Codable, Equatable {
    var color: SIMD3<Float>? = nil  // nil = use operation-based color (blue/red)
    var isMetallic: Bool = false
    var opacity: Float = 1.0
    
    // Helper to get UIColor
    func uiColor(fallback: UIColor) -> UIColor {
        guard let rgb = color else { return fallback }
        return UIColor(red: CGFloat(rgb.x), green: CGFloat(rgb.y), blue: CGFloat(rgb.z), alpha: CGFloat(opacity))
    }
}

struct PMTransform: Codable, Equatable {
    var position: SIMD3<Float> = .zero
    var rotation: SIMD3<Float> = .zero // radians
    var scale: SIMD3<Float> = .one
}

// MARK: - Modifiers

enum ModifierType: String, Codable, CaseIterable {
    case linearArray
    case circularArray
    case gridArray
    case twist
    case bend
    case taper
    case mirror
}

struct ArrayModifier: Codable, Equatable {
    var type: ModifierType
    var count: Int = 3
    var spacing: SIMD3<Float> = SIMD3<Float>(20, 0, 0) // For linear
    var axis: SIMD3<Float> = SIMD3<Float>(0, 1, 0) // For circular
    var radius: Float = 50 // For circular
    var gridSize: SIMD3<Int> = SIMD3<Int>(3, 3, 1) // For grid
}

struct DeformModifier: Codable, Equatable {
    var type: ModifierType
    var amount: Float = 45 // Degrees for twist, factor for others
    var axis: SIMD3<Float> = SIMD3<Float>(0, 1, 0)
    var height: Float = 100 // Affected height/length
}

enum Modifier: Codable, Equatable {
    case array(ArrayModifier)
    case deform(DeformModifier)
}

// MARK: - Objects

struct PMObject: Identifiable, Codable, Equatable {
    var id: String = UUID().uuidString
    var name: String
    var kind: PrimitiveKind
    var op: BooleanOp = .add
    var params: [String: Float] // e.g. sx,sy,sz / r / h / r1,r2 / R,r
    var transform: PMTransform = .init()
    var modifiers: [Modifier] = []
    var groupID: String? = nil // If part of a group
    var controlPoints: [SIMD3<Float>] = [] // For tube primitive
    var isFinalized: Bool = false // For tubes - if true, curve is locked and tube can be transformed as a whole
    var isLoop: Bool = false // For tubes - if true, connects end to start (closed loop)
    var appearance: Appearance = Appearance() // Custom color/material (only used for finalized tubes)
}

struct PMGroup: Identifiable, Codable, Equatable {
    var id: String = UUID().uuidString
    var name: String
    var transform: PMTransform = .init()
    var memberIDs: [String] = []
    var modifiers: [Modifier] = []
}

// MARK: - Store

@MainActor
final class PMStore: ObservableObject {
    @Published var objects: [PMObject] = []
    @Published var groups: [PMGroup] = []
    @Published var selectedID: String? = nil
    @Published var selectedGroupID: String? = nil

    // addeddd
    @Published var gestureCreationEnabled = true
    @Published var defaultCreateKind: PrimitiveKind = .cylinder
    @Published var defaultCreateOp: BooleanOp = .add
    @Published var metaballMode: Bool = false
    @Published var metaballFusionPreview: Bool = false
    @Published var measurementMode: Bool = false
    @Published var showDimensions: Bool = true
    @Published var modifierMode: Bool = false
    @Published var curveMode: Bool = false
    @Published var showTubeMesh: Bool = true  // Toggle tube mesh visibility
    @Published var curveRedrawRequested: Bool = false  // Signal to enable new drawing
    
    // Default spawn position (in centimeters) - adjust this to change where UI button objects spawn
    // Default: (0, 0, 0) means world origin
    // Example: (0, 130, -100) = 0cm right, 130cm up (1.3m), 100cm forward
    @Published var defaultSpawnPosition: SIMD3<Float> = SIMD3<Float>(0, 130, -100)

    // Reference STL
    @Published var referenceEntity: Entity? = nil
    @Published var referenceName: String? = nil
    @Published var referenceVisible: Bool = true
    @Published var referenceOpacity: Float = 0.35

    // Export (ShareLink)
    @Published var exportURL: URL? = nil

    // Defaults match your web app
    func defaultParams(_ k: PrimitiveKind) -> [String: Float] {
        switch k { 
        case .cube: return ["sx":20, "sy":20, "sz":20]
        case .sphere: return ["r":10]
        case .cylinder: return ["r":8, "h":20]
        case .cone: return ["r1":10, "r2":2, "h":20]
        case .torus: return ["R":12, "r":4]
        case .metaball: return ["r": 20]
        case .tube: return ["r": 2, "segments": 12] // tube radius and smoothness (thinner default)
        }
    }

    // CRUD
    func add(_ kind: PrimitiveKind) {
        var o = PMObject(name: kind.rawValue, kind: kind, op: .add, params: defaultParams(kind))
        o.transform.position = defaultSpawnPosition  // Use the configurable default position
        
        // For tube primitives, add default control points
        if kind == .tube {
            let startPos = defaultSpawnPosition
            let endPos = startPos + SIMD3<Float>(0, 50, 0) // 50cm up
            o.controlPoints = [startPos, endPos]
        }
        
        objects.append(o)
        selectedID = o.id
    }
    
    /// Add tube primitive and enter curve drawing mode
    func addTubeWithCurveMode() {
        var o = PMObject(name: "tube", kind: .tube, op: .add, params: defaultParams(.tube))
        o.transform.position = SIMD3<Float>(0, 0, 0) // Tubes use absolute control point positions
        o.controlPoints = [] // Will be filled by curve mode
        objects.append(o)
        selectedID = o.id
        curveMode = true
    }
    
    /// Update control points for selected tube
    func updateControlPoints(_ points: [SIMD3<Float>]) {
        guard let id = selectedID else { return }
        update(id) { obj in
            // Ensure we don't exceed array bounds
            if obj.controlPoints.count != points.count {
                obj.controlPoints = points
            } else {
                // Update in place to avoid issues
                for (i, point) in points.enumerated() where i < obj.controlPoints.count {
                    obj.controlPoints[i] = point
                }
            }
        }
    }
    
    // Enable redrawing/extending curves in curve mode
    func enableCurveRedraw() {
        curveRedrawRequested = true
    }

    /// Close tube curve into a loop (smooth closed B-spline)
    func closeTubeLoop() {
        guard let id = selectedID else { return }
        update(id) { obj in
            guard obj.kind == .tube else { return }
            guard obj.controlPoints.count >= 3 else { return }  // Need at least 3 points for a good loop
            guard !obj.isLoop else { return } // Already a loop
            
            // Mark as loop - the spline generator will handle wrapping
            obj.isLoop = true
        }
    }
    
    /// Finalize tube curve - locks it and enables whole-tube transformations
    func finalizeTubeCurve() {
        guard let id = selectedID else { return }
        update(id) { obj in
            guard obj.kind == .tube else { return }
            guard !obj.controlPoints.isEmpty else { return }
            
            // Calculate center of control points
            let center = obj.controlPoints.reduce(SIMD3<Float>.zero, +) / Float(obj.controlPoints.count)
            
            // Set the transform position to the center
            // The mesh will be generated centered at local origin, and this position places it in world space
            obj.transform.position = center
            
            obj.isFinalized = true
        }
        curveMode = false  // Exit curve mode
    }

    func removeSelected() {
        if let id = selectedID {
            objects.removeAll { $0.id == id }
            selectedID = nil
        } else if let groupID = selectedGroupID {
            // Remove group and optionally its members
            groups.removeAll { $0.id == groupID }
            selectedGroupID = nil
        }
    }
    func clear() {
        objects.removeAll()
        groups.removeAll()
        selectedID = nil
        selectedGroupID = nil
    }
    func update(_ id: String, _ block: (inout PMObject)->Void) {
        guard let i = objects.firstIndex(where: { $0.id == id }) else { return }
        var o = objects[i]; block(&o); objects[i] = o
    }
    
    // MARK: - Grouping
    
    /// Create a group from selected objects
    func createGroupFromSelection() {
        guard let id = selectedID else { return }
        let group = PMGroup(name: "Group", memberIDs: [id])
        groups.append(group)
        
        // Mark object as part of group
        update(id) { obj in
            obj.groupID = group.id
        }
        
        selectedGroupID = group.id
        selectedID = nil
    }
    
    /// Add selected object to existing group
    func addToGroup(_ groupID: String) {
        guard let id = selectedID,
              let i = groups.firstIndex(where: { $0.id == groupID }) else { return }
        
        var group = groups[i]
        if !group.memberIDs.contains(id) {
            group.memberIDs.append(id)
            groups[i] = group
            
            update(id) { obj in
                obj.groupID = groupID
            }
        }
    }
    
    /// Remove object from its group
    func removeFromGroup(_ objectID: String) {
        guard let obj = objects.first(where: { $0.id == objectID }),
              let groupID = obj.groupID,
              let i = groups.firstIndex(where: { $0.id == groupID }) else { return }
        
        var group = groups[i]
        group.memberIDs.removeAll { $0 == objectID }
        
        // Delete group if empty
        if group.memberIDs.isEmpty {
            groups.remove(at: i)
        } else {
            groups[i] = group
        }
        
        update(objectID) { obj in
            obj.groupID = nil
        }
    }
    
    // MARK: - Modifiers
    
    /// Add a modifier to selected object or group
    func addModifier(_ modifier: Modifier) {
        if let id = selectedID {
            update(id) { obj in
                obj.modifiers.append(modifier)
            }
        } else if let groupID = selectedGroupID,
                  let i = groups.firstIndex(where: { $0.id == groupID }) {
            var group = groups[i]
            group.modifiers.append(modifier)
            groups[i] = group
        }
    }
    
    /// Remove modifier at index
    func removeModifier(at index: Int) {
        if let id = selectedID {
            update(id) { obj in
                guard index < obj.modifiers.count else { return }
                obj.modifiers.remove(at: index)
            }
        } else if let groupID = selectedGroupID,
                  let i = groups.firstIndex(where: { $0.id == groupID }) {
            var group = groups[i]
            guard index < group.modifiers.count else { return }
            group.modifiers.remove(at: index)
            groups[i] = group
        }
    }
    
    /// Get members of a group
    func getGroupMembers(_ groupID: String) -> [PMObject] {
        guard let group = groups.first(where: { $0.id == groupID }) else { return [] }
        return objects.filter { group.memberIDs.contains($0.id) }
    }

    // Export helpers
    func exportSCAD() {
        let text = Exporter.exportSCAD(objects: objects)
        exportURL = try? Exporter.writeTemp(text: text, suggested: "model.scad")
    }
    
    // Import helpers
    func importSCAD(from url: URL) throws {
        let importedObjects = try Importer.importSCAD(from: url)
        // Clear existing objects and load imported ones
        objects = importedObjects
        selectedID = importedObjects.first?.id
    }
}

// MARK: - Small convenience
extension SIMD3 where Scalar == Float {
    subscript(axis a: String) -> Float { get { a == "x" ? x : (a == "y" ? y : z) }
        set { if a == "x" { x = newValue } else if a == "y" { y = newValue } else { z = newValue } } }
}
