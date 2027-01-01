// Rectangles and text on the GPU, in two layers: the page, and what lies over it.

import FontGPU
import GPU
import GPUMetal
import ShaderDialect
import Shaders
import ShaderShapes
import SwiftFont

final class Painter {
    enum Layer { case page, overlay }
    /// Its place, its colour, and the radius of its corners.
    private typealias Box = InlineArray<3, SIMD4<Float>>

    let gpu: MetalDevice
    private var page: TextRenderer<MetalDevice>, overlay: TextRenderer<MetalDevice>
    private let boxes: Boxes.Pipeline
    private var pageBoxes: [Box] = [], overlayBoxes: [Box] = []
    private(set) var width = 0, height = 0
    /// Pixels in a point.
    private(set) var scale: Float = 2
    /// Glyphs drawn in the last frame.
    private(set) var glyphs = 0
    var layer = Layer.page

    init() throws {
        gpu = try MetalDevice()
        var options = GlyphCacheOptions()
        options.pageSize = 2048; options.maximumPages = 8
        page = try TextRenderer(gpu, options: options)
        overlay = try TextRenderer(gpu)
        boxes = try gpu.makePipeline(Boxes.self)
    }

    /// Text with more pixels per em is drawn from its outlines.
    var outlinesAbove: Float { get { page.outlinesAbove } set { page.outlinesAbove = newValue } }
    /// Glyphs that had to be drawn because they weren't in the atlas.
    var misses: Int { page.cache.misses }

    func begin(width: Int, height: Int, scale: Float) {
        self.width = width; self.height = height; self.scale = scale
        page.begin(); overlay.begin()
        pageBoxes.removeAll(keepingCapacity: true); overlayBoxes.removeAll(keepingCapacity: true)
        layer = .page
    }

    /// Everything here is in points, with y down.
    func fill(_ r: LayoutRect, _ color: RGBA, radius: Float = 0) {
        let premultiplied = SIMD4(color.x * color.w, color.y * color.w, color.z * color.w, color.w)
        let box: Box = [SIMD4(Float(r.x * Double(scale)), Float(r.y * Double(scale)), Float(r.width) * scale, Float(r.height) * scale), premultiplied, SIMD4(radius * scale, 0, 0, 0)]
        if layer == .page { pageBoxes.append(box) } else { overlayBoxes.append(box) }
    }

    func draw(_ layout: borrowing TextLayout, lines: Range<Int>? = nil, at p: LayoutPoint, zoom: Double = 1, color: (Int) -> RGBA) {
        let at = p * Double(scale), scale = Float(Double(scale) * zoom)
        if layer == .page { page.add(layout, lines: lines, at: at, scale: scale, color: color) }
        else { overlay.add(layout, lines: lines, at: at, scale: scale, color: color) }
    }

    func finish() throws -> [GPUDraw] {
        var all: [GPUDraw] = []
        func add(_ list: [Box]) throws {
            if list.isEmpty { return }
            all.append(boxes(count: list.count, all: try gpu.temporary(list.span).bound(to: Boxes.Box.self), size: SIMD2(Float(width), Float(height))))
        }
        glyphs = 0
        try add(pageBoxes)
        for d in try page.commands(width: width, height: height) { if case .exactly(let n) = d.count { glyphs += n.y }; all.append(d) }
        try add(overlayBoxes)
        all += try overlay.commands(width: width, height: height)
        return all
    }
}

/// Boxes with round corners.
@Drawing private nonisolated struct Boxes {
    struct Box: BitwiseCopyable { var frame: SIMD4<Float>, color: SIMD4<Float>, radius: SIMD4<Float> }
    let all: Reads<Box>, size: float2

    struct Corner: Varyings {
        var at = float2(), extent = float2(), color = float4(), radius = float()
        mutating func visit(_ v: inout VaryingVisitor) { v.straight(&at); v.flat(&extent); v.flat(&color); v.flat(&radius) }
    }
    func corner(_ v: VertexInputs) -> (float4, Corner) {
        let box = all[v.instance], frame = box.frame, extent = frame.zw / 2
        // Half a pixel more on each side, for soft edges.
        let unit = float2(float(v.vertex & 1), float(v.vertex >> 1)) - 0.5, at = unit * frame.zw + unit, p = frame.xy + extent + at
        return (float4(p.x / size.x * 2 - 1, 1 - p.y / size.y * 2, 0, 1), Corner(at: at, extent: extent, color: box.color, radius: min(box.radius.x, min(extent.x, extent.y))))
    }
    func pixel(_ p: FragmentInputs, _ c: Corner) -> float4 { c.color * RoundedBox(extent: c.extent, radius: c.radius, isContinuous: false).edge(at: c.at).coverage() }
}
