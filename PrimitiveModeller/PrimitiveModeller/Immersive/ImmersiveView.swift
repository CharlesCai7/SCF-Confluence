////
////  ImmersiveView.swift
////  PrimitiveModeller
////
//
//import SwiftUI
//import RealityKit
//import RealityKitContent
//import Spatial
//
//// Vector3D (Double) → SIMD3<Float>
//private extension Vector3D {
//    var simdFloat3: SIMD3<Float> { .init(Float(x), Float(y), Float(z)) }
//}
//
//// Point3D (Double) → SIMD3<Float>
//private extension Point3D {
//    var simdFloat3: SIMD3<Float> { .init(Float(x), Float(y), Float(z)) }
//}
//
//// Simple id component so gestures can resolve which object to update
//struct IDComponent: Component { var id: String }
//
//struct ImmersiveView: View {
//    @EnvironmentObject var store: PMStore
//    
//
//    // Remember starting values for gestures
//    @State private var dragStartPosCm: [String: SIMD3<Float>] = [:]
//    @State private var pinchStartScale: [String: SIMD3<Float>] = [:]
//    @State private var grabOffsetMeters: [String: SIMD3<Float>] = [:]
//    // at top with other @State
//    @State private var worldRoot: AnchorEntity?
//
//
//    // Head anchor for potential fallback placement (kept for future steps)
//    @State private var headAnchor: AnchorEntity?
//
//    var body: some View {
//        RealityView { content in
//            // inside RealityView { content in ... }
//            let anchor = AnchorEntity(world: .zero)
//            anchor.name = "worldRoot"
//            content.add(anchor)
//            self.worldRoot = anchor          // ← add this
//
////            
////            
////            // World-anchored root so objects stay fixed as user moves
////            let anchor = AnchorEntity(world: .zero)
////            anchor.name = "worldRoot"
////            content.add(anchor)
//
//            // Head anchor (useful if you ever want a forward fallback)
//            let head = AnchorEntity(.head)
//            head.name = "headAnchor"
//            content.add(head)
//            self.headAnchor = head
//
//            // Invisible tap-catcher (collision-only, no rendering)
//            let tapCatcher = Entity()
//            tapCatcher.name = "tapCatcher"
//            tapCatcher.position = [0, -0.01, 0]
//            tapCatcher.components.set(
//                CollisionComponent(
//                    shapes: [ShapeResource.generateBox(size: [20, 0.001, 20])]
//                )
//            )
//            tapCatcher.components.set(InputTargetComponent()) // needed for targeted gestures
//            anchor.addChild(tapCatcher)
//
//            syncScene(root: anchor)
//        } update: { content in
//            guard let anchor = content.entities.first(where: { $0.name == "worldRoot" }) else { return }
//            syncScene(root: anchor)
//        }
//
//        // --- Gestures: move ---
//        .gesture(
//            DragGesture()
//                .targetedToAnyEntity()
//                .onChanged { value in
//                    guard
//                        let id = value.entity.components[IDComponent.self]?.id,
//                        let parent = value.entity.parent
//                    else { return }
//
//                    // Pointer position in the entity's PARENT space (in METERS)
//                    let pointerInParent_m = value.convert(value.location3D, from: .local, to: parent)
//
//                    // On first frame, capture the offset between where we grabbed and the entity's current position.
//                    if grabOffsetMeters[id] == nil {
//                        let entPos_m = value.entity.position(relativeTo: parent)
//                        grabOffsetMeters[id] = entPos_m - pointerInParent_m
//                    }
//
//                    let offset_m = grabOffsetMeters[id] ?? .zero
//                    let newPos_m = pointerInParent_m + offset_m
//
//                    // Write back to the store in CENTIMETERS
//                    store.update(id) { obj in
//                        obj.transform.position = newPos_m * 100.0
//                    }
//                }
//                .onEnded { value in
//                    if let id = value.entity.components[IDComponent.self]?.id {
//                        grabOffsetMeters[id] = nil
//                    }
//                }
//        )
//
//        // --- Gestures: scale ---
//        .simultaneousGesture(
//            MagnificationGesture()
//                .targetedToAnyEntity()
//                .onChanged { value in
//                    guard let id = value.entity.components[IDComponent.self]?.id else { return }
//                    if pinchStartScale[id] == nil {
//                        pinchStartScale[id] = currentObject(id)?.transform.scale ?? .one
//                    }
//                    let s0 = pinchStartScale[id] ?? .one
//                    let s = Float(value.magnitude)
//                    store.update(id) { obj in
//                        obj.transform.scale = s0 * SIMD3<Float>(repeating: s)
//                    }
//                }
//                .onEnded { value in
//                    if let id = value.entity.components[IDComponent.self]?.id {
//                        pinchStartScale[id] = nil
//                    }
//                }
//        )
//
//        // --- PATCH #2: targeted spatial tap (fires even when looking at "empty" space via the invisible ground) ---
////        .simultaneousGesture(
////            SpatialTapGesture()
////                .targetedToAnyEntity()
////                .onEnded { _ in
////                    guard store.gestureCreationEnabled else { return }
////                    let pMeters = defaultSpawnPointInFrontOfHead()
////                    spawnPrimitive(kind: store.defaultCreateKind, atWorldMeters: pMeters)
////                }
////        )
//        
////        .simultaneousGesture(
////            SpatialTapGesture()
////                .targetedToAnyEntity()
////                .onEnded { value in
////                    guard store.gestureCreationEnabled else { return }
////                    handleSpatialTap(value)   // pass the targeted value through
////                }
////        )
////        
////        // --- Double tap: create Cylinder ---
////        .simultaneousGesture(
////            SpatialTapGesture(count: 2)          // <- Spatial, not plain TapGesture
////                .targetedToAnyEntity()
////                .onEnded { value in
////                    guard store.gestureCreationEnabled else { return }
////                    handleSpatialTapFor(kind: PrimitiveKind.cylinder, value: value)
////                }
////        )
//        // --- Tap to create (double-tap wins over single) ---
//        .simultaneousGesture(
//            SpatialTapGesture(count: 2).targetedToAnyEntity()           // double
//                .exclusively(before: SpatialTapGesture().targetedToAnyEntity()) // then single
//                .onEnded { result in
//                    guard store.gestureCreationEnabled else { return }
//                    switch result {
//                    case .first(let vDouble):   // double-tap recognized
//                        handleSpatialTapFor(kind: PrimitiveKind.torus, value: vDouble)
//
//                    case .second(let vSingle):  // double failed; treat as single-tap
//                        handleSpatialTap(vSingle) // this calls your shared placer for defaultCreateKind
//                    }
//                }
//        )
////        // --- Long press: toggle default boolean op (Add ⇄ Cut) ---
////        .simultaneousGesture(
////            LongPressGesture(minimumDuration: 0.6)
////                .onEnded { _ in
////                    guard store.gestureCreationEnabled else { return }
////                    store.defaultCreateOp = (store.defaultCreateOp == .add) ? .cut : .add
////                    // (optional) print to debug console:
////                    print("Default create op →", store.defaultCreateOp == .add ? "ADD" : "CUT")
////                }
////        )
//        
//        // --- Long press on a primitive: toggle its op (Add ⇄ Cut) ---
//        .simultaneousGesture(
//            LongPressGesture(minimumDuration: 0.6)
//                .targetedToAnyEntity()
//                .onEnded { value in
//                    guard store.gestureCreationEnabled else { return }
//                    // Ignore the invisible ground / non-models
//                    if value.entity.name == "tapCatcher" { return }
//                    // Only toggle if the entity is one of our primitives (has an IDComponent)
//                    guard let id = value.entity.components[IDComponent.self]?.id else { return }
//
//                    // Flip the op for that object
//                    store.update(id) { obj in
//                        obj.op = (obj.op == .add) ? .cut : .add
//                    }
//                }
//        )
//
//
//        
//
//
//
//
//    }
//
//    // Convenience: fetch current object by id
//    private func currentObject(_ id: String) -> PMObject? {
//        store.objects.first(where: { $0.id == id })
//    }
//
//    // MARK: - Scene Synchronization
//    func syncScene(root: Entity) {
//        let storeIDs = Set(store.objects.map { $0.id })
//
//        // Remove deleted
//        for child in root.children {
//            if let id = child.components[IDComponent.self]?.id,
//               !storeIDs.contains(id) {
//                child.removeFromParent()
//            }
//        }
//
//        // Add / update
//        for object in store.objects {
//            if let existing = root.children.first(where: { $0.components[IDComponent.self]?.id == object.id }) {
//                updateEntity(existing, with: object)
//            } else {
//                let entity = ModelEntity.primitiveEntity(for: object)
//                entity.name = object.name
//                entity.components.set(IDComponent(id: object.id))
//                entity.generateCollisionShapes(recursive: true)
//                entity.components.set(InputTargetComponent())   // 👈 required for targeted gestures
//                updateEntity(entity, with: object)
//                root.addChild(entity)
//            }
//        }
//    }
//
//    func updateEntity(_ entity: Entity, with object: PMObject) {
//        // cm → m for translation
//        entity.transform.translation = object.transform.position / 100.0
//        entity.transform.rotation =
//            simd_quatf(angle: object.transform.rotation.x, axis: [1,0,0]) *
//            simd_quatf(angle: object.transform.rotation.y, axis: [0,1,0]) *
//            simd_quatf(angle: object.transform.rotation.z, axis: [0,0,1])
//        entity.transform.scale = object.transform.scale
//
//        if var model = entity as? ModelEntity {
//            let color: UIColor = (object.op == .cut)
//                ? .systemRed.withAlphaComponent(0.4)
//                : .systemBlue
//            model.model?.materials = [SimpleMaterial(color: color, isMetallic: false)]
//        }
//    }
//
//
//    // MARK: - Spatial tap handling (spawn at gaze/tap hit point)
//    private func handleSpatialTap(_ value: EntityTargetValue<SpatialTapGesture.Value>) {
//        guard let root = worldRoot else { return }
//
//        // Tap point is in the tapped entity’s LOCAL space (meters)
//        let lp = value[keyPath: \.location3D]
//        let local = SIMD4<Float>(Float(lp.x/100), Float(lp.y/100), Float(lp.z/100), 1)
//
//        // LOCAL → worldRoot using the entity's transform matrix
//        let M = value.entity.transformMatrix(relativeTo: root)
//        let worldH = M * local
//        var spawn = SIMD3<Float>(worldH.x/100, worldH.y/100 + 0.7, worldH.z/100 - 0.5) // +1 cm
//
//        // If the invisible tap-catcher plane was hit, lift a hair to avoid z-fighting
//        if value.entity.name == "tapCatcher" {
//            spawn.y += 0.0002 // +2 cm
//        }
//
//        spawnPrimitive(kind: store.defaultCreateKind, atWorldMeters: spawn)
//    }
//    
//    
//    private func handleSpatialTapFor(
//        kind: PrimitiveKind,
//        value: EntityTargetValue<SpatialTapGesture.Value>
//    ) {
//        guard let root = worldRoot else { return }
//
//        // Tap point is in the tapped entity’s LOCAL space (meters)
//        let lp = value[keyPath: \.location3D]
//        let local = SIMD4<Float>(Float(lp.x/100), Float(lp.y/100), Float(lp.z/100), 1)
//
//        // LOCAL → worldRoot using the entity's transform matrix
//        let M = value.entity.transformMatrix(relativeTo: root)
//        let worldH = M * local
//        var spawn = SIMD3<Float>(worldH.x/100, worldH.y/100 + 0.7, worldH.z/100 - 0.5) // +1 cm
//
//        // If the invisible tap-catcher plane was hit, lift a hair to avoid z-fighting
//        if value.entity.name == "tapCatcher" {
//            spawn.y += 0.002 // +2 cm
//        }
//
//        
//        spawnPrimitive(kind: kind, atWorldMeters: spawn)
//
//    }
//
//
//
//
//
//    private func defaultSpawnPointInFrontOfHead(
//        distance: Float = 0.5,
//        verticalOffset: Float = -0.05
//    ) -> SIMD3<Float> {
//        // If we have a head anchor, use its pose; otherwise place at world forward
//        if let head = headAnchor {
//            let headPos: SIMD3<Float> = head.position(relativeTo: nil)
//            let headOri: simd_quatf = head.orientation(relativeTo: nil)
//
//            // Forward is +rotation * (0,0,-1), Up is +rotation * (0,1,0)
//            let forward = simd_normalize(headOri.act(SIMD3<Float>(0, 0, -1)))
//            let up      = headOri.act(SIMD3<Float>(0, 1, 0))
//
//            return headPos + forward * distance + up * verticalOffset
//        } else {
//            return SIMD3<Float>(0, 0, -distance)
//        }
//    }
//
////    private func spawnPrimitive(kind: PrimitiveKind, atWorldMeters p: SIMD3<Float>) {
////        // Use your existing add() so defaults & naming match, then set position
////        let prevSelected = store.selectedID
////        store.add(kind)
////
////        let newID = store.selectedID ?? store.objects.last?.id ?? prevSelected
////        if let id = newID {
////            store.update(id) { obj in
////                obj.transform.position = p * 100.0  // meters → centimeters
////            }
////            store.selectedID = id
////        }
////    }
//    
//    private func spawnPrimitive(kind: PrimitiveKind, atWorldMeters p_m: SIMD3<Float>) {
//        let prevSelected = store.selectedID
//        store.add(kind) // creates object (defaults to .add internally)
//
//        let newID = store.selectedID ?? store.objects.last?.id ?? prevSelected
//        if let id = newID {
//            store.update(id) { obj in
//                obj.transform.position = p_m * 100.0   // meters → centimeters
//                obj.op = store.defaultCreateOp         // ← apply current boolean op
//            }
//            store.selectedID = id
//        }
//    }
//
//}




//
//  ImmersiveView.swift
//  PrimitiveModeller
//

private let kMergeThresholdM: Float = 0.6

import SwiftUI
import RealityKit
import RealityKitContent
import Spatial

private let kFusionContainerName = "metaballFusionContainer"


// Vector3D (Double) → SIMD3<Float>
private extension Vector3D {
    var simdFloat3: SIMD3<Float> { .init(Float(x), Float(y), Float(z)) }
}

// Point3D (Double) → SIMD3<Float>
private extension Point3D {
    var simdFloat3: SIMD3<Float> { .init(Float(x), Float(y), Float(z)) }
}

private extension SIMD3 where Scalar == Float {
    var isFinite3: Bool { x.isFinite && y.isFinite && z.isFinite }
}

// Simple id component so gestures can resolve which object to update
struct IDComponent: Component { var id: String }

// Component to track control points for tube primitives (to detect changes)
struct ControlPointsComponent: Component {
    var controlPoints: [SIMD3<Float>]
}

struct ImmersiveView: View {
    @EnvironmentObject var store: PMStore
    @StateObject private var handMeasurement = HandMeasurementManager()
    @StateObject private var curveMode = CurveModeManager()

    // Remember starting values for gestures
    @State private var dragStartPosCm: [String: SIMD3<Float>] = [:]
    @State private var pinchStartScale: [String: SIMD3<Float>] = [:]
    @State private var grabOffsetMeters: [String: SIMD3<Float>] = [:]
    @State private var rotationStart: [String: simd_quatf] = [:]  // For rotation gesture

    // Anchor references
    @State private var worldRoot: AnchorEntity?
    @State private var headAnchor: AnchorEntity?
    
    // Performance optimization: track last rebuild state to avoid redundant fusion previews
    @State private var lastFusionPreviewHash: Int = 0
    
    // Throttle tube updates during drag
    @State private var lastTubeRebuildTime: Date = Date.distantPast

    // Debounce state changes to avoid excessive updates
    @State private var pendingControlPointUpdate: Task<Void, Never>? = nil
    @State private var lastSyncHash: Int = 0

    var body: some View {
        RealityView { content in
            // World-anchored root so objects stay fixed as user moves
            let anchor = AnchorEntity(world: .zero)
            anchor.name = "worldRoot"
            content.add(anchor)
            self.worldRoot = anchor

            // Head anchor
            let head = AnchorEntity(.head)
            head.name = "headAnchor"
            content.add(head)
            self.headAnchor = head

            // Invisible tap-catcher (collision-only, no rendering)
            let tapCatcher = Entity()
            tapCatcher.name = "tapCatcher"
            tapCatcher.position = [0, -0.01, 0]
            tapCatcher.components.set(
                CollisionComponent(
                    shapes: [ShapeResource.generateBox(size: [20, 0.001, 20])]
                )
            )
            tapCatcher.components.set(InputTargetComponent()) // needed for targeted gestures
            anchor.addChild(tapCatcher)

            syncScene(root: anchor)
            
            if store.metaballFusionPreview {
                rebuildFusionPreview(in: anchor)
            } else if let old = anchor.findEntity(named: kFusionContainerName) {
                old.removeFromParent()
            }
            
            // Start hand tracking for measurement mode
            if store.measurementMode {
                Task {
                    await handMeasurement.startHandTracking()
                }
            }

        } update: { content in
            guard let anchor = content.entities.first(where: { $0.name == "worldRoot" }) else { return }

            // Only sync scene if objects actually changed (performance optimization)
            let currentHash = calculateSceneHash()
            if currentHash != lastSyncHash {
                syncScene(root: anchor)
                lastSyncHash = currentHash
            }

            // Only rebuild fusion preview when metaball state actually changes
            if store.metaballFusionPreview {
                let currentHash = calculateFusionHash()
                if currentHash != lastFusionPreviewHash {
                    rebuildFusionPreview(in: anchor)
                    lastFusionPreviewHash = currentHash
                }
            } else {
                if let old = anchor.findEntity(named: kFusionContainerName) {
                    old.removeFromParent()
                }
                lastFusionPreviewHash = 0
            }
            
            // Handle measurement mode
            if store.measurementMode {
                // Start hand tracking if not already active
                if !handMeasurement.isActive {
                    Task {
                        await handMeasurement.startHandTracking()
                    }
                }
                // Update measurement visualization
                handMeasurement.updateMeasurementVisualization(in: anchor)
            } else {
                // Stop hand tracking if active
                if handMeasurement.isActive {
                    handMeasurement.stopHandTracking()
                }
            }
            
            // Handle curve mode
            if store.curveMode {
                // Handle redraw request
                if store.curveRedrawRequested {
                    curveMode.enableNewDrawing()
                    store.curveRedrawRequested = false
                    print("🔄 Curve redraw enabled - you can now extend the tube")
                }
                
                // Start curve mode if not already active
                if !curveMode.isActive, let selectedID = store.selectedID {
                    Task {
                        await curveMode.startCurveMode(for: selectedID)
                    }
                }
                
                // Show real-time drawing preview while user is actively drawing
                if curveMode.isDrawing && !curveMode.rawDrawingPath.isEmpty {
                    if curveMode.shouldUpdateDrawingVisualization() {
                        // Remove old drawing visualization
                        anchor.children.first(where: { $0.name == "DrawingVisualization" })?.removeFromParent()
                        
                        // Show current drawing stroke (throttled to 20 FPS max)
                        let drawViz = CurveVisualization.createDrawingVisualization(rawPath: curveMode.rawDrawingPath)
                        anchor.addChild(drawViz)
                        print("🎨 Drawing visualization updated: \(curveMode.rawDrawingPath.count) points")
                    }
                } else if !curveMode.isDrawing {
                    // Remove drawing visualization when not actively drawing
                    anchor.children.first(where: { $0.name == "DrawingVisualization" })?.removeFromParent()
                }
                
                // Update store when drawing finishes - IMMEDIATE (no debounce for simpler flow)
                if !curveMode.controlPoints.isEmpty && curveMode.hasControlPointsChanged() {
                    let points = curveMode.controlPoints

                    // Update store immediately
                    store.updateControlPoints(points)

                    // Show editable control points
                    anchor.children.first(where: { $0.name == "CurveVisualization" })?.removeFromParent()
                    let viz = CurveVisualization.createControlPointVisualization(points: points)
                    anchor.addChild(viz)
                }
                
                // Keep control points visible while in curve mode (unless finalized)
                if !curveMode.isDrawing && !curveMode.controlPoints.isEmpty {
                    // Check if tube is finalized
                    let isFinalized = store.selectedID.flatMap { id in
                        store.objects.first(where: { $0.id == id })?.isFinalized
                    } ?? false

                    if !isFinalized {
                        if anchor.children.first(where: { $0.name == "CurveVisualization" }) == nil {
                            let viz = CurveVisualization.createControlPointVisualization(points: curveMode.controlPoints)
                            anchor.addChild(viz)
                        }
                    } else {
                        // Finalized - remove control points
                        anchor.children.first(where: { $0.name == "CurveVisualization" })?.removeFromParent()
                    }
                }
            } else {
                // Stop curve mode if active
                if curveMode.isActive {
                    curveMode.stopCurveMode()
                }
                // Remove all visualizations when curve mode is off
                anchor.children.first(where: { $0.name == "CurveVisualization" })?.removeFromParent()
                anchor.children.first(where: { $0.name == "DrawingVisualization" })?.removeFromParent()
            }
            

            
            // Show modifier gizmos for selected object
            if let selectedID = store.selectedID,
               let selectedObj = store.objects.first(where: { $0.id == selectedID }),
               !selectedObj.modifiers.isEmpty {
                ModifierGizmo.updateGizmosForObject(selectedObj, in: anchor)
            } else {
                // Remove gizmos if no selection or no modifiers
                anchor.children.filter { $0.name.hasSuffix("Gizmo") }.forEach { $0.removeFromParent() }
            }
            
            // Show dimensions for selected object
            if store.showDimensions, let selectedID = store.selectedID,
               let selectedObj = store.objects.first(where: { $0.id == selectedID }) {
                // Find the entity for this object
                if let entity = anchor.children.first(where: { $0.components[IDComponent.self]?.id == selectedID }) {
                    // Remove old dimension overlay
                    entity.children.first(where: { $0.name.starts(with: "DimensionOverlay") })?.removeFromParent()
                    
                    // Create new dimension overlay
                    let dimensionOverlay = DimensionVisualizer.createDimensionOverlay(for: selectedObj)
                    entity.addChild(dimensionOverlay)
                }
            } else {
                // Remove all dimension overlays if disabled or nothing selected
                for entity in anchor.children {
                    entity.children.first(where: { $0.name.starts(with: "DimensionOverlay") })?.removeFromParent()
                }
            }
        }

        // --- Gestures: move ---
        .gesture(
            DragGesture()
                .targetedToAnyEntity()
                .onChanged { value in
                    // Check if we're dragging a control point
                    if value.entity.name.starts(with: "ControlPoint_") {
                        guard store.curveMode,
                              !curveMode.isDrawing,
                              let indexStr = value.entity.name.split(separator: "_").last,
                              let index = Int(indexStr),
                              index >= 0 && index < curveMode.controlPoints.count,
                              let vizContainer = value.entity.parent,
                              let worldRoot = vizContainer.parent else {
                            return
                        }
                        
                        let pointerInWorld_m = value.convert(value.location3D, from: .local, to: worldRoot)
                        let cpID = "cp_\(index)"
                        
                        if grabOffsetMeters[cpID] == nil {
                            let entPos_m = value.entity.position(relativeTo: worldRoot)
                            grabOffsetMeters[cpID] = entPos_m - pointerInWorld_m
                        }
                        
                        let offset_m = grabOffsetMeters[cpID] ?? .zero
                        let newPos_m = pointerInWorld_m + offset_m
                        
                        // Update entity position
                        value.entity.setPosition(newPos_m, relativeTo: worldRoot)

                        // Update control point in curveMode (convert m to cm)
                        let newPos_cm = newPos_m * 100.0

                        // Update control point in curveMode (bounds-safe)
                        if index < curveMode.controlPoints.count {
                            curveMode.controlPoints[index] = newPos_cm

                            // Update connecting lines in real-time (lightweight visualization)
                            if let vizContainer = value.entity.parent, curveMode.controlPoints.count >= 2 {
                                // Remove old lines only (keep control points)
                                vizContainer.children.filter { !$0.name.starts(with: "ControlPoint_") }.forEach { $0.removeFromParent() }

                                // Redraw lines connecting control points (fast)
                                for i in 0..<(curveMode.controlPoints.count - 1) {
                                    let start = curveMode.controlPoints[i] / 100.0
                                    let end = curveMode.controlPoints[i + 1] / 100.0
                                    let line = CurveVisualization.createLine(from: start, to: end, color: .systemGray.withAlphaComponent(0.3), thickness: 0.002)
                                    vizContainer.addChild(line)
                                }
                            }
                        }

                        // Don't rebuild tube mesh during drag - wait for onEnded (performance)
                        return
                    }
                    
                    // Check if we're dragging a frozen ruler
                    if value.entity.name == "FrozenRuler" || value.entity.parent?.name == "FrozenRuler" {
                        // Allow moving frozen rulers
                        let rulerEntity = value.entity.name == "FrozenRuler" ? value.entity : value.entity.parent!
                        guard let parent = rulerEntity.parent else { return }
                        
                        let pointerInParent_m = value.convert(value.location3D, from: .local, to: parent)
                        let rulerID = "ruler_\(ObjectIdentifier(rulerEntity).hashValue)"
                        
                        if grabOffsetMeters[rulerID] == nil {
                            let entPos_m = rulerEntity.position(relativeTo: parent)
                            grabOffsetMeters[rulerID] = entPos_m - pointerInParent_m
                        }
                        
                        let offset_m = grabOffsetMeters[rulerID] ?? .zero
                        let newPos_m = pointerInParent_m + offset_m
                        rulerEntity.position = newPos_m
                        return
                    }
                    
                    // Disable primitive interaction in measurement mode
                    guard !store.measurementMode else { return }
                    
                    // Regular primitive movement
                    guard
                        let id = value.entity.components[IDComponent.self]?.id,
                        let parent = value.entity.parent
                    else { return }

                    // Pointer position in the entity's PARENT space (in METERS)
                    let pointerInParent_m = value.convert(value.location3D, from: .local, to: parent)

                    // On first frame, capture the offset between where we grabbed and the entity's current position.
                    if grabOffsetMeters[id] == nil {
                        let entPos_m = value.entity.position(relativeTo: parent)
                        grabOffsetMeters[id] = entPos_m - pointerInParent_m
                    }

                    let offset_m = grabOffsetMeters[id] ?? .zero
                    let newPos_m = pointerInParent_m + offset_m

                    // Write back to the store in CENTIMETERS
                    // Finalized tubes use standard transform like other primitives
                    store.update(id) { obj in
                        obj.transform.position = newPos_m * 100.0
                    }
                }
                .onEnded { value in
                    // Handle control point drag end - rebuild tube mesh
                    if value.entity.name.starts(with: "ControlPoint_"),
                       let indexStr = value.entity.name.split(separator: "_").last,
                       let index = Int(indexStr),
                       let selectedID = store.selectedID,
                       let worldRoot = self.worldRoot {
                        let cpID = "cp_\(index)"
                        grabOffsetMeters[cpID] = nil

                        // Update store with final control points immediately
                        store.update(selectedID) { obj in
                            obj.controlPoints = curveMode.controlPoints
                        }

                        // Force sync by invalidating hash (ensures tube rebuilds)
                        lastSyncHash = 0

                        // Rebuild tube mesh asynchronously (off main thread when possible)
                        Task { @MainActor in
                            // Remove old tube entity
                            if let oldTube = worldRoot.children.first(where: { $0.components[IDComponent.self]?.id == selectedID }) {
                                oldTube.removeFromParent()
                            }

                            // Create new tube entity with updated control points
                            if let obj = store.objects.first(where: { $0.id == selectedID }) {
                                let newTube = ModelEntity.primitiveEntity(for: obj)
                                newTube.name = obj.name
                                newTube.components.set(IDComponent(id: obj.id))
                                newTube.components.set(ControlPointsComponent(controlPoints: obj.controlPoints))
                                newTube.generateCollisionShapes(recursive: false)
                                newTube.components.set(InputTargetComponent())
                                newTube.transform.translation = .zero
                                newTube.transform.rotation = .init(angle: 0, axis: [0,1,0])
                                newTube.transform.scale = .one
                                if store.curveMode && !store.showTubeMesh {
                                    newTube.isEnabled = false
                                }
                                worldRoot.addChild(newTube)
                            }

                            // Update connecting lines
                            if let vizContainer = value.entity.parent {
                                vizContainer.children.filter { !$0.name.starts(with: "ControlPoint_") }.forEach { $0.removeFromParent() }
                                if curveMode.controlPoints.count >= 2 {
                                    for i in 0..<(curveMode.controlPoints.count - 1) {
                                        let start = curveMode.controlPoints[i] / 100.0
                                        let end = curveMode.controlPoints[i + 1] / 100.0
                                        let line = CurveVisualization.createLine(from: start, to: end, color: .systemGray.withAlphaComponent(0.3), thickness: 0.002)
                                        vizContainer.addChild(line)
                                    }
                                }
                            }
                        }
                        return
                    }
                    
                    // Handle ruler drag end
                    if value.entity.name == "FrozenRuler" || value.entity.parent?.name == "FrozenRuler" {
                        let rulerEntity = value.entity.name == "FrozenRuler" ? value.entity : value.entity.parent!
                        let rulerID = "ruler_\(ObjectIdentifier(rulerEntity).hashValue)"
                        grabOffsetMeters[rulerID] = nil
                        return
                    }
                    
                    guard !store.measurementMode else { return }
                    if let id = value.entity.components[IDComponent.self]?.id {
                        grabOffsetMeters[id] = nil
                    }
                }
        )

        // --- Gestures: scale ---
        .simultaneousGesture(
            MagnificationGesture()
                .targetedToAnyEntity()
                .onChanged { value in
                    // Disable in measurement mode
                    guard !store.measurementMode else { return }
                    
                    guard let id = value.entity.components[IDComponent.self]?.id else { return }
                    if pinchStartScale[id] == nil {
                        pinchStartScale[id] = currentObject(id)?.transform.scale ?? .one
                    }
                    let s0 = pinchStartScale[id] ?? .one
                    let s = Float(value.magnitude)
                    // Finalized tubes use standard transform like other primitives
                    store.update(id) { obj in
                        obj.transform.scale = s0 * SIMD3<Float>(repeating: s)
                    }
                }
                .onEnded { value in
                    if let id = value.entity.components[IDComponent.self]?.id {
                        pinchStartScale[id] = nil
                    }
                }
        )
        
        // --- Gestures: rotate ---
        .simultaneousGesture(
            RotateGesture3D()
                .targetedToAnyEntity()
                .onChanged { value in
                    // Disable in measurement mode
                    guard !store.measurementMode else { return }
                    
                    guard let id = value.entity.components[IDComponent.self]?.id else { return }
                    
                    // Store initial rotation on first frame
                    if rotationStart[id] == nil {
                        let currentRot = currentObject(id)?.transform.rotation ?? .zero
                        // Convert euler angles to quaternion
                        rotationStart[id] = simd_quatf(angle: currentRot.x, axis: [1,0,0]) *
                                           simd_quatf(angle: currentRot.y, axis: [0,1,0]) *
                                           simd_quatf(angle: currentRot.z, axis: [0,0,1])
                    }
                    
                    guard let startQuat = rotationStart[id] else { return }
                    
                    // Apply rotation delta
                    let deltaQuat = simd_quatf(value.rotation)
                    let newQuat = deltaQuat * startQuat
                    
                    // Convert back to euler angles for storage
                    let euler = newQuat.eulerAngles
                    
                    store.update(id) { obj in
                        obj.transform.rotation = euler
                    }
                }
                .onEnded { value in
                    if let id = value.entity.components[IDComponent.self]?.id {
                        rotationStart[id] = nil
                    }
                }
        )

        // --- Tap to create (DISABLED - was causing unwanted cylinder/torus creation) ---
        // .simultaneousGesture(
        //     SpatialTapGesture(count: 2).targetedToAnyEntity()
        //         .exclusively(before: SpatialTapGesture().targetedToAnyEntity())
        //         .onEnded { result in
        //             guard store.gestureCreationEnabled && !store.measurementMode else { return }
        //             switch result {
        //             case .first(let vDouble):
        //                 handleSpatialTapFor(kind: PrimitiveKind.torus, value: vDouble)
        //             case .second(let vSingle):
        //                 handleSpatialTap(vSingle)
        //             }
        //         }
        // )

        // --- Long press on a primitive: toggle its op (Add ⇄ Cut) ---
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.6)
                .targetedToAnyEntity()
                .onEnded { value in
                    guard store.gestureCreationEnabled && !store.measurementMode else { return }
                    // Ignore the invisible ground / non-models
                    if value.entity.name == "tapCatcher" { return }
                    // Only toggle if the entity is one of our primitives (has an IDComponent)
                    guard let id = value.entity.components[IDComponent.self]?.id else { return }

                    // Flip the op for that object
                    store.update(id) { obj in
                        obj.op = (obj.op == .add) ? .cut : .add
                    }
                }
        )
    }

    // Convenience: fetch current object by id
    private func currentObject(_ id: String) -> PMObject? {
        store.objects.first(where: { $0.id == id })
    }
    
    // Extract UUID from ruler entity name
    private func extractRulerID(from name: String) -> UUID? {
        guard name.starts(with: "Ruler_") else { return nil }
        let uuidString = name.replacingOccurrences(of: "Ruler_", with: "")
        return UUID(uuidString: uuidString)
    }
    
    // Calculate hash of scene state to detect when sync is needed
    private func calculateSceneHash() -> Int {
        var hasher = Hasher()
        for obj in store.objects {
            hasher.combine(obj.id)
            hasher.combine(obj.kind.rawValue)
            hasher.combine(obj.op.rawValue)
            hasher.combine(obj.transform.position.x)
            hasher.combine(obj.transform.position.y)
            hasher.combine(obj.transform.position.z)
            hasher.combine(obj.transform.scale.x)
            hasher.combine(obj.transform.scale.y)
            hasher.combine(obj.transform.scale.z)
            hasher.combine(obj.transform.rotation.x)
            hasher.combine(obj.transform.rotation.y)
            hasher.combine(obj.transform.rotation.z)
            // Hash params
            for (key, value) in obj.params.sorted(by: { $0.key < $1.key }) {
                hasher.combine(key)
                hasher.combine(value)
            }
            // Hash control points - check actual positions to detect changes
            if obj.kind == .tube && !obj.controlPoints.isEmpty {
                hasher.combine(obj.controlPoints.count)
                hasher.combine(obj.controlPoints.first!)
                hasher.combine(obj.controlPoints.last!)
                if obj.controlPoints.count > 2 {
                    hasher.combine(obj.controlPoints[obj.controlPoints.count / 2])
                }
            } else {
                hasher.combine(obj.controlPoints.count)
            }
        }
        hasher.combine(store.selectedID)
        hasher.combine(store.curveMode)
        hasher.combine(store.showTubeMesh)
        return hasher.finalize()
    }

    // Calculate hash of metaball state to detect when fusion preview needs rebuilding
    private func calculateFusionHash() -> Int {
        var hasher = Hasher()
        for obj in store.objects where obj.kind == .metaball {
            hasher.combine(obj.id)
            hasher.combine(obj.transform.position.x)
            hasher.combine(obj.transform.position.y)
            hasher.combine(obj.transform.position.z)
            hasher.combine(obj.params["r"] ?? 0)
            hasher.combine(obj.transform.scale.x)
            hasher.combine(obj.transform.scale.y)
            hasher.combine(obj.transform.scale.z)
        }
        return hasher.finalize()
    }

    // MARK: - Scene Synchronization
    func syncScene(root: Entity) {
        let storeIDs = Set(store.objects.map { $0.id })

        // Remove deleted (skip tapCatcher and special entities)
        for child in root.children where child.name != "tapCatcher" && !child.name.starts(with: "FrozenRuler") {
            if let id = child.components[IDComponent.self]?.id,
               !storeIDs.contains(id) {
                child.removeFromParent()
            }
        }

        // Add / update objects with modifiers
        for object in store.objects {
            // Apply modifiers to get all transforms
            let transforms = ModifierApplier.applyModifiers(object.modifiers, baseTransform: object.transform)
            
            // If object has modifiers, create multiple instances
            if transforms.count > 1 {
                syncModifiedObject(object, transforms: transforms, in: root)
            } else {
                // Single instance - normal behavior
                if let existing = root.children.first(where: { $0.components[IDComponent.self]?.id == object.id }) {
                    // Check if params changed (requiring mesh rebuild)
                    if needsMeshRebuild(entity: existing, for: object) {
                        // Rebuild entity with new mesh
                        let newEntity = ModelEntity.primitiveEntity(for: object)
                        newEntity.name = object.name
                        newEntity.components.set(IDComponent(id: object.id))
                        // Store control points for tubes to track changes
                        if object.kind == .tube {
                            newEntity.components.set(ControlPointsComponent(controlPoints: object.controlPoints))
                        }
                        // OPTIMIZATION: Only generate collision shapes once at creation
                        newEntity.generateCollisionShapes(recursive: false)
                        newEntity.components.set(InputTargetComponent())
                        updateEntity(newEntity, with: object)
                        
                        existing.removeFromParent()
                        root.addChild(newEntity)
                    } else {
                        // Just update transform/material (much faster)
                        updateEntity(existing, with: object)
                    }
                } else {
                    // New entity
                    let entity = ModelEntity.primitiveEntity(for: object)
                    entity.name = object.name
                    entity.components.set(IDComponent(id: object.id))
                    // Store control points for tubes to track changes
                    if object.kind == .tube {
                        entity.components.set(ControlPointsComponent(controlPoints: object.controlPoints))
                    }
                    // OPTIMIZATION: Use non-recursive collision generation
                    entity.generateCollisionShapes(recursive: false)
                    entity.components.set(InputTargetComponent())
                    updateEntity(entity, with: object)
                    root.addChild(entity)
                }
            }
        }
    }
    
    // Sync object with modifiers (creates multiple instances)
    private func syncModifiedObject(_ object: PMObject, transforms: [PMTransform], in root: Entity) {
        // Find or create container for modified instances
        let containerName = "ModifiedContainer_\(object.id)"
        var container = root.children.first(where: { $0.name == containerName })
        
        if container == nil {
            container = Entity()
            container?.name = containerName
            if let c = container {
                root.addChild(c)
            }
        }
        
        guard let container = container else { return }
        
        // Remove excess instances
        while container.children.count > transforms.count {
            if let lastChild = container.children.reversed().first {
                lastChild.removeFromParent()
            }
        }
        
        // Update or create instances
        for (index, transform) in transforms.enumerated() {
            if index < container.children.count {
                // Update existing instance
                if let instance = container.children[index] as? ModelEntity {
                    updateEntityTransform(instance, with: transform)
                }
            } else {
                // Create new instance
                let instance = ModelEntity.primitiveEntity(for: object)
                instance.name = "\(object.name)_\(index)"
                // Don't add ID component to instances - they're not selectable individually
                updateEntityTransform(instance, with: transform)
                container.addChild(instance)
            }
        }
    }
    
    // Update just the transform of an entity
    private func updateEntityTransform(_ entity: Entity, with transform: PMTransform) {
        entity.transform.translation = transform.position / 100.0
        entity.transform.rotation = simd_quatf(angle: transform.rotation.x, axis: [1,0,0]) *
            simd_quatf(angle: transform.rotation.y, axis: [0,1,0]) *
            simd_quatf(angle: transform.rotation.z, axis: [0,0,1])
        entity.transform.scale = transform.scale
    }
    
    // Check if object params changed, requiring mesh rebuild
    private func needsMeshRebuild(entity: Entity, for object: PMObject) -> Bool {
        // For now, compare the current mesh vertex count with expected
        // A more robust approach would store params in a component
        guard let model = entity as? ModelEntity,
              let _ = model.model?.mesh else {
            return true
        }
        
        // For tube primitives, check if control points changed
        if object.kind == .tube {
            // Check if control points changed by comparing with stored component
            if let storedPoints = entity.components[ControlPointsComponent.self]?.controlPoints {
                // Compare control points - rebuild if they differ
                if storedPoints.count != object.controlPoints.count {
                    return true
                }
                for (stored, current) in zip(storedPoints, object.controlPoints) {
                    if distance(stored, current) > 0.01 { // 0.01cm threshold for floating point comparison
                        return true
                    }
                }
                return false // Points are the same, no rebuild needed
            } else {
                // No component yet, need to create mesh
                return true
            }
        }
        
        // Simple heuristic: if object kind changed or mesh looks wrong, rebuild
        // In practice, params rarely change so this optimization helps significantly
        return false  // TODO: Could add a ParamsComponent to track this properly
    }

    func updateEntity(_ entity: Entity, with object: PMObject) {
        // Non-finalized tubes use absolute positioning via control points, not transform
        if object.kind == .tube && !object.isFinalized {
            // Keep tube at world origin - control points define position
            entity.transform.translation = .zero
            entity.transform.rotation = .init(angle: 0, axis: [0,1,0])
            entity.transform.scale = .one
            
            // Hide tube mesh if in curve mode and toggle is off
            if store.curveMode && !store.showTubeMesh {
                entity.isEnabled = false
            } else {
                entity.isEnabled = true
            }
            return
        }
        
        // Finalized tubes use standard transforms like other primitives
        // (falls through to regular transform code below)
        
        // Regular primitives - ensure they're enabled
        entity.isEnabled = true
        
        // cm → m for translation (non-tube primitives)
        let newTranslation = object.transform.position / 100.0
        let newRotation = simd_quatf(angle: object.transform.rotation.x, axis: [1,0,0]) *
            simd_quatf(angle: object.transform.rotation.y, axis: [0,1,0]) *
            simd_quatf(angle: object.transform.rotation.z, axis: [0,0,1])
        let newScale = object.transform.scale
        
        // Only update transform if it actually changed
        if entity.transform.translation != newTranslation {
            entity.transform.translation = newTranslation
        }
        if entity.transform.rotation != newRotation {
            entity.transform.rotation = newRotation
        }
        if entity.transform.scale != newScale {
            entity.transform.scale = newScale
        }

        // Update material based on operation, kind, and custom appearance
        if let model = entity as? ModelEntity {
            // Check if this is a finalized tube with custom appearance
            if object.kind == .tube && object.isFinalized && object.appearance.color != nil {
                // Use custom appearance
                let customColor = object.appearance.uiColor(fallback: .systemBlue)
                model.model?.materials = [SimpleMaterial(color: customColor, isMetallic: object.appearance.isMetallic)]
            } else {
                // Use operation-based colors
                let existingMat = model.model?.materials.first as? SimpleMaterial
                let needsUpdate: Bool
                
                if let existingMat = existingMat {
                    // Check if material needs updating
                    if object.op == .cut {
                        needsUpdate = existingMat.color.tint != UIColor.systemRed.withAlphaComponent(0.4)
                    } else if object.kind == .metaball {
                        needsUpdate = existingMat.color.tint != UIColor.systemTeal.withAlphaComponent(0.85)
                    } else {
                        needsUpdate = existingMat.color.tint != UIColor.systemBlue
                    }
                } else {
                    // No existing material, definitely need to set one
                    needsUpdate = true
                }
                
                if needsUpdate {
                    let color: UIColor = (object.op == .cut)
                        ? .systemRed.withAlphaComponent(0.4)
                        : (object.kind == .metaball ? .systemTeal.withAlphaComponent(0.85) : .systemBlue)
                    model.model?.materials = [SimpleMaterial(color: color, isMetallic: false)]
                }
            }
        }
    }
    

//    // Simple distance-threshold "merge" preview for metaballs.
//    // If the distance between two metaball centers is below mergeThresholdM,
//    // draw a bright pink capsule bridging them.
//    // Units: store = centimeters (cm) for positions, mm for r; scene = meters (m).
//    private func rebuildFusionPreview(in root: Entity) {
//        let name = kFusionContainerName
//
//        struct Ball { var c: SIMD3<Float>; var r: Float } // center(m), radius(m)
//
//        // 1) Gather metaballs (clamp radius ≥ 1 mm)
//        let balls: [Ball] = store.objects.compactMap { o in
//            guard o.kind == .metaball else { return nil }
//            let center_m = o.transform.position / 100.0                  // cm → m
//            let r_mm     = max(o.params["r"] ?? 0, 1)                    // ≥ 1 mm
//            let r_m      = r_mm / 1000.0                                 // mm → m
//            return Ball(c: center_m, r: r_m)
//        }
//
//        // 2) Ensure/clear container
//        let container: Entity
//        if let existing = root.findEntity(named: name) {
//            existing.children.forEach { $0.removeFromParent() }
//            container = existing
//        } else {
//            container = Entity()
//            container.name = name
//            root.addChild(container)
//        }
//
//        guard balls.count >= 2 else {
//            // With <2 balls, nothing to bridge; early out is fine
//            return
//        }
//
//        // ---- Simple merge rule: distance < threshold → draw a bridge ----
//        // You can tune this: try 0.03...0.10 (3–10 cm)
//        let mergeThresholdM: Float = 0.6  // 6 cm
//
//        #if os(visionOS)
//        let bridgeMat = UnlitMaterial(color: .systemPink.withAlphaComponent(0.85))
//        #else
//        let bridgeMat = SimpleMaterial(color: .systemPink.withAlphaComponent(0.85), isMetallic: false)
//        #endif
//
//        // Build a "capsule" from a cylinder + two spheres, bridging p0 → p1.
//        // radius = bridge thickness (meters).
//        func addBridge(from p0: SIMD3<Float>, to p1: SIMD3<Float>, radius: Float) {
//            var dir = p1 - p0
//            let d = simd_length(dir)
//            if d < 1e-6 { return }
//            dir /= d
//
//            // Cylinder height is the distance minus two caps; clamp >= 1 mm
//            let capR = max(radius, 0.001)
//            let cylH = max(d - 2 * capR, 0.001)
//
//            // Build pieces
//            let cyl = ModelEntity(mesh: .generateCylinder(height: cylH, radius: capR),
//                                  materials: [bridgeMat])
//            let capMesh = MeshResource.generateSphere(radius: capR)
//            let capA = ModelEntity(mesh: capMesh, materials: [bridgeMat])
//            let capB = ModelEntity(mesh: capMesh, materials: [bridgeMat])
//
//            // Assemble under a parent so we can orient/position once
//            let parent = Entity()
//            parent.addChild(cyl)
//            parent.addChild(capA)
//            parent.addChild(capB)
//
//            // Place cylinder so its local Y axis runs along the bridge
//            // Put caps at the ends along +Y / -Y in local space
//            cyl.position = SIMD3<Float>(0, 0, 0)
//            capA.position = SIMD3<Float>(0,  (cylH * 0.5), 0)
//            capB.position = SIMD3<Float>(0, -(cylH * 0.5), 0)
//
//            // Now orient parent so +Y aligns to world-space 'dir'
//            let yAxis = SIMD3<Float>(0, 1, 0)
//            let dot = simd_clamp(simd_dot(yAxis, dir), -1, 1)
//            if abs(dot - 1) < 1e-6 {
//                parent.orientation = simd_quatf(angle: 0, axis: yAxis)
//            } else if abs(dot + 1) < 1e-6 {
//                parent.orientation = simd_quatf(angle: .pi, axis: SIMD3<Float>(1, 0, 0))
//            } else {
//                let axis = simd_normalize(simd_cross(yAxis, dir))
//                let angle = acos(dot)
//                parent.orientation = simd_quatf(angle: angle, axis: axis)
//            }
//
//            // Midpoint position
//            parent.position = (p0 + p1) * 0.5
//
//            container.addChild(parent)
//        }
//
//
//        // 3) For each pair, if close enough → bridge them
//        for i in 0..<(balls.count - 1) {
//            for j in (i + 1)..<balls.count {
//                let bi = balls[i], bj = balls[j]
//                let d  = simd_length(bj.c - bi.c)
//                if d < mergeThresholdM {
//                    // Make bridge thickness proportional to smaller ball radius
//                    let bridgeRadius = max(min(bi.r, bj.r) * 0.45, 0.005) // ≥ 5 mm
//                    addBridge(from: bi.c, to: bj.c, radius: bridgeRadius)
//                }
//            }
//        }
//
//        // (Optional) draw a thin white frame around the region spanned by metaballs
//        /*
//        var minP = balls[0].c
//        var maxP = balls[0].c
//        for b in balls { minP = simd_min(minP, b.c); maxP = simd_max(maxP, b.c) }
//        let pad: Float = 0.02
//        minP -= SIMD3<Float>(repeating: pad)
//        maxP += SIMD3<Float>(repeating: pad)
//
//        let frame = Entity()
//        frame.position = (minP + maxP) * 0.5
//        let size = maxP - minP
//        let edge = 0.006
//        let mx = MeshResource.generateBox(size: [size.x, edge, edge])
//        let my = MeshResource.generateBox(size: [edge, size.y, edge])
//        let mz = MeshResource.generateBox(size: [edge, edge, size.z])
//        let edgeMat = UnlitMaterial(color: .white.withAlphaComponent(0.9))
//        for m in [mx, my, mz] {
//            let e = ModelEntity(mesh: m, materials: [edgeMat])
//            frame.addChild(e)
//        }
//        container.addChild(frame)
//        */
//    }
    

    
    // Simple distance-threshold "merge" preview for metaballs.
    // If the distance between two metaball centers is below mergeThresholdM,
    // draw a bright pink capsule bridging them.
    // Units: store = centimeters (cm) for positions, mm for r; scene = meters (m).
    private func rebuildFusionPreview(in root: Entity) {
        let name = kFusionContainerName


//        struct Ball { var c: SIMD3<Float>; var r: Float } // center (m), effective radius (m)
//
//        // 1) Gather metaballs (r in mm → m; include transform.scale)
//        let balls: [Ball] = store.objects.compactMap { o in
//            guard o.kind == .metaball else { return nil }
//
//            // position: cm → m
//            let center_m = o.transform.position / 100.0
//
//            // base radius from params: mm → m (clamp to ≥1 mm)
//            let r_mm = max(o.params["r"] ?? 0, 1)
//            let r_m  = r_mm / 1000.0
//
//            // include object scale (dimensionless). Use average as uniform proxy.
//            let s = o.transform.scale * 10   // scale * radius (m)
//            let sUniform = max(0.0001, (abs(s.x) + abs(s.y) + abs(s.z)) / 3.0)
//
//            // effective (visual) radius in meters
//            let r_eff_m = r_m * sUniform
//
//            return Ball(c: center_m, r: r_eff_m)
//        }
        
        struct Ball {
            var c: SIMD3<Float>   // center (m)
            var r: Float          // effective radius (m)
            var color: UIColor    // display color to reuse on bridges
        }

        let balls: [Ball] = store.objects.compactMap { o in
            guard o.kind == .metaball else { return nil }

            // position: cm → m
            let center_m = o.transform.position / 100.0

            // base radius (mm → m) + scale
            let r_mm = max(o.params["r"] ?? 0, 1)
            let r_m  = r_mm / 1000.0
            let s = o.transform.scale * 10   // scale * radius (m)addLiquidBridgeMeshTangent
            let sUniform = max(0.0001, (abs(s.x) + abs(s.y) + abs(s.z)) / 3.0)
            let r_eff_m = r_m * sUniform

            // match your existing object coloring (add = blue, cut = red)
            let color: UIColor = (o.op == .cut)
                ? .systemRed.withAlphaComponent(0.85)
                : .systemBlue.withAlphaComponent(0.85)

            return Ball(c: center_m, r: r_eff_m, color: color)
        }



        // 2) Ensure/clear container
        let container: Entity
        if let existing = root.findEntity(named: name) {
            existing.children.forEach { $0.removeFromParent() }
            container = existing
        } else {
            container = Entity()
            container.name = name
            root.addChild(container)
        }

        guard balls.count >= 2 else {
            // With <2 balls, nothing to bridge; early out is fine
            return
        }

        // ---- Simple merge rule: distance < threshold → draw a bridge ----
        let _ = kMergeThresholdM  // Use global threshold

        #if os(visionOS)
        let bridgeMat = SimpleMaterial(color: .systemTeal.withAlphaComponent(0.85), isMetallic: false)
        #else
        let bridgeMat = SimpleMaterial(color: .systemPink.withAlphaComponent(0.85), isMetallic: false)
        #endif

        
        
        // Tangent-continuous liquid bridge between two metaballs.
        // - p0, p1: sphere centers (m)
        // - r0, r1: sphere radii (m)
        // Uses: `bridgeMat` material and `container` entity in the caller's scope.
        func addLiquidBridgeMeshTangent(from p0: SIMD3<Float>, to p1: SIMD3<Float>, r0: Float, r1: Float) {
            var axis = p1 - p0
            let L = simd_length(axis)
            if L < 1e-6 { return }
            axis /= L

            // ---------- Attachment into spheres (trim) ----------
            // Go a little way INSIDE each sphere so the bridge overlaps;
            // this lets us match the sphere’s slope (C1 visual continuity).
            let attachFrac0: Float = 0.55   // 55% of radius inside sphere 0
            let attachFrac1: Float = 0.55   // 55% of radius inside sphere 1
            let a0 = min(r0 * attachFrac0, max(0.0, L * 0.45)) // clamp so we still have length
            let a1 = min(r1 * attachFrac1, max(0.0, L * 0.45))

            let rawRS0 = max(0.0, sqrt(max(0.0, r0 * r0 - a0 * a0)))
            let rawRS1 = max(0.0, sqrt(max(0.0, r1 * r1 - a1 * a1)))
            let rs0 = max(rawRS0, r0 * 0.25)   // ≥ 25% of sphere radius
            let rs1 = max(rawRS1, r1 * 0.25)

            // Segment we actually mesh
            let c0 = p0 + axis * a0
            let c1 = p1 - axis * a1
            let len = simd_length(c1 - c0)
            if len < 1e-5 { return }

            // ---------- Match end slopes (sphere tangent) ----------
            // For a sphere r(s) = sqrt(R^2 - s^2), dr/ds = -s / sqrt(R^2 - s^2).
            // At the cut planes s=a0 and s=a1 (measured from each sphere center):
            var m0 = (rs0 > 1e-6) ? (-a0 / rs0) : 0.0      // slope at start (dr/ds)
            var m1 = (rs1 > 1e-6) ? (+a1 / rs1) : 0.0      // slope at end
            // Tame extreme slopes so the tube doesn’t collapse:
            let slopeClamp: Float = 3.0
            m0 = simd_clamp(m0, -slopeClamp, slopeClamp)
            m1 = simd_clamp(m1, -slopeClamp, slopeClamp)

            // ---------- Radius profile via cubic Hermite ----------
            @inline(__always)
            func radius(at s: Float) -> Float {
                let t = simd_clamp(s / len, 0.0, 1.0)
                let t2 = t * t
                let t3 = t2 * t
                let h00 = ( 2.0 * t3 - 3.0 * t2 + 1.0)
                let h10 = (       t3 - 2.0 * t2 + t)
                let h01 = (-2.0 * t3 + 3.0 * t2)
                let h11 = (       t3 -       t2)
                var r = h00 * rs0 + h10 * (m0 * len) + h01 * rs1 + h11 * (m1 * len)

                // FIX: use a smooth belly (no rounding!)
                let bellyCore = 1.0 - abs(t - 0.5) * 2.0        // 0..1..0
                let bellyGain: Float = 0.20                      // make it pop a bit more
                r += bellyGain * min(rs0, rs1) * bellyCore

                // Safety floor so it never collapses to a line
                let minRadius: Float = min(rs0, rs1) * 0.12
                return max(minRadius, r)
            }

            // ---------- Orthonormal frame for rings ----------
            let worldUp = SIMD3<Float>(0, 1, 0)
            let tmp     = (abs(simd_dot(axis, worldUp)) < 0.95) ? worldUp : SIMD3<Float>(1, 0, 0)
            let xp      = simd_normalize(simd_cross(tmp, axis))
            let yp      = simd_normalize(simd_cross(axis, xp))

            // ---------- Tessellation ----------
            let radialSegments: Int = 36                      // around the tube
            let stepLen: Float = 0.018                        // ~1.8 cm ring spacing
            let lengthSegments: Int = max(8, min(80, Int(ceil(len / stepLen))))

            var positions: [SIMD3<Float>] = []
            var normals:   [SIMD3<Float>] = []
            positions.reserveCapacity((lengthSegments + 1) * (radialSegments + 1))
            normals.reserveCapacity(positions.capacity)

            // Build rings. For the very first and last ring, set normals to sphere normals.
            for i in 0...lengthSegments {
                let s = Float(i) / Float(lengthSegments) * len
                let center = c0 + axis * s
                let rt = radius(at: s)

                for j in 0...radialSegments {
                    let th: Float = (Float(j) / Float(radialSegments)) * 2.0 * Float.pi
                    let ringDir = cosf(th) * xp + sinf(th) * yp // unit in ring plane
                    let pos = center + ringDir * rt
                    positions.append(pos)

                    if i == 0 {
                        // Sphere-0 normal at the join → perfect tangent shading
                        normals.append(simd_normalize(pos - p0))
                    } else if i == lengthSegments {
                        // Sphere-1 normal at the join
                        normals.append(simd_normalize(pos - p1))
                    } else {
                        // Tube normal
                        normals.append(ringDir)
                    }
                }
            }

            // Indices
            var indices: [UInt32] = []
            indices.reserveCapacity(lengthSegments * radialSegments * 6)
            let stride = radialSegments + 1
            for i in 0..<lengthSegments {
                let r0 = i * stride
                let r1 = (i + 1) * stride
                for j in 0..<radialSegments {
                    let a = UInt32(r0 + j)
                    let b = UInt32(r0 + j + 1)
                    let c = UInt32(r1 + j)
                    let d = UInt32(r1 + j + 1)
                    indices.append(contentsOf: [a, b, d,  a, d, c])
                }
            }

            // Build mesh
            var desc = MeshDescriptor()
            desc.positions  = .init(positions)
            desc.normals    = .init(normals)
            desc.primitives = .triangles(indices)

            do {
                let mesh = try MeshResource.generate(from: [desc])
                let e = ModelEntity(mesh: mesh, materials: [bridgeMat])
                container.addChild(e)
            } catch {
                print("Tangent bridge mesh failed:", error.localizedDescription)
            }
        }



          // 6 cm



        for i in 0..<(balls.count - 1) {
            for j in (i + 1)..<balls.count {
                let bi = balls[i], bj = balls[j]
                let d  = simd_length(bj.c - bi.c)
                let mergeThresholdM = kMergeThresholdM   // your fixed constant
                if d < mergeThresholdM {
                    addLiquidBridgeMeshTangent(from: bi.c, to: bj.c, r0: bi.r, r1: bj.r)
                }
            }
        }




        // (Optional) draw a thin white frame around the region spanned by metaballs
        /*
        var minP = balls[0].c
        var maxP = balls[0].c
        for b in balls { minP = simd_min(minP, b.c); maxP = simd_max(maxP, b.c) }
        let pad: Float = 0.02
        minP -= SIMD3<Float>(repeating: pad)
        maxP += SIMD3<Float>(repeating: pad)

        let frame = Entity()
        frame.position = (minP + maxP) * 0.5
        let size = maxP - minP
        let edge = 0.006
        let mx = MeshResource.generateBox(size: [size.x, edge, edge])
        let my = MeshResource.generateBox(size: [edge, size.y, edge])
        let mz = MeshResource.generateBox(size: [edge, edge, size.z])
        let edgeMat = UnlitMaterial(color: .white.withAlphaComponent(0.9))
        for m in [mx, my, mz] {
            let e = ModelEntity(mesh: m, materials: [edgeMat])
            frame.addChild(e)
        }
        container.addChild(frame)
        */
    }






    // MARK: - Single-tap convenience → defaultCreateKind at hit point (meters)
    private func handleSpatialTap(_ value: EntityTargetValue<SpatialTapGesture.Value>) {
        handleSpatialTapFor(kind: store.defaultCreateKind, value: value)
    }

    // MARK: - Shared placer: convert LOCAL tap point → worldRoot (meters), then spawn
    private func handleSpatialTapFor(
        kind: PrimitiveKind,
        value: EntityTargetValue<SpatialTapGesture.Value>
    ) {
        guard let root = worldRoot else { return }

        // Tap point is in the tapped entity’s LOCAL space (meters)
        let lp = value[keyPath: \.location3D]
        let localH = SIMD4<Float>(Float(lp.x), Float(lp.y), Float(lp.z), 1)

        // LOCAL → worldRoot using the entity's transform matrix
        let M = value.entity.transformMatrix(relativeTo: root)
        var spawn_m = SIMD3<Float>((M * localH).x, (M * localH).y, (M * localH).z) // meters

        // If the invisible tap-catcher plane was hit, lift a hair to avoid z-fighting (2 cm)
        if value.entity.name == "tapCatcher" {
            spawn_m.y += 0.02
        }

        spawnPrimitive(kind: kind, atWorldMeters: spawn_m)
    }

    private func defaultSpawnPointInFrontOfHead(
        distance: Float = 0.5,
        verticalOffset: Float = -0.05
    ) -> SIMD3<Float> {
        if let head = headAnchor {
            let headPos: SIMD3<Float> = head.position(relativeTo: nil)
            let headOri: simd_quatf = head.orientation(relativeTo: nil)
            let forward = simd_normalize(headOri.act(SIMD3<Float>(0, 0, -1)))
            let up      = headOri.act(SIMD3<Float>(0, 1, 0))
            return headPos + forward * distance + up * verticalOffset
        } else {
            return SIMD3<Float>(0, 0, -distance)
        }
    }

    private func spawnPrimitive(kind: PrimitiveKind, atWorldMeters p_m: SIMD3<Float>) {
        let prevSelected = store.selectedID
        store.add(kind) // creates object (defaults to .add internally)

        let newID = store.selectedID ?? store.objects.last?.id ?? prevSelected
        if let id = newID {
            store.update(id) { obj in
                obj.transform.position = p_m * 100.0   // meters → centimeters
                obj.op = store.defaultCreateOp         // apply current boolean op
            }
            store.selectedID = id
        }
    }
}

// MARK: - Quaternion Helper
extension simd_quatf {
    /// Convert quaternion to Euler angles (XYZ order, in radians)
    var eulerAngles: SIMD3<Float> {
        // simd_quatf components: vector (x,y,z) and real (w)
        let qx = vector.x
        let qy = vector.y
        let qz = vector.z
        let qw = real
        
        // Roll (x-axis rotation)
        let sinr_cosp = 2.0 * (qw * qx + qy * qz)
        let cosr_cosp = 1.0 - 2.0 * (qx * qx + qy * qy)
        let roll = atan2(sinr_cosp, cosr_cosp)
        
        // Pitch (y-axis rotation)
        let sinp = 2.0 * (qw * qy - qz * qx)
        let pitch: Float
        if abs(sinp) >= 1 {
            pitch = copysign(.pi / 2, sinp)
        } else {
            pitch = asin(sinp)
        }
        
        // Yaw (z-axis rotation)
        let siny_cosp = 2.0 * (qw * qz + qx * qy)
        let cosy_cosp = 1.0 - 2.0 * (qy * qy + qz * qz)
        let yaw = atan2(siny_cosp, cosy_cosp)
        
        return SIMD3<Float>(roll, pitch, yaw)
    }
}

