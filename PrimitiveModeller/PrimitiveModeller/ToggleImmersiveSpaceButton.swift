//
//  ToggleImmersiveSpaceButton.swift
//  PrimitiveModeller
//
//  Created by Interactive 3D Design on 2/10/25.
//

//  ToggleImmersiveSpaceButton.swift
//  PrimitiveModeller

import SwiftUI
import RealityKit

struct ToggleImmersiveSpaceButton: View {
    @Binding var showImmersiveSpace: Bool
    @Binding var immersiveSpaceIsShown: Bool

    @Environment(\.openImmersiveSpace) private var openImmersiveSpace
    @Environment(\.dismissImmersiveSpace) private var dismissImmersiveSpace

    var body: some View {
        Button {
            Task {
                if immersiveSpaceIsShown {
                    await dismissImmersiveSpace()
                    immersiveSpaceIsShown = false
                } else {
                    let result = await openImmersiveSpace(id: "ModelSpace")
                    switch result {
                    case .opened: immersiveSpaceIsShown = true
                    case .userCancelled, .error: immersiveSpaceIsShown = false
                    @unknown default: immersiveSpaceIsShown = false
                    }
                }
            }
        } label: {
            Label(
                immersiveSpaceIsShown ? "Hide Immersive Space" : "Show Immersive Space",
                systemImage: immersiveSpaceIsShown ? "xmark.circle.fill" : "arkit"
            )
            .fontWeight(.semibold)
        }
        .buttonStyle(.borderedProminent)
        .disabled(false) // leave enabled; we toggle based on result above
    }
}
