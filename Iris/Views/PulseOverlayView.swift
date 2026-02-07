import SwiftUI

struct PulseOverlayView: View {
    let isError: Bool

    @State private var opacity: Double = 0
    @State private var scale: Double = 0.3

    private var dotColor: Color {
        isError ? .red : .green
    }

    var body: some View {
        Circle()
            .fill(dotColor)
            .frame(width: 16, height: 16)
            .scaleEffect(scale)
            .opacity(opacity)
            .onAppear {
                // Flash in
                withAnimation(.easeOut(duration: 0.15)) {
                    opacity = 1.0
                    scale = 1.0
                }
                // Flash out
                withAnimation(.easeIn(duration: 0.3).delay(1.2)) {
                    opacity = 0.0
                    scale = 0.5
                }
            }
    }
}
