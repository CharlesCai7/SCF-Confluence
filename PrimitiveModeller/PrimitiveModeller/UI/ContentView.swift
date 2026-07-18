//
//  ContentView.swift
//  PrimitiveModeller
//
//  Created by Interactive 3D Design on 2/10/25.
//

import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var store: PMStore
    @Binding var showImmersiveSpace: Bool
    @Binding var immersiveSpaceIsShown: Bool
    
    @State private var showingImportPicker = false
    @State private var importError: String?


    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Top toolbar - beautifully organized
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Primitive Modeler")
                        .font(.title)
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)

                    Spacer()

                    // Toggle immersive space
                    ToggleImmersiveSpaceButton(
                        showImmersiveSpace: $showImmersiveSpace,
                        immersiveSpaceIsShown: $immersiveSpaceIsShown
                    )
                }
                
                // Settings section
                GroupBox {
                    VStack(spacing: 12) {
                        HStack {
                            Label("View Settings", systemImage: "eye.fill")
                                .font(.headline)
                            Spacer()
                        }
                        
                        HStack(spacing: 16) {
                            // Hand Measurement Mode
                            VStack(alignment: .leading, spacing: 8) {
                                Toggle(isOn: $store.measurementMode) {
                                    HStack {
                                        Image(systemName: store.measurementMode ? "hand.point.up.left.and.text.fill" : "hand.point.up.left.and.text")
                                            .foregroundStyle(store.measurementMode ? .orange : .secondary)
                                        Text("Measurement")
                                    }
                                }
                                .toggleStyle(.button)
                                .buttonStyle(.bordered)
                                .tint(store.measurementMode ? .orange : .gray)
                                
                                if store.measurementMode {
                                    Text("Pinch both hands")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            
                            Divider()
                            
                            // Curve Mode
                            VStack(alignment: .leading, spacing: 8) {
                                Toggle(isOn: $store.curveMode) {
                                    HStack {
                                        Image(systemName: store.curveMode ? "scribble.variable" : "scribble")
                                            .foregroundStyle(store.curveMode ? .purple : .secondary)
                                        Text("Curve Mode")
                                    }
                                }
                                .toggleStyle(.button)
                                .buttonStyle(.bordered)
                                .tint(store.curveMode ? .purple : .gray)
                                
                                if store.curveMode {
                                    VStack(spacing: 4) {
                                        Text("Pinch & draw in mid-air")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        
                                        HStack(spacing: 8) {
                                            Toggle(isOn: $store.showTubeMesh) {
                                                HStack {
                                                    Image(systemName: store.showTubeMesh ? "eye.fill" : "eye.slash.fill")
                                                    Text("Show Tube")
                                                }
                                                .font(.caption)
                                            }
                                            .toggleStyle(.button)
                                            .buttonStyle(.bordered)
                                            .tint(store.showTubeMesh ? .blue : .gray)
                                            
                                            Button {
                                                store.enableCurveRedraw()
                                            } label: {
                                                HStack {
                                                    Image(systemName: "arrow.triangle.2.circlepath")
                                                    Text("Redraw")
                                                }
                                                .font(.caption)
                                            }
                                            .buttonStyle(.bordered)
                                            .tint(.purple)
                                            
                                            Button {
                                                store.closeTubeLoop()
                                            } label: {
                                                HStack {
                                                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                                                    Text("Close Loop")
                                                }
                                                .font(.caption)
                                            }
                                            .buttonStyle(.bordered)
                                            .tint(.orange)
                                            .disabled(store.selectedID.flatMap { id in
                                                store.objects.first(where: { $0.id == id })?.isLoop
                                            } ?? true)

                                            Button {
                                                store.finalizeTubeCurve()
                                            } label: {
                                                HStack {
                                                    Image(systemName: "checkmark.circle.fill")
                                                    Text("Finalize Curve")
                                                }
                                                .font(.caption)
                                            }
                                            .buttonStyle(.bordered)
                                            .tint(.green)
                                        }
                                    }
                                }
                            }
                            
                            Divider()
                            
                            // Show Dimensions Toggle
                            Toggle(isOn: $store.showDimensions) {
                                HStack {
                                    Image(systemName: store.showDimensions ? "ruler.fill" : "ruler")
                                        .foregroundStyle(store.showDimensions ? .blue : .secondary)
                                    Text("Show Dimensions")
                                }
                            }
                            .toggleStyle(.button)
                            .buttonStyle(.bordered)
                            .tint(store.showDimensions ? .blue : .gray)
                            
                            Divider()
                            
                            // Gesture Mode
                            Toggle(isOn: $store.gestureCreationEnabled) {
                                HStack {
                                    Image(systemName: "hand.tap.fill")
                                    Text("Gesture Mode")
                                }
                            }
                            .toggleStyle(.button)
                            .buttonStyle(.bordered)
                            .tint(store.gestureCreationEnabled ? .blue : .gray)
                            
                            Divider()
                            
                            // Metaball Controls
                            VStack(spacing: 8) {
                                Toggle(isOn: $store.metaballMode) {
                                    HStack {
                                        Image(systemName: "circle.hexagongrid.fill")
                                        Text("Metaball Mode")
                                    }
                                }
                                .toggleStyle(.button)
                                .buttonStyle(.bordered)
                                .tint(store.metaballMode ? .purple : .gray)
                                
                                if store.metaballMode {
                                    Toggle(isOn: $store.metaballFusionPreview) {
                                        HStack {
                                            Image(systemName: "eye.fill")
                                            Text("Fusion Preview")
                                        }
                                    }
                                    .toggleStyle(.button)
                                    .buttonStyle(.bordered)
                                    .tint(store.metaballFusionPreview ? .purple : .gray)
                                    .font(.caption)
                                }
                            }
                        }
                    }
                    .padding(4)
                }
            }
            
            Divider()

            // Add primitives section
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Add Primitives", systemImage: "cube.fill")
                        .font(.headline)
                    
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(PrimitiveKind.allCases) { kind in
                                Button {
                                    if kind == .tube {
                                        store.addTubeWithCurveMode()
                                    } else {
                                        store.add(kind)
                                    }
                                    print("Added \(kind.rawValue)")
                                } label: {
                                    VStack(spacing: 4) {
                                        Image(systemName: primitiveIcon(for: kind))
                                            .font(.title2)
                                        Text(kind.rawValue.capitalized)
                                            .font(.caption)
                                    }
                                    .frame(minWidth: 70)
                                }
                                .buttonStyle(.bordered)
                                .tint(kind == .tube ? .purple : .blue)
                            }
                        }
                    }
                }
                .padding(4)
            }

            // Objects list with grouping controls
            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("Scene Objects", systemImage: "list.bullet")
                            .font(.headline)
                        
                        Spacer()
                        
                        // Group button
                        Button {
                            store.createGroupFromSelection()
                        } label: {
                            Label("Group", systemImage: "square.stack.3d.up")
                        }
                        .buttonStyle(.bordered)
                        .disabled(store.selectedID == nil)
                        .tint(.purple)
                    }
                    
                    List(selection: $store.selectedID) {
                        ForEach(store.objects) { obj in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(obj.name)
                                        .font(.headline)
                                    HStack(spacing: 4) {
                                        Text("\(obj.kind.rawValue) • \(obj.op == .cut ? "Cut" : "Add")")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        
                                        if !obj.modifiers.isEmpty {
                                            Image(systemName: "wand.and.stars")
                                                .font(.caption2)
                                                .foregroundStyle(.purple)
                                            Text("×\(obj.modifiers.count)")
                                                .font(.caption2)
                                                .foregroundStyle(.purple)
                                        }
                                        
                                        if obj.groupID != nil {
                                            Image(systemName: "square.stack.3d.up.fill")
                                                .font(.caption2)
                                                .foregroundStyle(.orange)
                                        }
                                    }
                                }
                                
                                Spacer()
                            }
                            .tag(obj.id)
                        }
                        .onDelete { indexSet in
                            indexSet.map { store.objects[$0].id }.forEach { id in
                                store.objects.removeAll { $0.id == id }
                            }
                        }
                    }
                    .frame(minHeight: 200)
                }
                .padding(4)
            }

            // Selected object inspector - simplified for spatial interaction
            if let selected = store.objects.first(where: { $0.id == store.selectedID }) {
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Selected", systemImage: "checkmark.circle.fill")
                            .font(.headline)
                            .foregroundStyle(.blue)

                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(selected.name)
                                    .font(.title3)
                                    .fontWeight(.semibold)
                                Text("\(selected.kind.rawValue) • \(selected.op == .cut ? "Cut" : "Add")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            
                            Spacer()
                            
                            // Operation toggle
                            Picker("", selection: Binding(
                                get: { selected.op },
                                set: { newOp in store.update(selected.id) { obj in obj.op = newOp } }
                            )) {
                                Text("Add").tag(BooleanOp.add)
                                Text("Cut").tag(BooleanOp.cut)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 150)
                        }
                        
                        Text("Use gestures in immersive space to adjust")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .italic()
                        
                        // Appearance section (only for finalized tubes)
                        if selected.kind == .tube && selected.isFinalized {
                            Divider()
                            
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Appearance", systemImage: "paintpalette.fill")
                                    .font(.headline)
                                
                                // Color palette
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Color")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    
                                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 40))], spacing: 8) {
                                        ForEach(presetColors, id: \.self) { colorRGB in
                                            ColorButton(
                                                color: UIColor(red: CGFloat(colorRGB.x), green: CGFloat(colorRGB.y), blue: CGFloat(colorRGB.z), alpha: 1.0),
                                                isSelected: selected.appearance.color == colorRGB
                                            ) {
                                                store.update(selected.id) { obj in
                                                    obj.appearance.color = colorRGB
                                                }
                                            }
                                        }
                                        
                                        // Custom color picker
                                        ColorPicker("", selection: Binding(
                                            get: {
                                                if let rgb = selected.appearance.color {
                                                    return Color(red: Double(rgb.x), green: Double(rgb.y), blue: Double(rgb.z))
                                                }
                                                return .blue
                                            },
                                            set: { newColor in
                                                let components = UIColor(newColor).cgColor.components ?? [0, 0, 1, 1]
                                                store.update(selected.id) { obj in
                                                    obj.appearance.color = SIMD3<Float>(Float(components[0]), Float(components[1]), Float(components[2]))
                                                }
                                            }
                                        ))
                                        .labelsHidden()
                                        .frame(width: 40, height: 40)
                                    }
                                }
                                
                                // Metallic toggle
                                Toggle(isOn: Binding(
                                    get: { selected.appearance.isMetallic },
                                    set: { newValue in store.update(selected.id) { obj in obj.appearance.isMetallic = newValue } }
                                )) {
                                    HStack {
                                        Image(systemName: "sparkles")
                                        Text("Metallic")
                                    }
                                }
                                .toggleStyle(.switch)
                                
                                // Opacity slider
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Opacity: \(Int(selected.appearance.opacity * 100))%")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    
                                    Slider(value: Binding(
                                        get: { Double(selected.appearance.opacity) },
                                        set: { newValue in store.update(selected.id) { obj in obj.appearance.opacity = Float(newValue) } }
                                    ), in: 0.1...1.0)
                                }
                            }
                        }
                        
                        Divider()
                        
                        // Quick actions
                        HStack(spacing: 12) {
                            Button(role: .destructive) {
                                store.removeSelected()
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(4)
                }
            } else {
                Text("Select an object to edit.")
                    .foregroundStyle(.secondary)
                    .padding(.vertical)
            }

            Divider()
            
            // Modifier Panel
            ModifierPanel()
            
            Divider()

            // Import/Export
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Label("File Operations", systemImage: "doc.fill")
                        .font(.headline)
                    
                    HStack(spacing: 12) {
                        // Import button
                        Button {
                            showingImportPicker = true
                        } label: {
                            Label("Import .scad", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(.bordered)
                        .tint(.green)
                        
                        // Export button
                        Button {
                            store.exportSCAD()
                        } label: {
                            Label("Export .scad", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.borderedProminent)

                        if let url = store.exportURL {
                            ShareLink(item: url) {
                                Label("Share", systemImage: "square.and.arrow.up.fill")
                            }
                            .buttonStyle(.bordered)
                        }

                        Spacer()

                        Button("Clear All", role: .destructive) {
                            store.clear()
                        }
                        .buttonStyle(.bordered)
                    }
                    
                    if let error = importError {
                        Text("Import failed: \(error)")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
                .padding(4)
            }
        }
        .padding()
        .fileImporter(
            isPresented: $showingImportPicker,
            allowedContentTypes: [UTType(filenameExtension: "scad") ?? .plainText],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                do {
                    // Access security-scoped resource
                    guard url.startAccessingSecurityScopedResource() else {
                        importError = "Permission denied"
                        return
                    }
                    defer { url.stopAccessingSecurityScopedResource() }
                    
                    try store.importSCAD(from: url)
                    importError = nil
                } catch {
                    importError = error.localizedDescription
                }
            case .failure(let error):
                importError = error.localizedDescription
            }
        }
    }

    // MARK: - Helper Functions
    
    /// Preset colors for the color palette
    private var presetColors: [SIMD3<Float>] {
        [
            SIMD3<Float>(0.0, 0.478, 1.0),    // Blue
            SIMD3<Float>(1.0, 0.231, 0.188),  // Red
            SIMD3<Float>(0.204, 0.78, 0.349), // Green
            SIMD3<Float>(1.0, 0.8, 0.0),      // Yellow
            SIMD3<Float>(0.686, 0.322, 0.871), // Purple
            SIMD3<Float>(1.0, 0.584, 0.0),    // Orange
            SIMD3<Float>(0.596, 0.596, 0.596), // Gray
            SIMD3<Float>(0.0, 0.0, 0.0),      // Black
        ]
    }
    
    /// Get SF Symbol icon for each primitive type
    func primitiveIcon(for kind: PrimitiveKind) -> String {
        switch kind {
        case .cube: return "cube.fill"
        case .sphere: return "circle.fill"
        case .cylinder: return "cylinder.fill"
        case .cone: return "cone.fill"
        case .torus: return "circle.circle.fill"
        case .metaball: return "circle.hexagongrid.fill"
        case .tube: return "scribble.variable"
        }
    }
    
    // MARK: - Transform slider row builder
    @ViewBuilder
    func TransformRow(label: String, keyPath: WritableKeyPath<PMTransform, Float>, range: ClosedRange<Double>, step: Double, radians: Bool = false) -> some View {
        if let selected = store.objects.first(where: { $0.id == store.selectedID }) {
            AxisSliderRow(
                label: label,
                value: Binding(
                    get: {
                        let v = selected.transform[keyPath: keyPath]
                        return Double(radians ? v * 180 / .pi : v)
                    },
                    set: { newVal in
                        store.update(selected.id) { obj in
                            obj.transform[keyPath: keyPath] = Float(radians ? newVal * .pi / 180 : newVal)
                        }
                    }
                ),
                range: range,
                units: radians ? "°" : "",
                step: step
            )
        }
    }
}

// MARK: - Color Button

private struct ColorButton: View {
    let color: UIColor
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(color))
                .frame(width: 40, height: 40)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(isSelected ? Color.white : Color.clear, lineWidth: 3)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Reusable slider row

private struct AxisSliderRow: View {
    var label: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var units: String
    var step: Double = 1

    var body: some View {
        HStack {
            Text(label).frame(width: 28, alignment: .trailing)
            Slider(value: $value, in: range, step: step)
            Text(formatted(value))
                .monospacedDigit()
                .frame(width: 70, alignment: .trailing)
            Text(units).foregroundStyle(.secondary)
        }
    }

    private func formatted(_ v: Double) -> String {
        if step < 1 { return String(format: "%.2f", v) }
        return String(format: "%.0f", v)
    }
}
