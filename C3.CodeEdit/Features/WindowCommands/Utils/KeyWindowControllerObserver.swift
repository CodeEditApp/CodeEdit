//
//  KeyWindowControllerObserver.swift
//  CodeEdit
//
//  Created by Khan Winter on 7/2/24.
//

import SwiftUI

struct KeyWindowControllerObserver: ViewModifier {
    @Binding var windowController: C3CodeEditWindowController?

    func body(content: Content) -> some View {
        content.onReceive(NSApp.publisher(for: \.keyWindow)) { window in
            windowController = window?.windowController as? C3CodeEditWindowController
        }
    }
}

extension View {
    @ViewBuilder
    func observeWindowController(_ binding: Binding<C3CodeEditWindowController?>) -> some View {
        self.modifier(KeyWindowControllerObserver(windowController: binding))
    }
}
