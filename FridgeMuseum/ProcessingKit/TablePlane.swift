import Foundation

/// 1.5: the table under the artwork, found in a depth map.
///
/// For a pinhole camera, 1 / distance of a flat surface is an affine function of the image position, so in disparity
/// the table is `d = a·(x − ½) + b·(y − ½) + c` over normalized coordinates — however the phone was tilted. Heights are
/// measured along the viewing ray as a fraction of the distance to the table (`relief`), which does not need the
/// absolute scale that dual-camera disparity lacks.
struct DepthPlane: Sendable, Equatable {
    var a: Double
    var b: Double
    var c: Double

    @inline(__always)
    func disparity(x: Double, y: Double) -> Double { a * (x - 0.5) + b * (y - 0.5) + c }
}

struct PlaneFit: Sendable, Equatable {
    var plane: DepthPlane
    /// Robust spread of the table's own readings, as a fraction of the distance (1.4826 × MAD of the inliers).
    var noise: Double
    /// Share of the fitted points that lie on the plane (within max(3 × noise, the RANSAC tolerance)).
    var inlierFraction: Double
    /// Readings the fit used.
    var pointCount: Int

    /// Distance to the table in metres at the middle of the photo, when the disparity looks like 1/metres
    /// (8 cm … 2 m); nil otherwise (relative-accuracy maps may have any scale).
    var plausibleDistance: Double? {
        guard plane.c > 0 else { return nil }
        let z = 1 / plane.c
        return z >= 0.08 && z <= 2 ? z : nil
    }
}

enum TablePlane {
    static let ransacIterations = 160
    /// RANSAC inlier band: 1.2 % of the distance (≈ 4 mm at 35 cm).
    static let ransacTolerance = 0.012
    static let minPoints = 60
    /// Readings used for scoring a RANSAC candidate / for the final reweighted fit (strided, deterministic).
    static let scoringPoints = 3000
    static let refinePoints = 20000

    /// Robust plane through the given pixels of `map` (indices into `map.disparity`; holes are skipped).
    /// Deterministic: fixed-seed RANSAC (MSAC score), then Tukey-biweight iteratively reweighted least squares.
    static func fit(_ map: DepthMap, points: [Int]) -> PlaneFit? {
        let w = map.width, h = map.height
        var xs: [Double] = [], ys: [Double] = [], ds: [Double] = []
        let step = max(1, points.count / refinePoints)
        xs.reserveCapacity(points.count / step + 1)
        ys.reserveCapacity(points.count / step + 1)
        ds.reserveCapacity(points.count / step + 1)
        var k = 0
        while k < points.count {
            let i = points[k]
            k += step
            guard i >= 0, i < map.disparity.count else { continue }
            let v = map.disparity[i]
            guard DepthMap.isValid(v) else { continue }
            xs.append((Double(i % w) + 0.5) / Double(w))
            ys.append((Double(i / w) + 0.5) / Double(h))
            ds.append(Double(v))
        }
        let n = ds.count
        guard n >= minPoints else { return nil }

        // RANSAC: three readings → a plane; score every candidate on the same strided subset.
        let evalStep = max(1, n / scoringPoints)
        let tol = ransacTolerance
        var rng = DeterministicRandom(seed: 0x464D_4445_5054_4831)   // "FMDEPTH1"
        var best: DepthPlane?
        var bestScore = -Double.infinity
        for _ in 0..<ransacIterations {
            let i0 = rng.next(below: n), i1 = rng.next(below: n), i2 = rng.next(below: n)
            guard i0 != i1, i1 != i2, i0 != i2 else { continue }
            // Skip nearly collinear triples (twice the triangle area in normalized units).
            let area2 = abs((xs[i1] - xs[i0]) * (ys[i2] - ys[i0]) - (xs[i2] - xs[i0]) * (ys[i1] - ys[i0]))
            guard area2 > 0.004 else { continue }
            guard let p = plane(through: [(xs[i0], ys[i0], ds[i0]), (xs[i1], ys[i1], ds[i1]), (xs[i2], ys[i2], ds[i2])]) else { continue }
            var score = 0.0
            var j = 0
            while j < n {
                let r = (ds[j] - p.disparity(x: xs[j], y: ys[j])) / ds[j]
                let q = (r / tol) * (r / tol)
                if q < 1 { score += 1 - q }
                j += evalStep
            }
            if score > bestScore {
                bestScore = score
                best = p
            }
        }
        guard var p = best else { return nil }

        // Tukey biweight IRLS on all (strided) readings; the residual is relative, so each row is weighted by 1/d².
        var scale = tol / 2
        for _ in 0..<8 {
            var inlierAbs: [Double] = []
            inlierAbs.reserveCapacity(n)
            for j in 0..<n {
                let r = abs((ds[j] - p.disparity(x: xs[j], y: ys[j])) / ds[j])
                if r < max(3 * scale, tol) { inlierAbs.append(r) }
            }
            guard inlierAbs.count >= minPoints else { break }
            scale = max(0.0015, 1.4826 * median(inlierAbs))
            let cut = 4.685 * scale
            var suu = 0.0, suv = 0.0, su = 0.0, svv = 0.0, sv = 0.0, s1 = 0.0, sud = 0.0, svd = 0.0, sd = 0.0
            for j in 0..<n {
                let r = (ds[j] - p.disparity(x: xs[j], y: ys[j])) / ds[j]
                guard abs(r) < cut else { continue }
                let t = r / cut
                let wt = (1 - t * t) * (1 - t * t) / (ds[j] * ds[j])
                let u = xs[j] - 0.5, v = ys[j] - 0.5, d = ds[j]
                suu += wt * u * u; suv += wt * u * v; su += wt * u
                svv += wt * v * v; sv += wt * v; s1 += wt
                sud += wt * u * d; svd += wt * v * d; sd += wt * d
            }
            let A = [suu, suv, su, suv, svv, sv, su, sv, s1]
            guard let s = LinearSolve.solve(A, [sud, svd, sd], n: 3) else { break }
            p = DepthPlane(a: s[0], b: s[1], c: s[2])
        }

        // Final noise and inlier share.
        var rel: [Double] = []
        rel.reserveCapacity(n)
        for j in 0..<n { rel.append(abs((ds[j] - p.disparity(x: xs[j], y: ys[j])) / ds[j])) }
        let inner = rel.filter { $0 < max(3 * scale, tol) }
        let noise = inner.isEmpty ? 1 : 1.4826 * median(inner)
        let band = max(3 * noise, tol)
        let inliers = rel.filter { $0 < band }.count
        return PlaneFit(plane: p, noise: noise, inlierFraction: Double(inliers) / Double(n), pointCount: n)
    }

    /// Height above the plane as a fraction of the distance to it, `(d − d_plane) / d` (= Δz / z_table along the
    /// ray). Positive = closer to the camera than the table. NaN where there is no reading.
    static func relief(_ map: DepthMap, _ plane: DepthPlane) -> [Float] {
        let w = map.width, h = map.height
        var out = [Float](repeating: .nan, count: w * h)
        for y in 0..<h {
            let fy = (Double(y) + 0.5) / Double(h)
            for x in 0..<w {
                let i = y * w + x
                let v = map.disparity[i]
                guard DepthMap.isValid(v) else { continue }
                let p = plane.disparity(x: (Double(x) + 0.5) / Double(w), y: fy)
                out[i] = Float((Double(v) - p) / Double(v))
            }
        }
        return out
    }

    /// Exact plane through three readings (x, y, disparity); nil when degenerate.
    static func plane(through pts: [(Double, Double, Double)]) -> DepthPlane? {
        guard pts.count == 3 else { return nil }
        var A = [Double](repeating: 0, count: 9), B = [Double](repeating: 0, count: 3)
        for (r, p) in pts.enumerated() {
            A[r * 3] = p.0 - 0.5
            A[r * 3 + 1] = p.1 - 0.5
            A[r * 3 + 2] = 1
            B[r] = p.2
        }
        guard let s = LinearSolve.solve(A, B, n: 3) else { return nil }
        return DepthPlane(a: s[0], b: s[1], c: s[2])
    }

    static func median(_ a: [Double]) -> Double {
        guard !a.isEmpty else { return 0 }
        let s = a.sorted()
        return s[s.count / 2]
    }
}

/// Small dense linear systems (Gaussian elimination with partial pivoting). Row-major `A` (n × n).
enum LinearSolve {
    static func solve(_ A0: [Double], _ b0: [Double], n: Int) -> [Double]? {
        guard n > 0, A0.count == n * n, b0.count == n else { return nil }
        var A = A0, b = b0
        var scaleRef = 0.0
        for v in A where abs(v) > scaleRef { scaleRef = abs(v) }
        guard scaleRef > 0 else { return nil }
        for col in 0..<n {
            var pivot = col
            for r in (col + 1)..<max(col + 1, n) where abs(A[r * n + col]) > abs(A[pivot * n + col]) { pivot = r }
            guard abs(A[pivot * n + col]) > scaleRef * 1e-12 else { return nil }
            if pivot != col {
                for c in 0..<n { A.swapAt(col * n + c, pivot * n + c) }
                b.swapAt(col, pivot)
            }
            let inv = 1 / A[col * n + col]
            for r in (col + 1)..<max(col + 1, n) {
                let f = A[r * n + col] * inv
                guard f != 0 else { continue }
                for c in col..<n { A[r * n + c] -= f * A[col * n + c] }
                b[r] -= f * b[col]
            }
        }
        var x = [Double](repeating: 0, count: n)
        for r in stride(from: n - 1, through: 0, by: -1) {
            var s = b[r]
            for c in (r + 1)..<max(r + 1, n) { s -= A[r * n + c] * x[c] }
            x[r] = s / A[r * n + r]
        }
        return x.allSatisfy(\.isFinite) ? x : nil
    }
}

/// SplitMix64 with a fixed seed: the same sample sequence on every run and device, so re-renders are identical.
struct DeterministicRandom {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func next(below n: Int) -> Int {
        guard n > 1 else { return 0 }
        return Int(next() % UInt64(n))
    }

    /// Uniform in [0, 1).
    mutating func nextUnit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
