.pragma library

// Single source of truth for the code-based space cover on the Welcome page & README banner.
// All vector artwork uses explicit Bézier paths and gradients (zero <clipPath> / <mask> for Qt QSvgRenderer safety).

var DESIGN_W = 496;
var DESIGN_H = 156;
var SEED = 20261224;

var LOGO = { x: 20, y: 46, size: 64 };
var TITLE = {
    centerX: 244,
    baselineY: 91,
    bigSize: 38,
    smallSize: 22,
    gapPx: 6,
    bigColor: "#e6f0ff",
    smallColor: "#a6c3ed",
    starColor: "#fff8d6"
};

var DUCKS = {
    astronaut: { x: 132, y: 50, scale: 0.188, rot: -24, driftX: 3.4, driftY: -2.0, driftRot: 6.5, durMs: 7400 },
    alien:     { x: 408, y: 88, scale: 0.215, rot: 18,  driftX: -3.2, driftY: 3.6, driftRot: -5.5, durMs: 6600 }
};

var SPARKLES = [
    { x: 54,  y: 24,  r: 3.1, phase: 0.4 },
    { x: 306, y: 24,  r: 2.8, phase: 2.1 },
    { x: 244, y: 136, r: 2.6, phase: 4.3 }
];

var UFO_LIGHTS = [
    { x: 122, y: 224, r: 5.6, c: "#7dffb2", phase: 0.0 },
    { x: 164, y: 236, r: 5.8, c: "#6be2ff", phase: 1.5 },
    { x: 208, y: 240, r: 6.0, c: "#ffe678", phase: 3.0 },
    { x: 252, y: 236, r: 5.8, c: "#6be2ff", phase: 4.5 },
    { x: 294, y: 224, r: 5.6, c: "#7dffb2", phase: 6.0 }
];

function dataUri(svg) {
    return "data:image/svg+xml;utf8," + encodeURIComponent(svg);
}

function mulberry32(seed) {
    var a = seed >>> 0;
    return function() {
        a |= 0;
        a = (a + 0x6D2B79F5) | 0;
        var t = Math.imul(a ^ (a >>> 15), 1 | a);
        t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}

function generateStars() {
    var rand = mulberry32(SEED);
    var out = [];
    var palette = ["#ffffff", "#ffffff", "#d8ecff", "#cfe4ff", "#fff5dc", "#e8dcff"];
    function pickPos(avoidTight) {
        for (var i = 0; i < 16; i++) {
            var x = 6 + rand() * (DESIGN_W - 12);
            var y = 5 + rand() * (DESIGN_H - 10);
            if (avoidTight && x > 142 && x < 346 && y > 58 && y < 104 && rand() < 0.78) continue;
            if (x > 16 && x < 88 && y > 42 && y < 114 && rand() < 0.85) continue;
            return { x: Number(x.toFixed(1)), y: Number(y.toFixed(1)) };
        }
        return { x: Number((6 + rand() * (DESIGN_W - 12)).toFixed(1)), y: Number((5 + rand() * (DESIGN_H - 10)).toFixed(1)) };
    }
    var i, p;
    for (i = 0; i < 48; i++) {
        p = pickPos(true);
        out.push({ x: p.x, y: p.y, r: Number((0.48 + rand() * 0.34).toFixed(2)), a: Number((0.26 + rand() * 0.28).toFixed(2)), c: palette[Math.floor(rand() * palette.length)], tier: 0, phase: rand() * Math.PI * 2 });
    }
    for (i = 0; i < 26; i++) {
        p = pickPos(true);
        out.push({ x: p.x, y: p.y, r: Number((0.86 + rand() * 0.38).toFixed(2)), a: Number((0.52 + rand() * 0.32).toFixed(2)), c: palette[Math.floor(rand() * palette.length)], tier: 1, phase: rand() * Math.PI * 2 });
    }
    for (i = 0; i < 9; i++) {
        p = pickPos(true);
        out.push({ x: p.x, y: p.y, r: Number((1.30 + rand() * 0.45).toFixed(2)), a: Number((0.74 + rand() * 0.24).toFixed(2)), c: palette[Math.floor(rand() * palette.length)], tier: 2, phase: rand() * Math.PI * 2 });
    }
    return out;
}

function backdropSvg() {
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 496 156" preserveAspectRatio="xMidYMid slice">' +
        '<defs>' +
        '  <linearGradient id="bg" x1="0%" y1="0%" x2="100%" y2="100%">' +
        '    <stop offset="0%" stop-color="#020307"/>' +
        '    <stop offset="52%" stop-color="#050814"/>' +
        '    <stop offset="100%" stop-color="#020409"/>' +
        '  </linearGradient>' +
        '  <radialGradient id="nebL" cx="18%" cy="18%" r="58%">' +
        '    <stop offset="0%" stop-color="#3c67c4" stop-opacity="0.22"/>' +
        '    <stop offset="60%" stop-color="#203770" stop-opacity="0.06"/>' +
        '    <stop offset="100%" stop-color="#04060d" stop-opacity="0"/>' +
        '  </radialGradient>' +
        '  <radialGradient id="nebR" cx="84%" cy="32%" r="52%">' +
        '    <stop offset="0%" stop-color="#6b4ec4" stop-opacity="0.18"/>' +
        '    <stop offset="55%" stop-color="#2e245c" stop-opacity="0.06"/>' +
        '    <stop offset="100%" stop-color="#04060d" stop-opacity="0"/>' +
        '  </radialGradient>' +
        '  <radialGradient id="scrim" cx="49%" cy="54%" r="28%">' +
        '    <stop offset="0%" stop-color="#03050c" stop-opacity="0.72"/>' +
        '    <stop offset="65%" stop-color="#03050c" stop-opacity="0.30"/>' +
        '    <stop offset="100%" stop-color="#03050c" stop-opacity="0"/>' +
        '  </radialGradient>' +
        '</defs>' +
        '<rect width="496" height="156" fill="url(#bg)"/>' +
        '<rect width="496" height="156" fill="url(#nebL)"/>' +
        '<rect width="496" height="156" fill="url(#nebR)"/>' +
        '<rect width="496" height="156" fill="url(#scrim)"/>' +
        '</svg>'
    );
}

function dotGlowSvg() {
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 40">' +
        '<defs><radialGradient id="g" cx="50%" cy="50%" r="50%">' +
        '  <stop offset="0%" stop-color="#e8f3ff" stop-opacity="0.78"/>' +
        '  <stop offset="28%" stop-color="#b9dcff" stop-opacity="0.26"/>' +
        '  <stop offset="68%" stop-color="#8cb8ff" stop-opacity="0.06"/>' +
        '  <stop offset="100%" stop-color="#8cb8ff" stop-opacity="0"/>' +
        '</radialGradient></defs>' +
        '<circle cx="20" cy="20" r="20" fill="url(#g)"/>' +
        '</svg>'
    );
}

function sparkleSvg() {
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-4 -4 8 8">' +
        '<path d="M 0 -3.2 Q 0.77 -0.77 3.2 0 Q 0.77 0.77 0 3.2 Q -0.77 0.77 -3.2 0 Q -0.77 -0.77 0 -3.2 Z" fill="#e6f2ff"/>' +
        '</svg>'
    );
}

function titleStarGlowSvg() {
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 40">' +
        '<defs><radialGradient id="g" cx="50%" cy="50%" r="50%">' +
        '  <stop offset="0%" stop-color="#fff8d6" stop-opacity="0.92"/>' +
        '  <stop offset="30%" stop-color="#ffefaa" stop-opacity="0.42"/>' +
        '  <stop offset="66%" stop-color="#9ccfff" stop-opacity="0.12"/>' +
        '  <stop offset="100%" stop-color="#9ccfff" stop-opacity="0"/>' +
        '</radialGradient></defs>' +
        '<circle cx="20" cy="20" r="20" fill="url(#g)"/>' +
        '</svg>'
    );
}

function titleStarSvg() {
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-6 -6 12 12">' +
        '<path d="M 0 -4.5 Q 1.0 -1.0 4.5 0 Q 1.0 1.0 0 4.5 Q -1.0 1.0 -4.5 0 Q -1.0 -1.0 0 -4.5 Z" fill="#fff8d6"/>' +
        '</svg>'
    );
}

// Inline Anserin logo with fill-rule="evenodd" so Qt QSvgRenderer keeps the duck silhouette crisp & hollow
function logoSvg(c1, c2) {
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="52 50 412 412">' +
        '<defs><linearGradient id="lg" x1="0%" y1="0%" x2="100%" y2="100%">' +
        '  <stop offset="0%" stop-color="' + c1 + '"/>' +
        '  <stop offset="100%" stop-color="' + c2 + '"/>' +
        '</linearGradient></defs>' +
        '<g fill="url(#lg)" fill-rule="evenodd">' +
        '  <path d="M 440.00 260.00 L 439.94 264.88 L 439.75 269.72 L 439.44 274.54 L 439.01 279.32 L 438.46 284.06 L 437.79 288.77 L 437.00 293.43 L 436.10 298.06 L 435.09 302.65 L 433.96 307.19 L 432.72 311.69 L 431.38 316.14 L 429.92 320.55 L 428.36 324.90 L 426.70 329.21 L 424.93 333.46 L 423.06 337.66 L 421.09 341.80 L 419.03 345.88 L 416.86 349.91 L 414.61 353.88 L 412.25 357.78 L 409.81 361.63 L 407.27 365.40 L 404.65 369.11 L 401.94 372.76 L 399.14 376.33 L 396.26 379.84 L 393.29 383.27 L 390.24 386.63 L 387.11 389.91 L 383.91 393.11 L 380.63 396.24 L 377.27 399.29 L 373.84 402.26 L 370.33 405.14 L 366.76 407.94 L 363.11 410.65 L 359.40 413.27 L 355.63 415.81 L 351.78 418.25 L 347.88 420.61 L 343.91 422.86 L 339.88 425.03 L 335.80 427.09 L 331.66 429.06 L 327.46 430.93 L 323.21 432.70 L 318.90 434.36 L 314.55 435.92 L 310.14 437.38 L 305.69 438.72 L 301.19 439.96 L 296.65 441.09 L 292.06 442.10 L 287.43 443.00 L 282.77 443.79 L 278.06 444.46 L 273.32 445.01 L 268.54 445.44 L 263.72 445.75 L 258.88 445.94 L 254.00 446.00 L 249.12 445.94 L 244.28 445.75 L 239.46 445.44 L 234.68 445.01 L 229.94 444.46 L 225.23 443.79 L 220.57 443.00 L 215.94 442.10 L 211.35 441.09 L 206.81 439.96 L 202.31 438.72 L 197.86 437.38 L 193.45 435.92 L 189.10 434.36 L 184.79 432.70 L 180.54 430.93 L 176.34 429.06 L 172.20 427.09 L 168.12 425.03 L 164.09 422.86 L 160.12 420.61 L 156.22 418.25 L 152.37 415.81 L 148.60 413.27 L 144.89 410.65 L 141.24 407.94 L 137.67 405.14 L 134.16 402.26 L 130.73 399.29 L 127.37 396.24 L 124.09 393.11 L 120.89 389.91 L 117.76 386.63 L 114.71 383.27 L 111.74 379.84 L 108.86 376.33 L 106.06 372.76 L 103.35 369.11 L 100.73 365.40 L 98.19 361.63 L 95.75 357.78 L 93.39 353.88 L 91.14 349.91 L 88.97 345.88 L 86.91 341.80 L 84.94 337.66 L 83.07 333.46 L 81.30 329.21 L 79.64 324.90 L 78.08 320.55 L 76.62 316.14 L 75.28 311.69 L 74.04 307.19 L 72.91 302.65 L 71.90 298.06 L 71.00 293.43 L 70.21 288.77 L 69.54 284.06 L 68.99 279.32 L 68.56 274.54 L 68.25 269.72 L 68.06 264.88 L 68.00 260.00 L 68.06 255.12 L 68.25 250.28 L 68.56 245.46 L 68.99 240.68 L 69.54 235.94 L 70.21 231.23 L 71.00 226.57 L 71.90 221.94 L 72.91 217.35 L 74.04 212.81 L 75.28 208.31 L 76.62 203.86 L 78.08 199.45 L 79.64 195.10 L 81.30 190.79 L 83.07 186.54 L 84.94 182.34 L 86.91 178.20 L 88.97 174.12 L 91.14 170.09 L 93.39 166.12 L 95.75 162.22 L 98.19 158.37 L 100.73 154.60 L 103.35 150.89 L 106.06 147.24 L 108.86 143.67 L 111.74 140.16 L 114.71 136.73 L 117.76 133.37 L 120.89 130.09 L 124.09 126.89 L 127.37 123.76 L 130.73 120.71 L 134.16 117.74 L 137.67 114.86 L 141.24 112.06 L 144.89 109.35 L 148.60 106.73 L 152.37 104.19 L 156.22 101.75 L 160.12 99.39 L 164.09 97.14 L 168.12 94.97 L 172.20 92.91 L 176.34 90.94 L 180.54 89.07 L 184.79 87.30 L 189.10 85.64 L 193.45 84.08 L 197.86 82.62 L 202.31 81.28 L 206.81 80.04 L 210.15 79.21 L 207.86 80.74 L 204.83 82.89 L 201.85 85.11 L 198.93 87.39 L 196.07 89.75 L 193.26 92.17 L 190.52 94.66 L 187.84 97.22 L 185.22 99.84 L 182.66 102.52 L 180.17 105.26 L 177.75 108.07 L 175.39 110.93 L 173.11 113.85 L 170.89 116.83 L 168.74 119.86 L 166.67 122.95 L 164.67 126.09 L 162.75 129.28 L 160.91 132.52 L 159.14 135.82 L 157.45 139.15 L 155.84 142.54 L 154.31 145.97 L 152.87 149.44 L 151.51 152.96 L 150.23 156.52 L 149.05 160.12 L 147.95 163.76 L 146.94 167.44 L 146.01 171.15 L 145.19 174.90 L 144.45 178.68 L 143.81 182.49 L 143.26 186.34 L 142.81 190.22 L 142.46 194.12 L 142.20 198.05 L 142.05 202.01 L 142.00 206.00 L 142.05 209.99 L 142.20 213.95 L 142.46 217.88 L 142.81 221.78 L 143.26 225.66 L 143.81 229.51 L 144.45 233.32 L 145.19 237.10 L 146.01 240.85 L 146.94 244.56 L 147.95 248.24 L 149.05 251.88 L 150.23 255.48 L 151.51 259.04 L 152.87 262.56 L 153.27 263.51 L 153.43 264.36 L 153.63 265.33 L 153.84 266.30 L 154.06 267.27 L 154.29 268.23 L 154.53 269.19 L 154.77 270.14 L 155.03 271.09 L 155.30 272.04 L 155.57 272.98 L 155.86 273.91 L 156.15 274.84 L 156.46 275.77 L 156.77 276.69 L 157.09 277.60 L 157.43 278.51 L 157.77 279.41 L 158.12 280.31 L 158.58 281.43 L 159.05 282.55 L 159.54 283.67 L 160.05 284.78 L 160.58 285.90 L 161.13 287.01 L 161.70 288.12 L 162.28 289.22 L 162.88 290.33 L 163.50 291.43 L 164.13 292.52 L 164.79 293.62 L 165.46 294.70 L 166.14 295.79 L 166.85 296.86 L 167.57 297.94 L 168.30 299.00 L 169.06 300.06 L 169.83 301.12 L 170.61 302.17 L 171.41 303.21 L 172.23 304.24 L 173.06 305.27 L 173.91 306.29 L 174.77 307.30 L 175.65 308.30 L 176.55 309.30 L 177.45 310.28 L 178.38 311.26 L 179.32 312.23 L 180.27 313.18 L 181.24 314.13 L 182.22 315.07 L 183.21 315.99 L 184.22 316.91 L 185.25 317.81 L 186.28 318.70 L 187.33 319.58 L 188.40 320.45 L 189.47 321.30 L 190.56 322.14 L 191.67 322.97 L 192.78 323.79 L 193.91 324.59 L 195.05 325.38 L 196.21 326.15 L 197.37 326.91 L 198.55 327.65 L 199.74 328.38 L 200.84 329.03 L 200.95 329.09 L 201.94 329.68 L 203.06 330.32 L 204.19 330.94 L 205.33 331.55 L 206.48 332.16 L 207.64 332.75 L 208.81 333.33 L 209.99 333.89 L 211.18 334.45 L 212.38 334.99 L 213.59 335.52 L 214.81 336.05 L 216.03 336.55 L 216.33 336.68 L 217.28 337.25 L 220.52 339.09 L 223.82 340.86 L 227.15 342.55 L 230.54 344.16 L 233.97 345.69 L 237.44 347.13 L 240.96 348.49 L 244.52 349.77 L 248.12 350.95 L 251.76 352.05 L 255.44 353.06 L 259.15 353.99 L 262.90 354.81 L 266.68 355.55 L 270.49 356.19 L 274.34 356.74 L 278.22 357.19 L 282.12 357.54 L 286.05 357.80 L 290.01 357.95 L 294.00 358.00 L 297.99 357.95 L 301.95 357.80 L 305.88 357.54 L 309.78 357.19 L 313.66 356.74 L 317.51 356.19 L 321.32 355.55 L 325.10 354.81 L 328.85 353.99 L 332.56 353.06 L 336.24 352.05 L 339.88 350.95 L 343.48 349.77 L 347.04 348.49 L 350.56 347.13 L 354.03 345.69 L 357.46 344.16 L 360.85 342.55 L 364.18 340.86 L 367.48 339.09 L 370.72 337.25 L 373.91 335.33 L 377.05 333.33 L 380.14 331.26 L 383.17 329.11 L 386.15 326.89 L 389.07 324.61 L 391.93 322.25 L 394.74 319.83 L 397.48 317.34 L 400.16 314.78 L 402.78 312.16 L 405.34 309.48 L 407.83 306.74 L 410.25 303.93 L 412.61 301.07 L 414.89 298.15 L 417.11 295.17 L 419.26 292.14 L 421.33 289.05 L 423.33 285.91 L 425.25 282.72 L 427.09 279.48 L 428.86 276.18 L 430.55 272.85 L 432.16 269.46 L 433.69 266.03 L 435.13 262.56 L 436.49 259.04 L 437.77 255.48 L 438.95 251.88 L 439.70 249.43 L 439.75 250.28 L 439.94 255.12 L 440.00 260.00 Z"/>' +
        '  <path d="M 120 130 A 198 198 0 0 1 354 88" fill="none" stroke="url(#lg)" stroke-width="8" stroke-linecap="round"/>' +
        '  <path d="M 251.46 134.08 C 261.95 121.93 278.85 115.52 294.52 115.25 C 310.19 114.98 327.25 120.77 338.24 131.76 C 349.08 142.60 354.71 156.11 356.82 164.54 L 351.00 166.00 L 351.35 160.01 C 368.73 161.03 386.93 164.44 394.24 171.76 C 394.70 172.21 395.08 172.74 395.37 173.32 C 396.70 175.98 396.85 180.02 395.92 182.71 C 395.06 185.19 392.93 188.10 390.65 190.06 C 386.47 193.64 379.12 196.84 370.79 197.95 L 370.00 192.00 L 370.99 197.92 C 358.79 199.95 349.87 200.84 343.98 204.21 L 341.00 199.00 L 344.84 203.61 C 342.88 205.24 342.50 206.07 342.50 208.25 C 342.50 210.59 343.20 212.35 345.56 215.10 L 341.00 219.00 L 345.34 214.85 C 357.21 227.27 363.50 244.70 363.50 261.38 C 363.50 278.00 357.31 296.02 345.58 309.88 L 341.00 306.00 L 345.66 309.78 C 331.67 327.00 306.61 336.91 280.95 338.86 C 255.39 340.79 226.82 335.19 204.93 322.16 L 208.00 317.00 L 204.98 322.18 C 186.06 311.15 172.53 294.85 165.55 277.35 C 158.56 259.81 157.46 239.42 162.18 220.54 L 168.00 222.00 L 162.15 220.65 C 163.77 213.63 166.57 207.11 169.85 203.08 C 173.48 198.63 180.01 195.62 185.65 197.23 C 190.86 198.72 195.03 203.53 199.24 207.27 C 203.53 211.09 208.07 214.44 215.37 216.16 L 214.00 222.00 L 214.99 216.08 C 223.11 217.44 228.98 216.68 234.07 214.13 C 238.97 211.68 241.63 208.56 243.27 203.24 L 249.00 205.00 L 243.43 207.23 C 235.04 186.26 233.92 154.90 251.41 134.14 L 251.46 134.08 M 260.59 141.86 C 246.08 159.10 246.96 183.74 254.57 202.77 C 254.85 203.46 255.00 204.21 255.00 205.00 C 255.00 205.62 254.91 206.21 254.74 206.77 L 254.73 206.76 C 252.37 214.44 246.53 221.32 239.43 224.87 C 232.52 228.32 222.89 229.56 213.01 227.92 L 212.62 227.84 C 202.93 225.56 195.97 220.41 191.26 216.23 C 186.47 211.97 184.14 209.28 182.35 208.77 C 180.99 208.38 181.02 208.37 179.15 210.67 C 176.93 213.39 175.23 217.37 173.85 223.35 L 173.82 223.46 C 169.54 240.58 170.44 257.19 176.70 272.90 C 182.97 288.65 193.94 301.85 211.02 311.82 L 211.07 311.84 C 231.18 323.81 256.11 328.71 280.05 326.89 C 303.89 325.09 324.33 317.00 336.34 302.22 L 336.42 302.12 C 346.69 289.98 351.50 276.00 351.50 261.38 C 351.50 246.80 346.79 233.73 336.66 223.15 L 336.44 222.90 C 332.80 218.65 330.50 212.91 330.50 208.25 C 330.50 203.43 333.12 197.76 337.16 194.39 C 337.43 194.17 337.72 193.96 338.02 193.79 C 346.13 189.16 357.21 188.05 369.01 186.08 L 369.21 186.05 C 375.88 185.16 380.03 183.36 382.85 180.94 C 384.07 179.90 384.31 179.56 384.58 178.79 C 384.77 178.23 384.80 179.02 384.63 178.68 L 390.00 176.00 L 385.76 180.24 C 381.07 175.56 367.27 172.97 350.65 171.99 C 347.99 171.84 345.80 169.96 345.18 167.46 C 343.29 159.89 338.92 149.40 329.76 140.24 C 320.75 131.23 308.31 127.02 294.73 127.25 C 281.15 127.48 269.05 132.07 260.54 141.92 L 256.00 138.00 L 260.59 141.86 Z"/>' +
        '  <path d="M 204 254 C 230 286 286 291 321 263 C 290 278 243 274 214 249 C 208 244 200 248 204 254 Z"/>' +
        '  <path d="M 406.00 89.00 Q 408.36 117.64 437.00 120.00 Q 408.36 122.36 406.00 151.00 Q 403.64 122.36 375.00 120.00 Q 403.64 117.64 406.00 89.00 Z"/>' +
        '  <path d="M 436.00 160.00 Q 437.09 170.91 448.00 172.00 Q 437.09 173.09 436.00 184.00 Q 434.91 173.09 424.00 172.00 Q 434.91 170.91 436.00 160.00 Z"/>' +
        '  <circle cx="364" cy="84" r="4.5"/>' +
        '</g></svg>'
    );
}

// White Call Duck + wide bubble space helmet (bill completely enclosed inside r=74 dome)
function astronautDuckSvg() {
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="66 0 318 302">' +
        '<defs>' +
        '  <radialGradient id="plum" cx="236" cy="150" r="178" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0" stop-color="#ffffff"/><stop offset="0.5" stop-color="#f6f4ee"/>' +
        '    <stop offset="0.82" stop-color="#e2e3e4"/><stop offset="1" stop-color="#c6c9d0"/>' +
        '  </radialGradient>' +
        '  <radialGradient id="hL" cx="262" cy="80" r="46" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0" stop-color="#ffffff" stop-opacity="1"/><stop offset="0.7" stop-color="#ffffff" stop-opacity="0.5"/>' +
        '    <stop offset="1" stop-color="#ffffff" stop-opacity="0"/>' +
        '  </radialGradient>' +
        '  <radialGradient id="bL" cx="272" cy="194" r="56" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0" stop-color="#ffffff" stop-opacity="0.98"/><stop offset="1" stop-color="#ffffff" stop-opacity="0"/>' +
        '  </radialGradient>' +
        '  <linearGradient id="rS" x1="108" y1="0" x2="156" y2="0" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0" stop-color="#b3b9c3" stop-opacity="0.6"/><stop offset="1" stop-color="#b3b9c3" stop-opacity="0"/>' +
        '  </linearGradient>' +
        '  <linearGradient id="bel" x1="0" y1="206" x2="0" y2="260" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0" stop-color="#b9bfc9" stop-opacity="0"/><stop offset="1" stop-color="#b9bfc9" stop-opacity="0.82"/>' +
        '  </linearGradient>' +
        '  <linearGradient id="wng" x1="0" y1="150" x2="0" y2="202" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0" stop-color="#fdfcf9"/><stop offset="1" stop-color="#dfe2e7"/>' +
        '  </linearGradient>' +
        '  <linearGradient id="prm" x1="108" y1="0" x2="196" y2="0" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0" stop-color="#cdd2da"/><stop offset="1" stop-color="#f3f2ee"/>' +
        '  </linearGradient>' +
        '  <linearGradient id="bil" x1="0" y1="100" x2="0" y2="134" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0" stop-color="#ffc35e"/><stop offset="1" stop-color="#ec8f2c"/>' +
        '  </linearGradient>' +
        '  <linearGradient id="leg" x1="0" y1="246" x2="0" y2="280" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0" stop-color="#f6a23a"/><stop offset="1" stop-color="#e07b22"/>' +
        '  </linearGradient>' +
        '  <radialGradient id="eye" cx="268" cy="90" r="8" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0" stop-color="#34405a"/><stop offset="0.6" stop-color="#151a24"/><stop offset="1" stop-color="#07090d"/>' +
        '  </radialGradient>' +
        '  <radialGradient id="hGlass" cx="35%" cy="30%" r="72%">' +
        '    <stop offset="0%" stop-color="#ffffff" stop-opacity="0.30"/>' +
        '    <stop offset="55%" stop-color="#8dd0ff" stop-opacity="0.14"/>' +
        '    <stop offset="88%" stop-color="#a6dbff" stop-opacity="0.36"/>' +
        '    <stop offset="100%" stop-color="#e4f5ff" stop-opacity="0.58"/>' +
        '  </radialGradient>' +
        '  <linearGradient id="col" x1="0%" y1="0%" x2="100%" y2="0%">' +
        '    <stop offset="0%" stop-color="#8394ad"/><stop offset="50%" stop-color="#d2deef"/><stop offset="100%" stop-color="#6b7b94"/>' +
        '  </linearGradient>' +
        '</defs>' +
        '<path d="M 214 246 C 215 252 216 258 216 264" fill="none" stroke="#d27420" stroke-width="6" stroke-linecap="round"/>' +
        '<path d="M 214 262 C 222 262 232 266 238 271 C 230 275 222 274 216 272 C 210 274 204 272 200 268 C 204 264 209 262 214 262 Z" fill="#d27420"/>' +
        '<path d="M 122 154 C 114 144 108 134 104 122 C 98 136 98 152 106 166 C 116 168 120 162 122 154 Z" fill="url(#plum)"/>' +
        '<path d="M 118 154 C 112 146 108 138 106 128 M 112 160 C 106 152 104 144 102 136" fill="none" stroke="#c3c7ce" stroke-width="1.3" stroke-linecap="round" opacity="0.8"/>' +
        '<path d="M 112 162 C 124 144 152 132 186 132 C 204 132 214 134 222 138 C 218 124 218 110 222 98 C 228 68 250 48 276 48 C 302 48 324 66 326 94 C 327 108 322 118 314 126 C 306 134 300 142 300 152 C 314 174 310 214 282 238 C 254 260 190 264 152 250 C 124 240 108 218 108 196 C 108 184 108 172 112 162 Z" fill="url(#plum)" stroke="#cfd6e2" stroke-width="1.6"/>' +
        '<path d="M 232 92 C 236 66 254 56 274 58 C 296 60 312 76 310 98 C 300 114 276 118 258 114 C 240 110 230 104 232 92 Z" fill="url(#hL)"/>' +
        '<path d="M 226 176 C 236 150 284 150 300 170 C 310 196 298 222 276 234 C 252 244 228 230 222 210 C 220 198 222 186 226 176 Z" fill="url(#bL)"/>' +
        '<path d="M 112 162 C 124 150 148 140 172 136 C 158 170 158 214 172 258 C 164 256 158 253 152 250 C 124 240 108 218 108 196 C 108 184 108 172 112 162 Z" fill="url(#rS)"/>' +
        '<path d="M 124 232 C 156 250 222 256 276 230 C 266 246 250 254 234 258 C 200 264 166 260 152 250 C 140 244 130 238 124 232 Z" fill="url(#bel)"/>' +
        '<path d="M 196 172 C 166 166 136 160 108 152 C 120 170 146 188 196 190 Z" fill="url(#prm)" stroke="#bfc4cc" stroke-width="1"/>' +
        '<path d="M 236 166 C 220 152 182 150 156 160 C 144 165 136 170 126 172 C 142 188 166 200 192 202 C 218 202 234 190 236 166 Z" fill="url(#wng)" stroke="#c3c8cf" stroke-width="1.2"/>' +
        '<path d="M 230 172 C 214 164 190 164 168 170 M 224 184 C 206 178 182 178 158 182" fill="none" stroke="#c0c6cf" stroke-width="1.2" stroke-linecap="round"/>' +
        '<ellipse cx="313" cy="88" rx="3.8" ry="6.6" fill="#ece8df"/>' +
        '<ellipse cx="313.4" cy="88" rx="2.7" ry="5.4" fill="#10141c"/>' +
        '<ellipse cx="314" cy="85.6" rx="0.9" ry="1.3" fill="#ffffff" opacity="0.85"/>' +
        '<path d="M 292 120 C 302 130 318 138 330 138 C 326 144 306 144 294 132 Z" fill="#d97a22"/>' +
        '<path d="M 290 108 C 298 100 312 98 320 104 C 328 110 338 116 340 124 C 342 132 334 138 324 137 C 310 136 296 128 290 118 Z" fill="url(#bil)" stroke="#c46c22" stroke-width="1"/>' +
        '<path d="M 304 106 C 316 110 328 116 336 124" fill="none" stroke="#ffd58c" stroke-width="1.5" stroke-linecap="round" opacity="0.85"/>' +
        '<path d="M 290 118 C 300 128 314 135 326 137" fill="none" stroke="#a85a1c" stroke-width="1.2" stroke-linecap="round"/>' +
        '<ellipse cx="308" cy="114" rx="2.8" ry="1.4" fill="#a6591d" transform="rotate(30 308 114)"/>' +
        '<ellipse cx="268" cy="90" rx="8.0" ry="9.2" fill="#ece8df"/>' +
        '<ellipse cx="268.4" cy="90" rx="6.3" ry="7.5" fill="url(#eye)"/>' +
        '<ellipse cx="271.1" cy="86.6" rx="2.2" ry="2.4" fill="#ffffff"/>' +
        '<ellipse cx="266" cy="93.4" rx="0.9" ry="0.9" fill="#ffffff" opacity="0.65"/>' +
        '<path d="M 180 250 C 180 256 179 262 178 268" fill="none" stroke="url(#leg)" stroke-width="7" stroke-linecap="round"/>' +
        '<path d="M 176 266 C 186 266 198 270 206 276 C 198 281 188 280 180 279 C 172 280 162 278 156 274 C 160 269 168 266 176 266 Z" fill="#f08f2c"/>' +
        '<path d="M 216 146 C 242 162 296 168 332 150 L 328 164 C 292 182 242 176 216 159 Z" fill="url(#col)" stroke="#dde8f8" stroke-width="1.6"/>' +
        '<path d="M 222 154 C 248 169 292 173 323 157" fill="none" stroke="#627289" stroke-width="2.0" stroke-linecap="round"/>' +
        '<circle cx="298" cy="166" r="4.2" fill="#46e0ff" opacity="0.94"/>' +
        '<circle cx="298" cy="166" r="1.8" fill="#ffffff"/>' +
        '<circle cx="280" cy="96" r="74" fill="url(#hGlass)" stroke="#cfe9ff" stroke-width="3.0" opacity="0.96"/>' +
        '<circle cx="280" cy="96" r="69" fill="none" stroke="#85c8ff" stroke-width="1.3" opacity="0.46"/>' +
        '<path d="M 226 76 C 234 46 258 32 288 32 C 276 40 256 49 243 72 C 238 78 232 80 226 76 Z" fill="#ffffff" opacity="0.44"/>' +
        '<circle cx="235" cy="94" r="4.5" fill="#ffffff" opacity="0.30"/>' +
        '<path d="M 244 33 L 231 12" fill="none" stroke="#b9c8dc" stroke-width="2.8" stroke-linecap="round"/>' +
        '<circle cx="230" cy="9" r="4.8" fill="#ff9e64" stroke="#ffe4cf" stroke-width="1.4"/>' +
        '</svg>'
    );
}

// Solid-green Alien Call Duck with orb antennae riding an open-top mini UFO (mirrored via QML Scale xScale:-1)
function alienDuckUfoSvg() {
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="66 -26 286 300">' +
        '<defs>' +
        '  <radialGradient id="aPlum" cx="238" cy="146" r="172" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0%" stop-color="#9dff88"/><stop offset="52%" stop-color="#58d452"/>' +
        '    <stop offset="85%" stop-color="#35a93a"/><stop offset="100%" stop-color="#227f2b"/>' +
        '  </radialGradient>' +
        '  <radialGradient id="aHL" cx="264" cy="80" r="46" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0%" stop-color="#d4ffba" stop-opacity="0.72"/>' +
        '    <stop offset="70%" stop-color="#98f782" stop-opacity="0.28"/>' +
        '    <stop offset="100%" stop-color="#58d452" stop-opacity="0"/>' +
        '  </radialGradient>' +
        '  <linearGradient id="aSh" x1="118" y1="0" x2="168" y2="0" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0%" stop-color="#196b23" stop-opacity="0.58"/><stop offset="100%" stop-color="#196b23" stop-opacity="0"/>' +
        '  </linearGradient>' +
        '  <linearGradient id="aWng" x1="0" y1="150" x2="0" y2="202" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0%" stop-color="#7ef06f"/><stop offset="100%" stop-color="#2e9937"/>' +
        '  </linearGradient>' +
        '  <linearGradient id="aBil" x1="0" y1="100" x2="0" y2="136" gradientUnits="userSpaceOnUse">' +
        '    <stop offset="0%" stop-color="#87f268"/><stop offset="100%" stop-color="#2b9c38"/>' +
        '  </linearGradient>' +
        '  <radialGradient id="aOrb" cx="35%" cy="32%" r="70%">' +
        '    <stop offset="0%" stop-color="#dbffc4"/><stop offset="45%" stop-color="#7dff68"/><stop offset="100%" stop-color="#2ba336"/>' +
        '  </radialGradient>' +
        '  <radialGradient id="aOrbG" cx="50%" cy="50%" r="50%">' +
        '    <stop offset="0%" stop-color="#9dff7c" stop-opacity="0.75"/>' +
        '    <stop offset="45%" stop-color="#5ae85f" stop-opacity="0.22"/>' +
        '    <stop offset="100%" stop-color="#5ae85f" stop-opacity="0"/>' +
        '  </radialGradient>' +
        '  <linearGradient id="hull" x1="0%" y1="0%" x2="100%" y2="0%">' +
        '    <stop offset="0%" stop-color="#5f6f87"/><stop offset="30%" stop-color="#cbd8ea"/>' +
        '    <stop offset="56%" stop-color="#94a5be"/><stop offset="100%" stop-color="#48566d"/>' +
        '  </linearGradient>' +
        '  <linearGradient id="lip" x1="0%" y1="0%" x2="100%" y2="0%">' +
        '    <stop offset="0%" stop-color="#8c9db5"/><stop offset="50%" stop-color="#ebf2fc"/><stop offset="100%" stop-color="#6b7b94"/>' +
        '  </linearGradient>' +
        '</defs>' +
        '<ellipse cx="208" cy="212" rx="116" ry="30" fill="#2c374c" stroke="#647796" stroke-width="2"/>' +
        '<ellipse cx="208" cy="204" rx="82" ry="21" fill="#172030" stroke="#7ef59b" stroke-width="1.6" opacity="0.85"/>' +
        '<g transform="translate(0 -6)">' +
        '  <path d="M 128 164 C 118 152 111 140 107 128 C 102 142 102 158 110 172 C 120 174 125 168 128 164 Z" fill="url(#aPlum)" stroke="#2f8d38" stroke-width="1.4"/>' +
        '  <path d="M 124 176 C 134 150 158 134 188 134 C 206 134 214 136 222 140 C 218 124 218 110 222 98 C 228 68 250 48 276 48 C 302 48 324 66 326 94 C 327 108 322 118 314 126 C 306 134 300 142 300 152 C 308 168 308 190 296 208 L 122 208 C 118 198 119 186 124 176 Z" fill="url(#aPlum)" stroke="#277b2f" stroke-width="1.8"/>' +
        '  <path d="M 232 92 C 236 66 254 56 274 58 C 296 60 312 76 310 98 C 300 114 276 118 258 114 C 240 110 230 104 232 92 Z" fill="url(#aHL)"/>' +
        '  <path d="M 226 174 C 236 150 280 150 294 170 C 299 182 298 196 290 206 L 222 206 C 220 194 222 184 226 174 Z" fill="url(#aHL)" opacity="0.55"/>' +
        '  <path d="M 124 176 C 134 156 156 142 178 138 C 166 164 166 188 172 206 L 122 206 C 119 196 120 186 124 176 Z" fill="url(#aSh)"/>' +
        '  <path d="M 236 166 C 220 152 182 150 156 160 C 144 165 136 170 126 172 C 142 188 166 200 192 202 C 218 202 234 190 236 166 Z" fill="url(#aWng)" stroke="#2b8434" stroke-width="1.3"/>' +
        '  <path d="M 230 172 C 214 164 190 164 168 170 M 224 184 C 206 178 182 178 158 182" fill="none" stroke="#2c8f37" stroke-width="1.3" stroke-linecap="round" opacity="0.72"/>' +
        '  <path d="M 255 54 C 248 34 240 19 233 9" fill="none" stroke="#58dc5a" stroke-width="5.2" stroke-linecap="round"/>' +
        '  <path d="M 284 52 C 292 31 302 15 314 5" fill="none" stroke="#58dc5a" stroke-width="5.2" stroke-linecap="round"/>' +
        '  <circle cx="231" cy="7" r="19" fill="url(#aOrbG)"/>' +
        '  <circle cx="316" cy="3" r="19" fill="url(#aOrbG)"/>' +
        '  <circle cx="231" cy="7" r="10.2" fill="url(#aOrb)" stroke="#1f6e27" stroke-width="1.5"/>' +
        '  <circle cx="228" cy="3.8" r="2.9" fill="#f0ffe8" opacity="0.92"/>' +
        '  <circle cx="316" cy="3" r="10.2" fill="url(#aOrb)" stroke="#1f6e27" stroke-width="1.5"/>' +
        '  <circle cx="313" cy="-0.2" r="2.9" fill="#f0ffe8" opacity="0.92"/>' +
        '  <path d="M 292 120 C 302 130 318 138 330 138 C 326 144 306 144 294 132 Z" fill="#2d9937"/>' +
        '  <path d="M 290 108 C 298 100 312 98 320 104 C 328 110 338 116 340 124 C 342 132 334 138 324 137 C 310 136 296 128 290 118 Z" fill="url(#aBil)" stroke="#1e7127" stroke-width="1.2"/>' +
        '  <path d="M 304 106 C 316 110 328 116 336 124" fill="none" stroke="#c8ffaa" stroke-width="1.5" stroke-linecap="round" opacity="0.72"/>' +
        '  <path d="M 290 118 C 300 128 314 135 326 137" fill="none" stroke="#1b6723" stroke-width="1.2" stroke-linecap="round"/>' +
        '  <ellipse cx="308" cy="114" rx="2.8" ry="1.4" fill="#1b6723" transform="rotate(30 308 114)"/>' +
        '  <ellipse cx="313" cy="87" rx="4.6" ry="7.8" fill="#071209" transform="rotate(10 313 87)"/>' +
        '  <ellipse cx="314" cy="83.6" rx="1.4" ry="2.0" fill="#d9ffe0" opacity="0.92"/>' +
        '  <ellipse cx="268" cy="90" rx="9.2" ry="11.2" fill="#071209" transform="rotate(-12 268 90)"/>' +
        '  <ellipse cx="271.2" cy="85.2" rx="2.8" ry="3.2" fill="#e8ffeb" opacity="0.95"/>' +
        '  <ellipse cx="265.2" cy="94.5" rx="1.3" ry="1.3" fill="#9dffa8" opacity="0.65"/>' +
        '</g>' +
        '<path d="M 128 206 C 154 220 262 220 288 206" fill="none" stroke="#9dffc4" stroke-width="2.4" stroke-linecap="round" opacity="0.65"/>' +
        '<path d="M 88 212 C 110 244 158 258 208 258 C 258 258 306 244 328 212 C 304 228 258 235 208 235 C 158 235 112 228 88 212 Z" fill="url(#hull)" stroke="#cdddf0" stroke-width="1.8"/>' +
        '<path d="M 88 212 C 112 228 158 235 208 235 C 258 235 304 228 328 212 C 316 204 294 198 272 195 C 282 206 250 218 208 218 C 166 218 134 206 144 195 C 122 198 100 204 88 212 Z" fill="url(#lip)" stroke="#b8cae0" stroke-width="1.4"/>' +
        '<ellipse cx="208" cy="252" rx="44" ry="8" fill="#67ff9c" opacity="0.82"/>' +
        '<ellipse cx="208" cy="252" rx="28" ry="4.5" fill="#e8fff0" opacity="0.92"/>' +
        '</svg>'
    );
}

function ufoBeamSvg() {
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="66 -26 286 380">' +
        '<defs><linearGradient id="bm" x1="0%" y1="0%" x2="0%" y2="100%">' +
        '  <stop offset="0%" stop-color="#7effb2" stop-opacity="0.34"/>' +
        '  <stop offset="55%" stop-color="#5ee8ff" stop-opacity="0.10"/>' +
        '  <stop offset="100%" stop-color="#5ee8ff" stop-opacity="0"/>' +
        '</linearGradient></defs>' +
        '<path d="M 152 246 L 266 246 L 298 334 L 120 334 Z" fill="url(#bm)"/>' +
        '</svg>'
    );
}
