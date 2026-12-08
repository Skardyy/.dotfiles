// Cursor Glide: a Ghostty cursor shader that copies Neovide's cursor animation.
// The cursor is drawn as one quad. Each of its four corners chases its destination on
// a critically damped spring, and Ghostty's own cursor is hidden while the quad moves.
//
// Each corner has a spring length, which is roughly how many seconds it takes to
// settle. Corners at the back of the move get ANIMATION_LENGTH and corners at the front
// get less, so the quad stretches toward its destination and then catches up. A move of
// up to two cells along one row (typing) is rigid: every corner uses SHORT_ANIMATION_LENGTH.
//
// Limits:
//   A shader keeps nothing between frames. A move that starts while another one is
//   still gliding restarts from the previous destination instead of continuing.
//   Cursor opacity must stay at 1.
//   While a block cursor glides, the letter under its destination is redrawn in the
//   foreground color.
//
// The quad distance function is after Inigo Quilez's 2D distance functions.
// Needs Ghostty 1.4 or later.

// Ghostty's y axis points down on macOS (Metal) and up on Linux (OpenGL). A shader
// cannot detect which one it is running on, so home.nix rewrites this line per OS.
const bool Y_UP = false;

// Neovide's default settings.
const float ANIMATION_LENGTH = 0.150;          // seconds for the back corners to settle
const float SHORT_ANIMATION_LENGTH = 0.04;     // seconds for every corner on a typing move
const float TRAIL_SIZE = 1.0;                  // 0 keeps the corners together, 1 snaps the front ones
const float BAR_CELL_PERCENTAGE = 0.25;        // bar width as a share of the cell width
const float UNDERLINE_CELL_PERCENTAGE = 0.20;  // underline height as a share of the cell height

// How Neovide picks each corner's spring length on a longer move.
// true copies Neovide 0.15 to 0.16.x. It ranks the corners from back to front and gives
// them the full length, half of it, then the short length twice. Corners that tie on a
// straight move are ordered by index, which tilts the trail: `\` going right, `/` going left.
// false copies Neovide 0.17 and newer. It blends each corner's length smoothly by how far
// the corner faces the direction of travel, so a straight move does not tilt.
const bool RANK_TRAIL = true;

const float SETTLE_PX = 0.05;          // the real cursor takes over once every corner is this close
const float FRAME_TIME = 1.0 / 120.0;  // a corner whose spring is shorter than this snaps at once
const float CELL_ASPECT = 0.5;         // assumed cell width over height when a bar's cell width is unknown
const float YS = Y_UP ? -1.0 : 1.0;    // +1 when y grows downward, -1 when it grows upward

// A cursor rectangle is (x, y, width, height). The y value is the edge with the larger
// y, so the center is half a width to the right and half a height down the y axis.
// This holds for both y directions.
vec2 rectCenter(vec4 r) {
    return vec2(r.x + 0.5 * r.z, r.y - 0.5 * r.w);
}

// Size in pixels of one terminal cell, worked out from the cursor rectangle.
// A block fills its cell. A bar is as tall as the cell but its width is not reported.
// A typing move is exactly one cell sideways, so that move measures it. Otherwise the
// width is guessed from CELL_ASPECT. An underline is as wide as the cell.
vec2 cellSizeOf(vec4 r, vec2 move) {
    float width = r.z;
    if (iCurrentCursorStyle == CURSORSTYLE_BAR) {
        width = r.w * CELL_ASPECT;
        float sideways = abs(move.x);
        if (abs(move.y) < 0.5 && sideways > 0.3 * r.w && sideways < 0.9 * r.w) width = sideways;
    }
    float height = iCurrentCursorStyle == CURSORSTYLE_UNDERLINE ? r.z / CELL_ASPECT : r.w;
    return vec2(width, height);
}

// The corner of the cursor's cell that has the smallest x and the smallest y.
vec2 cellOrigin(vec2 center, vec2 halfSize, vec2 cell) {
    float y = Y_UP ? center.y - halfSize.y : center.y + halfSize.y - cell.y;
    return vec2(center.x - halfSize.x, y);
}

// Folds one edge a to b of a quad into the running squared distance d and the inside
// or outside sign s. Used four times by sdQuad.
float quadEdge(vec2 p, vec2 a, vec2 b, inout float s, float d) {
    vec2 edge = b - a;
    vec2 toP = p - a;
    vec2 nearest = a + edge * clamp(dot(toP, edge) / max(dot(edge, edge), 1e-6), 0.0, 1.0);
    d = min(d, dot(p - nearest, p - nearest));

    // The sign flips when the point is on the inner side of this edge in all three
    // tests below, or on the outer side in all three.
    float c0 = step(0.0, p.y - a.y);
    float c1 = 1.0 - step(0.0, p.y - b.y);
    float c2 = 1.0 - step(0.0, edge.x * toP.y - edge.y * toP.x);
    float allHit = c0 * c1 * c2;
    float noneHit = (1.0 - c0) * (1.0 - c1) * (1.0 - c2);
    s *= mix(1.0, -1.0, step(0.5, allHit + noneHit));
    return d;
}

// Signed distance from p to the quad v1 v2 v3 v4: negative inside, positive outside.
float sdQuad(vec2 p, vec2 v1, vec2 v2, vec2 v3, vec2 v4) {
    float s = 1.0;
    float d = dot(p - v1, p - v1);
    d = quadEdge(p, v1, v2, s, d);
    d = quadEdge(p, v2, v3, s, d);
    d = quadEdge(p, v3, v4, s, d);
    d = quadEdge(p, v4, v1, s, d);
    return s * sqrt(d);
}

// Fraction of its journey a corner still has to go, t seconds after it starts from rest.
// For a critically damped spring with w = 4 / len this is (1 + w t) * exp(-w t).
// It is 1 at t = 0 and falls smoothly toward 0.
float springLeft(float t, float len) {
    if (len <= FRAME_TIME) return 0.0;
    float wt = 4.0 * t / len;
    return (1.0 + wt) * exp(-wt);
}

// The color Ghostty draws the letter under a block cursor in. iCursorText is only set
// when the cursor text setting is a color, otherwise the letter takes the background color.
vec3 cursorTextColor() {
    return dot(iCursorText, iCursorText) > 1e-6 ? iCursorText : iBackgroundColor;
}

// How much of a pixel inside the real block cursor is letter rather than cursor.
// The pixel's color lies between the cursor color (0) and the letter color (1), so its
// position along that line is the answer.
float letterCoverage(vec3 pixel, vec3 letterColor) {
    vec3 span = letterColor - iCurrentCursorColor.rgb;
    float spanSq = dot(span, span);
    if (spanSq < 1e-4) return 0.0; // the two colors are the same, so there is nothing to tell apart
    return clamp(dot(pixel - iCurrentCursorColor.rgb, span) / spanSq, 0.0, 1.0);
}

// Background color of the cell that starts at origin, read from two pixels along its top
// edge because letters rarely reach there. The w component says how far to trust the
// color: 1 when both pixels agree, falling to 0 when they differ.
vec4 backgroundOfCell(vec2 origin, vec2 cell) {
    float row = Y_UP ? cell.y - 1.0 : 1.0; // pixel row just inside the cell's top edge
    vec3 first = texture(iChannel0, (origin + vec2(1.0, row)) / iResolution.xy).rgb;
    vec3 second = texture(iChannel0, (origin + vec2(cell.x - 1.0, row)) / iResolution.xy).rgb;
    return vec4(first, 1.0 - smoothstep(0.02, 0.08, distance(first, second)));
}

// Background that belongs behind the cursor's own cell, which the cursor itself covers.
// It is taken from the cell on the right if that color is reliable, else from the cell
// on the left, else it is the terminal background.
vec3 backgroundBehindCursor(vec2 cellStart, vec2 cell) {
    vec4 right = backgroundOfCell(cellStart + vec2(cell.x, 0.0), cell);
    if (right.w > 0.5) return right.rgb;
    vec4 left = backgroundOfCell(cellStart - vec2(cell.x, 0.0), cell);
    return left.w > 0.5 ? left.rgb : iBackgroundColor;
}

// Position of corner i in a ranking of the four corners by f, lowest first.
// Equal values are ordered by corner index.
float cornerRank(vec4 f, int i) {
    float rank = 0.0;
    for (int j = 0; j < 4; j++) {
        if (f[j] < f[i] - 1e-4 || (abs(f[j] - f[i]) <= 1e-4 && j < i)) rank += 1.0;
    }
    return rank;
}

// Spring length for a corner with the given rank: rank 0 is the back corner and gets
// the full length, rank 1 gets half way to the front length, ranks 2 and 3 get the front length.
float rankLength(float rank) {
    float front = ANIMATION_LENGTH * (1.0 - clamp(TRAIL_SIZE, 0.0, 1.0));
    return rank >= 2.0 ? front : (rank >= 1.0 ? 0.5 * (front + ANIMATION_LENGTH) : ANIMATION_LENGTH);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    // Leave the frame alone when the cursor is hidden or the window is unfocused
    // (Ghostty then draws a hollow block), or when the style is not one we animate.
    if (iCursorVisible == 0 || iFocus == 0) return;
    if (iCurrentCursorStyle == CURSORSTYLE_BLOCK_HOLLOW || iCurrentCursorStyle == CURSORSTYLE_LOCK) return;

    // Regaining focus swaps the hollow block for the real cursor. That is not a move.
    if (abs(iTimeCursorChange - iTimeFocus) < 0.05) return;

    // Ghostty starts with an all zero previous cursor, which is not a real position.
    if (iPreviousCursor.z < 1.0 || iPreviousCursor.w < 1.0) return;

    // Seconds since the cursor moved. Ghostty stamps the move with the same frame's
    // time, so the first frame would sit at 0 and show no motion. Adding one frame
    // makes the first drawn frame already one step into the animation.
    float t = iTime - iTimeCursorChange + clamp(iTimeDelta, 1.0 / 240.0, 1.0 / 30.0);

    vec2 cc = rectCenter(iCurrentCursor);   // where the cursor is going
    vec2 pc = rectCenter(iPreviousCursor);  // where it came from
    vec2 d = cc - pc;
    if (t > 1.0 || length(d) < 0.5) return; // at rest, so Ghostty's own cursor is shown

    vec2 ch = iCurrentCursor.zw * 0.5;   // half size of the destination rectangle
    vec2 ph = iPreviousCursor.zw * 0.5;  // half size of the starting rectangle
    vec2 cell = cellSizeOf(iCurrentCursor, d);
    vec2 cellStart = cellOrigin(cc, ch, cell);

    bool isBar = iCurrentCursorStyle == CURSORSTYLE_BAR;
    bool isUnderline = iCurrentCursorStyle == CURSORSTYLE_UNDERLINE;
    bool isBlock = iCurrentCursorStyle == CURSORSTYLE_BLOCK;

    // The four corners in Neovide's order: top left, top right, bottom right, bottom left.
    // o holds the direction of each corner from the rectangle's center.
    vec2 o1 = vec2(-1.0, -YS), o2 = vec2(1.0, -YS);
    vec2 o3 = vec2(1.0, YS), o4 = vec2(-1.0, YS);
    vec2 n1 = cc + o1 * ch, n2 = cc + o2 * ch, n3 = cc + o3 * ch, n4 = cc + o4 * ch; // destinations
    vec2 p1 = pc + o1 * ph, p2 = pc + o2 * ph, p3 = pc + o3 * ph, p4 = pc + o4 * ph; // starting points

    // Pixels outside the box around every start and destination are never touched.
    vec2 boxLo = min(min(min(n1, n2), min(n3, n4)), min(min(p1, p2), min(p3, p4))) - 2.0;
    vec2 boxHi = max(max(max(n1, n2), max(n3, n4)), max(max(p1, p2), max(p3, p4))) + 2.0;
    if (any(lessThan(fragCoord, boxLo)) || any(greaterThan(fragCoord, boxHi))) return;

    // A move of up to two cells along one row is rigid and fast. A bar's cell width may
    // be a guess, so its limit sits between two and three cells to tolerate the error.
    bool shortMove = abs(d.x) <= (isBar ? 2.5 : 2.001) * cell.x && abs(d.y) < 0.5;

    // Where each corner sits inside its cell, as a fraction of the cell with y growing
    // downward. A block fills the cell. Neovide squeezes a bar's corners toward the left
    // edge and an underline's toward the bottom edge.
    float shareX = isBar ? BAR_CELL_PERCENTAGE : 1.0;
    float shareY = isUnderline ? UNDERLINE_CELL_PERCENTAGE : 1.0;
    float xLeft = -0.5, xRight = shareX - 0.5;
    float yTop = 0.5 - shareY, yBottom = 0.5;
    vec2 r1 = vec2(xLeft, yTop), r2 = vec2(xRight, yTop);
    vec2 r3 = vec2(xRight, yBottom), r4 = vec2(xLeft, yBottom);

    // How much each corner points along the direction of travel (1 is straight ahead,
    // -1 is straight behind).
    vec2 travel = normalize(vec2(d.x, d.y * YS));
    vec4 face = vec4(dot(normalize(r1), travel), dot(normalize(r2), travel),
                     dot(normalize(r3), travel), dot(normalize(r4), travel));

    // The same value rescaled so the back corner is 0 and the front corner is 1.
    float faceLo = min(min(face.x, face.y), min(face.z, face.w));
    float faceHi = max(max(face.x, face.y), max(face.z, face.w));
    vec4 align = (faceHi - faceLo) > 1e-4 ? (face - faceLo) / (faceHi - faceLo) : vec4(1.0);

    // Spring length of each corner.
    float trail = clamp(TRAIL_SIZE, 0.0, 1.0);
    vec4 rankLens = vec4(rankLength(cornerRank(face, 0)), rankLength(cornerRank(face, 1)),
                         rankLength(cornerRank(face, 2)), rankLength(cornerRank(face, 3)));
    vec4 blendLens = ANIMATION_LENGTH * (1.0 - trail * align);
    vec4 len = shortMove ? vec4(min(ANIMATION_LENGTH, SHORT_ANIMATION_LENGTH))
                         : (RANK_TRAIL ? rankLens : blendLens);

    // Share of the journey each corner still has to go.
    vec4 left = vec4(springLeft(t, len.x), springLeft(t, len.y),
                     springLeft(t, len.z), springLeft(t, len.w));

    // Stop once every corner is almost home. Ghostty's real cursor is then identical.
    float away = max(max(left.x * distance(p1, n1), left.y * distance(p2, n2)),
                     max(left.z * distance(p3, n3), left.w * distance(p4, n4)));
    if (away < SETTLE_PX) return;

    // Current corner positions: the destination plus the part of the journey that is left,
    // rounded to whole pixels around the destination's fractional offset.
    vec2 fr = fract(cc - ch);
    vec2 v1 = floor(mix(n1, p1, left.x) - fr + 0.5) + fr;
    vec2 v2 = floor(mix(n2, p2, left.y) - fr + 0.5) + fr;
    vec2 v3 = floor(mix(n3, p3, left.z) - fr + 0.5) + fr;
    vec2 v4 = floor(mix(n4, p4, left.w) - fr + 0.5) + fr;

    // Ghostty blinks its cursor by not drawing it, and the cursor uniforms stay the same
    // meanwhile. Probe one pixel just inside the cursor's corner (the center, for a thin
    // bar): it has the cursor's color only while the real cursor is drawn.
    vec2 probe = cc - ch + min(vec2(1.5), ch);
    bool realDrawn = distance(texture(iChannel0, probe / iResolution.xy).rgb,
                              iCurrentCursorColor.rgb) < 0.15;

    bool onReal = all(lessThanEqual(abs(fragCoord - cc), ch)); // this pixel is inside the real cursor
    vec3 text = cursorTextColor();

    // Hide the real cursor by repainting its rectangle as the row's background.
    // A block cursor also hides a letter, so that letter is put back in the foreground color.
    float ink = 0.0;
    if (onReal && realDrawn) {
        ink = isBlock ? letterCoverage(fragColor.rgb, text) : 0.0;
        fragColor.rgb = mix(backgroundBehindCursor(cellStart, cell), iForegroundColor, ink);
    }

    // Draw the moving quad on top with a one pixel antialiased edge. It is opaque, like
    // Neovide's, and covers any text it passes over. Where it overlaps the destination's
    // letter, that letter shows through in the cursor's text color.
    float cover = clamp(0.5 - sdQuad(fragCoord, v1, v2, v3, v4), 0.0, 1.0);
    if (cover > 0.0) {
        vec3 color = mix(iCurrentCursorColor.rgb, text, ink);
        fragColor.rgb = mix(fragColor.rgb, color, cover);
    }
}
