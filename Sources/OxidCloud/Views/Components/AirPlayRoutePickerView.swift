import AppKit
import AVKit
import SwiftUI

/// Native macOS AirPlay & Audio Output Route Picker (`AVRoutePickerView`) for PlayerDock.
public struct AirPlayRoutePickerView: NSViewRepresentable {
    public let tintColor: Color

    public init(tintColor: Color) {
        self.tintColor = tintColor
    }

    public func makeNSView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.isRoutePickerButtonBordered = false
        picker.setRoutePickerButtonColor(NSColor.secondaryLabelColor, for: .normal)
        picker.setRoutePickerButtonColor(NSColor.labelColor, for: .normalHighlighted)
        picker.setRoutePickerButtonColor(NSColor(tintColor), for: .active)
        picker.setRoutePickerButtonColor(NSColor(tintColor), for: .activeHighlighted)
        return picker
    }

    public func updateNSView(_ nsView: AVRoutePickerView, context: Context) {
        nsView.setRoutePickerButtonColor(NSColor(tintColor), for: .active)
        nsView.setRoutePickerButtonColor(NSColor(tintColor), for: .activeHighlighted)
    }
}
