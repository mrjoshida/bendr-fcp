// BENDRGrade.metal — 1:1 Metal compute port of BENDR v39.0 GRADE stage (grade.frag.glsl + grade_math.js)

#include <metal_stdlib>
using namespace metal;

#include "../../Shared/Metal/BendrCommon.h"

struct GradeParams {
    float gradeMix;
    float gradeExposure;
    float gradeBlack;
    float gradeWhite;
    float gradeContrast;
    float gradeBright;
    float gradeGamma;
    float gradeSat;
    float gradeVib;
    float gradeHue;
    float gradeCycle;
    float gradeR;
    float gradeG;
    float gradeB;
    float gradeWarmth;
    float gradeTint;
    float gradeSwap;
    float gradeSwapOrder;
    float gradeIso;
    float gradeIsoCh;
    float gradeFalse;
    float gradeThresh;
    float gradeSpot;
    float gradeGradMap;
    float gradePalettePreset;
    float gradePal;
    float gradePalMethod;
    float gradePalSmooth;
    float gradeRestrict;
    float gradeDither;
    float gradeDitherKind;
    float time;
    float2 res;
};

// Built-in luma-sorted palettes matching BENDR v39.0 DEFAULT_RESTRICT + GRADE_PALETTES
// Each palette occupies up to 8 entries in a flat table indexed by preset (0..8).
constant int GRADE_PAL_COUNTS[9] = { 8, 8, 4, 4, 4, 5, 5, 4, 6 };

constant float3 GRADE_PAL_DATA[9][8] = {
    // 0: DEFAULT_RESTRICT (#000000, #2b00ff, #ff0055, #00c853, #ff7a00, #00e0ff, #ffe600, #ffffff)
    {
        float3(0.000, 0.000, 0.000), float3(0.169, 0.000, 1.000), float3(1.000, 0.000, 0.333), float3(0.000, 0.784, 0.325),
        float3(1.000, 0.478, 0.000), float3(0.000, 0.878, 1.000), float3(1.000, 0.902, 0.000), float3(1.000, 1.000, 1.000)
    },
    // 1: 8-COLOUR HOME MICRO
    {
        float3(0.000, 0.000, 0.000), float3(0.000, 0.000, 0.843), float3(0.843, 0.000, 0.000), float3(0.843, 0.000, 0.843),
        float3(0.000, 0.843, 0.000), float3(0.000, 0.843, 0.843), float3(0.843, 0.843, 0.000), float3(0.843, 0.843, 0.843)
    },
    // 2: 4-TONE GREEN LCD
    {
        float3(0.059, 0.220, 0.059), float3(0.188, 0.384, 0.188), float3(0.545, 0.675, 0.059), float3(0.608, 0.737, 0.059),
        float3(0.608, 0.737, 0.059), float3(0.608, 0.737, 0.059), float3(0.608, 0.737, 0.059), float3(0.608, 0.737, 0.059)
    },
    // 3: CYAN MAGENTA DUO
    {
        float3(0.000, 0.000, 0.000), float3(1.000, 0.333, 1.000), float3(0.333, 1.000, 1.000), float3(1.000, 1.000, 1.000),
        float3(1.000, 1.000, 1.000), float3(1.000, 1.000, 1.000), float3(1.000, 1.000, 1.000), float3(1.000, 1.000, 1.000)
    },
    // 4: AMBER TERMINAL
    {
        float3(0.071, 0.031, 0.000), float3(0.353, 0.165, 0.000), float3(0.769, 0.416, 0.000), float3(1.000, 0.690, 0.000),
        float3(1.000, 0.690, 0.000), float3(1.000, 0.690, 0.000), float3(1.000, 0.690, 0.000), float3(1.000, 0.690, 0.000)
    },
    // 5: SEPIA PRINT
    {
        float3(0.106, 0.071, 0.043), float3(0.290, 0.204, 0.141), float3(0.541, 0.416, 0.290), float3(0.847, 0.765, 0.627),
        float3(0.957, 0.918, 0.847), float3(0.957, 0.918, 0.847), float3(0.957, 0.918, 0.847), float3(0.957, 0.918, 0.847)
    },
    // 6: SODIUM NIGHT
    {
        float3(0.020, 0.016, 0.039), float3(0.165, 0.102, 0.227), float3(0.541, 0.227, 0.102), float3(0.878, 0.478, 0.102),
        float3(1.000, 0.824, 0.478), float3(1.000, 0.824, 0.478), float3(1.000, 0.824, 0.478), float3(1.000, 0.824, 0.478)
    },
    // 7: RISO PINK BLUE
    {
        float3(0.102, 0.102, 0.227), float3(0.000, 0.471, 0.749), float3(1.000, 0.282, 0.690), float3(0.957, 0.941, 0.902),
        float3(0.957, 0.941, 0.902), float3(0.957, 0.941, 0.902), float3(0.957, 0.941, 0.902), float3(0.957, 0.941, 0.902)
    },
    // 8: THERMAL
    {
        float3(0.000, 0.000, 0.063), float3(0.227, 0.039, 0.416), float3(0.690, 0.063, 0.353), float3(0.941, 0.353, 0.063),
        float3(1.000, 0.816, 0.188), float3(1.000, 1.000, 0.878), float3(1.000, 1.000, 0.878), float3(1.000, 1.000, 0.878)
    }
};

inline float3 gradeOklabSpot(float h) {
    float a = h * 6.2831853;
    float L = 0.72, oa = 0.2 * cos(a), ob = 0.2 * sin(a);
    float l_ = L + 0.3963377774 * oa + 0.2158037573 * ob;
    float m_ = L - 0.1055613458 * oa - 0.0638541728 * ob;
    float s_ = L - 0.0894841775 * oa - 1.2914855480 * ob;
    float l = l_ * l_ * l_, m = m_ * m_ * m_, s = s_ * s_ * s_;
    float3 lin = clamp(float3(
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
    ), 0.0, 1.0);
    return float3(
        lin.x <= 0.0031308 ? 12.92 * lin.x : 1.055 * pow(lin.x, 1.0 / 2.4) - 0.055,
        lin.y <= 0.0031308 ? 12.92 * lin.y : 1.055 * pow(lin.y, 1.0 / 2.4) - 0.055,
        lin.z <= 0.0031308 ? 12.92 * lin.z : 1.055 * pow(lin.z, 1.0 / 2.4) - 0.055
    );
}

inline float gradeBayer(float2 p, float k) {
    float2 a = fmod(floor(p), 2.0);
    float2 b = fmod(floor(p * 0.5), 2.0);
    float2 c = fmod(floor(p * 0.25), 2.0);
    if (k < 0.5) return (2.0 * a.x + 3.0 * a.y - 4.0 * a.x * a.y + 0.5) / 4.0;
    float v4 = (2.0 * a.x + 3.0 * a.y - 4.0 * a.x * a.y) * 4.0 + (2.0 * b.x + 3.0 * b.y - 4.0 * b.x * b.y);
    if (k < 1.5) return (v4 + 0.5) / 16.0;
    float v8 = v4 * 4.0 + (2.0 * c.x + 3.0 * c.y - 4.0 * c.x * c.y);
    if (k < 2.5) return (v8 + 0.5) / 64.0;
    return h21(floor(p) * 0.0137 + 0.31);
}

inline float3 gradeNearestPal(float3 c, int palIdx, int palN) {
    float3 best = GRADE_PAL_DATA[palIdx][0];
    float bd = 1e9;
    for (int i = 0; i < 8; i++) {
        if (i >= palN) break;
        float3 d = c - GRADE_PAL_DATA[palIdx][i];
        d *= float3(0.30, 0.59, 0.11) * 3.0 + 0.2;
        float e = dot(d, d);
        if (e < bd) { bd = e; best = GRADE_PAL_DATA[palIdx][i]; }
    }
    return best;
}

inline float3 gradeGradPal(float y, float smoothAmt, int palIdx, int palN) {
    float pf = clamp(y, 0.0, 1.0) * float(max(1, palN - 1));
    int n0 = int(floor(pf));
    int n1 = min(n0 + 1, palN - 1);
    float fr = pf - float(n0);
    if (smoothAmt < 0.5) fr = step(0.5, fr);
    return mix(GRADE_PAL_DATA[palIdx][n0], GRADE_PAL_DATA[palIdx][n1], fr);
}

inline float3 gradeHeat(float y) {
    return clamp(float3(1.5 - abs(4.0 * y - 3.0), 1.5 - abs(4.0 * y - 2.0), 1.5 - abs(4.0 * y - 1.0)), 0.0, 1.0);
}

inline float3 gradeSwapC(float3 c, float m) {
    if (m < 0.5) return c;
    if (m < 1.5) return c.rbg;
    if (m < 2.5) return c.grb;
    if (m < 3.5) return c.gbr;
    if (m < 4.5) return c.brg;
    return c.bgr;
}

kernel void bendrGrade(
    texture2d<float, access::sample> inTex  [[texture(0)]],
    texture2d<float, access::write>  outTex [[texture(1)]],
    constant GradeParams &p                 [[buffer(0)]],
    uint2 gid                               [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;

    constexpr sampler smp(address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / p.res;
    float4 src = inTex.sample(smp, uv);
    float a = clamp(p.gradeMix, 0.0, 1.0);
    if (a <= 0.0001) {
        outTex.write(src, gid);
        return;
    }

    // Scale every correction from its neutral value by gradeMix (exact match to grade_math.js)
    float exposure = p.gradeExposure * a;
    float black = p.gradeBlack * a;
    float white = 1.0 + (p.gradeWhite - 1.0) * a;
    float contrast = 1.0 + (p.gradeContrast - 1.0) * a;
    float bright = p.gradeBright * a;
    float gamma = 1.0 + (p.gradeGamma - 1.0) * a;
    float sat = 1.0 + (p.gradeSat - 1.0) * a;
    float vib = p.gradeVib * a;
    float hue = p.gradeHue * a + p.gradeCycle * p.time * 0.0625 * a;
    float warm = p.gradeWarmth * a;
    float tint = p.gradeTint * a;
    float3 gain = float3(
        (1.0 + (p.gradeR - 1.0) * a) * (1.0 + 0.22 * warm) * (1.0 + 0.1 * tint),
        (1.0 + (p.gradeG - 1.0) * a) * (1.0 - 0.2 * tint),
        (1.0 + (p.gradeB - 1.0) * a) * (1.0 - 0.22 * warm) * (1.0 + 0.1 * tint)
    );

    float swapOrder = clamp(round(p.gradeSwapOrder), 0.0, 5.0);
    float swapAmt = (swapOrder > 0.5) ? max(0.0, p.gradeSwap) * a : 0.0;
    float isoCh = clamp(round(p.gradeIsoCh), 0.0, 2.0);
    float isoAmt = max(0.0, p.gradeIso) * a;
    float falseCol = max(0.0, p.gradeFalse) * a;
    float thresh = max(0.0, p.gradeThresh) * a;
    float gradMap = max(0.0, p.gradeGradMap) * a;
    float3 spot = gradeOklabSpot(p.gradeSpot);

    int palIdx = clamp(int(round(p.gradePalettePreset)), 0, 8);
    int palN = GRADE_PAL_COUNTS[palIdx];
    float palAmt0 = max(0.0, p.gradePal) * a;
    float palMethod = (palAmt0 > 0.0) ? clamp(round(p.gradePalMethod), 1.0, 5.0) : 0.0;
    float palAmt = (palAmt0 > 0.0) ? clamp(palAmt0, 0.0, 1.0) : 0.0;
    float restrictAmt = max(0.0, p.gradeRestrict) * a;
    float ditherBase = max(0.0, p.gradeDither) * a;
    if (restrictAmt > 0.0 && palMethod != 3.0 && palMethod != 4.0) {
        palMethod = (ditherBase > 0.0) ? 4.0 : 3.0;
        palAmt = clamp(restrictAmt, 0.0, 1.0);
    }
    float ditherKind = clamp(round(p.gradeDitherKind), 0.0, 3.0);
    float ditherAmt = max(ditherBase, (palMethod == 4.0) ? 1.0 : 0.0);

    // Neutral short-circuit
    float eps = 1e-5;
    bool neutral = abs(exposure) < eps && abs(gain.x - 1.0) < eps && abs(gain.y - 1.0) < eps && abs(gain.z - 1.0) < eps &&
        abs(black) < eps && abs(white - 1.0) < eps && abs(contrast - 1.0) < eps && abs(bright) < eps &&
        abs(gamma - 1.0) < eps && abs(sat - 1.0) < eps && abs(vib) < eps && abs(hue - round(hue)) < eps &&
        swapAmt < eps && isoAmt < eps && falseCol < eps && thresh < eps && gradMap < eps &&
        (palMethod < 0.5 || palAmt < eps) && ditherAmt < eps;
    if (neutral) {
        outTex.write(src, gid);
        return;
    }

    float3 c = (src.a > 1e-5) ? (src.rgb / src.a) : float3(0.0);
    c *= exp2(exposure) * gain;
    c = (c - black) / max(1e-3, white - black);
    c = (c - 0.5) * contrast + 0.5 + bright;
    float invGamma = 1.0 / max(0.05, gamma);
    c = select(float3(0.0), pow(max(c, float3(1e-7)), float3(invGamma)), c > float3(0.0));

    float3 y = rgb2yiq(c);
    float ang = hue * 6.2831853;
    float ca = cos(ang), sa = sin(ang);
    y.yz = float2(y.y * ca - y.z * sa, y.y * sa + y.z * ca);
    float chromaN = min(1.0, length(y.yz) / 0.5);
    y.yz *= sat * (1.0 + vib * (1.0 - chromaN));
    c = clamp(yiq2rgb(y), 0.0, 1.0);

    if (swapAmt > 0.0) c = mix(c, gradeSwapC(c, swapOrder), clamp(swapAmt, 0.0, 1.0));
    if (isoAmt > 0.0) {
        float v = (isoCh < 0.5) ? c.r : ((isoCh < 1.5) ? c.g : c.b);
        float3 iso = (isoCh < 0.5) ? float3(v, 0.0, 0.0) : ((isoCh < 1.5) ? float3(0.0, v, 0.0) : float3(0.0, 0.0, v));
        c = mix(c, iso, clamp(isoAmt, 0.0, 1.0));
    }

    float L = dot(c, float3(0.299, 0.587, 0.114));
    if (falseCol > 0.0) c = mix(c, gradeHeat(L), clamp(falseCol, 0.0, 1.0));
    if (gradMap > 0.0) {
        bool usePalGrad = (palIdx > 0) || (palMethod > 0.5 && palAmt > 0.0);
        float3 g = usePalGrad ? gradeGradPal(L, 1.0, palIdx, palN)
                              : (mix(float3(0.0), spot, smoothstep(0.0, 1.0, L)) + float3(smoothstep(0.75, 1.0, L)));
        c = mix(c, g, clamp(gradMap, 0.0, 1.0));
    }

    float2 fc = float2(gid);
    float dth = (ditherAmt > 0.0) ? (gradeBayer(fc, ditherKind) - 0.5) * ditherAmt : 0.0;
    if (thresh > 0.0) {
        L = dot(c, float3(0.299, 0.587, 0.114));
        float3 th = ((L + dth * 0.5) > 0.5) ? spot : float3(0.0);
        c = mix(c, th, clamp(thresh, 0.0, 1.0));
    }

    if (palMethod > 0.5 && palAmt > 0.0) {
        L = dot(c, float3(0.299, 0.587, 0.114));
        float3 pl;
        if (palMethod < 1.5) {
            float3 n = gradeNearestPal(c, palIdx, palN);
            float3 ny = rgb2yiq(n), cy = rgb2yiq(c);
            pl = yiq2rgb(float3(cy.x, mix(cy.yz, ny.yz, 0.85)));
        } else if (palMethod < 2.5) {
            pl = gradeGradPal(L, p.gradePalSmooth, palIdx, palN);
        } else if (palMethod < 3.5) {
            pl = gradeNearestPal(c, palIdx, palN);
        } else if (palMethod < 4.5) {
            float d = (dth == 0.0) ? (gradeBayer(fc, ditherKind) - 0.5) * 0.35 : dth * 0.35;
            pl = gradeNearestPal(clamp(c + float3(d), 0.0, 1.0), palIdx, palN);
        } else {
            float3 avg = float3(0.0);
            for (int i = 0; i < 8; i++) {
                if (i >= palN) break;
                avg += GRADE_PAL_DATA[palIdx][i];
            }
            avg /= max(1.0, float(palN));
            pl = clamp(L * avg / max(0.15, dot(avg, float3(0.299, 0.587, 0.114))), 0.0, 1.0);
        }
        c = mix(c, clamp(pl, 0.0, 1.0), palAmt);
    } else if (ditherAmt > 0.0) {
        c = floor(c * 4.0 + 0.5 + dth) / 4.0;
    }

    outTex.write(float4(clamp(c, 0.0, 1.0) * src.a, src.a), gid);
}
