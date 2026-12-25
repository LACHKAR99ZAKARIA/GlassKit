import SwiftUI
import UIKit

// MARK: - Verre réfractant avant iOS 26
//
// SwiftUI public ne sait pas déformer ce qui passe DERRIÈRE une vue. On utilise donc, comme
// Telegram, des classes PRIVÉES de Core Animation (`CABackdropLayer`, `CAFilter`,
// `CAMutableMeshTransform`). Conséquences: Apple peut refuser l'app à la review, et une mise à
// jour d'iOS peut les changer. `.glassRefraction(false)` revient au flou public.
// Si une classe manque, `LiquidBackdrop.isAvailable` est faux et on retombe sur le flou.

private struct GlassRefractionKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    public var glassRefraction: Bool {
        get { self[GlassRefractionKey.self] }
        set { self[GlassRefractionKey.self] = newValue }
    }
}

extension View {
    /// Réfraction du verre avant iOS 26 (API privées). Activée par défaut; `false` = flou public.
    public func glassRefraction(_ enabled: Bool) -> some View {
        environment(\.glassRefraction, enabled)
    }
}

private typealias MeshFactory = @convention(c) (AnyObject, Selector, UInt, UnsafeRawPointer, UInt, UnsafeRawPointer, NSString) -> NSObject?

private let meshSelector = NSSelectorFromString("meshTransformWithVertexCount:vertices:faceCount:faces:depthNormalization:")
private let filterSelector = NSSelectorFromString("filterWithName:")

// Dispositions mémoire attendues par CAMeshTransform.
private struct MeshVertex { var from: CGPoint; var x: CGFloat; var y: CGFloat; var z: CGFloat }
private struct MeshFace { var indices: (UInt32, UInt32, UInt32, UInt32); var w: (Float, Float, Float, Float) }

struct LiquidBackdrop<S: InsettableShape>: UIViewRepresentable {
    let shape: S
    /// Verre `clear`: lisse, bord plus courbé. Sinon: givré (le fond est diffusé, pas flouté).
    let clear: Bool

    static var isAvailable: Bool {
        guard NSClassFromString("CABackdropLayer") != nil,
              let filter = NSClassFromString("CAFilter") as? NSObject.Type,
              let mesh = NSClassFromString("CAMutableMeshTransform") as? NSObject.Type
        else { return false }
        return filter.responds(to: filterSelector) && mesh.responds(to: meshSelector)
    }

    func makeUIView(context: Context) -> LiquidBackdropView { LiquidBackdropView() }

    func updateUIView(_ view: LiquidBackdropView, context: Context) {
        view.configure(blur: clear ? 0.8 : 1.2, bend: clear ? 16 : 20, frost: clear ? 0 : 4) { shape.path(in: $0).cgPath }
    }
}

private final class BackdropHostView: UIView {
    override class var layerClass: AnyClass {
        NSClassFromString("CABackdropLayer") ?? CALayer.self
    }
}

final class LiquidBackdropView: UIView {
    private let backdrop = BackdropHostView()
    private let maskShape = CAShapeLayer()
    private var path: ((CGRect) -> CGPath)?
    private var blur: CGFloat = 3
    private var bend: CGFloat = 20
    /// Amplitude (pt) de la diffusion givrée; 0 = verre lisse.
    private var frost: CGFloat = 0
    private var builtSize = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        addSubview(backdrop)
        layer.mask = maskShape
        backdrop.layer.setValue(1, forKey: "scale")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(blur: CGFloat, bend: CGFloat, frost: CGFloat, path: @escaping (CGRect) -> CGPath) {
        self.path = path
        if self.blur != blur || self.bend != bend || self.frost != frost || backdrop.layer.filters == nil {
            self.blur = blur
            self.bend = bend
            self.frost = frost
            builtSize = .zero
            backdrop.layer.filters = [saturationFilter(1.15), blurFilter(blur)].compactMap { $0 }
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let path, bounds.width > 1, bounds.height > 1 else { return }
        backdrop.frame = bounds
        let outline = path(bounds)
        maskShape.path = outline
        guard builtSize != bounds.size else { return }
        builtSize = bounds.size
        backdrop.layer.setValue(mesh(size: bounds.size, radius: cornerRadius(of: outline)), forKey: "meshTransform")
    }

    /// Rayon d'angle d'un chemin arrondi: on avance sur la diagonale jusqu'à entrer dans la forme.
    private func cornerRadius(of path: CGPath) -> CGFloat {
        let half = min(bounds.width, bounds.height) / 2
        var low: CGFloat = 0, high = half
        for _ in 0..<10 {
            let mid = (low + high) / 2
            if path.contains(CGPoint(x: mid, y: mid)) { high = mid } else { low = mid }
        }
        return min(half, high / (1 - 1 / 2.0.squareRoot()))
    }

    /// Grille régulière à l'arrivée; à la source, les points proches du bord sont pris plus à
    /// l'intérieur, le long de la normale: le fond se courbe comme dans une lentille.
    private func mesh(size: CGSize, radius: CGFloat) -> NSObject? {
        let columns = max(2, min(120, Int(size.width / 3)))
        let rows = max(2, min(60, Int(size.height / 3)))
        let band = max(1, min(min(size.width, size.height) / 2, 22))
        let amount = min(bend, band * 0.9)

        var vertices: [MeshVertex] = []
        for row in 0...rows {
            for column in 0...columns {
                let u = CGFloat(column) / CGFloat(columns)
                let v = CGFloat(row) / CGFloat(rows)
                // Distance signée à un rectangle arrondi, centré.
                let px = (u - 0.5) * size.width, py = (v - 0.5) * size.height
                let qx = abs(px) - (size.width / 2 - radius), qy = abs(py) - (size.height / 2 - radius)
                let distance = hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - radius
                var nx: CGFloat = 0, ny: CGFloat = 0
                if qx > 0 && qy > 0 {
                    let length = hypot(qx, qy)
                    nx = qx / length; ny = qy / length
                } else if qx > qy {
                    nx = 1
                } else {
                    ny = 1
                }
                if px < 0 { nx = -nx }
                if py < 0 { ny = -ny }
                let t = max(0, min(1, 1 + distance / band))
                let shift = amount * t * t
                // Givre: chaque point va chercher le fond un peu à côté, au hasard (mais
                // toujours le même hasard, pour que le verre ne scintille pas).
                let grainX = Self.noise(column, row, 1) * frost
                let grainY = Self.noise(column, row, 2) * frost
                let from = CGPoint(x: u - (nx * shift - grainX) / size.width,
                                   y: v - (ny * shift - grainY) / size.height)
                vertices.append(MeshVertex(from: from, x: u, y: v, z: 0))
            }
        }

        var faces: [MeshFace] = []
        for row in 0..<rows {
            for column in 0..<columns {
                let a = UInt32(row * (columns + 1) + column), c = a + UInt32(columns + 1)
                faces.append(MeshFace(indices: (a, a + 1, c + 1, c), w: (0, 0, 0, 0)))
            }
        }

        guard let type = NSClassFromString("CAMutableMeshTransform") as? NSObject.Type,
              let method = class_getClassMethod(type, meshSelector) else { return nil }
        let make = unsafeBitCast(method_getImplementation(method), to: MeshFactory.self)
        let result = vertices.withUnsafeBytes { v in
            faces.withUnsafeBytes { f in
                make(type, meshSelector, UInt(vertices.count), v.baseAddress!,
                     UInt(faces.count), f.baseAddress!, "none")
            }
        }
        result?.setValue(0, forKey: "subdivisionSteps")
        return result
    }

    /// Pseudo-hasard stable dans -1...1.
    private static func noise(_ x: Int, _ y: Int, _ seed: Int) -> CGFloat {
        var h = UInt64(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263 &+ seed &* 2_147_483_647)
        h = (h ^ (h >> 13)) &* 1_274_126_177
        h ^= h >> 16
        return CGFloat(h % 2001) / 1000 - 1
    }

    private func filter(_ name: String) -> NSObject? {
        (NSClassFromString("CAFilter") as? NSObject.Type)?
            .perform(filterSelector, with: name)?.takeUnretainedValue() as? NSObject
    }

    private func blurFilter(_ radius: CGFloat) -> NSObject? {
        let blur = filter("gaussianBlur")
        blur?.setValue(radius, forKey: "inputRadius")
        return blur
    }

    private func saturationFilter(_ s: Float) -> NSObject? {
        let matrix = filter("colorMatrix")
        let r = (1 - s) * 0.213, g = (1 - s) * 0.715, b = (1 - s) * 0.072
        var values: [Float] = [r + s, g, b, 0, 0.02,
                               r, g + s, b, 0, 0.02,
                               r, g, b + s, 0, 0.02,
                               0, 0, 0, 1, 0]
        matrix?.setValue(NSValue(bytes: &values, objCType: "{CAColorMatrix=ffffffffffffffffffff}"),
                         forKey: "inputColorMatrix")
        return matrix
    }
}

// MARK: - Grain du givre

/// Le grain fin d'un verre dépoli: une tuile de bruit clair/sombre, générée une fois.
struct FrostGrain: View {
    var body: some View {
        Image(uiImage: Self.tile)
            .resizable(resizingMode: .tile)
            .allowsHitTesting(false)
    }

    private static let tile: UIImage = {
        let side = 128
        var generator = SystemRandomNumberGenerator()
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let white = Bool.random(using: &generator)
            let alpha = UInt8.random(in: 0...34, using: &generator)
            let value = white ? alpha : 0           // RGB prémultiplié
            pixels[i] = value; pixels[i + 1] = value; pixels[i + 2] = value; pixels[i + 3] = alpha
        }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32,
                            bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                            provider: provider, decode: nil, shouldInterpolate: false,
                            intent: .defaultIntent)!
        return UIImage(cgImage: image, scale: 2, orientation: .up)
    }()
}
