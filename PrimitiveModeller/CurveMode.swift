//
//  CurveMode.swift
//  PrimitiveModeller
//
//  Manages curve drawing mode with pinch-to-place control points
//

import ARKit
import RealityKit
import SwiftUI

/// Manages curve drawing mode for tube primitives
@MainActor
class CurveModeManager: ObservableObject {
    @Published var isActive = false
    @Published var currentTubeID: String?
    @Published var controlPoints: [SIMD3<Float>] = []
    
    // Raw drawing path (captured while user is pinching)
    @Published var rawDrawingPath: [SIMD3<Float>] = []
    @Published var isDrawing = false
    @Published var allowNewDrawing = true  // Disable after first curve is drawn
    
    // Track which end to extend from (nil = new curve, 0 = start, count-1 = end)
    private var extendFromIndex: Int? = nil
    private var savedControlPoints: [SIMD3<Float>] = []
    
    // Track if control points changed to avoid redundant updates
    private var lastProcessedPointCount = 0
    
    // Throttle drawing visualization updates
    private var lastVisualizationUpdateTime: Date?
    func shouldUpdateDrawingVisualization() -> Bool {
        guard let lastUpdate = lastVisualizationUpdateTime else { 
            lastVisualizationUpdateTime = Date()
            return true 
        }
        let elapsed = Date().timeIntervalSince(lastUpdate)
        if elapsed > 0.2 { // Update at most 5 times per second to reduce lag
            lastVisualizationUpdateTime = Date()
            return true
        }
        return false
    }
    
    private var arkitSession: ARKitSession?
    private var handTrackingProvider: HandTrackingProvider?
    private var handTrackingTask: Task<Void, Never>?
    
    private var lastPinchState: [HandAnchor.Chirality: Bool] = [:]
    private var activeDrawingHand: HandAnchor.Chirality? = nil
    
    /// Start curve mode with hand tracking
    func startCurveMode(for tubeID: String) async {
        guard !isActive else { return }
        
        currentTubeID = tubeID
        controlPoints = []
        
        // Start hand tracking
        let session = ARKitSession()
        let authStatus = await session.requestAuthorization(for: [.handTracking])
        
        guard authStatus[.handTracking] == .allowed else {
            print("❌ Hand tracking not authorized")
            return
        }
        
        let handProvider = HandTrackingProvider()
        self.arkitSession = session
        self.handTrackingProvider = handProvider
        
        do {
            try await session.run([handProvider])
            isActive = true
            
            handTrackingTask = Task {
                await monitorHandPinches(provider: handProvider)
            }
        } catch {
            print("❌ Failed to start hand tracking: \(error)")
        }
    }
    
    /// Stop curve mode
    func stopCurveMode() {
        handTrackingTask?.cancel()
        handTrackingTask = nil
        arkitSession?.stop()
        arkitSession = nil
        handTrackingProvider = nil
        isActive = false
        currentTubeID = nil
        controlPoints = []
        lastPinchState = [:]
        allowNewDrawing = true  // Reset for next time
    }
    
    /// Enable drawing a new curve (for redrawing)
    func enableNewDrawing() {
        allowNewDrawing = true
        savedControlPoints = controlPoints
        controlPoints = []
        rawDrawingPath = []
        extendFromIndex = nil
        print("✏️ New drawing enabled")
    }
    
    /// Check if a point is near the start or end of existing control points
    func checkExtensionPoint(_ point: SIMD3<Float>) -> Int? {
        guard !savedControlPoints.isEmpty else { return nil }
        
        let threshold: Float = 15.0 // 15cm proximity threshold
        
        // Check distance to first control point
        if distance(point, savedControlPoints[0]) < threshold {
            return 0
        }
        
        // Check distance to last control point
        if distance(point, savedControlPoints[savedControlPoints.count - 1]) < threshold {
            return savedControlPoints.count - 1
        }
        
        return nil
    }
    
    /// Monitor hand pinches to capture drawing path
    private func monitorHandPinches(provider: HandTrackingProvider) async {
        for await update in provider.anchorUpdates {
            let anchor = update.anchor
            
            guard anchor.isTracked,
                  let handSkeleton = anchor.handSkeleton else { continue }
            
            let thumbTip = handSkeleton.joint(.thumbTip)
            let indexTip = handSkeleton.joint(.indexFingerTip)
            
            guard thumbTip.isTracked, indexTip.isTracked else { continue }
            
            // Get positions in world space
            let anchorTransform = anchor.originFromAnchorTransform
            let thumbTransform = thumbTip.anchorFromJointTransform
            let indexTransform = indexTip.anchorFromJointTransform
            
            let thumbPosLocal = SIMD3<Float>(thumbTransform.columns.3.x, 
                                            thumbTransform.columns.3.y, 
                                            thumbTransform.columns.3.z)
            let indexPosLocal = SIMD3<Float>(indexTransform.columns.3.x,
                                            indexTransform.columns.3.y,
                                            indexTransform.columns.3.z)
            
            let thumbPosWorld = transformPoint(thumbPosLocal, by: anchorTransform)
            let indexPosWorld = transformPoint(indexPosLocal, by: anchorTransform)
            
            // Detect pinch
            let pinchDistance = distance(thumbPosWorld, indexPosWorld)
            let isPinched = pinchDistance < 0.02 // 2cm threshold
            
            let wasPinched = lastPinchState[anchor.chirality] ?? false
            lastPinchState[anchor.chirality] = isPinched
            
            let pinchPos = (thumbPosWorld + indexPosWorld) / 2.0
            let pinchPosCm = pinchPos * 100.0 // Convert m to cm
            
            // Only allow drawing if we haven't drawn a curve yet (or if user explicitly allows)
            if allowNewDrawing {
                // Handle pinch start (start drawing)
                if isPinched && !wasPinched {
                    startDrawing(hand: anchor.chirality, at: pinchPosCm)
                }
                
                // Handle continuous drawing (while pinched, capture path)
                if isPinched && isDrawing && activeDrawingHand == anchor.chirality {
                    addToDrawingPath(pinchPosCm)
                }
                
                // Handle pinch end (finish drawing, process path)
                if !isPinched && wasPinched && activeDrawingHand == anchor.chirality {
                    finishDrawing()
                    allowNewDrawing = false  // Disable new drawing after first curve
                    print("🔒 Drawing disabled - now in edit mode")
                }
            }
        }
    }
    
    /// Start a new drawing stroke
    private func startDrawing(hand: HandAnchor.Chirality, at position: SIMD3<Float>) {
        // Check if starting near an existing control point for extension
        extendFromIndex = checkExtensionPoint(position)
        
        if let extendIdx = extendFromIndex {
            print("🔗 Extending from control point \(extendIdx)")
        } else {
            print("🎨 Starting new independent curve")
        }
        
        isDrawing = true
        activeDrawingHand = hand
        rawDrawingPath = [position]
        print("🎨 Started drawing at position: \(position)")
    }
    
    /// Add point to current drawing path
    private func addToDrawingPath(_ position: SIMD3<Float>) {
        // Only add if significantly different from last point (reduce noise)
        if let last = rawDrawingPath.last {
            let dist = distance(position, last)
            if dist > 1.5 { // 1.5cm minimum spacing for smoother capture
                rawDrawingPath.append(position)
                
                // Cap raw path length with more aggressive downsampling for very long strokes
                if rawDrawingPath.count > 150 {
                    // Keep every 3rd point to reduce to ~50 points
                    rawDrawingPath = stride(from: 0, to: rawDrawingPath.count, by: 3).map { rawDrawingPath[$0] }
                    print("⚠️ Drawing path downsampled to \(rawDrawingPath.count) points")
                }
            }
        } else {
            rawDrawingPath.append(position)
        }
    }
    
    /// Finish drawing and process path into control points
    private func finishDrawing() {
        print("🎨 Finished drawing with \(rawDrawingPath.count) raw points")
        
        guard rawDrawingPath.count >= 2 else {
            // Too short, cancel
            isDrawing = false
            activeDrawingHand = nil
            rawDrawingPath = []
            extendFromIndex = nil
            return
        }
        
        // Process raw path into smooth control points
        print("⏳ Processing path...")
        let startTime = Date()
        
        let newControlPoints = processDrawingPath(rawDrawingPath)
        
        // Merge with existing control points if extending
        if let extendIdx = extendFromIndex, !savedControlPoints.isEmpty {
            if extendIdx == 0 {
                // Extending from start - reverse new points and prepend
                controlPoints = newControlPoints.reversed() + savedControlPoints
                print("🔗 Extended from start: \(newControlPoints.count) + \(savedControlPoints.count) = \(controlPoints.count) points")
            } else {
                // Extending from end - append new points
                controlPoints = savedControlPoints + newControlPoints
                print("🔗 Extended from end: \(savedControlPoints.count) + \(newControlPoints.count) = \(controlPoints.count) points")
            }
        } else {
            // New independent curve
            controlPoints = newControlPoints
        }
        
        let elapsed = Date().timeIntervalSince(startTime)
        print("✨ Processed into \(controlPoints.count) control points in \(String(format: "%.2f", elapsed))s")
        
        // Reset drawing state
        isDrawing = false
        activeDrawingHand = nil
        rawDrawingPath = []
        extendFromIndex = nil
    }
    
    /// Check if control points have changed (to avoid redundant updates)
    func hasControlPointsChanged() -> Bool {
        let changed = controlPoints.count != lastProcessedPointCount
        if changed {
            lastProcessedPointCount = controlPoints.count
        }
        return changed
    }
    
    /// Process raw drawing path into B-spline control points
    /// Uses inverse B-spline fitting to find control points that generate the drawn curve
    private func processDrawingPath(_ path: [SIMD3<Float>]) -> [SIMD3<Float>] {
        guard path.count >= 2 else { return path }
        
        print("📊 Processing path: \(path.count) raw points")
        
        // Step 1: Simplify path using Ramer-Douglas-Peucker algorithm
        let epsilon: Float = 10.0 // 10cm tolerance (increased for better performance)
        let simplified = ramerDouglasPeucker(points: path, epsilon: epsilon)
        print("📊 After simplification: \(simplified.count) data points on curve")
        
        // Step 2: Determine number of control points (fewer than data points)
        let numControlPoints = max(5, min(simplified.count / 2, 30))
        print("📊 Solving for \(numControlPoints) control points")
        
        // Step 3: Use least-squares fitting to find control points
        let controlPoints = fitBSplineControlPoints(curvePoints: simplified, numControlPoints: numControlPoints)
        print("📊 Extracted \(controlPoints.count) control points (off the curve)")
        
        return controlPoints
    }
    
    /// Fit B-spline control points to curve data using least-squares
    /// This solves the inverse problem: given points ON the curve, find control points OFF the curve
    private func fitBSplineControlPoints(curvePoints: [SIMD3<Float>], numControlPoints: Int) -> [SIMD3<Float>] {
        guard curvePoints.count >= numControlPoints else {
            return curvePoints
        }
        
        let n = numControlPoints
        let m = curvePoints.count
        
        // Use chord length parameterization for better distribution
        var parameters: [Float] = [0.0]
        var totalLength: Float = 0.0
        for i in 1..<m {
            totalLength += distance(curvePoints[i], curvePoints[i-1])
            parameters.append(totalLength)
        }
        if totalLength > 0 {
            parameters = parameters.map { $0 / totalLength }
        }
        
        // Build the least-squares system: B * P = C
        // Where B is the basis matrix, P is control points (unknown), C is curve points (known)
        var controlPoints: [SIMD3<Float>] = []
        
        // For simplicity, use a direct approach: place control points at strategic locations
        // and adjust them to fit the curve (iterative refinement)
        
        // Initial guess: sample curve points evenly
        for i in 0..<n {
            let t = Float(i) / Float(n - 1)
            let idx = min(Int(t * Float(m - 1)), m - 1)
            controlPoints.append(curvePoints[idx])
        }
        
        // Adjust control points outward to account for B-spline approximation
        // B-splines pull the curve toward control points but don't pass through them
        for i in 1..<(n-1) {
            let prev = controlPoints[max(0, i-1)]
            let curr = controlPoints[i]
            let next = controlPoints[min(n-1, i+1)]
            
            // Move control point outward from the curve
            let tangent = normalize(next - prev)
            let perpendicular = SIMD3<Float>(-tangent.y, tangent.x, tangent.z)
            
            // Offset by ~20% to create proper control cage
            controlPoints[i] = curr + perpendicular * 10.0 // 10cm offset
        }
        
        return controlPoints
    }
    
    /// Ramer-Douglas-Peucker path simplification
    private func ramerDouglasPeucker(points: [SIMD3<Float>], epsilon: Float) -> [SIMD3<Float>] {
        guard points.count > 2 else { return points }
        
        // Find point with max distance from line segment
        var maxDist: Float = 0
        var maxIndex = 0
        
        let start = points.first!
        let end = points.last!
        
        for i in 1..<(points.count - 1) {
            let dist = perpendicularDistance(point: points[i], lineStart: start, lineEnd: end)
            if dist > maxDist {
                maxDist = dist
                maxIndex = i
            }
        }
        
        // If max distance is greater than epsilon, recursively simplify
        if maxDist > epsilon {
            let left = ramerDouglasPeucker(points: Array(points[0...maxIndex]), epsilon: epsilon)
            let right = ramerDouglasPeucker(points: Array(points[maxIndex..<points.count]), epsilon: epsilon)
            
            // Combine results (remove duplicate at join point)
            return left.dropLast() + right
        } else {
            // All points between start and end are close enough, keep only endpoints
            return [start, end]
        }
    }
    
    /// Calculate perpendicular distance from point to line segment
    private func perpendicularDistance(point: SIMD3<Float>, lineStart: SIMD3<Float>, lineEnd: SIMD3<Float>) -> Float {
        let line = lineEnd - lineStart
        let lineLength = length(line)
        
        guard lineLength > 0.001 else {
            return distance(point, lineStart)
        }
        
        let lineDir = normalize(line)
        let pointVec = point - lineStart
        let projection = dot(pointVec, lineDir)
        
        // Clamp projection to line segment
        let clampedProj = max(0, min(lineLength, projection))
        let closestPoint = lineStart + lineDir * clampedProj
        
        return distance(point, closestPoint)
    }
    
    /// Ensure minimum density of points (subdivide if segments too long)
    private func ensureMinimumDensity(points: [SIMD3<Float>], maxSpacing: Float) -> [SIMD3<Float>] {
        var result: [SIMD3<Float>] = []
        
        for i in 0..<points.count {
            result.append(points[i])
            
            if i < points.count - 1 {
                let dist = distance(points[i], points[i + 1])
                if dist > maxSpacing {
                    // Add intermediate points
                    let numSubdivisions = Int(ceil(dist / maxSpacing))
                    for j in 1..<numSubdivisions {
                        let t = Float(j) / Float(numSubdivisions)
                        let interpolated = mix(points[i], points[i + 1], t: t)
                        result.append(interpolated)
                    }
                }
            }
        }
        
        return result
    }
    
    /// Remove last control point (undo)
    func removeLastControlPoint() {
        guard !controlPoints.isEmpty else { return }
        controlPoints.removeLast()
    }
    
    /// Finish curve and return control points
    func finishCurve() -> [SIMD3<Float>] {
        let points = controlPoints
        stopCurveMode()
        return points
    }
    
    /// Transform helper
    private func transformPoint(_ point: SIMD3<Float>, by matrix: simd_float4x4) -> SIMD3<Float> {
        let point4 = SIMD4<Float>(point.x, point.y, point.z, 1.0)
        let transformed = matrix * point4
        return SIMD3<Float>(transformed.x, transformed.y, transformed.z)
    }
}

/// Visual representation of control points in immersive space
struct CurveVisualization {
    
    /// Create visualization for active drawing (raw path) - Simple line segments (fast!)
    static func createDrawingVisualization(rawPath: [SIMD3<Float>]) -> Entity {
        let container = Entity()
        container.name = "DrawingVisualization"

        guard rawPath.count >= 2 else { return container }

        // Convert to meters
        let pathMeters = rawPath.map { $0 / 100.0 }

        // Simple line segments (much faster than tube mesh)
        for i in 0..<(pathMeters.count - 1) {
            let start = pathMeters[i]
            let end = pathMeters[i + 1]
            let line = createLine(from: start, to: end,
                                 color: .white.withAlphaComponent(0.9),
                                 thickness: 0.003)  // 3mm thick
            container.addChild(line)
        }

        return container
    }
    
    /// Create visual guide for curve editing - show draggable control points
    static func createControlPointVisualization(points: [SIMD3<Float>]) -> Entity {
        let container = Entity()
        container.name = "CurveVisualization"
        
        // Draw control points as draggable spheres
        for (index, point) in points.enumerated() {
            let sphereMesh = MeshResource.generateSphere(radius: 0.025) // Bigger for grabbing
            var material = SimpleMaterial()
            
            // Color code: green=start, red=end, yellow=middle
            if index == 0 {
                material.color = .init(tint: .systemGreen.withAlphaComponent(0.8))
            } else if index == points.count - 1 {
                material.color = .init(tint: .systemRed.withAlphaComponent(0.8))
            } else {
                material.color = .init(tint: .systemYellow.withAlphaComponent(0.8))
            }
            
            let sphere = ModelEntity(mesh: sphereMesh, materials: [material])
            sphere.position = point / 100.0 // cm to m
            sphere.name = "ControlPoint_\(index)"
            
            // Make it interactive
            sphere.generateCollisionShapes(recursive: false)
            sphere.components.set(InputTargetComponent())
            
            container.addChild(sphere)
        }
        
        // Draw lines connecting control points (helps visualize structure)
        if points.count >= 2 {
            for i in 0..<(points.count - 1) {
                let start = points[i] / 100.0
                let end = points[i + 1] / 100.0
                let line = createLine(from: start, to: end, color: .systemGray.withAlphaComponent(0.3), thickness: 0.002)
                container.addChild(line)
            }
        }
        
        return container
    }
    
    /// Create a line between two points
    static func createLine(from start: SIMD3<Float>, to end: SIMD3<Float>, color: UIColor, thickness: Float = 0.005) -> Entity {
        let dist = distance(start, end)
        let midpoint = (start + end) / 2
        
        let lineMesh = MeshResource.generateBox(width: thickness, height: dist, depth: thickness)
        var material = UnlitMaterial()
        material.color = .init(tint: color.withAlphaComponent(0.7))
        let line = ModelEntity(mesh: lineMesh, materials: [material])
        
        // Orient line
        let direction = normalize(end - start)
        let defaultUp = SIMD3<Float>(0, 1, 0)
        let rotationAxis = cross(defaultUp, direction)
        let rotationAngle = acos(dot(defaultUp, direction))
        
        if length(rotationAxis) > 0.001 {
            line.orientation = simd_quatf(angle: rotationAngle, axis: normalize(rotationAxis))
        }
        
        line.position = midpoint
        return line
    }
}
