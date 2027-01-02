#include <metal_stdlib>
using namespace metal;

struct Constants {
    float2 procRes;
    float scanlines, beamWidth, beamShape, aperture, maskDark, curvature, cornerRound;
    float vignette, time, outModel, hasPersist;
    float bloom, bloomRad, halation, defocus, grain;
    float outGamma, outBright, outContrast, outSat, outWarmth, blackLevel, whiteClip;
    float phosphor, hvSag;
    float letterbox, pillarbox, bezel, glassRefl, dust, scratches, ovMoire, rollShutter, safeArea;
    float lensDist, lensCA, lensStreak, streakHue, lensSmudge;
    float lightLeak, leakHue, gateWeave, gateHair, stuckPix, lcdGrid;
    float osdShow, osdGlow, probe, rows;
    float grainModel, grainSize, grainChroma, frameGuard;
};

#include "../../Shared/Metal/BendrCommon.h"
#include "../../Shared/Metal/BendrGrain.h"

inline float vnoise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = h21(i), b = h21(i + float2(1.0, 0.0));
    float c2 = h21(i + float2(0.0, 1.0)), d2 = h21(i + float2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c2, d2, f.x), f.y);
}

inline float fbm2(float2 p) {
    return vnoise(p) * 0.6 + vnoise(p * 2.1 + 7.3) * 0.3 + vnoise(p * 4.3 + 13.1) * 0.1;
}

inline float lum3(float3 c) { return dot(c, float3(0.299, 0.587, 0.114)); }

inline float3 hsvOut(float3 c) {
    float3 q = abs(fract(c.xxx + float3(0.0, 2.0/3.0, 1.0/3.0)) * 6.0 - 3.0);
    return c.z * mix(float3(1.0), clamp(q - 1.0, 0.0, 1.0), c.y);
}

inline float2 bendrCRTWarpP(float2 uv, float effCurv, float sag) {
    float2 p = uv * 2.0 - 1.0;
    return p * (1.0 + effCurv * 0.09 * dot(p, p) - sag);
}

inline float2 bendrCRTApplyLens(float2 p, float effLensDist, float2 weaveOff) {
    float2 cuv = p * 0.5 + 0.5;
    if (abs(effLensDist) > 0.003) {
        float2 dl = cuv - 0.5;
        float r2 = dot(dl, dl);
        cuv = 0.5 + dl * (1.0 + effLensDist * 0.9 * r2);
    }
    return cuv + weaveOff;
}

inline float bendrCRTCornerSDF(float2 p, float effCorner) {
    float cr = effCorner * 0.18;
    float2 ab = abs(p) - float2(1.0 - cr);
    return length(max(ab, float2(0.0))) + min(max(ab.x, ab.y), 0.0) - cr;
}

// Phosphor aperture grille / slot mask / triad patterns
float3 maskAt(float2 fc, float model, float maskDark) {
    float dark = 1.0 - maskDark * 0.55;
    if(model < 1.5) { 
        // Trinitron Aperture Grille
        float m = fmod(fc.x, 3.0);
        return float3(m < 1.0 ? 1.0 : dark, (m >= 1.0 && m < 2.0) ? 1.0 : dark, m >= 2.0 ? 1.0 : dark); 
    }
    if(model < 2.5) { 
        // Slot Mask
        float2 g = floor(fc / float2(3.0, 6.0));
        float off = fmod(g.y, 2.0) * 1.5;
        float m = fmod(fc.x + off, 3.0);
        float v = fmod(fc.y, 6.0) < 5.0 ? 1.0 : dark;
        return float3(m < 1.0 ? 1.0 : dark, (m >= 1.0 && m < 2.0) ? 1.0 : dark, m >= 2.0 ? 1.0 : dark) * v; 
    }
    if(model < 3.5) { 
        // Dot Triad
        float2 q = fc / float2(6.0, 6.0);
        float2 f = fract(q) - 0.5;
        float r = length(f);
        float tri = fmod(floor(q.x) + floor(q.y) * 2.0, 3.0);
        float3 t = float3(tri < 0.5 ? 1.0 : dark, (tri >= 0.5 && tri < 1.5) ? 1.0 : dark, tri >= 1.5 ? 1.0 : dark);
        return t * (1.0 - smoothstep(0.28, 0.5, r) * maskDark); 
    }
    if(model < 4.5) { 
        // Monochrome B&W Phosphor
        float m = fmod(fc.x, 2.0);
        return mix(float3(1.0), float3(m < 1.0 ? 1.06 : dark), 0.85); 
    }
    return float3(1.0);
}

// Compute kernel
kernel void bendrCRT(texture2d<float, access::sample> u_tex [[texture(0)]],
                   texture2d<float, access::sample> u_persist [[texture(1)]],
                   texture2d<float, access::write> outTex [[texture(2)]],
                   constant Constants& u [[buffer(0)]],
                   uint2 gid [[thread_position_in_grid]]) {
    
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    
    constexpr sampler s(address::clamp_to_edge, filter::linear);
    
    float2 res = float2(outTex.get_width(), outTex.get_height());
    float2 uv = (float2(gid) + 0.5) / res;
    
    // FRAME GUARD enforcement (0=Free, 1=Protected holds geometry/matte, 2=Strict also holds bezel/glass/vignette/safeArea)
    // Note: gateWeave is held in Protected mode here because FCP CRT does not apply an overscan safety margin.
    bool guardProt = u.frameGuard > 0.5;
    bool guardStrict = u.frameGuard > 1.5;
    float effCurv = guardProt ? 0.0 : u.curvature;
    float effCorner = guardProt ? 0.0 : u.cornerRound;
    float effHvSag = guardProt ? 0.0 : u.hvSag;
    float effLensDist = guardProt ? 0.0 : u.lensDist;
    float effGateWeave = guardProt ? 0.0 : u.gateWeave;
    float effRollShut = guardProt ? 0.0 : u.rollShutter;
    float effLetterbox = guardProt ? 0.0 : u.letterbox;
    float effPillarbox = guardProt ? 0.0 : u.pillarbox;
    float effVignette = guardStrict ? 0.0 : u.vignette;
    float effBezel = guardStrict ? 0.0 : u.bezel;
    float effGlassRefl = guardStrict ? 0.0 : u.glassRefl;
    float effSafeArea = guardStrict ? 0.0 : u.safeArea;

    // --- Authentic CRT Barrel Curvature + HV Sag (matches bendr crt.frag.glsl) ---
    float sag = (effHvSag > 0.003)
        ? effHvSag * 0.035 * (lum3(u_tex.sample(s, float2(0.5)).rgb) + 0.35)
        : 0.0;
    float2 weaveOff = float2(0.0);
    if (effGateWeave > 0.003) {
        float tw = u.time * 1.7;
        float2 wv = float2(vnoise(float2(tw, 3.1)) - 0.5, vnoise(float2(tw * 0.8 + 11.0, 7.9)) - 0.5);
        wv += float2(0.0, (h21(float2(floor(u.time * 24.0), 5.0)) - 0.5) * 0.35);
        weaveOff = wv * effGateWeave * 0.03;
    }

    float2 p = bendrCRTWarpP(uv, effCurv, sag);
    float2 cuv = bendrCRTApplyLens(p, effLensDist, weaveOff);

    // --- Tube Mask / Rounded Corners & Raster Edge Anti-Aliasing (finite-difference fwidth) ---
    float tube = 1.0;
    bool flatGeom = (effCurv <= 0.001) && (effCorner <= 0.001)
        && (abs(effLensDist) <= 0.003) && (effGateWeave <= 0.003) && (abs(effHvSag) <= 0.003);
    if (!flatGeom) {
        float2 pxStep = 1.0 / res;
        float2 pDx = bendrCRTWarpP(uv + float2(pxStep.x, 0.0), effCurv, sag);
        float2 pDy = bendrCRTWarpP(uv + float2(0.0, pxStep.y), effCurv, sag);
        float2 cuvDx = bendrCRTApplyLens(pDx, effLensDist, weaveOff);
        float2 cuvDy = bendrCRTApplyLens(pDy, effLensDist, weaveOff);

        float corner = bendrCRTCornerSDF(p, effCorner);
        float cornerDx = bendrCRTCornerSDF(pDx, effCorner);
        float cornerDy = bendrCRTCornerSDF(pDy, effCorner);
        float caa = (abs(cornerDx - corner) + abs(cornerDy - corner)) * 0.75 + 1e-6;
        tube = 1.0 - smoothstep(-caa, caa, corner);

        float2 ed = min(cuv, 1.0 - cuv);
        float2 ew = (abs(cuvDx - cuv) + abs(cuvDy - cuv)) * 0.75 + float2(1e-6);
        tube *= smoothstep(0.0, ew.x, ed.x) * smoothstep(0.0, ew.y, ed.y);
        if (tube <= 0.0) {
            outTex.write(float4(0.0, 0.0, 0.0, 1.0), gid);
            return;
        }
    }

    if (effRollShut > 0.003) {
        cuv.y += sin((uv.y * 3.0 + u.time * 0.7) * 3.14159) * effRollShut * 0.004;
    }
    
    // --- Source Sampling ---
    float3 c = u_tex.sample(s, clamp(cuv, 0.0, 1.0)).rgb;
    
    // Lens Chromatic Aberration
    if(u.lensCA > 0.003) {
        float2 dc = cuv - 0.5;
        float kr = 1.0 + u.lensCA * 0.012, kb = 1.0 - u.lensCA * 0.012;
        c.r = u_tex.sample(s, clamp(0.5 + dc * kr, 0.0, 1.0)).r;
        c.b = u_tex.sample(s, clamp(0.5 + dc * kb, 0.0, 1.0)).b;
    }
    
    // Phosphor Persistence
    if(u.phosphor > 0.003 && u.hasPersist > 0.5) {
        c = max(c, u_persist.sample(s, clamp(cuv, 0.0, 1.0)).rgb);
    }
    
    // --- Defocus, Bloom & Halation (exact 12-tap bendr crt.frag.glsl kernel) ---
    if (u.defocus > 0.003 || u.bloom > 0.003) {
        float2 px = 1.0 / res;
        float3 blur = float3(0.0);
        float wsum = 0.0;
        float rad = 1.5 + u.bloomRad * 16.0;
        for (int i = 0; i < 12; i++) {
            float a = float(i) * 0.5236;
            float r = (1.0 + fmod(float(i), 3.0)) * 0.45;
            float2 off = float2(cos(a), sin(a)) * rad * r * px;
            float2 tp = cuv + off;
            float inb = step(0.0, tp.x) * step(tp.x, 1.0) * step(0.0, tp.y) * step(tp.y, 1.0);
            float w = inb / (1.0 + r * 1.4);
            blur += u_tex.sample(s, clamp(tp, 0.0, 1.0)).rgb * w;
            wsum += w;
        }
        blur = (wsum > 0.0001) ? blur / wsum : c;
        c = mix(c, blur, u.defocus * 0.85);
        if (u.bloom > 0.003) {
            float3 hot = max(blur - 0.42, 0.0) * 1.9;
            float3 tint = mix(float3(1.0), float3(1.25, 0.62, 0.42), u.halation);
            c += hot * u.bloom * 1.5 * tint;
        }
    }

    // --- Display Model: Lottes Gaussian Scanlines + Phosphor Mask ---
    float model = u.outModel;
    if (model > 0.5) {
        float lines = (u.procRes.y > 0.5) ? u.procRes.y : res.y;
        float bw = (u.beamWidth > 0.001) ? u.beamWidth : 1.0;
        float fy = fract(cuv.y * lines) - 0.5;
        float bright = lum3(c);
        float w = bw * (0.35 + 0.65 * mix(1.0, bright, u.beamShape));
        float beam = exp(-(fy * fy) / max(0.005, w * w * 0.22));
        c *= mix(1.0, beam * 1.35, u.scanlines);
        if (u.aperture > 0.001) {
            c *= mix(float3(1.0), maskAt(float2(gid), model, u.maskDark), u.aperture);
        }
        if (model > 4.5) c = mix(c, float3(lum3(c)), 0.85);
        if (model > 5.5) c *= float3(0.75, 1.0, 0.8);
    }

    // --- Output Transform (order matches bendr crt.frag.glsl) ---
    c = max(c - u.blackLevel, 0.0);
    if (abs(u.outGamma - 1.0) > 0.001) {
        c = pow(max(c, 0.0), float3(1.0 / max(0.05, u.outGamma)));
    }
    if (abs(u.outContrast - 1.0) > 0.001 || abs(u.outBright) > 0.001) {
        c = (c - 0.5) * u.outContrast + 0.5 + u.outBright;
    }
    if (abs(u.outSat - 1.0) > 0.001) {
        float L = lum3(c);
        c = mix(float3(L), c, u.outSat);
    }
    if (abs(u.outWarmth) > 0.001) {
        c *= mix(float3(1.0), float3(1.12, 1.0, 0.86), max(u.outWarmth, 0.0)) *
             mix(float3(1.0), float3(0.86, 1.0, 1.14), max(-u.outWarmth, 0.0));
    }
    c = min(c, float3(u.whiteClip));

    // --- Vignette (matches bendr crt.frag.glsl) ---
    if (effVignette > 0.001) {
        float vpLen = length(p * 0.75);
        if (vpLen > 1e-6) {
            c *= max(0.0, 1.0 - effVignette * 0.9 * pow(vpLen, 2.6));
        }
    }
    
    // Glass reflection
    if(effGlassRefl > 0.003) {
        float g = smoothstep(0.75, 0.0, length(uv - float2(0.28, 0.78)));
        c += g * effGlassRefl * 0.16;
        c += smoothstep(0.5, 0.0, abs(uv.x - uv.y * 0.4 - 0.15)) * effGlassRefl * 0.05;
    }
    if(effBezel > 0.003) {
        float edge = smoothstep(0.0, 0.06, min(min(cuv.x, 1.0 - cuv.x), min(cuv.y, 1.0 - cuv.y)));
        c = mix(c * 0.15, c, mix(1.0, edge, effBezel));
    }
    if(u.ovMoire > 0.003) {
        float mo = sin(float(gid.x) * 2.399) * sin(float(gid.y) * 2.017);
        c *= 1.0 + mo * u.ovMoire * 0.18;
    }
    if(u.dust > 0.003) {
        float d = h21(floor(uv * float2(180.0, 140.0)) + floor(u.time * 8.0) * 13.0);
        if(d > 1.0 - u.dust * 0.012) c += 0.7;
        float dk = h21(floor(uv * float2(150.0, 120.0)) + 77.0);
        if(dk > 1.0 - u.dust * 0.008) c *= 0.25;
    }
    if(u.scratches > 0.003) {
        float sx = h21(float2(floor(uv.x * 90.0), floor(u.time * 3.0)));
        if(sx > 1.0 - u.scratches * 0.05) c += float3(0.35) * smoothstep(0.0, 0.3, uv.y);
    }
    if(u.grain > 0.003) {
        uint frameId = uint(max(0.0, floor(u.time * 60.0 + 0.5)));
        float gs = (res.y / 720.0) * max(0.25, u.grainSize);
        c = applyBendrGrain(c, float2(gid) + 0.5, gs, u.time, frameId, u.grain, clamp(u.grainChroma, 0.0, 1.0), u.grainModel, max(1.0, u.whiteClip));
    }
    
    if(effLetterbox > 0.001 && (uv.y < effLetterbox || uv.y > 1.0 - effLetterbox)) c = float3(0.0);
    if(effPillarbox > 0.001 && (uv.x < effPillarbox || uv.x > 1.0 - effPillarbox)) c = float3(0.0);
    if(effSafeArea > 0.003) {
        float2 d90 = abs(uv - 0.5) - float2(0.45, 0.45);
        float2 d80 = abs(uv - 0.5) - float2(0.40, 0.40);
        float g1 = step(-0.002, max(d90.x, d90.y)) * step(max(d90.x, d90.y), 0.002);
        float g2 = step(-0.002, max(d80.x, d80.y)) * step(max(d80.x, d80.y), 0.002);
        c = mix(c, float3(0.2, 1.0, 0.9), (g1 + g2) * effSafeArea * 0.8);
    }
    
    outTex.write(float4(max(c, 0.0) * tube * u_tex.sample(s, clamp(cuv, 0.0, 1.0)).a, 1.0), gid);
}
