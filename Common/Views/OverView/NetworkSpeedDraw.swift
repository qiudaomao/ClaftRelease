//
//  NetworkSpeedDraw.swift
//  claft
//
//  Created by zfu on 2022/3/2.
//

import SwiftUI

struct NetworkSpeedDraw: View {
    var trafficHistory: [TrafficData] = []
    private let sampleCapacity = 100

    private var yMax: Int {
        let downMax = trafficHistory.map { $0.down }.max() ?? 0
        let upMax = trafficHistory.map { $0.up }.max() ?? 0
        let rawMax = max(downMax, upMax)
        guard rawMax > 0 else { return 1024 }
        // Add ~15% headroom and round nicely
        let padded = Int(Double(rawMax) * 1.15)
        let step = max(100, padded / 10)
        return max(1024, ((padded + step - 1) / step) * step)
    }

    private func buildPoints(values: [Int], width: CGFloat, midY: CGFloat, upward: Bool) -> [CGPoint] {
        guard !values.isEmpty, width > 0, midY > 0 else { return [] }
        let maxVal = CGFloat(max(yMax, 1))
        let count = min(values.count, sampleCapacity)
        let slice = values.suffix(count)
        let denom = CGFloat(max(sampleCapacity - 1, 1))

        return slice.enumerated().map { offset, val in
            let reversedIndex = count - 1 - offset
            let x = width - (CGFloat(reversedIndex) / denom) * width
            let ratio = min(max(CGFloat(val) / maxVal, 0), 1)
            let delta = ratio * (midY - 6)
            let y = upward ? (midY - delta) : (midY + delta)
            return CGPoint(x: x, y: y)
        }
    }

    private func linePath(points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for pt in points.dropFirst() {
            path.addLine(to: pt)
        }
        return path
    }

    private func areaPath(points: [CGPoint], midY: CGFloat) -> Path {
        var path = Path()
        guard let first = points.first, let last = points.last else { return path }
        path.move(to: CGPoint(x: first.x, y: midY))
        for pt in points {
            path.addLine(to: pt)
        }
        path.addLine(to: CGPoint(x: last.x, y: midY))
        path.closeSubpath()
        return path
    }

    var body: some View {
        #if os(tvOS)
        let scale: CGFloat = 2.0
        #else
        let scale: CGFloat = 1.0
        #endif

        let halfMax = yMax / 2

        HStack(spacing: 8 * scale) {
            // Left Y-Axis Labels (accurately aligned with 0%, 25%, 50%, 75%, 100%)
            VStack(alignment: .trailing, spacing: 0) {
                Text("\(yMax.humanReadableByteCountInt())/s")
                Spacer()
                Text("\(halfMax.humanReadableByteCountInt())/s")
                Spacer()
                Text("0")
                Spacer()
                Text("\(halfMax.humanReadableByteCountInt())/s")
                Spacer()
                Text("\(yMax.humanReadableByteCountInt())/s")
            }
            .font(.system(size: 10 * scale, weight: .medium))
            .monospacedDigit()
            .foregroundColor(.secondary)
            .frame(width: 58 * scale, alignment: .trailing)

            // Chart Canvas
            GeometryReader { geo in
                let width = geo.size.width
                let height = geo.size.height
                let midY = height / 2
                let downs = trafficHistory.map { $0.down }
                let ups = trafficHistory.map { $0.up }
                let downPoints = buildPoints(values: downs, width: width, midY: midY, upward: true)
                let upPoints = buildPoints(values: ups, width: width, midY: midY, upward: false)

                ZStack {
                    // Subtle dashed horizontal gridlines
                    Path { path in
                        for fraction in [0.02, 0.25, 0.75, 0.98] {
                            let y = height * CGFloat(fraction)
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: width, y: y))
                        }
                    }
                    .stroke(
                        Color.primary.opacity(0.08),
                        style: StrokeStyle(lineWidth: 0.75, dash: [4, 4])
                    )

                    // Center 0 baseline
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: midY))
                        path.addLine(to: CGPoint(x: width, y: midY))
                    }
                    .stroke(Color.primary.opacity(0.18), lineWidth: 1)

                    // Download area + stroke (above baseline)
                    if !downPoints.isEmpty {
                        areaPath(points: downPoints, midY: midY)
                            .fill(
                                LinearGradient(
                                    gradient: Gradient(colors: [
                                        Color.green.opacity(0.38),
                                        Color.green.opacity(0.04)
                                    ]),
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                        linePath(points: downPoints)
                            .stroke(
                                Color.green,
                                style: StrokeStyle(lineWidth: 1.8 * scale, lineCap: .round, lineJoin: .round)
                            )
                    }

                    // Upload area + stroke (below baseline)
                    if !upPoints.isEmpty {
                        areaPath(points: upPoints, midY: midY)
                            .fill(
                                LinearGradient(
                                    gradient: Gradient(colors: [
                                        Color.blue.opacity(0.04),
                                        Color.blue.opacity(0.38)
                                    ]),
                                    startPoint: .center,
                                    endPoint: .bottom
                                )
                            )
                        linePath(points: upPoints)
                            .stroke(
                                Color.blue,
                                style: StrokeStyle(lineWidth: 1.8 * scale, lineCap: .round, lineJoin: .round)
                            )
                    }
                }
            }
        }
    }
}

#if DEBUG
struct NetworkSpeedDraw_Previews: PreviewProvider {
    static var previews: some View {
        let downs = [400, 1200, 3500, 2200, 4800, 6200, 5100, 3000, 1400, 3800, 7200, 2900, 4100]
        let ups = [40, 250, 900, 420, 600, 800, 1200, 500, 210, 480, 950, 340, 520]
        let history = zip(ups, downs).map { TrafficData(up: $0, down: $1) }
        return NetworkSpeedDraw(trafficHistory: history)
            .frame(height: 220)
            .padding()
            .previewLayout(.sizeThatFits)
    }
}
#endif
