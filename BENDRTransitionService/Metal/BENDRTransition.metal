#include <metal_stdlib>
using namespace metal;

#include "../../Shared/Metal/BendrCommon.h"
#include "../../Shared/Metal/BendrBlends.metal"

struct TransitionParams {
    // Transition, blend, and alpha law (5 floats)
    float abMix;
    float mixMode;
    float mixBlend;
    float blendCurve;
    float mixAlphaLaw;

    // Wipe geometry (8 floats)
    float wipeSoft;
    float wipeDetail;
    float wipeX;
    float wipeY;
    float wipeInv;
    float wipeBord;
    float wipeBordCol;
    float wipeRep;

    // Keyer and luma sweep (11 floats)
    float mixKey;
    float mixKeySrc;
    float mixKeyThresh;
    float mixKeySoft;
    float mixKeyHue;
    float mixKeyInv;
    float mixKeyGain;
    float mixKeyDens;
    float mixKeyEdge;
    float mixKeyEdgeCol;
    float mixKeyShadow;

    // Recursive BENDR melts (11 floats: exact mix.frag.glsl modes 0..5)
    float meltMode;
    float edgeAmt;
    float edgeHold;
    float edgeWidth;
    float edgeCreep;
    float edgeSwirl;
    float meltZoom;
    float meltSoft;
    float edgeChroma;
    float meltHue;
    float hasPrev;

    // Dirty mixer crossbar glitches (6 floats)
    float mixDirt;
    float mixDirtRate;
    float mixDirtKnock;
    float mixDirtCut;
    float mixDirtDrop;
    float mixDirtNoise;

    // Time (1 float -> 42 floats = 168 bytes) + resolution (offset 168 -> total 176 bytes)
    float time;
    float2 res;
};

// Eight classic bench-mixer back/border colors: white, yellow, cyan, green, magenta, red, blue, black
inline float3 backCol(float i) {
    int k = int(clamp(floor(i * 7.999), 0.0, 7.0));
    if (k == 0) return float3(1.0);
    if (k == 1) return float3(1.0, 1.0, 0.0);
    if (k == 2) return float3(0.0, 1.0, 1.0);
    if (k == 3) return float3(0.0, 1.0, 0.0);
    if (k == 4) return float3(1.0, 0.0, 1.0);
    if (k == 5) return float3(1.0, 0.0, 0.0);
    if (k == 6) return float3(0.0, 0.0, 1.0);
    return float3(0.0);
}

inline float wipeField(float2 uv, float mode, float outA, float repIn, float wx, float wy, float detail) {
    float rep = max(1.0, floor(repIn + 0.5));
    float2 tu = (rep > 1.5) ? fract(uv * rep) : uv;
    float2 off = float2(wx, wy) * 0.5;
    float2 c = tu - 0.5 - off;
    float2 far = abs(off) + 0.5;
    float n = 2.0 + floor(detail * 14.0);

    if (mode < 1.5) return tu.x;                                                                          // Horizontal wipe
    if (mode < 2.5) return 1.0 - tu.y;                                                                    // Vertical wipe
    if (mode < 3.5) return (tu.x + (1.0 - tu.y)) * 0.5;                                                   // Diagonal wipe
    if (mode < 4.5) return max(abs(c.x) / far.x, abs(c.y) / far.y);                                       // Box / Rectangle wipe
    if (mode < 5.5) return length(c * float2(outA, 1.0)) / max(length(far * float2(outA, 1.0)), 0.0001);  // Circle wipe
    if (mode < 6.5) return abs(c.x) / far.x;                                                              // Horizontal split
    if (mode < 7.5) return abs(c.y) / far.y;                                                              // Vertical split
    if (mode < 8.5) return fract(tu.x * n);                                                               // Venetian blinds H
    if (mode < 9.5) return fract(tu.y * n);                                                               // Venetian blinds V
    if (mode < 10.5) {
        float a = ((abs(c.x) + abs(c.y)) > 1e-6 ? atan2(c.y, c.x) : 0.0) / (2.0 * PI) + 0.5;
        return fract(a);                                                                                  // Clock wipe
    }
    if (mode < 11.5) return fract((tu.x + tu.y) * n * 0.5);                                               // Checker wipe
    return h21(floor(tu * float2(n * 2.0, n)));                                                           // Noise wipe
}

inline float2 slideUV(float2 uv, float dir, float t, thread float &inside) {
    float2 d = dir < 0.5 ? float2(1.0, 0.0)
             : dir < 1.5 ? float2(-1.0, 0.0)
             : dir < 2.5 ? float2(0.0, 1.0)
             : float2(0.0, -1.0);
    float2 p = uv + d * (1.0 - t);
    inside = step(0.0, p.x) * step(p.x, 1.0) * step(0.0, p.y) * step(p.y, 1.0);
    return p;
}

inline float2 stretchUV(float2 uv, float dir, float t, thread float &inside) {
    float k = max(t, 0.0001);
    float2 p = uv;
    if (dir < 0.5)      { p.x = uv.x / k; }
    else if (dir < 1.5) { p.x = 1.0 - (1.0 - uv.x) / k; }
    else if (dir < 2.5) { p.y = uv.y / k; }
    else                { p.y = 1.0 - (1.0 - uv.y) / k; }
    inside = step(0.0, p.x) * step(p.x, 1.0) * step(0.0, p.y) * step(p.y, 1.0);
    return p;
}

inline float evalKeyMatte(
    texture2d<float, access::sample> texA,
    texture2d<float, access::sample> texB,
    sampler smp,
    float2 pA,
    float2 pB,
    constant TransitionParams &p,
    float wipeD,
    float hasWipe,
    float t
) {
    float3 ks = (p.mixKeySrc > 0.5)
        ? texA.sample(smp, clamp(pA, 0.0, 1.0)).rgb
        : texB.sample(smp, clamp(pB, 0.0, 1.0)).rgb;

    float k = 0.0;
    if (p.mixKey < 2.5) {
        // Luma Sweep (1 = bright first, 2 = dark first): clamp HDR luma so sweep completes cleanly at 1.0
        float lum = clamp(luma(clamp(ks, 0.0, 1.0)), 0.0, 1.0);
        float v = (p.mixKey < 1.5) ? (1.0 - lum) : lum;
        if (p.mixKeyInv > 0.5) v = 1.0 - v;
        if (hasWipe > 0.5) v = mix(wipeD, v, 0.5);
        float sw = max(p.mixKeySoft * 0.45, 0.015);
        float sweepT = t * (1.0 + 2.0 * sw) - sw;
        k = clamp((sweepT - v) / sw + 0.5, 0.0, 1.0);
    } else {
        // Fixed matte keyers: 3 = Luma White, 4 = Luma Black, 5 = Chroma Key
        float isChroma = (p.mixKey > 4.5) ? 1.0 : 0.0;
        float invFlag = (p.mixKey < 3.5) ? (1.0 - p.mixKeyInv) : p.mixKeyInv;
        k = keyOf(ks, isChroma, p.mixKeyHue, p.mixKeyThresh, p.mixKeySoft, invFlag);
    }

    float kc = clamp(k, 0.0, 1.0);
    float gainExp = mix(3.2, 0.3, clamp(p.mixKeyGain, 0.0, 1.0));
    k = (kc > 0.0) ? pow(kc, gainExp) : 0.0;
    return k * clamp(p.mixKeyDens, 0.0, 1.0);
}

inline float matteAt(
    texture2d<float, access::sample> texA,
    texture2d<float, access::sample> texB,
    sampler smp,
    float2 uv,
    float mm,
    float t,
    float outA,
    constant TransitionParams &p
) {
    float m = t;
    float ins = 1.0;
    float2 buv = uv;
    float wipeD = 0.0;
    float hasWipe = 0.0;
    if (mm > 0.5 && mm < 12.5) {
        hasWipe = 1.0;
        wipeD = wipeField(uv, mm, outA, p.wipeRep, p.wipeX, p.wipeY, p.wipeDetail);
        if (p.wipeInv > 0.5) wipeD = 1.0 - wipeD;
        float sw = max(p.wipeSoft * 0.5, 0.002);
        m = smoothstep(wipeD - sw, wipeD + sw, t * (1.0 + 2.0 * sw) - sw);
    } else if (mm > 12.5 && mm < 16.5) {
        buv = slideUV(uv, mm - 13.0, t, ins);
        m = ins;
    } else if (mm > 16.5 && mm < 20.5) {
        buv = stretchUV(uv, mm - 17.0, t, ins);
        m = ins;
    }
    if (p.mixKey > 0.5) {
        float km = evalKeyMatte(texA, texB, smp, uv, buv, p, wipeD, hasWipe, t);
        m = (p.mixKey < 2.5) ? (km * ins) : (m * km);
    }
    return clamp(m, 0.0, 1.0);
}

// Recursive melt feedback stage ported from bendr mix.frag.glsl (EDGE, FRAME, MOTION, MELD, DRIP, BLEED)
inline float3 applyMelt(
    float3 src,
    float2 uv,
    float outA,
    float band,
    float2 en,
    float t,
    texture2d<float, access::sample> prevTex,
    sampler smp,
    constant TransitionParams &p
) {
    bool meltOn = p.hasPrev > 0.5 && p.edgeHold > 0.002 &&
                  ((p.meltMode > 0.5 && p.edgeAmt > 0.002) || (p.meltMode < 0.5 && band > 0.001));
    if (!meltOn) {
        return src;
    }

    float meltEnv = (p.blendCurve < 0.5)
        ? (smoothstep(0.0, 0.08, t) * smoothstep(0.0, 0.08, 1.0 - t))
        : 1.0;
    if (meltEnv <= 0.0005) {
        return src;
    }

    float2 puv = uv;
    float w = band;
    if (p.meltMode > 0.5) {
        float2 c = (uv - 0.5) * float2(outA, 1.0);
        float ro = p.edgeSwirl * 0.10;
        float zo = 1.0 - p.meltZoom * 0.05;
        float cs = cos(ro), sn = sin(ro);
        c = float2(cs * c.x - sn * c.y, sn * c.x + cs * c.y) * zo;
        puv = c / float2(outA, 1.0) + 0.5;
        w = 1.0;
        if (p.meltMode > 1.5 && p.meltMode < 2.5) {
            float d = abs(luma(src) - luma(prevTex.sample(smp, uv).rgb));
            w = clamp(d * (3.0 + p.edgeWidth * 14.0), 0.0, 1.0);
        }
    } else {
        puv = uv + en * (0.0015 + p.edgeAmt * 0.04);
    }

    puv = clamp(puv, 0.0, 1.0);
    float3 pv = prevTex.sample(smp, puv).rgb;

    if (p.meltSoft > 0.002) {
        float sr = p.meltSoft * 0.006;
        pv = (pv
            + prevTex.sample(smp, clamp(puv + float2(sr / outA, 0.0), 0.0, 1.0)).rgb
            + prevTex.sample(smp, clamp(puv - float2(sr / outA, 0.0), 0.0, 1.0)).rgb
            + prevTex.sample(smp, clamp(puv + float2(0.0, sr), 0.0, 1.0)).rgb
            + prevTex.sample(smp, clamp(puv - float2(0.0, sr), 0.0, 1.0)).rgb) * 0.2;
    }

    if (p.edgeChroma > 0.002) {
        float2 co = (p.meltMode > 0.5) ? (puv - uv) : (en * (0.0015 + p.edgeAmt * 0.04));
        float3 pc = prevTex.sample(smp, clamp(puv + co * 3.0 * p.edgeChroma, 0.0, 1.0)).rgb;
        float3 y1 = rgb2yiq(pv);
        float3 y2 = rgb2yiq(pc);
        pv = yiq2rgb(float3(y1.x, mix(y1.yz, y2.yz, p.edgeChroma)));
    }

    if (abs(p.meltHue) > 0.002) {
        float3 yy = rgb2yiq(pv);
        float ha = p.meltHue * 0.22;
        float hc = cos(ha), hs = sin(ha);
        pv = yiq2rgb(float3(yy.x, hc * yy.y - hs * yy.z, hs * yy.y + hc * yy.z));
    }

    float hcap = min(0.90 + max(p.edgeAmt - 1.0, 0.0) * 0.055
                          + max(p.edgeHold - 1.0, 0.0) * 0.055, 0.998);
    float mixAmt = (p.meltMode < 0.5) ? (band * p.edgeHold)
                 : (p.meltMode > 2.5) ? (w * p.edgeHold)
                                      : (w * p.edgeHold * p.edgeAmt);
    if (p.meltMode > 4.5) {
        float bg = smoothstep(0.001, 0.02, t) * smoothstep(0.001, 0.02, 1.0 - t) * (4.0 * t * (1.0 - t));
        mixAmt *= bg;
    }
    mixAmt *= meltEnv;
    return mix(src, pv, clamp(mixAmt, 0.0, hcap));
}

inline float3 combineTransition(float3 a, float3 b, float m, int mode, float blendCurve) {
    if (mode == 0) {
        return mix(a, b, m);
    }
    float3 blended = bendrBlend(a, b, mode);
    if (blendCurve < 0.5) {
        // Transition curve: A -> Blend(A, B) -> B
        return (m <= 0.5)
            ? mix(a, blended, m * 2.0)
            : mix(blended, b, (m - 0.5) * 2.0);
    }
    // Mixer Hold curve: A -> Blend(A, B)
    if (mode == 1) {
        return a + b * m;
    }
    return mix(a, blended, m);
}

kernel void bendrTransition(
    texture2d<float, access::sample> texA    [[texture(0)]],
    texture2d<float, access::sample> texB    [[texture(1)]],
    texture2d<float, access::sample> prevTex [[texture(2)]],
    texture2d<float, access::write>  outTex  [[texture(3)]],
    constant TransitionParams &p             [[buffer(0)]],
    uint2 gid                                [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) {
        return;
    }

    constexpr sampler smp(address::clamp_to_edge, filter::linear);
    float2 safeRes = max(p.res, float2(1.0));
    float2 uv = (float2(gid) + 0.5) / safeRes;
    float outA = safeRes.x / safeRes.y;
    float t = clamp(p.abMix, 0.0, 1.0);

    // Exact boundary passthrough so clips sit bit-clean before/after the transition
    if (t <= 0.0005) {
        outTex.write(texA.sample(smp, uv), gid);
        return;
    }
    if (t >= 0.9995 && p.blendCurve < 0.5 && p.mixKey < 2.5 && p.mixKeyDens >= 0.999) {
        outTex.write(texB.sample(smp, uv), gid);
        return;
    }

    float mm = p.mixMode;

    // 0. Dirty mixer event clock (stateless hash-driven, gated cleanly to transition interior)
    float dirtE = 0.0;
    float dirtSeed = 0.0;
    float dirtEnv = (p.blendCurve < 0.5)
        ? (smoothstep(0.0, 0.06, t) * smoothstep(0.0, 0.06, 1.0 - t))
        : 1.0;
    float2 duv = uv;
    if (p.mixDirt > 0.002 && dirtEnv > 0.0005) {
        float dr = 0.5 + p.mixDirtRate * 15.0;
        float ph = p.time * dr;
        float tk = floor(ph);
        float fr = fract(ph);
        dirtSeed = tk;
        float fire = step(h21(float2(tk, 7.71)), clamp(p.mixDirt, 0.0, 1.0) * 0.85);
        dirtE = fire * exp(-fr * mix(11.0, 1.6, clamp(p.mixDirt, 0.0, 1.0))) * dirtEnv;

        float kn = dirtE * p.mixDirtKnock;
        if (kn > 0.0005) {
            float rowI = floor(uv.y * safeRes.y);
            float shove = (h21(float2(tk, 5.53)) - 0.5) * 0.16 * kn;
            shove *= mix(1.0, 1.0 - uv.y, 0.6);
            shove += (h21(float2(rowI, tk * 0.77)) - 0.5) * 0.05 * kn;
            duv.x += shove;
            duv.y = fract(duv.y + (h21(float2(tk, 2.19)) - 0.5) * 0.06 * kn);
        }
    }

    float4 sampleA = texA.sample(smp, clamp(duv, 0.0, 1.0));
    float3 a = sampleA.rgb;

    // 1. Transition geometry (dissolve, 12 wipes, 4 slides, 4 stretches)
    float2 buv = duv;
    float m = t;
    float inside = 1.0;
    float wipeBand = 0.0;
    float wipeD = 0.0;
    float hasWipe = 0.0;
    if (mm > 0.5 && mm < 12.5) {
        hasWipe = 1.0;
        wipeD = wipeField(duv, mm, outA, p.wipeRep, p.wipeX, p.wipeY, p.wipeDetail);
        if (p.wipeInv > 0.5) wipeD = 1.0 - wipeD;
        float sw = max(p.wipeSoft * 0.5, 0.002);
        float tt = t * (1.0 + 2.0 * sw) - sw;
        m = smoothstep(wipeD - sw, wipeD + sw, tt);
        if (p.wipeBord > 0.002) {
            float bw = 0.004 + p.wipeBord * 0.1;
            float borderDist = abs(wipeD - tt);
            if (mm > 9.5 && mm < 10.5) {
                // Convert angular delta with mod-1 wrap to screen-space arc distance so border stays uniform
                borderDist = min(borderDist, 1.0 - borderDist);
                float rep = max(1.0, floor(p.wipeRep + 0.5));
                float2 tu = (rep > 1.5) ? fract(duv * rep) : duv;
                float2 c = (tu - 0.5 - float2(p.wipeX, p.wipeY) * 0.5) * float2(outA, 1.0);
                borderDist *= max(length(c), 0.02) * 2.0 * PI;
                bw = 0.003 + p.wipeBord * 0.022;
            }
            wipeBand = (1.0 - smoothstep(bw * 0.45, bw, borderDist))
                     * step(0.004, t) * step(t, 0.996);
        }
    } else if (mm > 12.5 && mm < 16.5) {
        buv = slideUV(duv, mm - 13.0, t, inside);
        m = inside;
    } else if (mm > 16.5 && mm < 20.5) {
        buv = stretchUV(duv, mm - 17.0, t, inside);
        m = inside;
    }

    // 2. Keyer and luma sweep (with outline edge and drop shadow)
    float keyEdge = 0.0;
    float keyShad = 0.0;
    if (p.mixKey > 0.5) {
        float km = evalKeyMatte(texA, texB, smp, duv, buv, p, wipeD, hasWipe, t);
        if (p.mixKeyEdge > 0.002) {
            float r = 0.002 + p.mixKeyEdge * 0.02;
            float2 rx = float2(r / outA, 0.0);
            float2 ry = float2(0.0, r);
            float wL = (hasWipe > 0.5) ? wipeField(duv - rx, mm, outA, p.wipeRep, p.wipeX, p.wipeY, p.wipeDetail) : 0.0;
            float wR = (hasWipe > 0.5) ? wipeField(duv + rx, mm, outA, p.wipeRep, p.wipeX, p.wipeY, p.wipeDetail) : 0.0;
            float wD = (hasWipe > 0.5) ? wipeField(duv - ry, mm, outA, p.wipeRep, p.wipeX, p.wipeY, p.wipeDetail) : 0.0;
            float wU = (hasWipe > 0.5) ? wipeField(duv + ry, mm, outA, p.wipeRep, p.wipeX, p.wipeY, p.wipeDetail) : 0.0;
            float wLD = (hasWipe > 0.5) ? wipeField(duv - rx - ry, mm, outA, p.wipeRep, p.wipeX, p.wipeY, p.wipeDetail) : 0.0;
            float wRU = (hasWipe > 0.5) ? wipeField(duv + rx + ry, mm, outA, p.wipeRep, p.wipeX, p.wipeY, p.wipeDetail) : 0.0;
            if (p.wipeInv > 0.5 && hasWipe > 0.5) {
                wL = 1.0 - wL; wR = 1.0 - wR; wD = 1.0 - wD; wU = 1.0 - wU; wLD = 1.0 - wLD; wRU = 1.0 - wRU;
            }
            float g = max(
                max(evalKeyMatte(texA, texB, smp, duv - rx, buv - rx, p, wL, hasWipe, t),
                    evalKeyMatte(texA, texB, smp, duv + rx, buv + rx, p, wR, hasWipe, t)),
                max(evalKeyMatte(texA, texB, smp, duv - ry, buv - ry, p, wD, hasWipe, t),
                    evalKeyMatte(texA, texB, smp, duv + ry, buv + ry, p, wU, hasWipe, t))
            );
            g = max(g, max(
                evalKeyMatte(texA, texB, smp, duv - rx - ry, buv - rx - ry, p, wLD, hasWipe, t),
                evalKeyMatte(texA, texB, smp, duv + rx + ry, buv + rx + ry, p, wRU, hasWipe, t)
            ));
            keyEdge = clamp(g - km, 0.0, 1.0);
        }
        if (p.mixKeyShadow > 0.002) {
            float sh = p.mixKeyShadow * 0.035;
            float2 so = float2(sh / outA, -sh);
            float wS = (hasWipe > 0.5) ? wipeField(duv - so, mm, outA, p.wipeRep, p.wipeX, p.wipeY, p.wipeDetail) : 0.0;
            if (p.wipeInv > 0.5 && hasWipe > 0.5) wS = 1.0 - wS;
            keyShad = clamp(evalKeyMatte(texA, texB, smp, duv - so, buv - so, p, wS, hasWipe, t) - km, 0.0, 1.0);
        }
        m = (p.mixKey < 2.5) ? (km * inside) : (m * km);
    }

    // 3. Melt contour / boundary stage (exact mix.frag.glsl EDGE, MELD, DRIP, and 3aad3ac BLEED)
    float band = 0.0;
    float2 en = float2(0.0);
    if (p.edgeAmt > 0.002 && p.meltMode < 0.5) {
        float r = 0.004 + p.edgeWidth * 0.085;
        float2 rx = float2(r / outA, 0.0);
        float2 ry = float2(0.0, r);
        float mL = matteAt(texA, texB, smp, duv - rx, mm, t, outA, p);
        float mR = matteAt(texA, texB, smp, duv + rx, mm, t, outA, p);
        float mD = matteAt(texA, texB, smp, duv - ry, mm, t, outA, p);
        float mU = matteAt(texA, texB, smp, duv + ry, mm, t, outA, p);
        float mn = min(min(mL, mR), min(mD, mU));
        float mx = max(max(mL, mR), max(mD, mU));
        band = clamp((mx - mn) * 1.25, 0.0, 1.0);
        float2 g = float2(mR - mL, mU - mD);
        float gl = length(g);
        en = (gl > 1e-5) ? (g / gl) : float2(0.0);
        float sa = p.edgeSwirl * 1.5708;
        en = float2(cos(sa) * en.x - sin(sa) * en.y, sin(sa) * en.x + cos(sa) * en.y);
        band *= mix(1.0, 1.0 - clamp(m, 0.0, 1.0), p.edgeCreep);
    }

    if (p.meltMode > 2.5 && p.hasPrev > 0.5 && p.edgeAmt > 0.002) {
        float amt = clamp(p.edgeAmt, 0.0, 2.0);
        float gt = smoothstep(0.0, 0.10, t) * smoothstep(0.0, 0.10, 1.0 - t);
        float ro = p.edgeSwirl * 0.10;
        float zo = 1.0 - p.meltZoom * 0.05;
        float2 cc = (uv - 0.5) * float2(outA, 1.0);
        cc = float2(cos(ro) * cc.x - sin(ro) * cc.y, sin(ro) * cc.x + cos(ro) * cc.y) * zo;
        float2 puv = clamp(cc / float2(outA, 1.0) + 0.5, 0.0, 1.0);
        float pl = luma(prevTex.sample(smp, puv).rgb);
        float sft = max(0.02, 0.34 - p.edgeWidth * 0.30);

        if (p.meltMode < 3.5) {
            // MELD: last frame luminance drives wipe islands
            float mm2 = clamp((m + (pl - 0.5) * amt * 1.5 - 0.5) / sft + 0.5, 0.0, 1.0);
            m = mix(m, mm2, gt);
        } else if (p.meltMode < 4.5) {
            // DRIP: directional max-luma smear along SWIRL angle
            float ang = p.edgeSwirl * 2.0 * PI;
            float2 dir = float2(sin(ang), -cos(ang));
            float acc = pl;
            for (int i = 1; i <= 6; i++) {
                float2 su = clamp(puv - dir * (float(i) / 6.0) * amt * 0.07, 0.0, 1.0);
                acc = max(acc, luma(prevTex.sample(smp, su).rgb));
            }
            float mm2 = clamp((m + (acc - 0.5) * amt * 1.7 - 0.5) / sft + 0.5, 0.0, 1.0);
            m = mix(m, mm2, gt);
        } else {
            // BLEED: 3aad3ac 9-tap Sobel smoothed luminance stencil (2..4px) + abMix auto-gate
            float bGate = smoothstep(0.001, 0.02, t) * smoothstep(0.001, 0.02, 1.0 - t) * (4.0 * t * (1.0 - t));
            if (bGate > 0.0001) {
                float2 px = 1.0 / safeRes;
                float rad = mix(2.0, 4.0, clamp(p.edgeWidth * 0.5, 0.0, 1.0));
                float2 sx = float2(px.x * rad, 0.0);
                float2 sy = float2(0.0, px.y * rad);
                float lTL = luma(prevTex.sample(smp, clamp(puv - sx + sy, 0.0, 1.0)).rgb);
                float lTC = luma(prevTex.sample(smp, clamp(puv      + sy, 0.0, 1.0)).rgb);
                float lTR = luma(prevTex.sample(smp, clamp(puv + sx + sy, 0.0, 1.0)).rgb);
                float lML = luma(prevTex.sample(smp, clamp(puv - sx     , 0.0, 1.0)).rgb);
                float lMR = luma(prevTex.sample(smp, clamp(puv + sx     , 0.0, 1.0)).rgb);
                float lBL = luma(prevTex.sample(smp, clamp(puv - sx - sy, 0.0, 1.0)).rgb);
                float lBC = luma(prevTex.sample(smp, clamp(puv      - sy, 0.0, 1.0)).rgb);
                float lBR = luma(prevTex.sample(smp, clamp(puv + sx - sy, 0.0, 1.0)).rgb);
                float2 g = float2(
                    (lTR + 2.0 * lMR + lBR) - (lTL + 2.0 * lML + lBL),
                    (lTL + 2.0 * lTC + lTR) - (lBL + 2.0 * lBC + lBR)
                ) * 0.25;
                float plSm = (lTL + lTR + lBL + lBR + 2.0 * (lTC + lML + lMR + lBC) + 4.0 * pl) * 0.0625;
                float2 dsp = g * amt * 0.55 * bGate;
                sampleA = texA.sample(smp, clamp(duv - dsp, 0.0, 1.0));
                a = sampleA.rgb;
                buv = clamp(buv + dsp, 0.0, 1.0);
                m = clamp(m + (plSm - 0.5) * amt * 0.6 * bGate, 0.0, 1.0);
            }
        }
    }

    float2 bd = en * band * p.edgeAmt * 0.055;
    float4 sampleB = texB.sample(smp, clamp(buv + bd, 0.0, 1.0));
    float3 b = sampleB.rgb;

    // Dirty mixer crossbar snap cut
    if (dirtE > 0.001 && p.mixDirtCut > 0.002) {
        float want = step(0.5, h21(float2(dirtSeed, 3.17)));
        m = mix(m, want, clamp(dirtE * p.mixDirtCut * 1.4, 0.0, 1.0));
    }

    float mc = clamp(m, 0.0, 1.0);
    float3 src = combineTransition(a, b, mc, int(p.mixBlend + 0.5), p.blendCurve);

    // Keyed edge treatments and wipe border rule
    if (keyShad > 0.001) {
        src = mix(src, src * (1.0 - 0.8 * p.mixKeyShadow), keyShad);
    }
    if (keyEdge > 0.001) {
        src = mix(src, backCol(p.mixKeyEdgeCol), keyEdge * clamp(p.mixKeyEdge * 3.0, 0.0, 1.0));
    }
    if (wipeBand > 0.001) {
        src = mix(src, backCol(p.wipeBordCol), wipeBand * clamp(p.wipeBord * 2.5, 0.0, 1.0));
    }

    // Apply recursive melt feedback trail
    src = applyMelt(src, uv, outA, band, en, t, prevTex, smp, p);

    // 4. Dirty mixer dropped crossbar lines and switching transient noise
    if (dirtE > 0.001) {
        if (p.mixDirtDrop > 0.002) {
            float bandH = 2.0 + 26.0 * h21(float2(dirtSeed, 1.31));
            float rowb = floor(uv.y * safeRes.y / bandH);
            float dh = h21(float2(rowb, dirtSeed * 0.77));
            float drop = step(1.0 - clamp(p.mixDirtDrop * dirtE * 1.3, 0.0, 0.95), dh);
            if (drop > 0.5) {
                float toOther = step(0.5, h21(float2(rowb * 1.7, dirtSeed)));
                float sk = (h21(float2(rowb, dirtSeed * 2.3)) - 0.5) * 0.09;
                float3 alt = mix(
                    texA.sample(smp, clamp(float2(uv.x + sk, uv.y), 0.0, 1.0)).rgb,
                    texB.sample(smp, clamp(float2(uv.x + sk, uv.y), 0.0, 1.0)).rgb,
                    toOther
                );
                float dead = step(0.82, h21(float2(rowb * 3.1, dirtSeed)));
                alt = mix(alt, float3(h21(float2(floor(uv.x * safeRes.x / 2.5), rowb + dirtSeed)) * 0.5), dead);
                src = mix(src, alt, clamp(p.mixDirtDrop * 1.2, 0.0, 1.0));
            }
        }
        if (p.mixDirtNoise > 0.002) {
            float nx = floor(uv.x * safeRes.x / 3.0);
            float ny = floor(uv.y * safeRes.y);
            float nz = h21(float2(nx + ny * 13.7, dirtSeed * 7.3)) - 0.5;
            src += nz * p.mixDirtNoise * dirtE * 1.6;
            src = mix(src, float3(luma(src)), p.mixDirtNoise * dirtE * 0.5);
        }
    }

    // Preserve FCP premultiplied-alpha invariant (rgb <= alpha) across all blend modes and overlays
    float linA = mix(sampleA.a, sampleB.a, mc);
    float finalAlpha = (p.mixAlphaLaw > 0.5)
        ? linA
        : max(sampleA.a * (1.0 - mc), sampleB.a * mc);
    if (keyEdge > 0.001) {
        finalAlpha = max(finalAlpha, keyEdge * clamp(p.mixKeyEdge * 3.0, 0.0, 1.0));
    }
    if (wipeBand > 0.001) {
        finalAlpha = max(finalAlpha, wipeBand * clamp(p.wipeBord * 2.5, 0.0, 1.0));
    }
    finalAlpha = clamp(finalAlpha, 0.0, 1.0);
    float alphaScale = (p.mixAlphaLaw > 0.5 || linA < 1e-5) ? 1.0 : (finalAlpha / linA);
    float3 outRGB = clamp(src, 0.0, 1.5) * alphaScale;
    if (finalAlpha < 1.0) {
        outRGB = min(outRGB, float3(finalAlpha));
    }
    outTex.write(float4(outRGB, finalAlpha), gid);
}
