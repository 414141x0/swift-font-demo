// Rectangles and text on the GPU, in two layers: the page, and what lies over it.

import FontGPU
import GPU
import GPUMetal
import SwiftFont

final class Painter {
    enum Layer { case page, overlay }
    /// Its place, its colour, and the radius of its corners.
    private typealias Box = InlineArray<3, SIMD4<Float>>

    var gpu: MetalDevice
    private var page: TextRenderer<MetalDevice>, overlay: TextRenderer<MetalDevice>
    private let boxes: GPUPipeline
    private var ring = GPUFrameBuffer(framesInFlight: 6)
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
        page = try TextRenderer(&gpu, options: options)
        overlay = try TextRenderer(&gpu)
        boxes = try gpu.makePipeline(GPUPipelineDescriptor(source: Self.shader, vertex: "box_vertex", fragment: "box_fragment"))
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
            let buffer = try ring.next(list.span.bytes, with: &gpu)
            var a = GPUArguments()
            a.append(buffer.address); a.append(SIMD2(Float(width), Float(height)))
            all.append(GPUDraw(boxes, instanceCount: list.count, arguments: a, buffers: [buffer]))
        }
        glyphs = 0
        try add(pageBoxes)
        for d in try page.commands(width: width, height: height, with: &gpu) { glyphs += d.instanceCount; all.append(d) }
        try add(overlayBoxes)
        all += try overlay.commands(width: width, height: height, with: &gpu)
        return all
    }

    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Box { float4 frame, color, radius; };
    struct Arguments { const device Box* boxes; float2 size; };
    struct Corner { float4 position [[position]]; float2 at; float2 extent [[flat]]; float4 color [[flat]]; float radius [[flat]]; };

    vertex Corner box_vertex(uint v [[vertex_id]], uint i [[instance_id]], constant Arguments& a [[buffer(0)]]) {
        const device Box& b = a.boxes[i];
        float2 unit = float2(v & 1, v >> 1), extra = (unit * 2 - 1) * 0.5, p = b.frame.xy + unit * b.frame.zw + extra;
        Corner c;
        c.position = float4(p.x / a.size.x * 2 - 1, 1 - p.y / a.size.y * 2, 0, 1);
        c.extent = b.frame.zw / 2;
        c.at = (unit - 0.5) * b.frame.zw + extra;
        c.color = b.color; c.radius = min(b.radius.x, min(c.extent.x, c.extent.y));
        return c;
    }
    fragment float4 box_fragment(Corner c [[stage_in]]) {
        float2 d = abs(c.at) - c.extent + c.radius;
        return c.color * saturate(0.5 - (length(max(d, 0)) + min(max(d.x, d.y), 0.0) - c.radius));
    }
    """
}
