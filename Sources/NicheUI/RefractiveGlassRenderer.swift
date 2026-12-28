import AppKit
import CoreGraphics
import Foundation
import Metal
import NicheCore
import NicheMenuBarEngine
import ScreenCaptureKit
import simd

/// Measured perceptual luminance behind the floating Niche panel so text & monochrome icons
/// remain effortlessly readable across bright web pages, dark terminals, and high-contrast wallpapers.
public struct BackdropLuminanceMetrics: Sendable, Equatable {
    /// Perceptual luma `0.0` (pitch black) .. `1.0` (pure white).
    public let averageLuma: Double
    /// Standard deviation of luma across the panel footprint (high = busy/mixed background).
    public let contrastSpread: Double

    public var isDarkBackdrop: Bool { averageLuma < 0.50 }
    public var isBusyBackdrop: Bool { contrastSpread > 0.16 }
}

/// GPU-accelerated rounded-rectangle optical refraction, RGB chromatic dispersion, silky center frost,
/// and specular rim renderer — inspired by real-backdrop Liquid Glass optical refraction physics.
/// Compiles its Metal compute pipeline once at runtime on Apple Silicon (zero Xcode/metallib tooling
/// requirement) and executes in ~1 ms per frame.
@MainActor
public final class RefractiveGlassRenderer {
    public static let shared = RefractiveGlassRenderer()

    private struct LensUniforms {
        var outSize: SIMD2<Float>
        var inSize: SIMD2<Float>
        var insetOrigin: SIMD2<Float>
        var cornerRadius: Float
        var rimWidth: Float
        var strength: Float
        var dispersion: Float
        var centerBlur: Float
        var isDarkBackdrop: Float
    }

    public struct RenderResult {
        public let image: CGImage
        public let metrics: BackdropLuminanceMetrics
        public let scale: CGFloat
    }

    private let device: MTLDevice?
    private let commandQueue: MTLCommandQueue?
    private var pipelineState: MTLComputePipelineState?
    private var didAttemptCompile = false

    private init() {
        let dev = MTLCreateSystemDefaultDevice()
        self.device = dev
        self.commandQueue = dev?.makeCommandQueue()
    }

    public var isMetalAvailable: Bool {
        ensurePipeline() != nil
    }

    /// Captures the exact desktop region behind `glassFrameInScreen` (excluding Niche itself),
    /// measures its perceptual luminance, and renders the Metal rounded-rectangle refractive lens.
    public func captureAndRender(
        glassFrameInScreen: NSRect,
        cornerRadius: CGFloat = 20,
        renderRefraction: Bool
    ) async -> (image: CGImage?, metrics: BackdropLuminanceMetrics, scale: CGFloat)? {
        guard LiveIconCapture.hasScreenRecordingPermission else { return nil }
        guard glassFrameInScreen.width >= 60, glassFrameInScreen.height >= 60 else { return nil }

        let screen = NSScreen.screens.first(where: { $0.frame.intersects(glassFrameInScreen) }) ?? NSScreen.main
        guard let screen else { return nil }
        let scale: CGFloat = renderRefraction ? min(screen.backingScaleFactor, 2.0) : 1.0
        let bleedPt: CGFloat = renderRefraction ? 28.0 : 0.0

        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let screenNum = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
            let display = content.displays.first(where: { $0.displayID == screenNum })
                ?? content.displays.first(where: { $0.frame.intersects(screen.frame) })
                ?? content.displays.first
            guard let display else { return nil }

            let myPID = ProcessInfo.processInfo.processIdentifier
            let myApps = content.applications.filter { $0.processID == myPID }
            let filter = SCContentFilter(display: display, excludingApplications: myApps, exceptingWindows: [])

            // Convert AppKit bottom-left screen frame -> display-local top-left coordinates
            let localX = glassFrameInScreen.minX - screen.frame.minX
            let localY = screen.frame.maxY - glassFrameInScreen.maxY

            let rawMinX = localX - bleedPt
            let rawMinY = localY - bleedPt
            let rawMaxX = localX + glassFrameInScreen.width + bleedPt
            let rawMaxY = localY + glassFrameInScreen.height + bleedPt

            let clampedMinX = max(0, rawMinX)
            let clampedMinY = max(0, rawMinY)
            let clampedMaxX = min(display.frame.width, rawMaxX)
            let clampedMaxY = min(display.frame.height, rawMaxY)
            let capW = clampedMaxX - clampedMinX
            let capH = clampedMaxY - clampedMinY
            guard capW >= 32, capH >= 32 else { return nil }

            let cfg = SCStreamConfiguration()
            cfg.sourceRect = CGRect(x: clampedMinX, y: clampedMinY, width: capW, height: capH)
            if renderRefraction {
                cfg.width = max(1, Int((capW * scale).rounded()))
                cfg.height = max(1, Int((capH * scale).rounded()))
            } else {
                // Ultra-fast tiny luminance probe (zero extra RAM) for Clear / Auto text contrast
                cfg.width = 48
                cfg.height = 48
            }
            cfg.showsCursor = false

            let captured = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
            let metrics = Self.measureLuminance(of: captured)

            guard renderRefraction else {
                return (nil, metrics, scale)
            }

            let insetOrigin = SIMD2<Float>(
                Float((localX - clampedMinX) * scale),
                Float((localY - clampedMinY) * scale)
            )
            let outW = max(1, Int((glassFrameInScreen.width * scale).rounded()))
            let outH = max(1, Int((glassFrameInScreen.height * scale).rounded()))

            let rendered = renderRefractiveCGImage(
                source: captured,
                outWidth: outW,
                outHeight: outH,
                insetOrigin: insetOrigin,
                scale: Float(scale),
                cornerRadiusPt: Float(cornerRadius),
                isDarkBackdrop: metrics.isDarkBackdrop
            )
            return (rendered, metrics, scale)
        } catch {
            return nil
        }
    }

    /// Runs the Metal rounded-box optical refraction + RGB dispersion + center frost shader on `source`.
    public func renderRefractiveCGImage(
        source: CGImage,
        outWidth: Int,
        outHeight: Int,
        insetOrigin: SIMD2<Float>,
        scale: Float,
        cornerRadiusPt: Float,
        isDarkBackdrop: Bool
    ) -> CGImage? {
        guard let device,
              let queue = commandQueue,
              let pipeline = ensurePipeline() else {
            return nil
        }

        let srcW = source.width
        let srcH = source.height
        guard srcW > 0, srcH > 0, outWidth > 0, outHeight > 0 else { return nil }

        return autoreleasepool {
            // Upload source CGImage into an RGBA8Unorm Metal texture
            var srcPixels = [UInt8](repeating: 0, count: srcW * srcH * 4)
            let cs = CGColorSpaceCreateDeviceRGB()
            let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            guard let srcCtx = CGContext(
                data: &srcPixels,
                width: srcW,
                height: srcH,
                bitsPerComponent: 8,
                bytesPerRow: srcW * 4,
                space: cs,
                bitmapInfo: bitmapInfo
            ) else {
                return nil
            }
            srcCtx.draw(source, in: CGRect(x: 0, y: 0, width: srcW, height: srcH))

            let inDesc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm,
                width: srcW,
                height: srcH,
                mipmapped: false
            )
            inDesc.usage = [.shaderRead]
            guard let inTex = device.makeTexture(descriptor: inDesc) else { return nil }
            inTex.replace(
                region: MTLRegionMake2D(0, 0, srcW, srcH),
                mipmapLevel: 0,
                withBytes: srcPixels,
                bytesPerRow: srcW * 4
            )
            srcPixels.removeAll(keepingCapacity: false)

            let outDesc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm,
                width: outWidth,
                height: outHeight,
                mipmapped: false
            )
            outDesc.usage = [.shaderWrite]
            guard let outTex = device.makeTexture(descriptor: outDesc) else { return nil }

            var uniforms = LensUniforms(
                outSize: SIMD2<Float>(Float(outWidth), Float(outHeight)),
                inSize: SIMD2<Float>(Float(srcW), Float(srcH)),
                insetOrigin: insetOrigin,
                cornerRadius: cornerRadiusPt * scale,
                rimWidth: 34.0 * scale,
                strength: 26.0 * scale,
                dispersion: 1.35,
                centerBlur: 3.6 * scale,
                isDarkBackdrop: isDarkBackdrop ? 1.0 : 0.0
            )

            guard let cmdBuf = queue.makeCommandBuffer(),
                  let enc = cmdBuf.makeComputeCommandEncoder() else {
                return nil
            }
            enc.setComputePipelineState(pipeline)
            enc.setTexture(inTex, index: 0)
            enc.setTexture(outTex, index: 1)
            enc.setBytes(&uniforms, length: MemoryLayout<LensUniforms>.stride, index: 0)

            let tgW = min(16, pipeline.threadExecutionWidth)
            let tgH = max(1, min(16, pipeline.maxTotalThreadsPerThreadgroup / tgW))
            let threadsPerGroup = MTLSize(width: tgW, height: tgH, depth: 1)
            let threadsPerGrid = MTLSize(width: outWidth, height: outHeight, depth: 1)
            enc.dispatchThreads(threadsPerGrid, threadsPerThreadgroup: threadsPerGroup)
            enc.endEncoding()
            cmdBuf.commit()
            cmdBuf.waitUntilCompleted()

            var outPixels = [UInt8](repeating: 0, count: outWidth * outHeight * 4)
            outTex.getBytes(
                &outPixels,
                bytesPerRow: outWidth * 4,
                from: MTLRegionMake2D(0, 0, outWidth, outHeight),
                mipmapLevel: 0
            )

            guard let outProvider = CGDataProvider(data: Data(outPixels) as CFData) else { return nil }
            return CGImage(
                width: outWidth,
                height: outHeight,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: outWidth * 4,
                space: cs,
                bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
                provider: outProvider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
            )
        }
    }

    /// Computes perceptual luma average and contrast spread over a fast 16×16 downsample.
    public nonisolated static func measureLuminance(of image: CGImage) -> BackdropLuminanceMetrics {
        let side = 16
        var buf = [UInt8](repeating: 0, count: side * side * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &buf,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return BackdropLuminanceMetrics(averageLuma: 0.5, contrastSpread: 0.1)
        }
        ctx.interpolationQuality = .low
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))

        var sum = 0.0
        var sumSq = 0.0
        let count = Double(side * side)
        for i in 0..<(side * side) {
            let idx = i * 4
            let r = Double(buf[idx]) / 255.0
            let g = Double(buf[idx + 1]) / 255.0
            let b = Double(buf[idx + 2]) / 255.0
            let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
            sum += y
            sumSq += y * y
        }
        let mean = sum / count
        let variance = max(0.0, (sumSq / count) - mean * mean)
        return BackdropLuminanceMetrics(averageLuma: mean, contrastSpread: sqrt(variance))
    }

    private func ensurePipeline() -> MTLComputePipelineState? {
        if let pipelineState { return pipelineState }
        guard !didAttemptCompile, let device else { return nil }
        didAttemptCompile = true
        do {
            let lib = try device.makeLibrary(source: Self.metalShaderSource, options: nil)
            guard let fn = lib.makeFunction(name: "roundedLiquidGlassLens") else { return nil }
            let pipe = try device.makeComputePipelineState(function: fn)
            self.pipelineState = pipe
            return pipe
        } catch {
            return nil
        }
    }

    // Pure Metal Rounded-Box Liquid Glass Shader:
    // - Exact rounded-rectangle SDF edge bevel refraction (no circular mismatch)
    // - RGB chromatic dispersion prism fringe along the curved glass rim
    // - Silky 9-tap optical frost in the interior for crisp readability over noisy backgrounds
    // - Adaptive translucent glass body glaze + directional specular edge highlight
    private static let metalShaderSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct LensUniforms {
        float2 outSize;
        float2 inSize;
        float2 insetOrigin;
        float cornerRadius;
        float rimWidth;
        float strength;
        float dispersion;
        float centerBlur;
        float isDarkBackdrop;
    };

    inline float sdRoundedBox(float2 p, float2 b, float r) {
        float2 q = abs(p) - b + r;
        return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
    }

    inline half sampleChannelBlurred(
        texture2d<half, access::sample> tex,
        sampler s,
        float2 posPx,
        float2 invInSize,
        float blurPx,
        int ch
    ) {
        float2 uv = clamp(posPx * invInSize, float2(0.001), float2(0.999));
        if (blurPx <= 0.35) {
            return tex.sample(s, uv)[ch];
        }
        // Smooth 2-ring 17-tap Gaussian disk eliminates text double-image aliasing cleanly
        float r1 = blurPx * 0.48;
        float r2 = blurPx * 1.00;
        const float2 dirs[8] = {
            float2( 1.0,  0.0), float2(-1.0,  0.0),
            float2( 0.0,  1.0), float2( 0.0, -1.0),
            float2( 0.7071,  0.7071), float2(-0.7071,  0.7071),
            float2( 0.7071, -0.7071), float2(-0.7071, -0.7071)
        };
        half sum = tex.sample(s, uv)[ch] * 0.16h;
        for (int i = 0; i < 8; i++) {
            float2 uv1 = clamp(uv + dirs[i] * r1 * invInSize, float2(0.001), float2(0.999));
            float2 uv2 = clamp(uv + dirs[i] * r2 * invInSize, float2(0.001), float2(0.999));
            sum += tex.sample(s, uv1)[ch] * 0.0725h;
            sum += tex.sample(s, uv2)[ch] * 0.0325h;
        }
        return sum;
    }

    kernel void roundedLiquidGlassLens(
        texture2d<half, access::sample> inTex [[texture(0)]],
        texture2d<half, access::write> outTex [[texture(1)]],
        constant LensUniforms& u [[buffer(0)]],
        uint2 gid [[thread_position_in_grid]]
    ) {
        if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) { return; }

        constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
        float2 pos = float2(gid) + 0.5;
        float2 halfSize = u.outSize * 0.5;
        float2 p = pos - halfSize;

        float sd = sdRoundedBox(p, halfSize, u.cornerRadius);
        // Smooth anti-aliased corner alpha
        half cornerMask = half(1.0 - smoothstep(-0.75, 0.75, sd));
        if (cornerMask <= 0.001h) {
            outTex.write(half4(0.0h), gid);
            return;
        }

        // Smooth outward normal from rounded-box SDF gradient
        float gx = sdRoundedBox(p + float2(1.0, 0.0), halfSize, u.cornerRadius)
                 - sdRoundedBox(p - float2(1.0, 0.0), halfSize, u.cornerRadius);
        float gy = sdRoundedBox(p + float2(0.0, 1.0), halfSize, u.cornerRadius)
                 - sdRoundedBox(p - float2(0.0, 1.0), halfSize, u.cornerRadius);
        float2 grad = float2(gx, gy);
        float gLen = length(grad);
        float2 normal = gLen > 0.0001 ? (grad / gLen) : float2(0.0, 0.0);

        float distToEdge = max(-sd, 0.0);
        float t = 1.0 - smoothstep(0.0, u.rimWidth, distToEdge);
        float band = pow(t, 2.35);

        // Gentle C-infinity smooth center lens magnification + strong curved rim refraction
        float2 normCenter = p / max(halfSize, float2(1.0));
        float bulge = 1.0 - clamp(dot(normCenter, normCenter), 0.0, 1.0);
        float2 baseOffset = -normal * (u.strength * band) - p * (0.028 * bulge);

        // RGB chromatic dispersion fringe concentrated cleanly along the curved meniscus bevel
        float chroma = u.dispersion * u.strength * 0.17 * band;
        float2 srcBase = u.insetOrigin + pos + baseOffset;
        float2 redPos   = srcBase + normal * chroma;
        float2 greenPos = srcBase;
        float2 bluePos  = srcBase - normal * chroma;

        float2 invInSize = 1.0 / max(u.inSize, float2(1.0));
        float blurPx = u.centerBlur + band * (u.centerBlur * 0.55);

        half r = sampleChannelBlurred(inTex, s, redPos, invInSize, blurPx, 0);
        half g = sampleChannelBlurred(inTex, s, greenPos, invInSize, blurPx, 1);
        half b = sampleChannelBlurred(inTex, s, bluePos, invInSize, blurPx, 2);
        half3 rgb = half3(r, g, b);

        // Gentle vibrancy boost so optical glass looks jewellike rather than muddy gray
        half luma = dot(rgb, half3(0.2126h, 0.7152h, 0.0722h));
        rgb = mix(half3(luma), rgb, 1.12h);

        // Adaptive optical body glaze ensuring effortless icon/text legibility in the center
        half3 glazeColor = u.isDarkBackdrop > 0.5
            ? half3(0.09h, 0.105h, 0.135h)
            : half3(0.975h, 0.985h, 1.0h);
        half glazeAmt = u.isDarkBackdrop > 0.5 ? 0.28h : 0.24h;
        rgb = mix(rgb, glazeColor, glazeAmt * (1.0h - half(band) * 0.45h));

        // Directional top-left & subtle bottom-right wet-glass specular bevel rim
        float rimLine = smoothstep(5.0, 0.0, distToEdge);
        float topLeftLight = max(0.0, dot(normal, normalize(float2(-0.55, -0.83))));
        float botRightBounce = max(0.0, dot(normal, normalize(float2(0.55, 0.83))));
        half spec = half(rimLine * (0.28 * topLeftLight + 0.12 * botRightBounce + 0.08));

        // Subtle cool-to-warm prismatic glint right on the outer bevel
        half3 prismRim = half3(
            spec * half(1.0 + 0.18 * topLeftLight),
            spec * 1.02h,
            spec * half(1.0 + 0.24 * botRightBounce)
        );
        rgb = clamp(rgb + prismRim, 0.0h, 1.0h);

        outTex.write(half4(rgb * cornerMask, cornerMask), gid);
    }
    """
}
