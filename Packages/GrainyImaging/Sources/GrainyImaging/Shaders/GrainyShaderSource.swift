import Foundation

/// Embedded Metal Shading Language source compiled at runtime per MTLDevice.
/// Embedding directly in Swift guarantees deterministic availability across iOS devices,
/// iOS Simulators, unit tests, and SwiftUI previews without SwiftPM .metal bundle quirks.
/// Canonical reference shader: Shaders/GrainyShaders.metal.
enum GrainyShaderSource {
    static let source: String = #"""
#include <metal_stdlib>
using namespace metal;

// ============================================================================
// GRAINY — Custom Metal Compute Kernels for Extended Linear Display P3 Imaging
// Separated into:
//   A. Technical Color Management (SDR/HDR headroom guard — bit-exact on SDR)
//   B. Creative Film Simulation (color science, tone curve, bloom/halation, optics, grain)
// All spatial parameters are resolution-independent (normalized to image short edge)
// and tile-aware via fullExtent + outputOrigin + inputOrigin for seamless 48MP renders.
// ============================================================================

struct TechnicalSDRGuardUniforms {
    float inputOriginX;
    float inputMaxY;
    float outputOriginX;
    float outputMaxY;
    float hdrHeadroom; // <= 1.01 -> exact SDR passthrough; > 1.01 -> smooth highlight shoulder
};

struct ColorToneUniforms {
    // Tile & full-image geometry
    float inputOriginX;
    float inputMaxY;
    float outputOriginX;
    float outputMaxY;

    // White balance & exposure
    float exposureMultiplier;
    float wbGainR;
    float wbGainG;
    float wbGainB;

    // Row-major 3x3 linear RGB crosstalk matrix
    float m00; float m01; float m02;
    float m10; float m11; float m12;
    float m20; float m21; float m22;

    // Tone response & shoulder roll-off
    float contrast;
    float highlightRolloff;
    float highlightKnee;
    float shadowLift;
    float fadeBlackPoint;

    // 5-point parametric film characteristic curve (X = 0.0, 0.25, 0.5, 0.75, 1.0)
    float curve0;
    float curve1;
    float curve2;
    float curve3;
    float curve4;

    // Color saturation, vibrance, skin protection, split tints
    float saturation;
    float vibrance;
    float skinToneProtection;
    float shadowTintR;
    float shadowTintG;
    float shadowTintB;
    float highlightTintR;
    float highlightTintG;
    float highlightTintB;

    // Fujifilm-inspired Tone, Color Chrome, Monochrome & Sepia controls
    float highlightTone;          // -2.0 ... +4.0
    float shadowTone;             // -2.0 ... +4.0
    float colorChromeStrength;    // 0.0 ... 1.0
    float colorChromeBlueStrength;// 0.0 ... 1.0
    float clarity;                // -1.0 ... +1.0
    float monochromeWeight;       // 0.0 ... 1.0
    float sepiaAmount;            // 0.0 ... 1.0
};

struct HighlightExtractUniforms {
    float inputOriginX;
    float inputMaxY;
    float outputOriginX;
    float outputMaxY;
    float threshold;
    float kneeSoftness;
    float tintR;
    float tintG;
    float tintB;
    float intensity;
};

struct GlowCompositeUniforms {
    float baseOriginX;
    float baseMaxY;
    float glowOriginX;
    float glowMaxY;
    float outputOriginX;
    float outputMaxY;
};

struct LUT3DUniforms {
    float inputOriginX;
    float inputMaxY;
    float outputOriginX;
    float outputMaxY;
    float lutSize;
    float strength;
    float domainMinR;
    float domainMinG;
    float domainMinB;
    float domainMaxR;
    float domainMaxG;
    float domainMaxB;
};

struct LensOpticsUniforms {
    float fullOriginX;
    float fullOriginY;
    float fullWidth;
    float fullHeight;
    float inputOriginX;
    float inputMaxY;
    float outputOriginX;
    float outputMaxY;
    float caMaxShiftPixels;
    float edgeSoftness;
    float vignetteIntensity;
    float vignetteFalloff;
    float flashFalloffStrength;
    float flashSpecularBoost;
    float lightLeakIntensity;
    float lightLeakR;
    float lightLeakG;
    float lightLeakB;
    float lightLeakSeed;
    int fisheyeMode;           // 0 = off, 1 = circular equidistant fisheye, 2 = full-frame wide fisheye
    float barrelDistortion;    // Brown-Conrady k1 radial distortion
    float starlightIntensity;  // 0.0 ... 1.0 4-point cross-screen diffraction star filter
};

struct GrainNoiseUniforms {
    float fullOriginX;
    float fullOriginY;
    float fullWidth;
    float fullHeight;
    float inputOriginX;
    float inputMaxY;
    float outputOriginX;
    float outputMaxY;
    int grainModel;            // 0 = none, 1 = silverHalideColor, 2 = silverHalideMono, 3 = ccdDigitalNoise
    float grainIntensity;
    float grainCellPixels;
    float grainRoughness;
    float digitalNoiseIntensity;
    float digitalChromaRatio;
    float seed;
    float dustAmount;          // 0.0 ... 1.0 procedural luma-masked emulsion dust specks
    float scratchAmount;       // 0.0 ... 1.0 subtle vertical film transport scratches
    float paperTextureAmount;  // 0.0 ... 1.0 instant/print paper micro-weave
    float chemicalIrregularity;// 0.0 ... 1.0 organic analog chemical density drift
};

// Display P3 luminance weights
constant float3 kP3Luma = float3(0.22897456f, 0.69173852f, 0.07928691f);

// Smooth linear <-> perceptual gamma transfer for curve & saturation steps
static inline float linearToPerceptual(float x) {
    float clamped = max(x, 0.0f);
    return (clamped <= 0.0031308f)
        ? (12.92f * clamped)
        : (1.055f * pow(clamped, 1.0f / 2.4f) - 0.055f);
}

static inline float3 linearToPerceptual3(float3 c) {
    return float3(linearToPerceptual(c.r), linearToPerceptual(c.g), linearToPerceptual(c.b));
}

static inline float perceptualToLinear(float x) {
    float clamped = max(x, 0.0f);
    return (clamped <= 0.04045f)
        ? (clamped / 12.92f)
        : pow((clamped + 0.055f) / 1.055f, 2.4f);
}

static inline float3 perceptualToLinear3(float3 c) {
    return float3(perceptualToLinear(c.r), perceptualToLinear(c.g), perceptualToLinear(c.b));
}

// Smooth rational highlight shoulder compression preserving linear headroom > 1.0
static inline float compressHighlightShoulder(float x, float knee, float rolloff) {
    if (x <= knee || rolloff <= 0.001f) {
        return x;
    }
    float headroom = max(1.0f - knee, 0.05f);
    float excess = x - knee;
    float strength = mix(0.15f, 2.6f, clamp(rolloff, 0.0f, 1.0f));
    float compressed = knee + headroom * (1.0f - exp(-excess * strength / headroom));
    return mix(x, compressed, clamp(rolloff, 0.0f, 1.0f));
}

// Monotonic-safe Catmull-Rom interpolation across 5 equally spaced control points [0, 0.25, 0.5, 0.75, 1.0].
// Boundary points are linearly extrapolated so an identity [0, 0.25, 0.5, 0.75, 1.0] curve
// evaluates as an exact linear identity without bowing upper highlights toward white.
static inline float evalToneCurve5(float x, float y0, float y1, float y2, float y3, float y4) {
    float cx = clamp(x, 0.0f, 1.0f);
    float t = cx * 4.0f;
    int seg = clamp(int(floor(t)), 0, 3);
    float u = t - float(seg);

    float pts[5] = { y0, y1, y2, y3, y4 };
    float p1 = pts[seg];
    float p2 = pts[seg + 1];
    float p0 = (seg == 0) ? (2.0f * p1 - p2) : pts[seg - 1];
    float p3 = (seg == 3) ? (2.0f * p2 - p1) : pts[seg + 2];

    float m1 = 0.5f * (p2 - p0);
    float m2 = 0.5f * (p3 - p1);
    float u2 = u * u;
    float u3 = u2 * u;

    float h00 = 2.0f * u3 - 3.0f * u2 + 1.0f;
    float h10 = u3 - 2.0f * u2 + u;
    float h01 = -2.0f * u3 + 3.0f * u2;
    float h11 = u3 - u2;

    return clamp(h00 * p1 + h10 * m1 + h01 * p2 + h11 * m2, 0.0f, 1.0f);
}

// Fast 2D hash & smooth value noise for procedural silver-halide grain and CCD noise
static inline float hash21(float2 p, float seed) {
    float3 p3 = fract(float3(p.xyx) * 0.1031f + seed * 0.0173f);
    p3 += dot(p3, p3.yzx + 33.33f);
    return fract((p3.x + p3.y) * p3.z);
}

static inline float valueNoise2D(float2 p, float seed) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0f - 2.0f * f);

    float a = hash21(i + float2(0.0f, 0.0f), seed);
    float b = hash21(i + float2(1.0f, 0.0f), seed);
    float c = hash21(i + float2(0.0f, 1.0f), seed);
    float d = hash21(i + float2(1.0f, 1.0f), seed);

    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// ============================================================================
// TECHNICAL KERNEL: Neutral SDR / HDR Headroom Guard (Stage A)
// - Strictly preserves SDR [0.0 ... 1.0] pixels untouched when hdrHeadroom <= 1.01
// - Smoothly tone-maps extended HDR pixels (> 1.0 linear) without clipping to flat white
// ============================================================================
kernel void grainy_technical_sdr_guard_kernel(
    texture2d<float, access::read> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant TechnicalSDRGuardUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) {
        return;
    }

    int2 inCoord = int2(
        int(round(u.outputOriginX - u.inputOriginX)) + int(gid.x),
        int(round(u.inputMaxY - u.outputMaxY)) + int(gid.y)
    );
    inCoord.x = clamp(inCoord.x, 0, int(inTex.get_width()) - 1);
    inCoord.y = clamp(inCoord.y, 0, int(inTex.get_height()) - 1);

    float4 src = inTex.read(uint2(inCoord));
    float3 rgb = max(src.rgb, float3(0.0f));

    if (u.hdrHeadroom <= 1.01f) {
        // Pure SDR path: only protect isolated out-of-gamut / >1.0 linear spikes softly,
        // leaving all valid [0.0 ... 1.0] SDR pixels mathematically untouched.
        float peak = max(rgb.r, max(rgb.g, rgb.b));
        if (peak <= 1.0f) {
            outTex.write(float4(rgb, src.a), gid);
            return;
        }
        float excess = peak - 1.0f;
        float compressed = 1.0f - 0.04f * exp(-excess * 4.0f);
        // Scale down gently to 1.0 ceiling preserving hue ratios
        rgb *= (min(1.0f, compressed) / peak);
        outTex.write(float4(rgb, src.a), gid);
        return;
    }

    // Extended HDR-to-SDR smooth shoulder compression starting at knee = 0.82 linear,
    // preserving midtones & shadows [0.0 ... 0.82] 1:1 while rolling off [0.82 ... hdrHeadroom] into [0.82 ... 1.0].
    float peak = max(rgb.r, max(rgb.g, rgb.b));
    const float knee = 0.82f;
    if (peak > knee) {
        float range = max(u.hdrHeadroom - knee, 0.25f);
        float t = (peak - knee) / range;
        float shoulder = knee + (1.0f - knee) * (1.0f - exp(-t * 2.2f)) / (1.0f - exp(-2.2f));
        float target = min(shoulder, 1.0f);
        float scale = target / max(peak, 1e-5f);
        float desat = clamp((peak - 1.0f) * 0.25f, 0.0f, 0.35f);
        float luma = dot(rgb * scale, kP3Luma);
        rgb = mix(rgb * scale, float3(luma), desat);
    }

    outTex.write(float4(rgb, src.a), gid);
}

// ============================================================================
// KERNEL 1: Linear Color Science, 3x3 Crosstalk Matrix, Highlight/Shadow Tone,
//           Color Chrome, Monochrome/Sepia & 5-Point Characteristic Curve
// ============================================================================
kernel void grainy_color_tone_kernel(
    texture2d<float, access::read> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant ColorToneUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) {
        return;
    }

    int2 inCoord = int2(
        int(round(u.outputOriginX - u.inputOriginX)) + int(gid.x),
        int(round(u.inputMaxY - u.outputMaxY)) + int(gid.y)
    );
    inCoord.x = clamp(inCoord.x, 0, int(inTex.get_width()) - 1);
    inCoord.y = clamp(inCoord.y, 0, int(inTex.get_height()) - 1);

    float4 src = inTex.read(uint2(inCoord));
    float3 rgb = max(src.rgb, float3(0.0f));

    // 1. Scene-referred exposure + chromatic white balance adaptation
    rgb *= u.exposureMultiplier;
    rgb *= float3(u.wbGainR, u.wbGainG, u.wbGainB);

    // 2. 3x3 linear dye-coupler / Bayer crosstalk color matrix
    float3 matrixed = float3(
        u.m00 * rgb.r + u.m01 * rgb.g + u.m02 * rgb.b,
        u.m10 * rgb.r + u.m11 * rgb.g + u.m12 * rgb.b,
        u.m20 * rgb.r + u.m21 * rgb.g + u.m22 * rgb.b
    );
    rgb = max(matrixed, float3(0.0f));

    // 3. Linear highlight shoulder compression (creamy film shoulder vs crisp CCD / DR200 / DR400)
    float lumaLin = dot(rgb, kP3Luma);
    if (lumaLin > u.highlightKnee && u.highlightRolloff > 0.001f) {
        float compressedLuma = compressHighlightShoulder(lumaLin, u.highlightKnee, u.highlightRolloff);
        float ratio = compressedLuma / max(lumaLin, 1e-5f);
        float3 scaled = rgb * ratio;
        float desatAmt = clamp((lumaLin - u.highlightKnee) * 0.45f * u.highlightRolloff, 0.0f, 0.55f);
        rgb = mix(scaled, float3(compressedLuma), desatAmt);
    }

    // Softly retain any remaining linear highlight peak > 1.0 before perceptual curve evaluation
    float peakLin = max(rgb.r, max(rgb.g, rgb.b));
    if (peakLin > 1.0f) {
        float excess = peakLin - 1.0f;
        float softPeak = 0.94f + 0.06f * (1.0f - exp(-(excess + 0.06f) / 0.18f));
        rgb *= (softPeak / peakLin);
    }

    // 4. Perceptual characteristic curve, contrast, shadow lift & Fujifilm Highlight/Shadow Tone
    float3 p = linearToPerceptual3(rgb);

    // Shadow lift concentrated in toe
    float lumaP = dot(p, kP3Luma);
    float shadowWeight = pow(max(1.0f - clamp(lumaP, 0.0f, 1.0f), 1e-6f), 2.2f);
    p += float3(u.shadowLift * shadowWeight * 0.55f);

    // Fujifilm-inspired Highlight Tone (-2 soft ... +4 hard) & Shadow Tone (-2 lifted ... +4 crushed)
    if (abs(u.highlightTone) > 0.01f) {
        float hiMask = smoothstep(0.45f, 0.96f, clamp(lumaP, 0.0f, 1.0f));
        p += float3(u.highlightTone * 0.036f * hiMask);
    }
    if (abs(u.shadowTone) > 0.01f) {
        float shMask = pow(max(1.0f - smoothstep(0.02f, 0.52f, clamp(lumaP, 0.0f, 1.0f)), 1e-6f), 1.4f);
        p -= float3(u.shadowTone * 0.034f * shMask);
    }

    // Midtone S-curve contrast around perceptual 0.50 (+ subtle clarity midtone slope)
    float effectiveContrast = u.contrast * (1.0f + u.clarity * 0.14f);
    p = (p - 0.5f) * effectiveContrast + 0.5f;

    // 5-point characteristic film curve (boundary-extrapolated Catmull-Rom)
    p.r = evalToneCurve5(p.r, u.curve0, u.curve1, u.curve2, u.curve3, u.curve4);
    p.g = evalToneCurve5(p.g, u.curve0, u.curve1, u.curve2, u.curve3, u.curve4);
    p.b = evalToneCurve5(p.b, u.curve0, u.curve1, u.curve2, u.curve3, u.curve4);

    // 5. Color Chrome Effect (deepens rich saturated colors) & Color Chrome FX Blue (deepens saturated blues/skies)
    lumaP = clamp(dot(p, kP3Luma), 0.0f, 1.0f);
    float maxC = max(p.r, max(p.g, p.b));
    float minC = min(p.r, min(p.g, p.b));
    float chroma = max(maxC - minC, 0.0f);

    if (u.colorChromeStrength > 0.01f && chroma > 0.08f) {
        float highSatMask = smoothstep(0.18f, 0.65f, chroma) * smoothstep(0.12f, 0.85f, lumaP);
        float darken = 1.0f - (u.colorChromeStrength * 0.18f * highSatMask);
        p *= darken;
        lumaP = clamp(dot(p, kP3Luma), 0.0f, 1.0f);
    }

    if (u.colorChromeBlueStrength > 0.01f && p.b > p.r && p.b > p.g) {
        float blueDominance = clamp((p.b - max(p.r, p.g)) * 3.0f, 0.0f, 1.0f);
        float skyMask = blueDominance * smoothstep(0.15f, 0.90f, lumaP);
        float blueDarken = 1.0f - (u.colorChromeBlueStrength * 0.22f * skyMask);
        p *= blueDarken;
        p.b = min(1.0f, p.b + u.colorChromeBlueStrength * 0.045f * skyMask);
        lumaP = clamp(dot(p, kP3Luma), 0.0f, 1.0f);
    }

    // 6. Shadow & highlight split tinting
    float invLuma = 1.0f - lumaP;
    float sMask = invLuma * invLuma;
    float hMask = lumaP * lumaP;
    p += float3(u.shadowTintR, u.shadowTintG, u.shadowTintB) * sMask;
    p += float3(u.highlightTintR, u.highlightTintG, u.highlightTintB) * hMask;

    // 7. Skin-tone protected saturation & vibrance
    float skinMask = 0.0f;
    if (p.r > p.g && p.g > p.b) {
        float rgDiff = clamp((p.r - p.g) * 3.5f, 0.0f, 1.0f);
        float gbDiff = clamp((p.g - p.b) * 3.5f, 0.0f, 1.0f);
        float skinLuma = smoothstep(0.18f, 0.42f, lumaP) * (1.0f - smoothstep(0.78f, 0.96f, lumaP));
        skinMask = rgDiff * gbDiff * skinLuma;
    }

    maxC = max(p.r, max(p.g, p.b));
    minC = min(p.r, min(p.g, p.b));
    float currentSat = maxC - minC;
    float vibranceFactor = 1.0f + u.vibrance * (1.0f - currentSat) * (1.0f - skinMask * u.skinToneProtection);
    float satDelta = (u.saturation - 1.0f) * (1.0f - skinMask * u.skinToneProtection * 0.65f);
    float totalSat = max(0.0f, (1.0f + satDelta) * vibranceFactor);
    p = mix(float3(lumaP), p, totalSat);

    // 8. Monochrome (ACROS / B&W) and Darkroom Sepia toning
    if (u.monochromeWeight > 0.01f) {
        float panLuma = clamp(dot(p, float3(0.30f, 0.59f, 0.11f)), 0.0f, 1.0f);
        float3 mono = float3(panLuma);
        if (u.sepiaAmount > 0.01f) {
            float3 sepiaColor = float3(
                min(1.0f, panLuma * 1.09f + 0.030f),
                min(1.0f, panLuma * 0.99f + 0.012f),
                max(0.0f, panLuma * 0.82f - 0.015f)
            );
            mono = mix(mono, sepiaColor, clamp(u.sepiaAmount, 0.0f, 1.0f));
        }
        p = mix(p, mono, clamp(u.monochromeWeight, 0.0f, 1.0f));
    }

    // 9. Matte black-point fade
    if (u.fadeBlackPoint > 0.0001f) {
        p = u.fadeBlackPoint + p * (1.0f - u.fadeBlackPoint);
    }

    float3 outLinear = perceptualToLinear3(clamp(p, 0.0f, 1.0f));
    outTex.write(float4(outLinear, src.a), gid);
}

// ============================================================================
// KERNEL 1B: 3D .cube LUT Color Grading (2D Strip Texture with Trilinear B-Slice)
// Samples perceptual Display P3 coordinates cleanly through an uploaded N×N×N .cube LUT
// and returns Extended Linear Display P3 while preserving source alpha.
// ============================================================================
kernel void grainy_lut3d_kernel(
    texture2d<float, access::read> inTex [[texture(0)]],
    texture2d<float, access::sample> lutTex [[texture(1)]],
    texture2d<float, access::write> outTex [[texture(2)]],
    constant LUT3DUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) {
        return;
    }

    int2 inCoord = int2(
        int(round(u.outputOriginX - u.inputOriginX)) + int(gid.x),
        int(round(u.inputMaxY - u.outputMaxY)) + int(gid.y)
    );
    inCoord.x = clamp(inCoord.x, 0, int(inTex.get_width()) - 1);
    inCoord.y = clamp(inCoord.y, 0, int(inTex.get_height()) - 1);

    float4 src = inTex.read(uint2(inCoord));
    if (u.strength <= 0.001f || u.lutSize < 2.0f) {
        outTex.write(src, gid);
        return;
    }

    float3 p = linearToPerceptual3(max(src.rgb, float3(0.0f)));
    float3 dMin = float3(u.domainMinR, u.domainMinG, u.domainMinB);
    float3 dMax = float3(u.domainMaxR, u.domainMaxG, u.domainMaxB);
    float3 dSpan = max(dMax - dMin, float3(1e-4f));
    float3 normC = clamp((p - dMin) / dSpan, 0.0f, 1.0f);

    float n = u.lutSize;
    float maxIdx = n - 1.0f;
    float bScaled = normC.b * maxIdx;
    float bLow = floor(bScaled);
    float bHigh = min(bLow + 1.0f, maxIdx);
    float bFrac = bScaled - bLow;

    float texW = n * n;
    float texH = n;
    float rCoord = normC.r * maxIdx + 0.5f;
    float gCoord = normC.g * maxIdx + 0.5f;

    constexpr sampler lutSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uvLow = float2((bLow * n + rCoord) / texW, gCoord / texH);
    float2 uvHigh = float2((bHigh * n + rCoord) / texW, gCoord / texH);

    float3 colLow = lutTex.sample(lutSampler, uvLow).rgb;
    float3 colHigh = lutTex.sample(lutSampler, uvHigh).rgb;
    float3 lutP = mix(colLow, colHigh, bFrac);

    float3 blendedP = mix(p, lutP, clamp(u.strength, 0.0f, 1.0f));
    float3 outLinear = perceptualToLinear3(clamp(blendedP, 0.0f, 1.0f));
    outTex.write(float4(outLinear, src.a), gid);
}

// ============================================================================
// KERNEL 2: Linear Specular Highlight Extraction for Halation & Diffusion Bloom
// Writes alpha = 0.0f so emission buffers never corrupt downstream premultiplied alpha.
// ============================================================================
kernel void grainy_highlight_extract_kernel(
    texture2d<float, access::read> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant HighlightExtractUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) {
        return;
    }

    int2 inCoord = int2(
        int(round(u.outputOriginX - u.inputOriginX)) + int(gid.x),
        int(round(u.inputMaxY - u.outputMaxY)) + int(gid.y)
    );
    inCoord.x = clamp(inCoord.x, 0, int(inTex.get_width()) - 1);
    inCoord.y = clamp(inCoord.y, 0, int(inTex.get_height()) - 1);

    float4 src = inTex.read(uint2(inCoord));
    float3 rgb = max(src.rgb, float3(0.0f));
    float luma = dot(rgb, kP3Luma);

    float knee = max(u.kneeSoftness, 0.02f);
    float soft = clamp(luma - u.threshold + knee, 0.0f, 2.0f * knee);
    soft = (soft * soft) / (4.0f * knee);
    float contribution = max(luma - u.threshold, soft) / max(luma, 1e-4f);
    contribution = max(contribution, 0.0f);

    float3 glow = rgb * contribution * float3(u.tintR, u.tintG, u.tintB) * u.intensity;
    outTex.write(float4(glow, 0.0f), gid);
}

// ============================================================================
// KERNEL 2B: Highlight-Preserving Glow Composite (Halation & Optical Bloom)
// Uses energy-bounded soft-screen attenuation so luminous halation & bloom
// preserve bright highlight detail instead of blowing out into flat pure white.
// ============================================================================
kernel void grainy_glow_composite_kernel(
    texture2d<float, access::read> baseTex [[texture(0)]],
    texture2d<float, access::read> glowTex [[texture(1)]],
    texture2d<float, access::write> outTex [[texture(2)]],
    constant GlowCompositeUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) {
        return;
    }

    int2 baseCoord = int2(
        int(round(u.outputOriginX - u.baseOriginX)) + int(gid.x),
        int(round(u.baseMaxY - u.outputMaxY)) + int(gid.y)
    );
    baseCoord.x = clamp(baseCoord.x, 0, int(baseTex.get_width()) - 1);
    baseCoord.y = clamp(baseCoord.y, 0, int(baseTex.get_height()) - 1);

    int2 glowCoord = int2(
        int(round(u.outputOriginX - u.glowOriginX)) + int(gid.x),
        int(round(u.glowMaxY - u.outputMaxY)) + int(gid.y)
    );
    glowCoord.x = clamp(glowCoord.x, 0, int(glowTex.get_width()) - 1);
    glowCoord.y = clamp(glowCoord.y, 0, int(glowTex.get_height()) - 1);

    float4 baseSrc = baseTex.read(uint2(baseCoord));
    float3 base = max(baseSrc.rgb, float3(0.0f));
    float3 glow = max(glowTex.read(uint2(glowCoord)).rgb, float3(0.0f));

    // Damp additive glow proportionally over already-bright highlights so clouds/skin/walls never clip flat white
    float3 headroomAtten = clamp(1.0f - base * 0.72f, 0.12f, 1.0f);
    float3 combined = base + glow * headroomAtten;

    float peak = max(combined.r, max(combined.g, combined.b));
    if (peak > 0.96f) {
        float excess = peak - 0.96f;
        float rolled = 0.96f + 0.04f * (1.0f - exp(-excess / 0.08f));
        combined *= (rolled / peak);
    }

    outTex.write(float4(combined, baseSrc.a), gid);
}

// ============================================================================
// KERNEL 3: Lens Optics — Circular/Wide Fisheye, Brown-Conrady Distortion,
//           Chromatic Aberration, Peripheral Softness, Direct Flash Falloff,
//           Analog Light Leaks & Natural Vignette
// ============================================================================
kernel void grainy_lens_optics_kernel(
    texture2d<float, access::sample> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant LensOpticsUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) {
        return;
    }

    constexpr sampler linearSampler(coord::pixel, address::clamp_to_edge, filter::linear);

    float ciX = u.outputOriginX + float(gid.x);
    float ciY = (u.outputMaxY - 1.0f) - float(gid.y);

    // Normalized optical coordinates [0, 1] & [-1, +1] relative to full image frame
    float2 uv = float2(
        (ciX - u.fullOriginX) / max(u.fullWidth, 1.0f),
        (ciY - u.fullOriginY) / max(u.fullHeight, 1.0f)
    );
    float2 centered = uv * 2.0f - 1.0f;
    float aspect = u.fullWidth / max(u.fullHeight, 1.0f);

    // 0. Optical Lens Projection (Circular Equidistant Fisheye, Wide Fisheye, or Brown-Conrady Barrel Distortion)
    float2 sampleUV = uv;
    float fisheyeEdgeMask = 1.0f;

    if (u.fisheyeMode == 1) {
        // Circular equidistant fisheye inscribed neatly inside image short edge
        float2 p = centered;
        if (aspect >= 1.0f) {
            p.x *= aspect;
        } else {
            p.y /= max(aspect, 1e-4f);
        }
        float r = length(p);
        const float rMax = 0.96f;
        if (r > rMax + 0.018f) {
            outTex.write(float4(0.0f, 0.0f, 0.0f, 1.0f), gid);
            return;
        }
        fisheyeEdgeMask = 1.0f - smoothstep(rMax - 0.018f, rMax + 0.012f, r);
        float rn = clamp(r / rMax, 0.0f, 1.0f);
        float theta = rn * 1.5707963f;
        float phi = atan2(p.y, p.x);
        float sinTheta = sin(theta);
        float2 mapped = float2(sinTheta * cos(phi), sinTheta * sin(phi));
        if (aspect >= 1.0f) {
            mapped.x /= aspect;
        } else {
            mapped.y *= aspect;
        }
        sampleUV = clamp(mapped * 0.5f + 0.5f, float2(0.0f), float2(1.0f));
    } else if (u.fisheyeMode == 2) {
        // Full-frame rectilinear wide fisheye (strong curved horizon without circular black crop)
        float2 p = centered;
        p.x *= aspect;
        float r = length(p);
        float rCorner = length(float2(aspect, 1.0f));
        float rn = clamp(r / max(rCorner, 1e-4f), 0.0f, 1.0f);
        float theta = rn * 1.38f;
        float phi = atan2(p.y, p.x);
        float mappedR = sin(theta) / max(sin(1.38f), 1e-4f) * rCorner;
        float2 mapped = float2(mappedR * cos(phi) / max(aspect, 1e-4f), mappedR * sin(phi));
        sampleUV = clamp(mapped * 0.5f + 0.5f, float2(0.0f), float2(1.0f));
    } else if (fabs(u.barrelDistortion) > 0.005f) {
        // Brown-Conrady radial barrel/pincushion lens distortion (edge-safe scaled so corners never show black)
        float2 p = centered;
        float r2 = dot(p, p);
        float k = u.barrelDistortion * 0.28f;
        float normScale = (k > 0.0f) ? (1.0f / (1.0f + k * 2.0f)) : 1.0f;
        float2 distorted = p * (1.0f + k * r2) * normScale;
        sampleUV = clamp(distorted * 0.5f + 0.5f, float2(0.0f), float2(1.0f));
    }

    float radialSq = dot(centered, centered);
    float radial = sqrt(radialSq);

    float sampleCIX = u.fullOriginX + sampleUV.x * u.fullWidth;
    float sampleCIY = u.fullOriginY + sampleUV.y * u.fullHeight;
    float2 baseSample = float2(
        (sampleCIX - u.inputOriginX) + 0.5f,
        (u.inputMaxY - sampleCIY) - 0.5f
    );

    float4 centerSample = inTex.sample(linearSampler, baseSample);
    float3 rgb = centerSample.rgb;

    // 1. Lateral Chromatic Aberration (radial R/B dispersion stronger near corners)
    if (u.caMaxShiftPixels > 0.05f) {
        float2 radialDir = (radial > 1e-4f) ? (centered / radial) : float2(0.0f);
        float2 radialDirTex = float2(radialDir.x, -radialDir.y);
        float shift = u.caMaxShiftPixels * clamp(radialSq, 0.0f, 1.4f);
        float rSample = inTex.sample(linearSampler, baseSample + radialDirTex * shift).r;
        float bSample = inTex.sample(linearSampler, baseSample - radialDirTex * shift).b;
        rgb.r = rSample;
        rgb.b = bSample;
    }

    // 2. Vintage peripheral corner lens softness
    if (u.edgeSoftness > 0.01f) {
        float edgeMask = smoothstep(0.42f, 1.15f, radial) * clamp(u.edgeSoftness, 0.0f, 0.8f);
        if (edgeMask > 0.005f) {
            float blurOffset = 1.5f + edgeMask * 2.5f;
            float3 blurSum =
                inTex.sample(linearSampler, baseSample + float2( blurOffset,  0.0f)).rgb +
                inTex.sample(linearSampler, baseSample + float2(-blurOffset,  0.0f)).rgb +
                inTex.sample(linearSampler, baseSample + float2( 0.0f,  blurOffset)).rgb +
                inTex.sample(linearSampler, baseSample + float2( 0.0f, -blurOffset)).rgb;
            rgb = mix(rgb, blurSum * 0.25f, edgeMask * 0.65f);
        }
    }

    // 3. Direct xenon flash inverse-square foreground punch & peripheral dropoff
    if (u.flashFalloffStrength > 0.01f) {
        float centerPop = exp(-radialSq * 1.15f);
        float flashGain = mix(1.0f - u.flashFalloffStrength * 0.34f, 1.0f + u.flashFalloffStrength * 0.20f, centerPop);
        rgb *= flashGain;

        if (u.flashSpecularBoost > 0.01f) {
            float luma = dot(rgb, kP3Luma);
            float specMask = smoothstep(0.55f, 0.95f, luma) * centerPop;
            rgb += rgb * (specMask * u.flashSpecularBoost * 0.25f);
        }
    }

    // 4. Natural optical lens vignette (suppressed on circular fisheye since optical circle defines falloff)
    if (u.vignetteIntensity > 0.005f && u.fisheyeMode != 1) {
        float inner = mix(0.28f, 0.68f, clamp(u.vignetteFalloff, 0.0f, 1.0f));
        float outer = inner + mix(0.55f, 1.15f, clamp(u.vignetteFalloff, 0.0f, 1.0f));
        float vig = smoothstep(inner, outer, radial);
        float attenuation = 1.0f - vig * clamp(u.vignetteIntensity, 0.0f, 0.95f);
        rgb *= max(attenuation, 0.08f);
    }

    // 5. Analog film-door edge light leak (warm amber/crimson streak bleeding from frame hinge edge)
    if (u.lightLeakIntensity > 0.005f) {
        float hx = uv.x / 0.28f;
        float hy = (uv.y - 0.62f) / 0.42f;
        float edgeHinge = exp(-(hx * hx)) * (0.45f + 0.55f * exp(-(hy * hy)));
        float cx = (1.0f - uv.x) / 0.20f;
        float cy = (uv.y - 0.22f) / 0.30f;
        float cornerBleed = exp(-(cx * cx)) * exp(-(cy * cy)) * 0.55f;
        float leakMask = clamp(edgeHinge + cornerBleed, 0.0f, 1.0f) * clamp(u.lightLeakIntensity, 0.0f, 1.0f);
        float3 leakColor = float3(u.lightLeakR, u.lightLeakG, u.lightLeakB);
        float3 headroomAtten = clamp(1.0f - rgb * 0.65f, 0.15f, 1.0f);
        rgb += leakColor * (leakMask * 0.40f) * headroomAtten;
    }

    // 6. 4-Point Optical Starlight Cross-Screen Diffraction Filter on specular highlights
    if (u.starlightIntensity > 0.01f) {
        float shortEdge = min(u.fullWidth, u.fullHeight);
        float maxArmPx = clamp(shortEdge * 0.036f, 4.0f, 36.0f);
        float2 diagA = float2(0.70710678f, 0.70710678f);
        float2 diagB = float2(0.70710678f, -0.70710678f);
        float3 starAccum = float3(0.0f);

        for (int step = 1; step <= 6; ++step) {
            float t = float(step) / 6.0f;
            float dist = t * maxArmPx;
            float falloff = pow(1.0f - t * 0.85f, 1.85f);
            // Subtle optical diffraction rainbow shimmer along ray tips
            float3 prismTint = float3(1.06f, 0.98f + 0.06f * sin(t * 4.2f), 1.08f + 0.08f * t);

            float3 s1 = inTex.sample(linearSampler, baseSample + diagA * dist).rgb;
            float3 s2 = inTex.sample(linearSampler, baseSample - diagA * dist).rgb;
            float3 s3 = inTex.sample(linearSampler, baseSample + diagB * dist).rgb;
            float3 s4 = inTex.sample(linearSampler, baseSample - diagB * dist).rgb;

            float w1 = smoothstep(0.55f, 0.92f, dot(s1, kP3Luma));
            float w2 = smoothstep(0.55f, 0.92f, dot(s2, kP3Luma));
            float w3 = smoothstep(0.55f, 0.92f, dot(s3, kP3Luma));
            float w4 = smoothstep(0.55f, 0.92f, dot(s4, kP3Luma));

            starAccum += (s1 * w1 + s2 * w2 + s3 * w3 + s4 * w4) * (falloff * 0.14f) * prismTint;
        }

        float3 starHeadroom = clamp(1.0f - rgb * 0.55f, 0.18f, 1.0f);
        rgb += starAccum * (clamp(u.starlightIntensity, 0.0f, 1.0f) * 0.72f) * starHeadroom;
    }

    rgb *= fisheyeEdgeMask;
    outTex.write(float4(max(rgb, float3(0.0f)), centerSample.a), gid);
}

// ============================================================================
// KERNEL 4: Procedural Silver-Halide Film Grain, CCD Noise & Organic Film Artifacts
//           (Luma-Masked Emulsion Dust, Transport Scratches, Paper Weave & Chemistry)
// ============================================================================
kernel void grainy_grain_noise_kernel(
    texture2d<float, access::read> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant GrainNoiseUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) {
        return;
    }

    int2 inCoord = int2(
        int(round(u.outputOriginX - u.inputOriginX)) + int(gid.x),
        int(round(u.inputMaxY - u.outputMaxY)) + int(gid.y)
    );
    inCoord.x = clamp(inCoord.x, 0, int(inTex.get_width()) - 1);
    inCoord.y = clamp(inCoord.y, 0, int(inTex.get_height()) - 1);

    float4 src = inTex.read(uint2(inCoord));
    bool hasArtifacts = (u.dustAmount > 0.002f)
        || (u.scratchAmount > 0.002f)
        || (u.paperTextureAmount > 0.002f)
        || (u.chemicalIrregularity > 0.002f);
    if (u.grainModel == 0 && !hasArtifacts) {
        outTex.write(src, gid);
        return;
    }

    float3 p = linearToPerceptual3(max(src.rgb, float3(0.0f)));
    float luma = clamp(dot(p, kP3Luma), 0.0f, 1.0f);

    float2 globalCoord = float2(
        u.outputOriginX + float(gid.x) - u.fullOriginX,
        ((u.outputMaxY - 1.0f) - float(gid.y)) - u.fullOriginY
    );
    float2 uv = float2(
        globalCoord.x / max(u.fullWidth, 1.0f),
        globalCoord.y / max(u.fullHeight, 1.0f)
    );
    float cell = max(u.grainCellPixels, 0.75f);
    float2 gCoord = globalCoord / cell;

    if (u.grainModel == 1 || u.grainModel == 2) {
        // Silver-halide organic emulsion grain: 2-octave clumped grain weighted by D-logE midtone sensitivity
        float nFine = valueNoise2D(gCoord * 1.0f, u.seed) - 0.5f;
        float nClump = valueNoise2D(gCoord * 0.45f, u.seed + 17.3f) - 0.5f;
        float baseGrain = mix(nFine, nClump, clamp(u.grainRoughness * 0.65f, 0.0f, 0.65f));

        // Film grain peaks in midtones, rolls off softly in pure D-min highlights and deep toe
        float midtoneResponse = 0.35f + 0.65f * (4.0f * luma * (1.0f - luma));
        float amp = u.grainIntensity * 0.24f * midtoneResponse;

        if (u.grainModel == 2) {
            // Pure monochrome tabular/cubic silver grain
            p += float3(baseGrain * amp);
        } else {
            // Color negative film: correlated luma grain + luminance-neutral RGB dye clouds
            float cR = valueNoise2D(gCoord * 0.65f, u.seed + 31.1f) - 0.5f;
            float cB = valueNoise2D(gCoord * 0.65f, u.seed + 83.9f) - 0.5f;
            float cG = -(cR + cB) * 0.5f;
            float3 dyeCloud = float3(cR, cG, cB);
            p += (float3(baseGrain) * 0.74f + dyeCloud * 0.26f) * amp;
        }
    } else if (u.grainModel == 3) {
        // Early-2000s small-sensor CCD digital noise: crisp pixel luma noise + coarser 2x2 Bayer chroma blotches
        float shadowBoost = mix(1.45f, 0.55f, smoothstep(0.05f, 0.75f, luma));
        float lumaNoise = (hash21(floor(gCoord), u.seed) - 0.5f) * u.digitalNoiseIntensity * 0.16f * shadowBoost;

        float2 bayerCell = floor(gCoord * 0.5f);
        float chromaR = (hash21(bayerCell, u.seed + 19.0f) - 0.5f);
        float chromaB = (hash21(bayerCell, u.seed + 47.0f) - 0.5f);
        float3 chromaNoise = float3(chromaR, -(chromaR + chromaB) * 0.35f, chromaB)
            * (u.digitalNoiseIntensity * u.digitalChromaRatio * 0.14f * shadowBoost);

        p += float3(lumaNoise) + chromaNoise;
    }

    // Organic film artifacts (resolution-independent, luma-masked so highlights/blacks remain clean)
    if (u.dustAmount > 0.002f) {
        float2 dGrid = floor(uv * 140.0f);
        float dRnd = hash21(dGrid, u.seed);
        float dDensity = clamp(u.dustAmount, 0.0f, 1.0f) * 0.035f;
        float appear = step(1.0f - dDensity, dRnd);
        if (appear > 0.5f) {
            float2 speckCenter = (dGrid + float2(
                hash21(dGrid, u.seed + 11.3f),
                hash21(dGrid, u.seed + 29.7f)
            )) / 140.0f;
            float dist = length(uv - speckCenter);
            float radius = mix(0.0012f, 0.0036f, hash21(dGrid, u.seed + 43.1f));
            float speck = 1.0f - smoothstep(radius * 0.55f, radius, dist);
            float dustVis = smoothstep(0.08f, 0.35f, luma) * (1.0f - smoothstep(0.86f, 0.99f, luma));
            float polarity = (hash21(dGrid, u.seed + 61.7f) < 0.65f) ? -0.09f : 0.07f;
            p += float3(polarity * speck * dustVis);
        }
    }

    if (u.scratchAmount > 0.002f) {
        float scratchVis = smoothstep(0.15f, 0.45f, luma) * (1.0f - smoothstep(0.88f, 0.99f, luma));
        float scratchAccum = 0.0f;
        int maxLines = clamp(int(ceil(u.scratchAmount * 4.0f)), 1, 3);
        for (int i = 0; i < 3; i++) {
            if (i >= maxLines) break;
            float sSeed = u.seed + float(i) * 19.3f;
            float lineX = hash21(float2(sSeed, 1.0f), 0.0f);
            float wave = sin(uv.y * 9.0f + sSeed) * 0.0018f;
            float width = mix(0.0005f, 0.0015f, hash21(float2(sSeed, 2.0f), 0.0f));
            float line = 1.0f - smoothstep(width, width * 2.0f, fabs(uv.x - (lineX + wave)));
            float segmentMask = step(0.35f, hash21(float2(floor(uv.y * 36.0f), sSeed), 0.0f));
            scratchAccum += line * segmentMask;
        }
        if (scratchAccum > 0.001f) {
            float polarity = (hash21(float2(floor(uv.x * 100.0f), u.seed), 0.0f) < 0.7f) ? -0.10f : 0.07f;
            p += float3(polarity * min(scratchAccum, 1.0f) * scratchVis * clamp(u.scratchAmount * 1.4f, 0.0f, 1.0f));
        }
    }

    if (u.chemicalIrregularity > 0.002f) {
        float n1 = valueNoise2D(uv * 2.6f, u.seed + 5.1f) - 0.5f;
        float n2 = valueNoise2D(uv * 4.4f + float2(0.3f, 0.7f), u.seed + 13.7f) - 0.5f;
        float irr = (n1 * 0.6f + n2 * 0.4f) * clamp(u.chemicalIrregularity, 0.0f, 1.0f);
        float midMask = 1.0f - fabs(luma - 0.5f) * 1.8f;
        p += float3(irr * 0.042f, irr * 0.036f, irr * 0.026f) * max(midMask, 0.15f);
    }

    if (u.paperTextureAmount > 0.002f) {
        float f1 = valueNoise2D(uv * 22.0f, 3.0f) - 0.5f;
        float f2 = valueNoise2D(uv * 68.0f, 9.0f) - 0.5f;
        float weave = (f1 * 0.65f + f2 * 0.35f) * clamp(u.paperTextureAmount, 0.0f, 1.0f) * 0.045f;
        p += float3(weave);
    }

    float3 outLinear = perceptualToLinear3(clamp(p, 0.0f, 1.0f));
    outTex.write(float4(outLinear, src.a), gid);
}
"""#
}
