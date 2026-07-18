//
//  ModifierPanel.swift
//  PrimitiveModeller
//
//  UI for adding and configuring modifiers (arrays, deforms, etc.)
//

import SwiftUI

struct ModifierPanel: View {
    @EnvironmentObject var store: PMStore
    
    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                Label("Modifiers", systemImage: "slider.horizontal.3")
                    .font(.headline)
                
                // Show existing modifiers
                if let selectedID = store.selectedID,
                   let obj = store.objects.first(where: { $0.id == selectedID }) {
                    objectModifiers(obj)
                } else if let groupID = store.selectedGroupID,
                          let group = store.groups.first(where: { $0.id == groupID }) {
                    groupModifiers(group)
                } else {
                    Text("Select an object to add modifiers")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }
                
                Divider()
                
                // Add modifier buttons
                HStack(spacing: 8) {
                    Menu {
                        Button {
                            store.addModifier(.array(ArrayModifier(
                                type: .linearArray,
                                count: 5,
                                spacing: SIMD3<Float>(30, 0, 0)
                            )))
                        } label: {
                            Label("Linear Array", systemImage: "arrow.right")
                        }
                        
                        Button {
                            store.addModifier(.array(ArrayModifier(
                                type: .circularArray,
                                count: 8,
                                spacing: .zero,
                                radius: 60
                            )))
                        } label: {
                            Label("Circular Array", systemImage: "arrow.triangle.2.circlepath")
                        }
                        
                        Button {
                            store.addModifier(.array(ArrayModifier(
                                type: .gridArray,
                                count: 1,
                                gridSize: SIMD3<Int>(3, 3, 1)
                            )))
                        } label: {
                            Label("Grid Array", systemImage: "square.grid.3x3")
                        }
                    } label: {
                        Label("Array", systemImage: "square.on.square")
                    }
                    .buttonStyle(.bordered)
                    .disabled(store.selectedID == nil && store.selectedGroupID == nil)
                    
                    Menu {
                        Button {
                            store.addModifier(.deform(DeformModifier(
                                type: .twist,
                                amount: 90,
                                axis: SIMD3<Float>(0, 1, 0),
                                height: 100
                            )))
                        } label: {
                            Label("Twist", systemImage: "arrow.triangle.2.circlepath.camera")
                        }
                        
                        Button {
                            store.addModifier(.deform(DeformModifier(
                                type: .taper,
                                amount: 0.5,
                                axis: SIMD3<Float>(0, 1, 0),
                                height: 100
                            )))
                        } label: {
                            Label("Taper", systemImage: "triangle")
                        }
                        
                        Button {
                            store.addModifier(.deform(DeformModifier(
                                type: .bend,
                                amount: 45,
                                axis: SIMD3<Float>(1, 0, 0),
                                height: 100
                            )))
                        } label: {
                            Label("Bend", systemImage: "arrow.turn.up.right")
                        }
                    } label: {
                        Label("Deform", systemImage: "waveform.path")
                    }
                    .buttonStyle(.bordered)
                    .disabled(store.selectedID == nil && store.selectedGroupID == nil)
                }
            }
            .padding(4)
        }
    }
    
    @ViewBuilder
    private func objectModifiers(_ obj: PMObject) -> some View {
        if obj.modifiers.isEmpty {
            Text("No modifiers")
                .foregroundStyle(.secondary)
                .font(.caption)
        } else {
            ForEach(Array(obj.modifiers.enumerated()), id: \.offset) { index, modifier in
                modifierRow(modifier, index: index)
            }
        }
    }
    
    @ViewBuilder
    private func groupModifiers(_ group: PMGroup) -> some View {
        if group.modifiers.isEmpty {
            Text("No modifiers")
                .foregroundStyle(.secondary)
                .font(.caption)
        } else {
            ForEach(Array(group.modifiers.enumerated()), id: \.offset) { index, modifier in
                modifierRow(modifier, index: index)
            }
        }
    }
    
    @ViewBuilder
    private func modifierRow(_ modifier: Modifier, index: Int) -> some View {
        HStack {
            switch modifier {
            case .array(let arrayMod):
                Image(systemName: iconForArrayType(arrayMod.type))
                    .foregroundStyle(.blue)
                Text(arrayMod.type.rawValue)
                    .font(.caption)
                Text("×\(arrayMod.count)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                
            case .deform(let deformMod):
                Image(systemName: iconForDeformType(deformMod.type))
                    .foregroundStyle(.purple)
                Text(deformMod.type.rawValue)
                    .font(.caption)
                Text("\(Int(deformMod.amount))°")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            
            Spacer()
            
            Button(role: .destructive) {
                store.removeModifier(at: index)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
        }
        .padding(4)
        .background(Color.secondary.opacity(0.1))
        .cornerRadius(4)
    }
    
    private func iconForArrayType(_ type: ModifierType) -> String {
        switch type {
        case .linearArray: return "arrow.right"
        case .circularArray: return "arrow.triangle.2.circlepath"
        case .gridArray: return "square.grid.3x3"
        default: return "square.on.square"
        }
    }
    
    private func iconForDeformType(_ type: ModifierType) -> String {
        switch type {
        case .twist: return "arrow.triangle.2.circlepath.camera"
        case .taper: return "triangle"
        case .bend: return "arrow.turn.up.right"
        case .mirror: return "arrow.left.and.right"
        default: return "waveform.path"
        }
    }
}
