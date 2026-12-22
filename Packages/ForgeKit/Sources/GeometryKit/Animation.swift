import Foundation

/// Rotation (quaternion unitaire), composantes x, y, z, w.
public struct Quat: Sendable, Equatable {
    public var x, y, z, w: Double
    public init(x: Double, y: Double, z: Double, w: Double) { self.x = x; self.y = y; self.z = z; self.w = w }

    public static let identity = Quat(x: 0, y: 0, z: 0, w: 1)

    public init(axis: Vec3, angle: Double) {
        let a = axis.normalized
        let s = sin(angle / 2)
        self.init(x: a.x * s, y: a.y * s, z: a.z * s, w: cos(angle / 2))
    }

    /// Plus petite rotation qui amène la direction `a` sur la direction `b`.
    public init(from a: Vec3, to b: Vec3) {
        let u = a.normalized, v = b.normalized
        let d = u.dot(v)
        if d > 1 - 1e-9 { self = .identity; return }
        if d < -1 + 1e-9 {
            var axis = Vec3(1, 0, 0).cross(u)
            if axis.length < 1e-6 { axis = Vec3(0, 1, 0).cross(u) }
            self.init(axis: axis, angle: .pi)
            return
        }
        let c = u.cross(v)
        let q = Quat(x: c.x, y: c.y, z: c.z, w: 1 + d)
        self = q.normalized
    }

    public var normalized: Quat {
        let n = (x * x + y * y + z * z + w * w).squareRoot()
        return Quat(x: x / n, y: y / n, z: z / n, w: w / n)
    }

    /// Composition : `self` appliquée après `q`.
    public static func * (p: Quat, q: Quat) -> Quat {
        Quat(x: p.w * q.x + p.x * q.w + p.y * q.z - p.z * q.y,
             y: p.w * q.y - p.x * q.z + p.y * q.w + p.z * q.x,
             z: p.w * q.z + p.x * q.y - p.y * q.x + p.z * q.w,
             w: p.w * q.w - p.x * q.x - p.y * q.y - p.z * q.z)
    }

    public func rotate(_ v: Vec3) -> Vec3 {
        let q = Vec3(x, y, z)
        let t = q.cross(v) * 2
        return v + t * w + q.cross(t)
    }
}

/// Une animation : pour certains os, une rotation à chaque instant (repère de la pièce).
public struct AnimationClip: Sendable {
    public var name: String
    public var duration: Double
    public var times: [Double]
    /// Index de l'os → une rotation par instant de `times`.
    public var rotations: [Int: [Quat]]
}

/// Animations de base calculées pour un squelette automatique.
public enum AnimationLibrary {
    public static func clips(for skeleton: Skeleton) -> [AnimationClip] {
        switch skeleton.body {
        case .human: [humanIdle(skeleton), humanWalk(skeleton), humanWave(skeleton)]
        case .fourLegged: [animalIdle(skeleton), animalWalk(skeleton)]
        }
    }

    static let up = Vec3(0, 0, 1)

    /// Construit un clip en échantillonnant `pose(t)` (t entre 0 et 1).
    static func clip(_ name: String, duration: Double, steps: Int = 24, skeleton: Skeleton,
                     pose: (Double) -> [String: Quat]) -> AnimationClip {
        let times = (0...steps).map { duration * Double($0) / Double(steps) }
        var rotations: [Int: [Quat]] = [:]
        for (k, t) in times.enumerated() {
            for (joint, q) in pose(t / duration) {
                guard let i = skeleton.index(of: joint) else { continue }
                rotations[i, default: Array(repeating: .identity, count: k)].append(q)
            }
        }
        // Un os absent d'une image garde la rotation neutre.
        for (i, list) in rotations where list.count < times.count {
            rotations[i] = list + Array(repeating: .identity, count: times.count - list.count)
        }
        return AnimationClip(name: name, duration: duration, times: times, rotations: rotations)
    }

    /// Axe autour duquel une jambe se balance vers l'avant (angle positif = vers l'avant).
    static func swingAxis(_ s: Skeleton) -> Vec3 { (-up).cross(s.forward).normalized }

    /// Bras ramenés le long du corps, à partir de la pose du scan.
    static func armsDown(_ s: Skeleton) -> [String: Quat] {
        var out: [String: Quat] = [:]
        for suffix in ["_l", "_r"] {
            guard let u = s.index(of: "upper_arm" + suffix), let h = s.index(of: "hand" + suffix) else { continue }
            let d = s.joints[h].position - s.joints[u].position
            let side = s.lateral * (s.lateral.dot(d) >= 0 ? 1 : -1)
            out["upper_arm" + suffix] = Quat(from: d, to: -up * 0.96 + side * 0.28)
        }
        return out
    }

    static func humanIdle(_ s: Skeleton) -> AnimationClip {
        let a = swingAxis(s)
        let down = armsDown(s)
        return clip("repos", duration: 3, skeleton: s) { t in
            let breathe = sin(2 * .pi * t)
            var pose = down
            pose["chest"] = Quat(axis: a, angle: -0.03 * breathe)
            pose["head"] = Quat(axis: a, angle: 0.04 * sin(2 * .pi * t + 1))
            for side in ["_l", "_r"] {
                if let d = down["upper_arm" + side] { pose["upper_arm" + side] = Quat(axis: s.forward, angle: 0.02 * breathe) * d }
            }
            return pose
        }
    }

    static func humanWalk(_ s: Skeleton) -> AnimationClip {
        let a = swingAxis(s)
        let down = armsDown(s)
        return clip("marche", duration: 1.1, skeleton: s) { t in
            let phase = 2 * .pi * t
            var pose: [String: Quat] = [:]
            for (suffix, shift) in [("_l", 0.0), ("_r", Double.pi)] {
                let swing = sin(phase + shift)
                pose["thigh" + suffix] = Quat(axis: a, angle: 0.45 * swing)
                pose["shin" + suffix] = Quat(axis: a, angle: -0.7 * max(0, sin(phase + shift - 1.2)))
                pose["foot" + suffix] = Quat(axis: a, angle: 0.15 * swing)
                if let d = down["upper_arm" + suffix] {
                    pose["upper_arm" + suffix] = Quat(axis: a, angle: -0.35 * swing) * d
                }
                pose["forearm" + suffix] = Quat(axis: a, angle: 0.25 + 0.15 * max(0, -swing))
            }
            pose["hips"] = Quat(axis: up, angle: 0.08 * sin(phase))
            pose["chest"] = Quat(axis: up, angle: -0.12 * sin(phase))
            return pose
        }
    }

    static func humanWave(_ s: Skeleton) -> AnimationClip {
        let down = armsDown(s)
        return clip("salut", duration: 2, skeleton: s) { t in
            var pose = down
            if let u = s.index(of: "upper_arm_r"), let h = s.index(of: "hand_r") {
                let d = s.joints[h].position - s.joints[u].position
                let side = s.lateral * (s.lateral.dot(d) >= 0 ? 1 : -1)
                pose["upper_arm_r"] = Quat(from: d, to: up * 0.45 + side * 0.9)
                // L'avant-bras se lève puis se balance de gauche à droite.
                let raise = Quat(axis: s.forward, angle: side.dot(s.lateral) > 0 ? 1.2 : -1.2)
                pose["forearm_r"] = Quat(axis: s.forward, angle: 0.35 * sin(4 * .pi * t)) * raise
            }
            pose["head"] = Quat(axis: up, angle: 0.15 * sin(2 * .pi * t))
            return pose
        }
    }

    static func animalIdle(_ s: Skeleton) -> AnimationClip {
        let a = swingAxis(s)
        return clip("repos", duration: 3, skeleton: s) { t in
            [
                "spine": Quat(axis: a, angle: 0.02 * sin(2 * .pi * t)),
                "neck": Quat(axis: a, angle: -0.05 * sin(2 * .pi * t + 0.5)),
                "tail": Quat(axis: up, angle: 0.35 * sin(4 * .pi * t)),
                "jaw": Quat(axis: a, angle: -0.05 * max(0, sin(2 * .pi * t))),
            ]
        }
    }

    static func animalWalk(_ s: Skeleton) -> AnimationClip {
        let a = swingAxis(s)
        return clip("marche", duration: 0.9, skeleton: s) { t in
            let phase = 2 * .pi * t
            var pose: [String: Quat] = [:]
            // Pas en diagonale : avant gauche avec arrière droit.
            for (leg, shift) in [("front_l", 0.0), ("back_r", 0.0), ("front_r", Double.pi), ("back_l", Double.pi)] {
                let swing = sin(phase + shift)
                pose["leg_" + leg] = Quat(axis: a, angle: 0.4 * swing)
                let bend = 0.5 * max(0, sin(phase + shift + 1.4))
                pose["knee_" + leg] = Quat(axis: a, angle: leg.hasPrefix("front") ? -bend : bend)
            }
            pose["tail"] = Quat(axis: up, angle: 0.25 * sin(2 * phase))
            pose["neck"] = Quat(axis: a, angle: 0.06 * sin(2 * phase))
            pose["spine"] = Quat(axis: up, angle: 0.04 * sin(phase))
            return pose
        }
    }
}
