.pragma library
// The model of a placed desktop widget (services/Widgets.qml, widgets/WidgetHost.qml): no QML, no I/O, tested by
// tests/qml/widgets.qml. An instance (Settings.widgets[] / Widgets.temps[]):
//   { uid, type, screen, workspace, x, y, w, h, shape, style, radius, opacity, options, z, locked, temp? }
//   w, h      real size in px (free, kept between the type's min / max)
//   shape     "rect" (rounded rectangle, radius adjustable) | "square" (1:1) | "circle" (1:1) | "pill" (round ends);
//             only the shapes the type declares
//   style     "glass" (theme opacity: the look widgets always had) | "card" (solid) | "outline" | "none"
//   radius    px for rect / square, null = the theme's
//   opacity   0..1 for the background, null = the theme's (Config.widgetOpacity)
//   options   the type's options ({ id: value }), missing ones take the type's defaults
//   z         stacking order (higher = in front); locked: not moved / resized by the editor
// Before 12/2026 an instance had `size` 0..2 (small / medium / large: 0.8 / 1 / 1.3 of the type's size) instead of
// w / h: normalize() turns it into the same w / h the old code drew, so nothing moves or changes look.

var shapes = ["rect", "square", "circle", "pill"]
var styles = ["glass", "card", "outline", "none"]
var legacyScales = [0.8, 1, 1.3]
var grid = 8

function snap(v) { return Math.round(v / grid) * grid }
function clamp(v, a, b) { return Math.max(a, Math.min(b, v)) }
function num(v) { return typeof v === "number" && isFinite(v) }

// the size the old small / medium / large presets gave (still the presets of Settings > Widgets)
function presetSize(t, size) {
    var k = legacyScales[size === 0 || size === 2 ? size : 1]
    return { w: snap(t.w * k), h: snap(t.h * k) }
}

function shapeFor(t, shape) {
    var list = (t.shapes && t.shapes.length) ? t.shapes : ["rect"]
    return list.indexOf(shape) >= 0 ? shape : list[0]
}

// a size kept within the type's limits and the shape's proportions (circle / square: 1:1; pill: at least 1.5:1)
function fit(t, shape, w, h) {
    var mn = t.min || { w: t.w, h: t.h }, mx = t.max || { w: t.w, h: t.h }
    w = num(w) ? w : t.w
    h = num(h) ? h : t.h
    if (shape === "circle" || shape === "square") {
        var side = clamp(Math.max(w, h), Math.max(mn.w, mn.h), Math.min(mx.w, mx.h))
        side = Math.round(side)
        return { w: side, h: side }
    }
    w = clamp(w, mn.w, mx.w)
    h = clamp(h, mn.h, mx.h)
    if (shape === "pill" && w < h * 1.5) {
        if (h * 1.5 <= mx.w) w = h * 1.5
        else h = w / 1.5
    }
    return { w: Math.round(w), h: Math.round(h) }
}

// resizing with the proportion kept (Shift in the editor, or the type's ratio): the width decides
function keepRatio(w, h, ratio) { return ratio > 0 ? { w: w, h: Math.round(w / ratio) } : { w: w, h: h } }

// a whole instance: every field present and valid; unknown fields are kept; the legacy `size` becomes w / h
function normalize(e, t) {
    var o = {}
    var keys = Object.keys(e)
    for (var i0 = 0; i0 < keys.length; i0++) if (keys[i0] !== "size") o[keys[i0]] = e[keys[i0]]
    var shape = shapeFor(t, e.shape)
    var sz = num(e.w) && num(e.h) ? { w: e.w, h: e.h } : presetSize(t, e.size)
    var d = fit(t, shape, sz.w, sz.h)
    o.w = d.w
    o.h = d.h
    o.x = num(e.x) ? Math.max(0, Math.round(e.x)) : 0
    o.y = num(e.y) ? Math.max(0, Math.round(e.y)) : 0
    o.shape = shape
    o.style = styles.indexOf(e.style) >= 0 ? e.style : "glass"
    o.radius = num(e.radius) && e.radius >= 0 ? Math.round(e.radius) : null
    o.opacity = num(e.opacity) ? clamp(e.opacity, 0, 1) : null
    var opts = {}
    var decl = t.options || []
    for (var i = 0; i < decl.length; i++) opts[decl[i].id] = decl[i].def
    var given = e.options && typeof e.options === "object" ? e.options : {}
    var gk = Object.keys(given)
    for (var j = 0; j < gk.length; j++) opts[gk[j]] = given[gk[j]]
    o.options = opts
    o.z = num(e.z) ? Math.round(e.z) : 0
    o.locked = e.locked === true
    return o
}

// the saved list, migrated: { list, changed } (entries of unknown types are kept as they are)
function migrate(list, typeOf) {
    var out = [], changed = false
    // Settings.widgets is a QML sequence, not an Array: anything with a length
    var src = list && typeof list.length === "number" ? list : []
    for (var i = 0; i < src.length; i++) {
        var e = src[i]
        var t = e ? typeOf(e.type) : null
        if (!t) { out.push(e); continue }
        var n = normalize(e, t)
        if (JSON.stringify(n) !== JSON.stringify(e)) changed = true
        out.push(n)
    }
    return { list: out, changed: changed }
}

// the factor the widget's content is drawn at (`k`): its size against the type's. When width and height disagree
// only by the grid rounding, the width wins (the old presets drew at exactly 0.8 / 1 / 1.3)
function scale(t, w, h) {
    var kw = w / t.w, kh = h / t.h
    return Math.abs(kw - kh) <= grid / t.h ? kw : Math.min(kw, kh)
}

// layout by breakpoint, from the content's factor: "compact" below the small preset (0.8), "expanded" above 1.4,
// "normal" between (the old presets, 0.8 / 1 / 1.3, are all "normal")
function layout(t, w, h) {
    var k = scale(t, w, h)
    return k < 0.79 ? "compact" : k > 1.4 ? "expanded" : "normal"
}

// corner radius of the card: circle and pill from the size, rect / square from the instance or the theme
function radius(e, themeRadius) {
    if (e.shape === "circle") return Math.min(e.w, e.h) / 2
    if (e.shape === "pill") return e.h / 2
    var r = num(e.radius) ? e.radius : themeRadius
    return clamp(r, 0, Math.min(e.w, e.h) / 2)
}

// room kept free inside the card: the content never sits under a round end
function padding(e, k) {
    var p = Math.round(12 * k)
    if (e.shape === "pill") return { x: Math.max(p, Math.round(e.h * 0.32)), y: p }
    if (e.shape === "circle") { var c = Math.round(e.w * 0.15); return { x: c, y: c } }
    return { x: p, y: p }
}

// stacking: a new widget goes in front of the others
function nextZ(list) {
    var z = 0
    for (var i = 0; i < (list || []).length; i++) if (list[i] && num(list[i].z)) z = Math.max(z, list[i].z)
    return z + 1
}
