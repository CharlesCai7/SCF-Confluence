//
//  Exporter.swift
//  PrimitiveModeller
//
//  Created by Interactive 3D Design on 2/10/25.
//


import Foundation
import simd

enum Exporter {
    static func writeTemp(text: String, suggested: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(suggested)
        try text.data(using: .utf8)?.write(to: url, options: .atomic)
        return url
    }

    static func scadNumber(_ v: Float, p: Int = 4) -> String { String(format: "%0.*f", p, v) }

    static func primitive(_ o: PMObject) -> String {
        switch o.kind {
        case .cube:
            let sx=o.params["sx", default:20], sy=o.params["sy", default:20], sz=o.params["sz", default:20]
            return "cube([\(scadNumber(sx)), \(scadNumber(sy)), \(scadNumber(sz))], center=true);"
        case .sphere:
            let r=o.params["r", default:10]; return "sphere(r=\(scadNumber(r)));"
        case .cylinder:
            let r=o.params["r", default:8], h=o.params["h", default:20]
            return "cylinder(r=\(scadNumber(r)), h=\(scadNumber(h)), center=true);"
        case .cone:
            let r1=o.params["r1", default:10], r2=o.params["r2", default:2], h=o.params["h", default:20]
            return "cylinder(r1=\(scadNumber(r1)), r2=\(scadNumber(r2)), h=\(scadNumber(h)), center=true);"
        case .torus:
            let R=o.params["R", default:12], r=o.params["r", default:4]
            return "rotate([90, 0, 0]) rotate_extrude(){ translate([\(scadNumber(R)),0,0]) circle(r=\(scadNumber(r))); }"
        case .metaball:
            let r = o.params["r", default: 12]
            // For now, export as a plain sphere (mm). Later we can emit an isosurface.
            return "sphere(r=\(scadNumber(r)));"
        case .tube:
            return exportTube(o)
        }
        
    }
    
    /// Export tube primitive using BOSL2 NURBS library
    static func exportTube(_ o: PMObject) -> String {
        let r = o.params["r", default: 5]
        
        guard o.controlPoints.count >= 2 else {
            // Fallback to sphere
            return "sphere(r=\(scadNumber(r)));"
        }
        
        // Format control points for BOSL2
        var controlPointsStr = "[\n"
        for (index, point) in o.controlPoints.enumerated() {
            let comma = index < o.controlPoints.count - 1 ? "," : ""
            // Swap Y and Z coordinates for OpenSCAD coordinate system
            controlPointsStr += "    [\(scadNumber(point.x)), \(scadNumber(point.z)), \(scadNumber(point.y))]\(comma)\n"
        }
        controlPointsStr += "]"
        
        // Determine appropriate degree (typically 3 for cubic B-spline)
        let degree = min(3, o.controlPoints.count - 1)
        
        var code = "// Tube along B-spline curve\n"
        code += "// Control points:\n"
        code += "control_points = \(controlPointsStr);\n\n"
        code += "// Generate the curve using BOSL2 NURBS\n"
        code += "curve_pts = nurbs_curve(control=control_points, degree=\(degree));\n\n"
        code += "// Render as tube\n"
        code += "stroke(curve_pts, width=\(scadNumber(r * 2)));"
        
        return code
    }

    static func transform(_ t: PMTransform) -> String {
        var out = ""
        if length(t.position) > 0.0001 { out += "translate([\(scadNumber(t.position.x)), \(scadNumber(t.position.z)), \(scadNumber(t.position.y))]) " }
        if length(t.rotation) > 0.0001 {
            let d = t.rotation * (180.0/Float.pi)
            out += "rotate([\(scadNumber(d.x)), \(scadNumber(d.z)), \(scadNumber(d.y))]) "
        }
        if abs(t.scale.x-1)>0.0001 || abs(t.scale.y-1)>0.0001 || abs(t.scale.z-1)>0.0001 {
            out += "scale([\(scadNumber(t.scale.x)), \(scadNumber(t.scale.z)), \(scadNumber(t.scale.y))]) "
        }
        return out
    }

    static func label(_ name: String, id: String) -> String {
        let base = name.trimmingCharacters(in: .whitespacesAndNewlines)
        .applyingTransform(.toLatin, reverse: false) ?? name
        let safe = base.replacingOccurrences(of: "[^A-Za-z0-9_]", with: "_", options: .regularExpression)
        let lead = safe.first?.isLetter == true || safe.first == "_" ? safe : "n_" + safe
        return lead + "_" + String(id.prefix(4))
    }

    static func entry(_ o: PMObject) -> String {
        let comment = "// \(label(o.name, id: o.id)) (\(o.kind.rawValue)\(o.op == .cut ? " • cut" : ""))\n"
        
        // If object has modifiers, wrap in modifier code
        if !o.modifiers.isEmpty {
            return comment + wrapWithModifiers(o.modifiers, content: transform(o.transform) + primitive(o))
        }
        
        return comment + transform(o.transform) + primitive(o)
    }
    
    // Generate OpenSCAD code for modifiers
    static func wrapWithModifiers(_ modifiers: [Modifier], content: String) -> String {
        var result = content
        
        for modifier in modifiers.reversed() {  // Apply in reverse order for proper nesting
            result = applyModifierCode(modifier, to: result)
        }
        
        return result
    }
    
    static func applyModifierCode(_ modifier: Modifier, to content: String) -> String {
        switch modifier {
        case .array(let arrayMod):
            return arrayModifierCode(arrayMod, content: content)
        case .deform(let deformMod):
            return deformModifierCode(deformMod, content: content)
        }
    }
    
    static func arrayModifierCode(_ modifier: ArrayModifier, content: String) -> String {
        switch modifier.type {
        case .linearArray:
            let spacing = modifier.spacing
            return """
            for (i = [0:\(modifier.count-1)]) {
              translate([i*\(scadNumber(spacing.x)), i*\(scadNumber(spacing.z)), i*\(scadNumber(spacing.y))]) \(content)
            }
            """
            
        case .circularArray:
            let angleStep = 360.0 / Float(modifier.count)
            let radius = modifier.radius
            return """
            for (i = [0:\(modifier.count-1)]) {
              rotate([0, i*\(scadNumber(angleStep)), 0]) translate([\(scadNumber(radius)), 0, 0]) \(content)
            }
            """
            
        case .gridArray:
            let grid = modifier.gridSize
            let spacing = modifier.spacing
            return """
            for (x = [0:\(grid.x-1)]) {
              for (y = [0:\(grid.y-1)]) {
                for (z = [0:\(grid.z-1)]) {
                  translate([x*\(scadNumber(spacing.x)), z*\(scadNumber(spacing.z)), y*\(scadNumber(spacing.y))]) \(content)
                }
              }
            }
            """
            
        default:
            return content
        }
    }
    
    static func deformModifierCode(_ modifier: DeformModifier, content: String) -> String {
        // Note: OpenSCAD doesn't have built-in twist/bend/taper
        // These would need custom modules or approximation with multiple instances
        // For now, just add a comment
        return "// Deform modifier (\(modifier.type.rawValue)) - requires custom implementation\n" + content
    }

    static func exportSCAD(objects: [PMObject]) -> String {
        let adds = objects.filter{ $0.op != .cut }
        let cuts = objects.filter{ $0.op == .cut }
        
        // Check if any tube primitives exist to determine if we need BOSL2 includes
        let hasTubes = objects.contains { $0.kind == .tube && $0.controlPoints.count >= 2 }
        
        // Header with BOSL2 includes if needed
        var header = "// Generated by PrimitiveModeler\n"
        if hasTubes {
            header += "// Requires BOSL2 library: https://github.com/BelfrySCAD/BOSL2\n\n"
            header += "include <BOSL2/std.scad>\n"
            header += "include <BOSL2/nurbs.scad>\n\n"
        }
        
        if adds.isEmpty && !cuts.isEmpty {
            return header + "// (No base object to subtract from)\n// Mark at least one object as Add (union)."
        }
        let addLines = adds.map(entry).joined(separator: "\n    ")
        let cutLines = cuts.map(entry).joined(separator: "\n    ")
        if !cuts.isEmpty {
            return header + "difference(){\n  union(){\n    \(addLines)\n  }\n  union(){\n    \(cutLines)\n  }\n}"
        }
        return header + "union(){\n  \(addLines)\n}"
    }
}
