/// Keeps dots on a ring of the color wheel readable: dots that would overlap go to lanes further inward.
public enum WheelLanes {
    /// The lane (0 = the outermost) of each dot. `positions` and `widths` are degrees around the wheel; two dots share a lane
    /// only when their centers are further apart than half their widths together. Dots that find no free lane among
    /// `count` go to the last one, however crowded it is. The result does not depend on the order of the dots.
    public static func assign(positions: [Double], widths: [Double], count: Int) -> [Int] {
        var lanes = [Int](repeating: 0, count: positions.count)
        var taken = [[Int]](repeating: [], count: max(1, count))
        let order = positions.indices.sorted {
            (ColorMath.normalizeDegrees(positions[$0]), widths[$0]) < (ColorMath.normalizeDegrees(positions[$1]), widths[$1])
        }
        for dot in order {
            let free = taken.indices.first { lane in
                taken[lane].allSatisfy { other in
                    abs(ColorMath.signedAngle(from: positions[dot], to: positions[other])) >= (widths[dot] + widths[other]) / 2
                }
            }
            let lane = free ?? taken.count - 1
            lanes[dot] = lane
            taken[lane].append(dot)
        }
        return lanes
    }
}
