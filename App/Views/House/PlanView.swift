import DesignSystem
import GeometryKit
import SwiftUI

/// Plan coté d'un niveau (F-31) : dessin à l'écran, et fichier SVG à l'échelle pour imprimer à 100 %.
struct PlanView: View {
    let building: Building
    @State var level: Int
    @State private var scale = 100.0
    @State private var file: URL?

    var body: some View {
        VStack(spacing: 12) {
            Picker("Niveau", selection: $level) {
                ForEach(building.levels, id: \.self) { Text(Building.levelName($0)).tag($0) }
            }
            .pickerStyle(.segmented)
            Canvas { ctx, size in draw(ctx, size) }
                .background(.white, in: .rect(cornerRadius: 12))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Picker("Échelle", selection: $scale) {
                Text("1/50").tag(50.0); Text("1/100").tag(100.0); Text("1/200").tag(200.0)
            }
            .pickerStyle(.segmented)
            if let file {
                HouseShareButton(title: "Exporter le plan (SVG à l'échelle)", file: file)
            }
            Text("Aide à la conception : à relire et valider par toi ou un professionnel. Imprime à 100 %, sans « ajuster à la page ».")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(16)
        .navigationTitle("Plan")
        .task(id: "\(level)-\(scale)") { write() }
    }

    private func write() {
        let svg = building.planSVG(level: level, scale: scale)
        let url = FileManager.default.temporaryDirectory.appending(path: "\(building.name) \(Building.levelName(level)) 1-\(Int(scale)).svg")
        try? svg.data(using: .utf8)?.write(to: url, options: .atomic)
        file = url
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize) {
        let rooms = building.rooms(on: level)
        var lo = CGPoint(x: Double.infinity, y: Double.infinity), hi = CGPoint(x: -Double.infinity, y: -Double.infinity)
        for r in rooms {
            let b = building.outer(r).bounds
            lo = CGPoint(x: min(lo.x, b.min.x), y: min(lo.y, b.min.y)); hi = CGPoint(x: max(hi.x, b.max.x), y: max(hi.y, b.max.y))
        }
        guard lo.x.isFinite, hi.x > lo.x, hi.y > lo.y else { return }
        let k = min((size.width - 24) / (hi.x - lo.x), (size.height - 24) / (hi.y - lo.y))
        func p(_ v: Vec2) -> CGPoint { CGPoint(x: 12 + (v.x - lo.x) * k, y: size.height - 12 - (v.y - lo.y) * k) }
        func path(_ c: Contour) -> Path {
            var path = Path()
            path.addLines(c.points.map(p)); path.closeSubpath(); return path
        }
        for r in rooms {
            let walls = building.walls(of: r)
            var wall = path(building.outer(r)); wall.addPath(path(r.outline))
            ctx.fill(wall, with: .color(.black.opacity(0.8)), style: FillStyle(eoFill: true))
            for o in r.openings {
                let pts = r.outline.points, n = pts.count
                guard o.wall < n else { continue }
                let t = o.wall < walls.count ? walls[o.wall].thickness : building.wallThickness
                let a = pts[o.wall], b = pts[(o.wall + 1) % n]
                let dir = (b - a).normalized, nrm = Vec2(dir.y, -dir.x)
                let s0 = a + dir * o.offset, s1 = a + dir * (o.offset + o.width)
                ctx.fill(path(Contour([s0 - nrm * 20, s1 - nrm * 20, s1 + nrm * (t + 20), s0 + nrm * (t + 20)])),
                         with: .color(o.kind == .window ? .blue.opacity(0.35) : .white))
            }
            for f in r.fixtures ?? [] {
                let shape = path(f.footprint)
                if f.kind == .niche {
                    ctx.fill(shape, with: .color(.white))
                    ctx.stroke(shape, with: .color(.gray), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                } else {
                    ctx.fill(shape, with: .color(f.confirmed ? Color.orange.opacity(0.35) : Color.gray.opacity(0.3)))
                    ctx.stroke(shape, with: .color(f.confirmed ? .orange : .gray), lineWidth: 1)
                }
            }
            // Cotes intérieures de chaque mur.
            let pts = r.outline.points
            for i in pts.indices {
                let a = pts[i], b = pts[(i + 1) % pts.count]
                let len = (b - a).length
                guard len * k > 40 else { continue }
                let d = (b - a).normalized
                let mid = (a + b) * 0.5 + Vec2(-d.y, d.x) * (14 / k)
                ctx.draw(Text(String(format: "%.2f", len / 1000).replacingOccurrences(of: ".", with: ","))
                    .font(.system(size: 9)).foregroundStyle(.blue), at: p(mid))
            }
            let c = p(r.outline.centroid)
            let s = r.outline.size
            ctx.draw(Text(r.name).font(.caption.bold()).foregroundStyle(.black), at: CGPoint(x: c.x, y: c.y - 8))
            ctx.draw(Text(String(format: "%.1f m² · %.2f × %.2f", r.area / 1e6, s.x / 1000, s.y / 1000).replacingOccurrences(of: ".", with: ","))
                .font(.caption2).foregroundStyle(.gray), at: CGPoint(x: c.x, y: c.y + 8))
        }
    }
}
