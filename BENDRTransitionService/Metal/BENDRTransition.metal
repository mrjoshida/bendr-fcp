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

    // Origin orientation flags (4 floats: 1.0 = top-left FCP, 0.0 = bottom-left Motion)
    float flipYDst;
    float flipYA;
    float flipYB;
    float flipYPrev;

    // Time (1 float -> 46 floats = 184 bytes) + resolution (offset 184 -> total 192 bytes)
    float time;
    float2 res;
};

// Map canonical bottom-left UV into texture coordinate space according to tile imageOrigin
inline float2 toTexUV(float2 cuv, float flipY) {
    float2 u = clamp(cuv, 0.0, 1.0);
    return float2(u.x, (flipY > 0.5) ? (1.0 - u.y) : u.y);
}

inline float3 unpremul(float4 c) {
    return (c.a > 1e-5) ? (c.rgb / c.a) : float3(0.0);
}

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
    if (mode < 8.5) return fract(tu.x * n);                                                               // Venetian blinds V
    if (mode < 9.5) return fract(tu.y * n);                                                               // Venetian blinds H
    if (mode < 10.5) {
        float a = ((abs(c.x) + abs(c.y)) > 1e-6 ? atan2(c.y, c.x) : 0.0) / (2.0 * PI) + 0.5;
        return fract(a);                                                                                  // Clock wipe
    }
    if (mode < 11.5) return fract((tu.x + tu.y) * n * 0.5);                                               // Diagonal bars
    return h21(floor(tu * float2(n * 2.0, n)));                                                           // Blocks / Noise wipe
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

// mixKey indices: 0=Off, 1=Luma White, 2=Luma Black, 3=Chroma, 4=Luma Sweep Bright, 5=Luma Sweep Dark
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
    float4 ks4 = (p.mixKeySrc > 0.5)
        ? texA.sample(smp, toTexUV(pA, p.flipYA))
        : texB.sample(smp, toTexUV(pB, p.flipYB));
    float3 ks = unpremul(ks4);

    float k = 0.0;
    if (p.mixKey > 3.5) {
        // Luma Sweep (4 = bright first, 5 = dark first): clamp HDR luma so sweep completes cleanly at 1.0
        float lum = clamp(luma(clamp(ks, 0.0, 1.0)), 0.0, 1.0);
        float v = (p.mixKey < 4.5) ? (1.0 - lum) : lum;
        if (p.mixKeyInv > 0.5) v = 1.0 - v;
        if (hasWipe > 0.5) v = mix(wipeD, v, 0.5);
        float sw = max(p.mixKeySoft * 0.45, 0.015);
        float sweepT = t * (1.0 + 2.0 * sw) - sw;
        k = clamp((sweepT - v) / sw + 0.5, 0.0, 1.0);
    } else {
        // Fixed matte keyers (BENDR v40 parity): 1 = Luma White, 2 = Luma Black, 3 = Chroma Key
        float isChroma = (p.mixKey > 2.5) ? 1.0 : 0.0;
        float invFlag = (p.mixKey < 1.5) ? (1.0 - p.mixKeyInv) : p.mixKeyInv;
        k = keyOf(ks, isChroma, p.mixKeyHue, p.mixKeyThresh, p.mixKeySoft, invFlag);
    }

    float kc = clamp(k, 0.0, 1.0);
    float gainExp = mix(3.2, 0.3, clamp(p.mixKeyGain, 0.0, 1.0));
    k = (kc > 0.0) ? pow(kc, gainExp) : 0.0;
    return k * clamp(p.mixKeyDens, 0.0, 1.0);
}

// Evaluates key matte at an offset canonical UV including Slide/Stretch bounds and wipe field
inline float evalOffsetKeyMatte(
    texture2d<float, access::sample> texA,
    texture2d<float, access::sample> texB,
    sampler smp,
    float2 uvOff,
    float mm,
    float t,
    float outA,
    constant TransitionParams &p
) {
    float insOff = 1.0;
    float2 buvOff = uvOff;
    float wipeDOff = 0.0;
    float hasWipeOff = 0.0;
    if (mm > 0.5 && mm < 12.5) {
        hasWipeOff = 1.0;
        wipeDOff = wipeField(uvOff, mm, outA, p.wipeRep, p.wipeX, p.wipeY, p.wipeDetail);
        if (p.wipeInv > 0.5) wipeDOff = 1.0 - wipeDOff;
    } else if (mm > 12.5 && mm < 16.5) {
        buvOff = slideUV(uvOff, mm - 13.0, t, insOff);
    } else if (mm > 16.5 && mm < 20.5) {
        buvOff = stretchUV(uvOff, mm - 17.0, t, insOff);
    }
    return evalKeyMatte(texA, texB, smp, uvOff, buvOff, p, wipeDOff, hasWipeOff, t) * insOff;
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
        m = (p.mixKey > 3.5) ? (km * ins) : (m * km);
    }
    return clamp(m, 0.0, 1.0);
}

// Recursive melt feedback stage ported from bendr mix.frag.glsl (EDGE, FRAME, MOTION, MELD, DRIP, BLEED).
// Operates in straight RGB and propagates alpha cleanly across ping-pong passes.
inline float4 applyMelt(
    float3 src,
    float curAlpha,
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
        return float4(src, curAlpha);
    }

    float meltEnv = 1.0;
    if (p.blendCurve < 0.5) {
        float fadeIn = smoothstep(0.0, 0.10, t);
        float fadeOut = (p.meltMode > 4.5)
            ? smoothstep(0.0, 0.08, 1.0 - t)
            : smoothstep(0.0, 0.40, 1.0 - t);
        meltEnv = fadeIn * fadeOut;
    }
    if (meltEnv <= 0.0005) {
        return float4(src, curAlpha);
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
            float3 prevHere = unpremul(prevTex.sample(smp, toTexUV(uv, p.flipYPrev)));
            float d = abs(luma(src) - luma(prevHere));
            w = clamp(d * (3.0 + p.edgeWidth * 14.0), 0.0, 1.0);
        }
    } else {
        puv = uv + en * (0.0015 + p.edgeAmt * 0.04);
    }

    puv = clamp(puv, 0.0, 1.0);
    float4 pv4 = prevTex.sample(smp, toTexUV(puv, p.flipYPrev));

    if (p.meltSoft > 0.002) {
        float sr = p.meltSoft * 0.006;
        pv4 = (pv4
            + prevTex.sample(smp, toTexUV(puv + float2(sr / outA, 0.0), p.flipYPrev))
            + prevTex.sample(smp, toTexUV(puv - float2(sr / outA, 0.0), p.flipYPrev))
            + prevTex.sample(smp, toTexUV(puv + float2(0.0, sr), p.flipYPrev))
            + prevTex.sample(smp, toTexUV(puv - float2(0.0, sr), p.flipYPrev))) * 0.2;
    }

    float pvA = clamp(pv4.a, 0.0, 1.0);
    float3 pv = unpremul(pv4);

    if (p.edgeChroma > 0.002) {
        float2 co = (p.meltMode > 0.5) ? (puv - uv) : (en * (0.0015 + p.edgeAmt * 0.04));
        float3 pc = unpremul(prevTex.sample(smp, toTexUV(puv + co * 3.0 * p.edgeChroma, p.flipYPrev)));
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

    float kMix = clamp(mixAmt, 0.0, hcap);
    float meltA = mix(curAlpha, pvA, kMix);
    float3 outPM = mix(src * curAlpha, pv * pvA, kMix);
    float3 outStraight = (meltA > 1e-5) ? (outPM / meltA) : float3(0.0);
    return float4(outStraight, meltA);
}

// Porter-Duff straight-space compositing returning float4(straightRGB, unionCoverageAlpha)
inline float4 combineTransitionRGBA(float4 sampleA, float4 sampleB, float m, int mode, float blendCurve) {
    float aa = clamp(sampleA.a, 0.0, 1.0);
    float ab = clamp(sampleB.a, 0.0, 1.0);
    float3 a = unpremul(sampleA);
    float3 b = unpremul(sampleB);
    float3 aPM = (aa > 1e-5) ? (a * aa) : float3(0.0);
    float3 bPM = (ab > 1e-5) ? (b * ab) : float3(0.0);

    if (mode == 0) {
        float linA = mix(aa, ab, m);
        float3 pm = mix(aPM, bPM, m);
        return float4((linA > 1e-5) ? (pm / linA) : float3(0.0), linA);
    }

    if (mode == 1 && blendCurve >= 0.5) {
        float3 addPM = aPM + bPM * m;
        float outA = max(aa, ab * m);
        return float4((outA > 1e-5) ? (addPM / outA) : float3(0.0), outA);
    }

    float unionA = aa + ab - aa * ab;
    float3 compPM = float3(0.0);
    if (unionA > 1e-5) {
        float3 bOut = (aa > 1e-5 && ab > 1e-5) ? bendrBlend(a, b, mode) : float3(0.0);
        compPM = aa * (1.0 - ab) * a + ab * (1.0 - aa) * b + aa * ab * bOut;
    }

    if (blendCurve >= 0.5) {
        float linA = mix(aa, unionA, m);
        float3 outPM = mix(aPM, compPM, m);
        return float4((linA > 1e-5) ? (outPM / linA) : float3(0.0), linA);
    }

    // Continuous C0 blend between linear dissolve (single-sided transparency) and A->Union->B blend
    float dissA = mix(aa, ab, m);
    float3 dissPM = mix(aPM, bPM, m);
    float blendA;
    float3 blendPM;
    if (m <= 0.5) {
        float w = m * 2.0;
        blendA = mix(aa, unionA, w);
        blendPM = mix(aPM, compPM, w);
    } else {
        float w = (m - 0.5) * 2.0;
        blendA = mix(unionA, ab, w);
        blendPM = mix(compPM, bPM, w);
    }
    float ov = min(aa, ab);
    float linA = mix(dissA, blendA, ov);
    float3 outPM = mix(dissPM, blendPM, ov);
    return float4((linA > 1e-5) ? (outPM / linA) : float3(0.0), linA);
}

inline void compositeOverStraight(thread float3 &dstRGB, thread float &dstA, float3 srcRGB, float cov) {
    float c = clamp(cov, 0.0, 1.0);
    float outA = c + dstA * (1.0 - c);
    dstRGB = (outA > 1e-5) ? ((srcRGB * c + dstRGB * dstA * (1.0 - c)) / outA) : float3(0.0);
    dstA = outA;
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
    // Canonical bottom-left UV matching BENDR WebGL mix.frag.glsl regardless of host imageOrigin
    float2 uvTex = (float2(gid) + 0.5) / safeRes;
    float2 uv = float2(uvTex.x, (p.flipYDst > 0.5) ? (1.0 - uvTex.y) : uvTex.y);
    float outA = safeRes.x / safeRes.y;
    float t = clamp(p.abMix, 0.0, 1.0);

    bool isFixedKey = (p.mixKey > 0.5 && p.mixKey < 3.5);
    bool isLumaSweep = (p.mixKey > 3.5);

    // Exact boundary passthrough so clips sit bit-clean before/after the transition
    if (t <= 0.0005) {
        outTex.write(texA.sample(smp, toTexUV(uv, p.flipYA)), gid);
        return;
    }
    if (t >= 0.9995 && p.blendCurve < 0.5 && !isFixedKey && (!isLumaSweep || p.mixKeyDens >= 0.999)) {
        outTex.write(texB.sample(smp, toTexUV(uv, p.flipYB)), gid);
        return;
    }

    float mm = p.mixMode;

    // 0. Dirty mixer event clock (stateless hash-driven, transition-local time wrapped in [0, 256))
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
        // Fold tick seed into [0, 128) so float32 h21 keeps full fractional precision even on long untimed ranges
        dirtSeed = fmod(tk, 128.0);
        if (dirtSeed < 0.0) dirtSeed += 128.0;
        float fire = step(h21(float2(dirtSeed, 7.71)), clamp(p.mixDirt, 0.0, 1.0) * 0.85);
        dirtE = fire * exp(-fr * mix(11.0, 1.6, clamp(p.mixDirt, 0.0, 1.0))) * dirtEnv;

        float kn = dirtE * p.mixDirtKnock;
        if (kn > 0.0005) {
            float rowI = floor(uv.y * safeRes.y);
            float shove = (h21(float2(dirtSeed, 5.53)) - 0.5) * 0.16 * kn;
            shove *= mix(1.0, 1.0 - uv.y, 0.6);
            shove += (h21(float2(rowI, dirtSeed * 0.77)) - 0.5) * 0.05 * kn;
            duv.x += shove;
            duv.y = fract(duv.y + (h21(float2(dirtSeed, 2.19)) - 0.5) * 0.06 * kn);
        }
    }

    float4 sampleA = texA.sample(smp, toTexUV(duv, p.flipYA));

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
            float clockFade = 1.0;
            if (mm > 9.5 && mm < 10.5) {
                // Clamp tt to [0, 1] before mod-1 wrap so soft clock wipes never flash negative distances,
                // and fade the seam out while tt lies outside [0, 1] so it does not freeze at 9 o'clock.
                float ttClamped = clamp(tt, 0.0, 1.0);
                clockFade = smoothstep(0.0, 0.02, tt) * (1.0 - smoothstep(0.98, 1.0, tt));
                borderDist = abs(wipeD - ttClamped);
                borderDist = min(borderDist, 1.0 - borderDist);
                float rep = max(1.0, floor(p.wipeRep + 0.5));
                float2 tu = (rep > 1.5) ? fract(duv * rep) : duv;
                float2 c = (tu - 0.5 - float2(p.wipeX, p.wipeY) * 0.5) * float2(outA, 1.0);
                borderDist *= max(length(c), 0.02) * 2.0 * PI;
                bw = 0.003 + p.wipeBord * 0.022;
            }
            wipeBand = (1.0 - smoothstep(bw * 0.45, bw, borderDist))
                     * clockFade * step(0.004, t) * step(t, 0.996);
        }
    } else if (mm > 12.5 && mm < 16.5) {
        buv = slideUV(duv, mm - 13.0, t, inside);
        m = inside;
    } else if (mm > 16.5 && mm < 20.5) {
        buv = stretchUV(duv, mm - 17.0, t, inside);
        m = inside;
    }

    // 2. Keyer and luma sweep (with outline edge and drop shadow respecting Slide/Stretch bounds)
    float keyEdge = 0.0;
    float keyShad = 0.0;
    if (p.mixKey > 0.5) {
        float km = evalKeyMatte(texA, texB, smp, duv, buv, p, wipeD, hasWipe, t) * inside;
        if (p.mixKeyEdge > 0.002) {
            float r = 0.002 + p.mixKeyEdge * 0.02;
            float2 rx = float2(r / outA, 0.0);
            float2 ry = float2(0.0, r);
            float g = max(
                max(evalOffsetKeyMatte(texA, texB, smp, duv - rx, mm, t, outA, p),
                    evalOffsetKeyMatte(texA, texB, smp, duv + rx, mm, t, outA, p)),
                max(evalOffsetKeyMatte(texA, texB, smp, duv - ry, mm, t, outA, p),
                    evalOffsetKeyMatte(texA, texB, smp, duv + ry, mm, t, outA, p))
            );
            g = max(g, max(
                evalOffsetKeyMatte(texA, texB, smp, duv - rx - ry, mm, t, outA, p),
                evalOffsetKeyMatte(texA, texB, smp, duv + rx + ry, mm, t, outA, p)
            ));
            keyEdge = clamp(g - km, 0.0, 1.0);
        }
        if (p.mixKeyShadow > 0.002) {
            float sh = p.mixKeyShadow * 0.035;
            float2 so = float2(sh / outA, -sh);
            keyShad = clamp(evalOffsetKeyMatte(texA, texB, smp, duv - so, mm, t, outA, p) - km, 0.0, 1.0);
        }
        m = isLumaSweep ? km : (m * km);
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
        bool isTransitionCurve = (p.blendCurve < 0.5);
        float gt = isTransitionCurve
            ? (smoothstep(0.0, 0.10, t) * smoothstep(0.0, 0.35, 1.0 - t))
            : (smoothstep(0.0, 0.10, t) * smoothstep(0.0, 0.10, 1.0 - t));
        float ro = p.edgeSwirl * 0.10;
        float zo = 1.0 - p.meltZoom * 0.05;
        float2 cc = (uv - 0.5) * float2(outA, 1.0);
        cc = float2(cos(ro) * cc.x - sin(ro) * cc.y, sin(ro) * cc.x + cos(ro) * cc.y) * zo;
        float2 puv = clamp(cc / float2(outA, 1.0) + 0.5, 0.0, 1.0);
        float3 prevRGB = unpremul(prevTex.sample(smp, toTexUV(puv, p.flipYPrev)));
        float pl = isTransitionCurve ? clamp(luma(clamp(prevRGB, 0.0, 1.0)), 0.0, 1.0) : luma(prevRGB);
        float sft = max(0.02, 0.34 - p.edgeWidth * 0.30);

        if (p.meltMode < 3.5) {
            // MELD: last frame luminance drives wipe islands
            float k = isTransitionCurve ? 0.95 : 1.5;
            float sftEff = isTransitionCurve ? max(sft, 0.36 + 0.18 * amt) : sft;
            float pad = 0.5 * amt * k + 0.5 * sftEff;
            float mBase = isTransitionCurve ? mix(0.5 - pad, 0.5 + pad, m) : m;
            float mm2 = clamp((mBase + (pl - 0.5) * amt * k - 0.5) / sftEff + 0.5, 0.0, 1.0);
            m = mix(m, mm2, gt);
        } else if (p.meltMode < 4.5) {
            // DRIP: directional max-luma smear along SWIRL angle (0 = downward in canonical bottom-left UV)
            float ang = p.edgeSwirl * 2.0 * PI;
            float2 dir = float2(sin(ang), -cos(ang));
            float acc = pl;
            for (int i = 1; i <= 6; i++) {
                float2 su = clamp(puv - dir * (float(i) / 6.0) * amt * 0.07, 0.0, 1.0);
                float3 sRGB = unpremul(prevTex.sample(smp, toTexUV(su, p.flipYPrev)));
                float sLum = isTransitionCurve ? clamp(luma(clamp(sRGB, 0.0, 1.0)), 0.0, 1.0) : luma(sRGB);
                acc = max(acc, sLum);
            }
            float k = isTransitionCurve ? 1.05 : 1.7;
            float sftEff = isTransitionCurve ? max(sft, 0.36 + 0.18 * amt) : sft;
            float pad = 0.5 * amt * k + 0.5 * sftEff;
            float mBase = isTransitionCurve ? mix(0.5 - pad, 0.5 + pad, m) : m;
            float mm2 = clamp((mBase + (acc - 0.5) * amt * k - 0.5) / sftEff + 0.5, 0.0, 1.0);
            m = mix(m, mm2, gt);
        } else {
            // BLEED: 3aad3ac 9-tap Sobel smoothed luminance stencil (2..4px) + abMix auto-gate
            float bGate = smoothstep(0.001, 0.02, t) * smoothstep(0.001, 0.02, 1.0 - t) * (4.0 * t * (1.0 - t));
            if (bGate > 0.0001) {
                float2 px = 1.0 / safeRes;
                float rad = mix(2.0, 4.0, clamp(p.edgeWidth * 0.5, 0.0, 1.0));
                float2 sx = float2(px.x * rad, 0.0);
                float2 sy = float2(0.0, px.y * rad);
                float lTL = luma(unpremul(prevTex.sample(smp, toTexUV(puv - sx + sy, p.flipYPrev))));
                float lTC = luma(unpremul(prevTex.sample(smp, toTexUV(puv      + sy, p.flipYPrev))));
                float lTR = luma(unpremul(prevTex.sample(smp, toTexUV(puv + sx + sy, p.flipYPrev))));
                float lML = luma(unpremul(prevTex.sample(smp, toTexUV(puv - sx     , p.flipYPrev))));
                float lMR = luma(unpremul(prevTex.sample(smp, toTexUV(puv + sx     , p.flipYPrev))));
                float lBL = luma(unpremul(prevTex.sample(smp, toTexUV(puv - sx - sy, p.flipYPrev))));
                float lBC = luma(unpremul(prevTex.sample(smp, toTexUV(puv      - sy, p.flipYPrev))));
                float lBR = luma(unpremul(prevTex.sample(smp, toTexUV(puv + sx - sy, p.flipYPrev))));
                float2 g = float2(
                    (lTR + 2.0 * lMR + lBR) - (lTL + 2.0 * lML + lBL),
                    (lTL + 2.0 * lTC + lTR) - (lBL + 2.0 * lBC + lBR)
                ) * 0.25;
                float plSm = (lTL + lTR + lBL + lBR + 2.0 * (lTC + lML + lMR + lBC) + 4.0 * pl) * 0.0625;
                float2 dsp = g * amt * 0.55 * bGate;
                sampleA = texA.sample(smp, toTexUV(duv - dsp, p.flipYA));
                buv = clamp(buv + dsp, 0.0, 1.0);
                m = clamp(m + (plSm - 0.5) * amt * 0.6 * bGate, 0.0, 1.0);
            }
        }
    }

    float2 bd = en * band * p.edgeAmt * 0.055;
    float4 sampleB = texB.sample(smp, toTexUV(buv + bd, p.flipYB));

    // Dirty mixer crossbar snap cut
    if (dirtE > 0.001 && p.mixDirtCut > 0.002) {
        float want = step(0.5, h21(float2(dirtSeed, 3.17)));
        m = mix(m, want, clamp(dirtE * p.mixDirtCut * 1.4, 0.0, 1.0));
    }

    float mc = clamp(m, 0.0, 1.0);
    float4 combined = combineTransitionRGBA(sampleA, sampleB, mc, int(p.mixBlend + 0.5), p.blendCurve);
    float3 src = combined.rgb;
    float curAlpha = (p.mixAlphaLaw > 0.5)
        ? combined.a
        : max(clamp(sampleA.a, 0.0, 1.0) * (1.0 - mc), clamp(sampleB.a, 0.0, 1.0) * mc);

    // Keyed edge treatments and wipe border rule composited in straight space
    if (keyShad > 0.001) {
        compositeOverStraight(src, curAlpha, float3(0.0), keyShad * 0.8 * p.mixKeyShadow);
    }
    if (keyEdge > 0.001) {
        compositeOverStraight(src, curAlpha, backCol(p.mixKeyEdgeCol), keyEdge * clamp(p.mixKeyEdge * 3.0, 0.0, 1.0));
    }
    if (wipeBand > 0.001) {
        compositeOverStraight(src, curAlpha, backCol(p.wipeBordCol), wipeBand * clamp(p.wipeBord * 2.5, 0.0, 1.0));
    }

    // Apply recursive melt feedback trail (straight RGB + alpha propagation)
    float4 melted = applyMelt(src, curAlpha, uv, outA, band, en, t, prevTex, smp, p);
    src = melted.rgb;
    curAlpha = melted.a;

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
                float4 altA = texA.sample(smp, toTexUV(float2(uv.x + sk, uv.y), p.flipYA));
                float4 altB = texB.sample(smp, toTexUV(float2(uv.x + sk, uv.y), p.flipYB));
                float4 altPM = mix(altA, altB, toOther);
                float dead = step(0.82, h21(float2(rowb * 3.1, dirtSeed)));
                float4 deadPM = float4(float3(h21(float2(floor(uv.x * safeRes.x / 2.5), rowb + dirtSeed)) * 0.5) * curAlpha, curAlpha);
                altPM = mix(altPM, deadPM, dead);
                float dm = clamp(p.mixDirtDrop * 1.2, 0.0, 1.0);
                float altA_c = clamp(altPM.a, 0.0, 1.0);
                float3 altU = unpremul(altPM);
                float3 altRGB_pm = (altA_c > 1e-5) ? (altU * altA_c) : float3(0.0);
                float dropA = mix(curAlpha, altA_c, dm);
                float3 outPM = mix(src * curAlpha, altRGB_pm, dm);
                src = (dropA > 1e-5) ? (outPM / dropA) : float3(0.0);
                curAlpha = dropA;
            }
        }
        if (p.mixDirtNoise > 0.002) {
            float nx = floor(uv.x * safeRes.x / 3.0);
            float ny = floor(uv.y * safeRes.y);
            // Fold both x and y with 2D plastic-constant (R2) multipliers to avoid short lattice repeats
            // while keeping float32 h21 precision sharp at 4K/8K
            float nseed = fract(fract(nx * 0.7548777) + fract(ny * 0.5698403)) * 16.0;
            float nz = h21(float2(nseed, fract(dirtSeed * 0.371) * 7.3)) - 0.5;
            src += nz * p.mixDirtNoise * dirtE * 1.6;
            src = mix(src, float3(luma(src)), p.mixDirtNoise * dirtE * 0.5);
        }
    }

    // Single re-premultiply on output in RGB_GAMMA_VIDEO working space with smooth ceiling
    // (1.0 on semi-transparent edges to prevent title halos, ramping smoothly to 1.6 for opaque peaks).
    // Boundary frames (t <= 0.0005 / t >= 0.9995) pass through unclamped for bit-clean cuts.
    float finalAlpha = clamp(curAlpha, 0.0, 1.0);
    float maxPeak = mix(1.0, 1.6, smoothstep(0.95, 1.0, finalAlpha));
    float3 outRGB = clamp(src, 0.0, maxPeak) * finalAlpha;
    outTex.write(float4(outRGB, finalAlpha), gid);
}
