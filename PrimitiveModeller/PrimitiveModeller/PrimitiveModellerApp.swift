//
//  PrimitiveModellerApp.swift
//  PrimitiveModeller
//
//  Created by Interactive 3D Design on 2/10/25.
//

import SwiftUI

@main
struct PrimitiveModellerApp: App {
    @StateObject private var store = PMStore()
    @State private var showImmersiveSpace = false
    @State private var immersiveSpaceIsShown = false
    @State private var immersionStyle: ImmersionStyle = .mixed

    var body: some Scene {
        WindowGroup("Inspector") {
            ContentView(showImmersiveSpace: $showImmersiveSpace,
                        immersiveSpaceIsShown: $immersiveSpaceIsShown)
                .environmentObject(store)
        }
        .defaultSize(width: 1000, height: 760)

        ImmersiveSpace(id: "ModelSpace") {
            ImmersiveView()
                .environmentObject(store)
        }
        .immersionStyle(selection: $immersionStyle, in: .mixed, .full)
    }
}
