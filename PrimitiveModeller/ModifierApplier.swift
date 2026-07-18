//
//  ModifierApplier.swift
//  PrimitiveModeller
//
//  Applies modifiers to generate multiple instances of primitives
//

import Foundation
import RealityKit
import simd

struct ModifierApplier {
    
    /// Apply all modifiers to an object and return array of transforms
    static func applyModifiers(_ modifiers: [Modifier], baseTransform: PMTransform) -> [PMTransform] {
        var transforms = [baseTransform]
        
        for modifier in modifiers {
            transforms = applyModifier(modifier, to: transforms)
        }
        
        return transforms
    }
    
    /// Apply a single modifier to existing transforms
    private static func applyModifier(_ modifier: Modifier, to transforms: [PMTransform]) -> [PMTransform] {
        switch modifier {
        case .array(let arrayMod):
            return applyArrayModifier(arrayMod, to: transforms)
        case .deform(let deformMod):
            return applyDeformModifier(deformMod, to: transforms)
        }
    }
    
    // MARK: - Array Modifiers
    
    private static func applyArrayModifier(_ modifier: ArrayModifier, to transforms: [PMTransform]) -> [PMTransform] {
        switch modifier.type {
        case .linearArray:
            return applyLinearArray(modifier, to: transforms)
        case .circularArray:
            return applyCircularArray(modifier, to: transforms)
        case .gridArray:
            return applyGridArray(modifier, to: transforms)
        default:
            return transforms
        }
    }
    
    private static func applyLinearArray(_ modifier: ArrayModifier, to transforms: [PMTransform]) -> [PMTransform] {
        var result: [PMTransform] = []
        
        for baseTransform in transforms {
            for i in 0..<modifier.count {
                var t = baseTransform
                let offset = modifier.spacing * Float(i)
                t.position += offset
                result.append(t)
            }
        }
        
        return result
    }
    
    private static func applyCircularArray(_ modifier: ArrayModifier, to transforms: [PMTransform]) -> [PMTransform] {
        var result: [PMTransform] = []
        
        let angleStep = (2.0 * Float.pi) / Float(modifier.count)
        
        for baseTransform in transforms {
            for i in 0..<modifier.count {
                var t = baseTransform
                let angle = angleStep * Float(i)
                
                // Rotate around the axis
                let radius = modifier.radius
                
                // Calculate position on circle (assuming Y-up axis by default)
                if modifier.axis.y > 0.9 {
                    // Y-axis rotation (horizontal circle)
                    t.position.x += cos(angle) * radius
                    t.position.z += sin(angle) * radius
                    t.rotation.y += angle
                } else if modifier.axis.x > 0.9 {
                    // X-axis rotation (vertical circle in YZ plane)
                    t.position.y += cos(angle) * radius
                    t.position.z += sin(angle) * radius
                    t.rotation.x += angle
                } else {
                    // Z-axis rotation (vertical circle in XY plane)
                    t.position.x += cos(angle) * radius
                    t.position.y += sin(angle) * radius
                    t.rotation.z += angle
                }
                
                result.append(t)
            }
        }
        
        return result
    }
    
    private static func applyGridArray(_ modifier: ArrayModifier, to transforms: [PMTransform]) -> [PMTransform] {
        var result: [PMTransform] = []
        
        let gridSize = modifier.gridSize
        let spacing = modifier.spacing
        
        for baseTransform in transforms {
            for x in 0..<gridSize.x {
                for y in 0..<gridSize.y {
                    for z in 0..<gridSize.z {
                        var t = baseTransform
                        t.position.x += Float(x) * spacing.x
                        t.position.y += Float(y) * spacing.y
                        t.position.z += Float(z) * spacing.z
                        result.append(t)
                    }
                }
            }
        }
        
        return result
    }
    
    // MARK: - Deform Modifiers
    
    private static func applyDeformModifier(_ modifier: DeformModifier, to transforms: [PMTransform]) -> [PMTransform] {
        // For now, deform modifiers just modify the transform directly
        // In a full implementation, you'd apply the deformation to the mesh geometry
        
        return transforms.map { baseTransform in
            var t = baseTransform
            
            switch modifier.type {
            case .twist:
                // Add twist rotation based on position along axis
                let twistAmount = modifier.amount * Float.pi / 180.0
                if modifier.axis.y > 0.9 {
                    t.rotation.y += twistAmount
                } else if modifier.axis.x > 0.9 {
                    t.rotation.x += twistAmount
                } else {
                    t.rotation.z += twistAmount
                }
                
            case .taper:
                // Scale down based on position along axis
                let taperFactor = 1.0 - (modifier.amount * 0.5)
                if modifier.axis.y > 0.9 {
                    t.scale.x *= taperFactor
                    t.scale.z *= taperFactor
                } else if modifier.axis.x > 0.9 {
                    t.scale.y *= taperFactor
                    t.scale.z *= taperFactor
                } else {
                    t.scale.x *= taperFactor
                    t.scale.y *= taperFactor
                }
                
            case .bend:
                // Bend by offsetting position
                let bendAmount = modifier.amount * Float.pi / 180.0
                let bendRadius = modifier.height
                let arcLength = t.position.y / bendRadius
                t.position.x += sin(bendAmount * arcLength) * bendRadius
                t.rotation.z += bendAmount * arcLength
                
            default:
                break
            }
            
            return t
        }
    }
    
    // MARK: - Group Application
    
    /// Apply group modifiers and get all member transforms
    static func applyGroupModifiers(_ group: PMGroup, members: [PMObject]) -> [(objectID: String, transform: PMTransform)] {
        var result: [(String, PMTransform)] = []
        
        for member in members {
            // First apply object's own modifiers
            var transforms = applyModifiers(member.modifiers, baseTransform: member.transform)
            
            // Then apply group modifiers
            transforms = applyModifiers(group.modifiers, baseTransform: transforms[0])
            
            // Add all resulting transforms for this object
            for transform in transforms {
                result.append((member.id, transform))
            }
        }
        
        return result
    }
}
