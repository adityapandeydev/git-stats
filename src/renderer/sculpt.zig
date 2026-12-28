//! The "2d" and "3d" card styles: every card is an object whose shape is the data.
//!
//! Layout contract, relied on by the README builder (profileConfig.js):
//!  - A cell is 480 x 300 with an 8 unit transparent gutter on all sides, so the
//!    file is 496 x 316. Gaps live inside the image and scale with it.
//!  - A tall card is exactly two cells (496 x 632) and a wide card is one cell
//!    high and two cells across (992 x 316). Any mix therefore lines up.
//!  - Nothing is drawn outside the frame.
//! Ids and animation names carry a per-card prefix so several cards can be
//! combined into one SVG without clashes.
const std = @import("std");
const models = @import("../github/models.zig");
const themes = @import("themes.zig");
const card = @import("card.zig");
const formatOffset = @import("rhythm.zig").formatOffset;
const Writer = std.Io.Writer;
const P = [2]f64;

pub const Style = enum {
    flat,
    solid,
    /// "2d" or "3d"; null means the classic cards.
    pub fn parse(name: []const u8) ?Style {
        if (std.ascii.eqlIgnoreCase(name, "2d")) return .flat;
        if (std.ascii.eqlIgnoreCase(name, "3d")) return .solid;
        return null;
    }
};
pub const Size = enum {
    standard,
    tall,
    wide,
    pub fn parse(name: []const u8) Size {
        return std.meta.stringToEnum(Size, name) orelse .standard;
    }
};
pub const Options = struct {
    theme: themes.Theme,
    style: Style = .solid,
    size: Size = .standard,
    border_radius: f64 = 14,
    hide_border: bool = false,
    animate: bool = true,
};

pub const gutter: f64 = 8;
pub const cell_w: f64 = 480;
pub const cell_h: f64 = 300;
/// Thickness of the 3D card base. It is part of the 300 unit cell height.
const base_h: f64 = 6;

// ---- Colour -----------------------------------------------------------------
const Rgb = struct {
    r: u8,
    g: u8,
    b: u8,
    pub fn format(self: Rgb, w: *Writer) Writer.Error!void {
        try w.print("#{x:0>2}{x:0>2}{x:0>2}", .{ self.r, self.g, self.b });
    }
};
fn rgb(comptime v: u24) Rgb {
    return .{ .r = v >> 16, .g = (v >> 8) & 255, .b = v & 255 };
}
const white = rgb(0xffffff);
const ink = rgb(0x11131c);

/// #rgb or #rrggbb; anything else (such as a CSS name) uses the fallback.
fn hex(s: []const u8, fallback: Rgb) Rgb {
    if (s.len == 0 or s[0] != '#') return fallback;
    const v = std.fmt.parseInt(u24, s[1..], 16) catch return fallback;
    if (s.len == 7) return .{ .r = @intCast(v >> 16), .g = @intCast((v >> 8) & 255), .b = @intCast(v & 255) };
    if (s.len == 4) return .{ .r = @intCast((v >> 8) * 17), .g = @intCast(((v >> 4) & 15) * 17), .b = @intCast((v & 15) * 17) };
    return fallback;
}
fn mix(a: Rgb, b: Rgb, t: f64) Rgb {
    const ch = struct {
        fn f(x: u8, y: u8, k: f64) u8 {
            const xf: f64 = @floatFromInt(x);
            const yf: f64 = @floatFromInt(y);
            return @intFromFloat(@round(std.math.clamp(xf + (yf - xf) * k, 0, 255)));
        }
    }.f;
    return .{ .r = ch(a.r, b.r, t), .g = ch(a.g, b.g, t), .b = ch(a.b, b.b, t) };
}
fn up(c: Rgb, t: f64) Rgb {
    return mix(c, white, t);
}
fn dn(c: Rgb, t: f64) Rgb {
    return mix(c, rgb(0x080914), t);
}
fn luminance(c: Rgb) f64 {
    const f = struct {
        fn f(v: u8) f64 {
            const x = @as(f64, @floatFromInt(v)) / 255;
            return if (x <= 0.03928) x / 12.92 else std.math.pow(f64, (x + 0.055) / 1.055, 2.4);
        }
    }.f;
    return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}
fn contrast(a: Rgb, b: Rgb) f64 {
    const x = luminance(a);
    const y = luminance(b);
    return (@max(x, y) + 0.05) / (@min(x, y) + 0.05);
}
/// Move a colour toward `to` until it reaches the wanted contrast on `bg`.
fn lift(c: Rgb, to: Rgb, bg: Rgb, min: f64) Rgb {
    var k: f64 = 0;
    while (k < 1 and contrast(mix(c, to, k), bg) < min) k += 0.05;
    return mix(c, to, @min(k, 1));
}

const Pal = struct {
    bg: Rgb,
    edge: Rgb,
    frame: Rgb,
    line: Rgb,
    text: Rgb,
    muted: Rgb,
    well: Rgb,
    /// Categorical order checked for colour-blind separation between neighbours.
    hues: [5]Rgb,
    day: Rgb,
    night: Rgb,
    light: bool,

    fn from(t: themes.Theme) Pal {
        const bg = hex(t.bg_color, rgb(0x1a1b27));
        const light = luminance(bg) > 0.35;
        const far = if (light) ink else white;
        const text = lift(hex(t.text_color, far), far, bg, 8);
        const main = lift(hex(t.title_color, rgb(0x70a5fd)), far, bg, 3.2);
        // Pink-led themes would clash with the orange and magenta slots.
        const pink = main.r > 200 and main.g < 110 and main.b > 80;
        return .{
            .bg = bg,
            .edge = if (light) dn(bg, 0.2) else mix(bg, text, 0.15),
            .frame = hex(t.border_color, mix(bg, text, 0.12)),
            .line = mix(bg, text, 0.16),
            .text = text,
            .muted = lift(hex(t.muted_color, text), text, bg, 5),
            .well = mix(bg, text, if (light) 0.09 else 0.1),
            .hues = if (pink)
                .{ main, rgb(0xd28e05), rgb(0x8a5cf0), rgb(0x12a9bd), rgb(0xe8622a) }
            else if (light)
                .{ main, rgb(0xf0692a), rgb(0x00a383), rgb(0xe09a00), rgb(0xe0588f) }
            else
                .{ main, rgb(0xe3722f), rgb(0x1fb091), rgb(0xd28e05), rgb(0xe8608f) },
            .day = if (light) rgb(0xf0952a) else rgb(0xf0a24e),
            .night = if (light) rgb(0x5b4bc9) else rgb(0x7466dc),
            .light = light,
        };
    }
    /// Official language colours such as Lua's navy vanish on dark cards.
    fn visible(self: Pal, c: Rgb) Rgb {
        return lift(c, if (self.light) rgb(0x20242c) else rgb(0xa9b8ff), self.bg, 2.2);
    }
};

// ---- Geometry ---------------------------------------------------------------
/// Axonometric camera: x runs right, y toward the viewer, z up.
const Cam = struct {
    c: f64,
    s: f64,
    e: f64,
    f: f64,
    k: f64,
    ox: f64,
    oy: f64,
    sx: f64 = 1,
    sy: f64 = 1,
    sz: f64 = 1,
    fn init(turn: f64, tilt: f64, k: f64, ox: f64, oy: f64) Cam {
        const a = turn * std.math.pi / 180.0;
        const b = tilt * std.math.pi / 180.0;
        return .{ .c = @cos(a), .s = @sin(a), .e = @sin(b), .f = @cos(b), .k = k, .ox = ox, .oy = oy };
    }
    fn at(self: Cam, x0: f64, y0: f64, z0: f64) P {
        const x = x0 * self.sx;
        const y = y0 * self.sy;
        const z = z0 * self.sz;
        return .{ (x * self.c - y * self.s) * self.k + self.ox, ((x * self.s + y * self.c) * self.e - z * self.f) * self.k + self.oy };
    }
};
const Faces = struct {
    left: Rgb,
    front: Rgb,
    top: Rgb,
    fn of(c: Rgb) Faces {
        return .{ .left = up(c, 0.1), .front = dn(c, 0.32), .top = up(c, 0.36) };
    }
};
fn num(v: anytype) f64 {
    return @floatFromInt(v);
}
/// 12,345 below 100k, then 123.4k, 1.2M and so on.
fn count(buf: []u8, n: u64) ![]const u8 {
    if (n < 1000) return std.fmt.bufPrint(buf, "{d}", .{n});
    if (n < 100_000) return std.fmt.bufPrint(buf, "{d},{d:0>3}", .{ n / 1000, n % 1000 });
    const f = num(n);
    if (n < 1_000_000) return std.fmt.bufPrint(buf, "{d:.1}k", .{f / 1e3});
    if (n < 1_000_000_000) return std.fmt.bufPrint(buf, "{d:.1}M", .{f / 1e6});
    if (n < 1_000_000_000_000) return std.fmt.bufPrint(buf, "{d:.1}B", .{f / 1e9});
    return std.fmt.bufPrint(buf, "{d:.1}T", .{f / 1e12});
}
fn plural(n: u64, comptime one: []const u8, comptime many: []const u8) []const u8 {
    return if (n == 1) one else many;
}

// ---- Block numerals: geometry, so they can be extruded ------------------------
const Contour = struct { p: []const P, hole: bool = false };
const Glyph = struct { w: f64, c: []const Contour };
fn box4(comptime a: f64, comptime b: f64, comptime c: f64, comptime d: f64) []const P {
    return &.{ .{ a, b }, .{ c, b }, .{ c, d }, .{ a, d } };
}
const upper_hole = Contour{ .p = box4(1.3, 1.3, 2.7, 2.35), .hole = true };
const lower_hole = Contour{ .p = box4(1.3, 3.65, 2.7, 4.7), .hole = true };
fn glyph(ch: u8) Glyph {
    return switch (ch) {
        '0' => .{ .w = 4, .c = &.{ .{ .p = &.{ .{ 0.7, 0 }, .{ 3.3, 0 }, .{ 4, 0.7 }, .{ 4, 5.3 }, .{ 3.3, 6 }, .{ 0.7, 6 }, .{ 0, 5.3 }, .{ 0, 0.7 } } }, .{ .p = comptime box4(1.3, 1.3, 2.7, 4.7), .hole = true } } },
        '1' => .{ .w = 2.6, .c = &.{.{ .p = &.{ .{ 1.3, 0 }, .{ 2.6, 0 }, .{ 2.6, 6 }, .{ 1.3, 6 }, .{ 1.3, 1.9 }, .{ 0.2, 1.9 }, .{ 0.2, 1.1 } } }} },
        '2' => .{ .w = 4, .c = &.{.{ .p = &.{ .{ 0.7, 0 }, .{ 3.3, 0 }, .{ 4, 0.7 }, .{ 4, 2.95 }, .{ 3.3, 3.65 }, .{ 1.3, 3.65 }, .{ 1.3, 4.7 }, .{ 4, 4.7 }, .{ 4, 6 }, .{ 0, 6 }, .{ 0, 3.05 }, .{ 0.7, 2.35 }, .{ 2.7, 2.35 }, .{ 2.7, 1.3 }, .{ 1.3, 1.3 }, .{ 1.3, 1.9 }, .{ 0, 1.9 }, .{ 0, 0.7 } } }} },
        '3' => .{ .w = 4, .c = &.{.{ .p = &.{ .{ 0.7, 0 }, .{ 3.3, 0 }, .{ 4, 0.7 }, .{ 4, 2.6 }, .{ 3.6, 3 }, .{ 4, 3.4 }, .{ 4, 5.3 }, .{ 3.3, 6 }, .{ 0.7, 6 }, .{ 0, 5.3 }, .{ 0, 4.1 }, .{ 1.3, 4.1 }, .{ 1.3, 4.7 }, .{ 2.7, 4.7 }, .{ 2.7, 3.65 }, .{ 1.2, 3.65 }, .{ 1.2, 2.35 }, .{ 2.7, 2.35 }, .{ 2.7, 1.3 }, .{ 1.3, 1.3 }, .{ 1.3, 1.9 }, .{ 0, 1.9 }, .{ 0, 0.7 } } }} },
        '4' => .{ .w = 4, .c = &.{.{ .p = &.{ .{ 0, 0 }, .{ 1.3, 0 }, .{ 1.3, 2.6 }, .{ 2.7, 2.6 }, .{ 2.7, 0 }, .{ 4, 0 }, .{ 4, 6 }, .{ 2.7, 6 }, .{ 2.7, 3.9 }, .{ 0.7, 3.9 }, .{ 0, 3.2 } } }} },
        '5' => .{ .w = 4, .c = &.{.{ .p = &.{ .{ 0, 0 }, .{ 4, 0 }, .{ 4, 1.3 }, .{ 1.3, 1.3 }, .{ 1.3, 2.35 }, .{ 3.3, 2.35 }, .{ 4, 3.05 }, .{ 4, 5.3 }, .{ 3.3, 6 }, .{ 0.7, 6 }, .{ 0, 5.3 }, .{ 0, 4.1 }, .{ 1.3, 4.1 }, .{ 1.3, 4.7 }, .{ 2.7, 4.7 }, .{ 2.7, 3.65 }, .{ 0, 3.65 } } }} },
        '6' => .{ .w = 4, .c = &.{ .{ .p = &.{ .{ 0.7, 0 }, .{ 3.3, 0 }, .{ 4, 0.7 }, .{ 4, 1.9 }, .{ 2.7, 1.9 }, .{ 2.7, 1.3 }, .{ 1.3, 1.3 }, .{ 1.3, 2.35 }, .{ 3.3, 2.35 }, .{ 4, 3.05 }, .{ 4, 5.3 }, .{ 3.3, 6 }, .{ 0.7, 6 }, .{ 0, 5.3 }, .{ 0, 0.7 } } }, lower_hole } },
        '7' => .{ .w = 4, .c = &.{.{ .p = &.{ .{ 0, 0 }, .{ 4, 0 }, .{ 4, 1.6 }, .{ 2.5, 6 }, .{ 1.1, 6 }, .{ 2.6, 1.3 }, .{ 0, 1.3 } } }} },
        '8' => .{ .w = 4, .c = &.{ .{ .p = &.{ .{ 0.7, 0 }, .{ 3.3, 0 }, .{ 4, 0.7 }, .{ 4, 2.6 }, .{ 3.6, 3 }, .{ 4, 3.4 }, .{ 4, 5.3 }, .{ 3.3, 6 }, .{ 0.7, 6 }, .{ 0, 5.3 }, .{ 0, 3.4 }, .{ 0.4, 3 }, .{ 0, 2.6 }, .{ 0, 0.7 } } }, upper_hole, lower_hole } },
        '9' => .{ .w = 4, .c = &.{ .{ .p = &.{ .{ 3.3, 6 }, .{ 0.7, 6 }, .{ 0, 5.3 }, .{ 0, 4.1 }, .{ 1.3, 4.1 }, .{ 1.3, 4.7 }, .{ 2.7, 4.7 }, .{ 2.7, 3.65 }, .{ 0.7, 3.65 }, .{ 0, 2.95 }, .{ 0, 0.7 }, .{ 0.7, 0 }, .{ 3.3, 0 }, .{ 4, 0.7 }, .{ 4, 5.3 } } }, upper_hole } },
        'A' => .{ .w = 4, .c = &.{ .{ .p = &.{ .{ 0.7, 0 }, .{ 3.3, 0 }, .{ 4, 0.7 }, .{ 4, 6 }, .{ 2.7, 6 }, .{ 2.7, 4 }, .{ 1.3, 4 }, .{ 1.3, 6 }, .{ 0, 6 }, .{ 0, 0.7 } } }, .{ .p = comptime box4(1.3, 1.3, 2.7, 2.7), .hole = true } } },
        'B' => .{ .w = 4, .c = &.{ .{ .p = &.{ .{ 0, 0 }, .{ 3.3, 0 }, .{ 4, 0.7 }, .{ 4, 2.6 }, .{ 3.6, 3 }, .{ 4, 3.4 }, .{ 4, 5.3 }, .{ 3.3, 6 }, .{ 0, 6 } } }, upper_hole, lower_hole } },
        'C' => .{ .w = 4, .c = &.{.{ .p = &.{ .{ 0.7, 0 }, .{ 3.3, 0 }, .{ 4, 0.7 }, .{ 4, 1.9 }, .{ 2.7, 1.9 }, .{ 2.7, 1.3 }, .{ 1.3, 1.3 }, .{ 1.3, 4.7 }, .{ 2.7, 4.7 }, .{ 2.7, 4.1 }, .{ 4, 4.1 }, .{ 4, 5.3 }, .{ 3.3, 6 }, .{ 0.7, 6 }, .{ 0, 5.3 }, .{ 0, 0.7 } } }} },
        'S' => .{ .w = 4, .c = &.{.{ .p = &.{ .{ 0.7, 0 }, .{ 3.3, 0 }, .{ 4, 0.7 }, .{ 4, 1.9 }, .{ 2.7, 1.9 }, .{ 2.7, 1.3 }, .{ 1.3, 1.3 }, .{ 1.3, 2.35 }, .{ 3.3, 2.35 }, .{ 4, 3.05 }, .{ 4, 5.3 }, .{ 3.3, 6 }, .{ 0.7, 6 }, .{ 0, 5.3 }, .{ 0, 4.1 }, .{ 1.3, 4.1 }, .{ 1.3, 4.7 }, .{ 2.7, 4.7 }, .{ 2.7, 3.65 }, .{ 0.7, 3.65 }, .{ 0, 2.95 }, .{ 0, 0.7 } } }} },
        '+' => .{ .w = 3.2, .c = &.{.{ .p = &.{ .{ 1, 1.4 }, .{ 2.2, 1.4 }, .{ 2.2, 2.4 }, .{ 3.2, 2.4 }, .{ 3.2, 3.6 }, .{ 2.2, 3.6 }, .{ 2.2, 4.6 }, .{ 1, 4.6 }, .{ 1, 3.6 }, .{ 0, 3.6 }, .{ 0, 2.4 }, .{ 1, 2.4 } } }} },
        '%' => .{ .w = 4.6, .c = &.{ .{ .p = comptime box4(0, 0, 1.7, 2) }, .{ .p = comptime box4(0.6, 0.6, 1.1, 1.4), .hole = true }, .{ .p = &.{ .{ 3.1, 0 }, .{ 4.3, 0 }, .{ 1.5, 6 }, .{ 0.3, 6 } } }, .{ .p = comptime box4(2.9, 4, 4.6, 6) }, .{ .p = comptime box4(3.5, 4.6, 4, 5.4), .hole = true } } },
        else => .{ .w = 2, .c = &.{} },
    };
}
const spacing: f64 = 0.55;
/// Width of a block string in glyph units.
fn blockWidth(s: []const u8) f64 {
    var w: f64 = -spacing;
    for (s) |ch| w += glyph(ch).w + spacing;
    return w;
}

// ---- Canvas -----------------------------------------------------------------
const TextOpts = struct { w: u16 = 500, a: enum { start, middle, end } = .start, max: f64 = 1000 };

const Canvas = struct {
    w: *Writer,
    p: Pal,
    o: Options,
    id: []const u8,
    /// Usable frame size; the 3D base is excluded from the height.
    width: f64,
    height: f64,

    fn open(w: *Writer, o: Options, id: []const u8, title: []const u8, desc: []const u8, css: []const u8) !Canvas {
        const p = Pal.from(o.theme);
        const fw: f64 = if (o.size == .wide) 2 * cell_w + 2 * gutter else cell_w;
        const fh: f64 = if (o.size == .tall) 2 * cell_h + 2 * gutter else cell_h;
        const vw = fw + 2 * gutter;
        const vh = fh + 2 * gutter;
        const r = if (std.math.isFinite(o.border_radius)) std.math.clamp(o.border_radius, 0, 60) else 14;
        const face_h = if (o.style == .solid) fh - base_h else fh;
        try w.print("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 {d} {d}\" width=\"{d}\" height=\"{d}\" role=\"img\"><title>", .{ vw, vh, vw, vh });
        try card.escape(w, title);
        try w.writeAll("</title><desc>");
        try card.escape(w, desc);
        try w.writeAll("</desc>");
        if (o.animate and css.len > 0) try w.print("<style>{s}@media(prefers-reduced-motion:reduce){{.{s}-a{{animation:none!important}}}}</style>", .{ css, id });
        try w.print("<g transform=\"translate({d} {d})\" font-family=\"-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif\">", .{ gutter, gutter });
        if (o.style == .solid) try w.print("<rect y=\"{d}\" width=\"{d}\" height=\"{d}\" rx=\"{d:.1}\" fill=\"{f}\"/>", .{ base_h, fw, face_h, r, p.edge });
        try w.print("<rect width=\"{d}\" height=\"{d}\" rx=\"{d:.1}\" fill=\"{f}\"/>", .{ fw, face_h, r, p.bg });
        try w.print("<clipPath id=\"{s}-k\"><rect width=\"{d}\" height=\"{d}\" rx=\"{d:.1}\"/></clipPath><g clip-path=\"url(#{s}-k)\">", .{ id, fw, face_h, r, id });
        return .{ .w = w, .p = p, .o = o, .id = id, .width = fw, .height = face_h };
    }
    fn close(self: *Canvas) !void {
        try self.w.writeAll("</g>");
        // Drawn last so full-bleed art never covers the outline.
        if (!self.o.hide_border) {
            const r = if (std.math.isFinite(self.o.border_radius)) std.math.clamp(self.o.border_radius, 0, 60) else 14;
            try self.w.print("<rect x=\".75\" y=\".75\" width=\"{d}\" height=\"{d}\" rx=\"{d:.1}\" fill=\"none\" stroke=\"{f}\" stroke-width=\"1.5\"/>", .{ self.width - 1.5, self.height - 1.5, @max(0, r - 0.75), self.p.frame });
        }
        try self.w.writeAll("</g></svg>");
    }
    fn wide(self: Canvas) bool {
        return self.o.size == .wide;
    }

    fn points(self: *Canvas, list: []const P) !void {
        for (list, 0..) |q, i| try self.w.print("{s}{d:.1} {d:.1}", .{ if (i == 0) "M" else "L", q[0], q[1] });
    }
    fn poly(self: *Canvas, list: []const P, fill: Rgb, extra: []const u8) !void {
        try self.w.writeAll("<path d=\"");
        try self.points(list);
        try self.w.print("Z\" fill=\"{f}\"{s}/>", .{ fill, extra });
    }
    fn stroke(self: *Canvas, list: []const P, color: Rgb, width: f64, extra: []const u8) !void {
        try self.w.writeAll("<path d=\"");
        try self.points(list);
        try self.w.print("\" fill=\"none\" stroke=\"{f}\" stroke-width=\"{d:.1}\"{s}/>", .{ color, width, extra });
    }
    fn rect(self: *Canvas, x: f64, y: f64, w: f64, h: f64, r: f64, fill: Rgb) !void {
        try self.w.print("<rect x=\"{d:.1}\" y=\"{d:.1}\" width=\"{d:.1}\" height=\"{d:.1}\" rx=\"{d:.1}\" fill=\"{f}\"/>", .{ x, y, @max(0, w), @max(0, h), r, fill });
    }
    fn circle(self: *Canvas, x: f64, y: f64, r: f64, fill: Rgb) !void {
        try self.w.print("<circle cx=\"{d:.1}\" cy=\"{d:.1}\" r=\"{d:.1}\" fill=\"{f}\"/>", .{ x, y, r, fill });
    }
    fn ellipse(self: *Canvas, x: f64, y: f64, rx: f64, ry: f64, fill: Rgb, opacity: f64) !void {
        try self.w.print("<ellipse cx=\"{d:.1}\" cy=\"{d:.1}\" rx=\"{d:.1}\" ry=\"{d:.1}\" fill=\"{f}\" fill-opacity=\"{d:.2}\"/>", .{ x, y, rx, ry, fill, opacity });
    }
    fn shadow(self: *Canvas, x: f64, y: f64, rx: f64, ry: f64) !void {
        try self.ellipse(x, y, rx, ry, if (self.p.light) self.p.edge else dn(self.p.bg, 0.6), if (self.p.light) 0.5 else 0.75);
    }
    /// Text shrinks to fit `max` so long names and huge numbers never overflow.
    fn text(self: *Canvas, x: f64, y: f64, value: []const u8, size: f64, fill: Rgb, o: TextOpts) !void {
        const n: f64 = num(std.unicode.utf8CountCodepoints(value) catch value.len);
        const fitted = @min(size, o.max / (@max(n, 1) * if (o.w >= 600) @as(f64, 0.56) else 0.5));
        try self.w.print("<text x=\"{d:.1}\" y=\"{d:.1}\" font-size=\"{d:.1}\" fill=\"{f}\" font-weight=\"{d}\"{s}>", .{ x, y, fitted, fill, o.w, switch (o.a) {
            .start => "",
            .middle => " text-anchor=\"middle\"",
            .end => " text-anchor=\"end\"",
        } });
        try card.escape(self.w, value);
        try self.w.writeAll("</text>");
    }
    fn print(self: *Canvas, x: f64, y: f64, comptime pattern: []const u8, args: anytype, size: f64, fill: Rgb, o: TextOpts) !void {
        var buf: [256]u8 = undefined;
        try self.text(x, y, try std.fmt.bufPrint(&buf, pattern, args), size, fill, o);
    }
    fn key(self: *Canvas, x: f64, y: f64, fill: Rgb) !void {
        try self.rect(x, y - 10.5, 12, 12, 3, fill);
    }

    fn box(self: *Canvas, cam: Cam, x: f64, y: f64, z: f64, w: f64, d: f64, h: f64, f: Faces, extra: []const u8) !void {
        try self.poly(&.{ cam.at(x, y, z), cam.at(x, y + d, z), cam.at(x, y + d, z + h), cam.at(x, y, z + h) }, f.left, extra);
        try self.poly(&.{ cam.at(x, y + d, z), cam.at(x + w, y + d, z), cam.at(x + w, y + d, z + h), cam.at(x, y + d, z + h) }, f.front, extra);
        try self.poly(&.{ cam.at(x, y, z + h), cam.at(x + w, y, z + h), cam.at(x + w, y + d, z + h), cam.at(x, y + d, z + h) }, f.top, extra);
    }
    fn slab(self: *Canvas, cam: Cam, x: f64, y: f64, z: f64, w: f64, d: f64, h: f64) !void {
        const c = self.p.well;
        try self.box(cam, x, y, z, w, d, h, .{ .left = up(c, 0.08), .front = dn(c, 0.3), .top = mix(c, self.p.text, 0.07) }, "");
    }
    /// Flat block text; y is the top edge and u the glyph unit (height is 6u).
    fn blockFlat(self: *Canvas, s: []const u8, x0: f64, y: f64, u: f64, fill: Rgb) !void {
        var x = x0;
        try self.w.writeAll("<path d=\"");
        for (s) |ch| {
            const g = glyph(ch);
            for (g.c) |ct| {
                for (ct.p, 0..) |q, i| try self.w.print("{s}{d:.1} {d:.1}", .{ if (i == 0) "M" else "L", x + q[0] * u, y + q[1] * u });
                try self.w.writeByte('Z');
            }
            x += (g.w + spacing) * u;
        }
        try self.w.print("\" fill=\"{f}\" fill-rule=\"evenodd\"/>", .{fill});
    }
    /// Extruded block text standing on z = 0, going back by `depth`.
    fn blockSolid(self: *Canvas, s: []const u8, cam: Cam, u: f64, depth: f64, fill: Rgb) !void {
        const Wall = struct { order: f64, q: [4]P, fill: Rgb };
        // Right to left: the camera is turned so the left glyphs are nearer.
        var end = blockWidth(s) * u;
        var i = s.len;
        while (i > 0) {
            i -= 1;
            const g = glyph(s[i]);
            const x = end - g.w * u;
            end = x - spacing * u;
            var walls: [48]Wall = undefined;
            var n: usize = 0;
            for (g.c) |ct| {
                var area: f64 = 0;
                for (ct.p, 0..) |q, k| {
                    const r = ct.p[(k + 1) % ct.p.len];
                    area += q[0] * r[1] - r[0] * q[1];
                }
                const flip = (area > 0) == ct.hole;
                for (ct.p, 0..) |q0, k| {
                    const q1 = ct.p[(k + 1) % ct.p.len];
                    const m = if (flip) [2]P{ q1, q0 } else [2]P{ q0, q1 };
                    const a = cam.at(x + m[0][0] * u, 0, (6 - m[0][1]) * u);
                    const b = cam.at(x + m[1][0] * u, 0, (6 - m[1][1]) * u);
                    const A = cam.at(x + m[0][0] * u, -depth, (6 - m[0][1]) * u);
                    const B = cam.at(x + m[1][0] * u, -depth, (6 - m[1][1]) * u);
                    const v = P{ A[0] - a[0], A[1] - a[1] };
                    const nx = b[1] - a[1];
                    const ny = a[0] - b[0];
                    if (nx * v[0] + ny * v[1] <= 0 or n == walls.len) continue;
                    const lit = (-nx * 0.45 - ny * 0.9) / @max(1e-9, @sqrt(nx * nx + ny * ny));
                    walls[n] = .{ .order = (a[0] + b[0]) * v[0] + (a[1] + b[1]) * v[1], .q = .{ a, b, B, A }, .fill = if (lit > 0.6) up(fill, 0.5) else if (lit > 0.3) up(fill, 0.25) else dn(fill, 0.3) };
                    n += 1;
                }
            }
            std.mem.sort(Wall, walls[0..n], {}, struct {
                fn less(_: void, l: Wall, r: Wall) bool {
                    return l.order > r.order;
                }
            }.less);
            for (walls[0..n]) |wall| try self.poly(&wall.q, wall.fill, "");
            try self.w.writeAll("<path d=\"");
            for (g.c) |ct| {
                for (ct.p, 0..) |q, k| {
                    const f = cam.at(x + q[0] * u, 0, (6 - q[1]) * u);
                    try self.w.print("{s}{d:.1} {d:.1}", .{ if (k == 0) "M" else "L", f[0], f[1] });
                }
                try self.w.writeByte('Z');
            }
            try self.w.print("\" fill=\"{f}\" fill-rule=\"evenodd\"/>", .{fill});
        }
    }
    fn gradient(self: *Canvas, i: usize, c: Rgb, vertical: bool) !void {
        try self.w.print("<linearGradient id=\"{s}-g{d}\"{s}><stop stop-color=\"{f}\"/><stop offset=\".42\" stop-color=\"{f}\"/><stop offset=\"1\" stop-color=\"{f}\"/></linearGradient>", .{ self.id, i, if (vertical) " x2=\"0\" y2=\"1\"" else "", up(c, 0.32), c, dn(c, 0.45) });
    }
};

// ---- 1. Contribution streak ---------------------------------------------------
/// One dot per day; the latest 14 are highlighted.
fn dayField(cv: *Canvas, x: f64, y: f64, w: f64, h: f64, total: u32, recent: bool) !void {
    const days: usize = @min(total, 10_000);
    if (days == 0) return;
    var pitch = @min(30, @sqrt(w * h / num(days)));
    var cols: usize = 1;
    while (true) : (pitch *= 0.98) {
        cols = @max(1, @as(usize, @intFromFloat(@floor(w / pitch))));
        if (num((days + cols - 1) / cols) * pitch <= h) break;
    }
    const rows = (days + cols - 1) / cols;
    const c = cv.p.hues[0];
    for (0..rows) |r| {
        const k = @min(cols, days - r * cols);
        try cv.w.print("<path d=\"M{d:.2} {d:.2}h{d:.2}\" stroke=\"{f}\" stroke-width=\"{d:.2}\" stroke-linecap=\"round\" stroke-dasharray=\"0 {d:.4}\"/>", .{ x + pitch / 2, y + (num(r) + 0.5) * pitch, num(k - 1) * pitch + 0.1, mix(cv.p.bg, c, 0.45 + 0.5 * num(r + 1) / num(rows)), pitch * 0.62, pitch });
    }
    if (recent) for (0..@min(14, days)) |j| {
        const d = days - 1 - j;
        try cv.circle(x + (num(d % cols) + 0.5) * pitch, y + (num(d / cols) + 0.5) * pitch, pitch * 0.41, cv.p.hues[1]);
    };
}

pub fn renderStreak(a: std.mem.Allocator, s: *const models.StreakStats, o: Options, recent: bool) ![]const u8 {
    var stream = Writer.Allocating.init(a);
    defer stream.deinit();
    var desc: [256]u8 = undefined;
    var cv = try Canvas.open(&stream.writer, o, "st", "Contribution streak", try std.fmt.bufPrint(&desc, "Current streak {d} days, longest {d} days. {d} contributions in total.", .{ s.current_streak, s.longest_streak, s.total_contributions }), "");
    const p = cv.p;
    var digits_buf: [16]u8 = undefined;
    const digits = try std.fmt.bufPrint(&digits_buf, "{d}", .{s.current_streak});
    var b1: [32]u8 = undefined;
    var b2: [32]u8 = undefined;
    var b3: [48]u8 = undefined;
    const active = s.current_streak > 0;
    const head = if (!active) "No active streak" else if (s.current_streak == 1) "day in a row" else "days in a row";
    const best = if (active and s.current_streak >= s.longest_streak) "Longest yet" else try std.fmt.bufPrint(&b3, "Longest: {d} {s}", .{ s.longest_streak, plural(s.longest_streak, "day", "days") });
    const total = try count(&b1, s.total_contributions);
    const last = try count(&b2, s.total_14_day_count);
    const w = blockWidth(digits);

    if (o.style == .solid) {
        const u = @min(20, 258 / w);
        const W = w * u;
        // Shorter numbers sit in the middle of the space on the left.
        const cam = Cam.init(-20, 30, 1, 50 + (258 - W) * 0.4, 207 - (258 - W) * 0.06);
        try cv.slab(cam, -16, -44, -12, W + 32, if (recent) 112 else 72, 12);
        try cv.poly(&.{ cam.at(-2, 0, 0), cam.at(W, 0, 0), cam.at(W + 10, 26, 0), cam.at(8, 26, 0) }, dn(p.well, 0.45), " fill-opacity=\".45\"");
        try cv.blockSolid(digits, cam, u, 34, p.hues[0]);
        if (recent) {
            const peak = num(@max(1, s.max_14_day_count));
            const step = W / 14;
            const f = Faces.of(p.hues[1]);
            var i: usize = 14;
            while (i > 0) {
                i -= 1;
                const v = s.recent_14_days[i];
                try cv.box(cam, num(i) * step + step * 0.08, 36, 0, step * 0.8, @min(step * 0.8, 24), if (v == 0) 1 else 3 + @min(1, num(v) / peak) * 30, if (v == 0) Faces.of(p.line) else f, "");
            }
        }
        const x: f64 = 346;
        try cv.text(x, 94, head, 17, p.text, .{ .w = 700, .max = 114 });
        try cv.text(x, 114, best, 12.5, p.muted, .{ .max = 114 });
        try cv.rect(x, 130, 112, 1.5, 0, p.line);
        try cv.text(x, 160, total, 20, p.text, .{ .w = 700, .max = 114 });
        try cv.text(x, 177, "contributions", 12.5, p.muted, .{});
        if (recent) {
            try cv.key(x, 206, p.hues[1]);
            try cv.text(x + 18, 206, last, 16, p.text, .{ .w = 700, .max = 94 });
            try cv.text(x, 224, "in the last 14 days", 12.5, p.muted, .{ .max = 114 });
        }
    } else {
        const u = @min(if (cv.wide()) @as(f64, 18) else 15.5, 226 / w);
        const y: f64 = if (cv.wide()) 34 else 26;
        try cv.blockFlat(digits, 26, y, u, p.hues[0]);
        const x = 26 + w * u + 24;
        const room = 456 - x;
        try cv.text(x, y + 22, head, 18, p.text, .{ .w = 700, .max = room });
        try cv.text(x, y + 43, best, 13, p.muted, .{ .max = room });
        if (!cv.wide()) {
            try cv.text(x, y + 73, total, 20, p.text, .{ .w = 700, .max = room });
            try cv.text(x, y + 90, "contributions", 12.5, p.muted, .{ .max = room });
        } else {
            try cv.text(26, 206, total, 30, p.text, .{ .w = 700, .max = 190 });
            try cv.text(26, 228, "contributions", 14, p.muted, .{});
            try cv.print(26, 250, "since {s}", .{s.first_contribution_date}, 13, p.muted, .{ .max = 190 });
            if (recent) {
                const peak = num(@max(1, s.max_14_day_count));
                for (s.recent_14_days, 0..) |v, i| {
                    const h = if (v == 0) 3 else 6 + @min(1, num(v) / peak) * 70;
                    try cv.rect(232 + num(i) * 16, 250 - h, 12, h, 3, if (v == 0) p.line else p.hues[1]);
                }
                try cv.print(232, 270, "{s} in the last 14 days", .{last}, 13, p.text, .{ .w = 600 });
            }
        }
    }

    // Day field: the lower half of the flat card, the right half of wide cards.
    if (o.style == .flat or cv.wide()) {
        const x: f64 = if (cv.wide()) 516 else 26;
        const w2: f64 = if (cv.wide()) 432 else 428;
        const y: f64 = if (cv.wide()) 40 else 146;
        const h: f64 = if (cv.wide()) 184 else 76;
        try dayField(&cv, x, y, w2, h, s.current_streak, recent);
        if (active) {
            try cv.text(x, 246, if (s.current_streak <= 10_000) "Every dot is one day of the streak." else "A very long streak.", 14, p.text, .{ .w = 600 });
            try cv.print(x, 269, "Started {s}", .{s.current_streak_start}, 12.5, p.muted, .{ .max = 220 });
        } else {
            try cv.rect(x, y, w2, h - 8, 10, p.well);
            try cv.text(x + w2 / 2, y + h / 2, "The next contribution starts a new streak.", 14, p.muted, .{ .a = .middle });
            if (s.longest_streak > 0) try cv.print(x, 246, "Longest: {s} to {s}", .{ s.longest_streak_start, s.longest_streak_end }, 13, p.muted, .{ .max = w2 });
        }
        if (recent and active and !cv.wide()) {
            try cv.text(454, 246, "Last 14 days", 12.5, p.muted, .{ .a = .end });
            try cv.print(454, 269, "{s} contributions", .{last}, 14, p.text, .{ .w = 700, .a = .end, .max = 180 });
        }
    }
    try cv.close();
    return stream.toOwnedSlice();
}

// ---- 2. Developer stats -------------------------------------------------------
pub fn renderStats(a: std.mem.Allocator, s: *const models.OverallStats, o0: Options) ![]const u8 {
    var o = o0;
    if (o.size == .wide) o.size = .standard;
    var stream = Writer.Allocating.init(a);
    defer stream.deinit();
    const r = s.rating;
    var desc: [256]u8 = undefined;
    var cv = try Canvas.open(&stream.writer, o, "sc", "Developer stats", try std.fmt.bufPrint(&desc, "Grade {s}, {d} of 1000. {d} commits, {d} merged pull requests, {d} stars, {d} repositories.", .{ r.tier, r.score, s.total_commits, s.merged_prs, s.total_stars, s.contributed_repos }), "");
    const p = cv.p;
    const Part = struct { name: []const u8, v: u32, m: u32 };
    const parts = [4]Part{ .{ .name = "Commits", .v = r.commits_pts, .m = 350 }, .{ .name = "Pull requests", .v = r.prs_pts, .m = 300 }, .{ .name = "Collaboration", .v = r.collab_pts, .m = 200 }, .{ .name = "Impact", .v = r.impact_pts, .m = 150 } };
    var b1: [32]u8 = undefined;
    var b2: [32]u8 = undefined;
    var b3: [32]u8 = undefined;
    const commits = try count(&b1, s.total_commits);
    const repos = try count(&b2, s.contributed_repos);
    const stars = try count(&b3, s.total_stars);
    const recent = std.mem.eql(u8, s.timeframe, "this-year");
    const w = blockWidth(r.tier);

    if (o.style == .solid) {
        const u = @min(20, 104 / w);
        try cv.shadow(92, 160, 64, 13);
        try cv.blockSolid(r.tier, Cam.init(-20, 30, 1, 48, 160), u, 30, p.hues[0]);
        try cv.print(26, 212, "{d}", .{r.score}, 28, p.text, .{ .w = 700 });
        try cv.text(if (r.score > 999) 94 else if (r.score > 99) 80 else if (r.score > 9) 64 else 48, 212, "/ 1000", 14, p.muted, .{});
        try cv.text(26, 232, r.title, 14, p.text, .{ .w = 650, .max = 150 });
        try cv.print(26, 254, "{s} {s}{s}", .{ commits, plural(s.total_commits, "commit", "commits"), if (recent) " this year" else "" }, 12.5, p.muted, .{ .max = 146 });
        try cv.print(26, 271, "{s} {s}, {s} {s}", .{ repos, plural(s.contributed_repos, "repo", "repos"), stars, plural(s.total_stars, "star", "stars") }, 12.5, p.muted, .{ .max = 146 });
        try cv.w.writeAll("<defs>");
        for (0..4) |i| try cv.gradient(i, p.hues[i], false);
        try cv.w.writeAll("</defs>");
        for (parts, 0..) |part, i| {
            const x = 206 + num(i) * 76;
            const y: f64 = 236;
            const rx: f64 = 23;
            const ry: f64 = 7;
            const H = num(part.m) * 0.56;
            const v = @min(part.v, part.m);
            const h = @max(3, num(v) * 0.56);
            const c = p.hues[i];
            const tube = "<path d=\"M{d:.1} {d:.1}V{d:.1}A{d} {d} 0 0 0 {d:.1} {d:.1}V{d:.1}A{d} {d} 0 0 1 {d:.1} {d:.1}Z\"";
            try cv.shadow(x + 4, y + 4, rx + 7, ry + 3);
            try cv.w.print(tube ++ " fill=\"{f}\" fill-opacity=\".09\"/>", .{ x - rx, y - H, y, rx, ry, x + rx, y, y - H, rx, ry, x - rx, y - H, p.text });
            try cv.w.print(tube ++ " fill=\"url(#{s}-g{d})\"/>", .{ x - rx, y - h, y, rx, ry, x + rx, y, y - h, rx, ry, x - rx, y - h, cv.id, i });
            try cv.ellipse(x, y - h, rx, ry, up(c, 0.45), 1);
            try cv.w.print("<path d=\"M{d:.1} {d:.1}V{d:.1}M{d:.1} {d:.1}V{d:.1}\" stroke=\"{f}\" stroke-opacity=\".6\"/>", .{ x - rx, y - H, y - h, x + rx, y - H, y - h, p.muted });
            try cv.w.print("<ellipse cx=\"{d:.1}\" cy=\"{d:.1}\" rx=\"{d}\" ry=\"{d}\" fill=\"{f}\" fill-opacity=\"{s}\" stroke=\"{f}\" stroke-width=\"1.2\"/>", .{ x, y - H, rx, ry, if (v == part.m) up(c, 0.45) else p.text, if (v == part.m) "1" else ".12", p.muted });
            try cv.w.print("<path d=\"M{d:.1} {d:.1}V{d}\" stroke=\"#fff\" stroke-opacity=\".38\" stroke-width=\"3\" stroke-linecap=\"round\"/>", .{ x - rx + 7, y - H + 10, y - 6 });
            try cv.print(x, 260, "{d}/{d}", .{ part.v, part.m }, 13, p.text, .{ .w = 700, .a = .middle });
            try cv.text(x, 276, part.name, 11.5, p.muted, .{ .a = .middle, .max = 76 });
        }
    } else {
        const cx: f64 = 150;
        const cy: f64 = 150;
        const rr: f64 = 106;
        const circ = 2 * std.math.pi * rr;
        var start: f64 = 0;
        for (parts, 0..) |part, i| {
            const len = circ * num(part.m) / 1000 - 5;
            const arcs = [2]struct { l: f64, c: Rgb }{ .{ .l = len, .c = p.well }, .{ .l = len * num(@min(part.v, part.m)) / num(part.m), .c = p.hues[i] } };
            for (arcs) |arc| if (arc.l > 0) try cv.w.print("<circle cx=\"{d}\" cy=\"{d}\" r=\"{d}\" fill=\"none\" stroke=\"{f}\" stroke-width=\"30\" stroke-dasharray=\"{d:.2} {d:.2}\" transform=\"rotate({d:.2} {d} {d})\"/>", .{ cx, cy, rr, arc.c, arc.l, circ, start * 360 - 90, cx, cy });
            start += num(part.m) / 1000;
            const y = 48 + num(i) * 46;
            try cv.key(296, y, p.hues[i]);
            try cv.text(315, y, part.name, 14, p.text, .{ .w = 600 });
            try cv.print(296, y + 19, "{d} of {d} points", .{ part.v, part.m }, 12.5, p.muted, .{});
        }
        const u = @min(13, 92 / w);
        try cv.blockFlat(r.tier, cx - w * u / 2, cy - 18 - 3 * u, u, p.text);
        try cv.print(cx, cy + 50, "{d}", .{r.score}, 24, p.text, .{ .w = 700, .a = .middle });
        try cv.text(cx, cy + 67, "of 1000", 12.5, p.muted, .{ .a = .middle });
        try cv.text(296, 240, r.title, 14, p.text, .{ .w = 700, .max = 166 });
        try cv.print(296, 258, "{s} {s}{s}", .{ commits, plural(s.total_commits, "commit", "commits"), if (recent) " this year" else "" }, 12.5, p.muted, .{ .max = 166 });
        try cv.print(296, 275, "{s} {s}, {s} {s}", .{ repos, plural(s.contributed_repos, "repo", "repos"), stars, plural(s.total_stars, "star", "stars") }, 12.5, p.muted, .{ .max = 166 });
    }
    try cv.close();
    return stream.toOwnedSlice();
}

// ---- 3. Most used languages -----------------------------------------------------
const Lang = struct { name: []const u8, share: f64, color: Rgb };

/// Layer sizes that add up to `room`; tiny languages keep a visible minimum.
fn layerSizes(langs: []const Lang, room: f64, min: f64, out: []f64) void {
    var scale = room;
    for (0..8) |_| {
        var fixed: f64 = 0;
        var free: f64 = 0;
        for (langs) |l| if (l.share * scale < min) {
            fixed += min;
        } else {
            free += l.share;
        };
        scale = if (free > 0) (room - fixed) / free else 0;
    }
    for (langs, 0..) |l, i| out[i] = @max(min, l.share * scale);
}

fn shorten(buf: []u8, name: []const u8, max_chars: usize) []const u8 {
    if (name.len <= max_chars) return name;
    // Never cut through a multi-byte character.
    var n = @max(1, max_chars -| 1);
    while (n > 0 and name[n] & 0xC0 == 0x80) n -= 1;
    return std.fmt.bufPrint(buf, "{s}\u{2026}", .{name[0..n]}) catch name;
}

const Tile = struct { x: f64, y: f64, w: f64, h: f64 };
const tile_pad: f64 = 10;

fn nameWidth(l: Lang) f64 {
    var w: f64 = 0;
    for (l.name) |c| w += switch (c) {
        '+', '#', 'M', 'W', 'm', 'w' => 0.86,
        'A'...'L', 'N'...'V', 'X'...'Z' => 0.68,
        'i', 'j', 'l', 't', 'f', 'r', ' ', '.' => 0.4,
        // Later bytes of a multi-byte character add no width.
        0x80...0xBF => 0,
        else => 0.59,
    };
    return @max(1.6, w);
}

fn languageTile(cv: *Canvas, l: Lang, t: Tile) !void {
    try cv.rect(t.x + 2, t.y + 2, t.w - 4, t.h - 4, 7, l.color);
    const on = if (contrast(white, l.color) >= 4.5 or contrast(white, l.color) > contrast(ink, l.color)) white else ink;
    const inner = t.w - 2 * tile_pad;
    const size = std.math.clamp(@min(inner / nameWidth(l), t.h / 3), 10, 30);
    const small = @min(@max(11, size * 0.7), 21);
    if (t.h < 27 or inner < 16) return;
    const base = t.y + 9 + size * 0.85;
    var buf: [48]u8 = undefined;
    const fits = nameWidth(l) * size <= inner + 1;
    try cv.text(t.x + tile_pad, base, if (fits) l.name else shorten(&buf, l.name, @intFromFloat(@max(2, @floor(inner / (size * 0.57))))), size, on, .{ .w = 700 });
    if (t.h > 62) {
        try cv.print(t.x + tile_pad, t.y + t.h - 12, "{d:.1}%", .{l.share * 100}, small, on, .{ .w = 600, .max = inner });
    } else if (t.h > 44) try cv.print(t.x + tile_pad, base + 15, "{d:.1}%", .{l.share * 100}, 11.5, on, .{ .w = 600, .max = inner });
}

/// Squarified treemap: tiles stay close to square, largest first.
fn treemap(langs: []const Lang, area: Tile, out: []Tile) void {
    var r = area;
    var left: f64 = 0;
    for (langs) |l| left += l.share;
    var i: usize = 0;
    while (i < langs.len) {
        const side = @min(r.w, r.h);
        const k = r.w * r.h / left;
        var n: usize = 0;
        var sum: f64 = 0;
        var best = std.math.inf(f64);
        while (i + n < langs.len) : (n += 1) {
            const s = sum + langs[i + n].share * k;
            const big = langs[i].share * k;
            const small = langs[i + n].share * k;
            const worst = @max(side * side * big / (s * s), s * s / (side * side * small));
            if (n > 0 and worst > best) break;
            best = worst;
            sum = s;
        }
        const thick = sum / side;
        const row = r.w <= r.h;
        var off: f64 = 0;
        for (langs[i .. i + n], out[i .. i + n]) |l, *t| {
            const len = l.share * k / thick;
            t.* = if (row) .{ .x = r.x + off, .y = r.y, .w = len, .h = thick } else .{ .x = r.x, .y = r.y + off, .w = thick, .h = len };
            off += len;
            left -= l.share;
        }
        if (row) {
            r.y += thick;
            r.h -= thick;
        } else {
            r.x += thick;
            r.w -= thick;
        }
        i += n;
    }
}

/// The most languages any card shows. The tall 2D card fits eight tiles and two
/// rows of five.
pub const max_languages = 18;

pub fn renderLanguages(a: std.mem.Allocator, stats: *const models.UserStats, o0: Options, limit: usize) ![]const u8 {
    var o = o0;
    if (o.size == .wide) o.size = .standard;
    var stream = Writer.Allocating.init(a);
    defer stream.deinit();
    const tall = o.size == .tall;
    const pal = Pal.from(o.theme);
    // The standard cell has room for twelve labels.
    var store: [max_languages]Lang = undefined;
    const n = @min(stats.languages.len, @min(@max(limit, 6), if (tall) store.len else 12));
    var total: f64 = 0;
    for (stats.languages[0..n]) |l| total += num(l.size);
    for (stats.languages[0..n], 0..) |l, i| store[i] = .{ .name = l.name, .share = if (total > 0) num(l.size) / total else 0, .color = pal.visible(hex(l.color, rgb(0x8b949e))) };
    std.mem.sort(Lang, store[0..n], {}, struct {
        fn less(_: void, l: Lang, r: Lang) bool {
            return l.share > r.share;
        }
    }.less);
    var used = n;
    while (used > 0 and store[used - 1].share <= 0) used -= 1;
    const langs = store[0..used];

    var desc = Writer.Allocating.init(a);
    defer desc.deinit();
    for (langs, 0..) |l, i| try desc.writer.print("{s}{s} {d:.1}%", .{ if (i > 0) ", " else "", l.name, l.share * 100 });
    var cv = try Canvas.open(&stream.writer, o, "la", "Most used languages", desc.written(), "");
    const p = cv.p;
    if (langs.len == 0) {
        try cv.text(24, 36, "Most used languages", 16, p.text, .{ .w = 700 });
        try cv.text(cv.width / 2, cv.height / 2 + 5, "No language data yet", 15, p.muted, .{ .a = .middle });
        try cv.close();
        return stream.toOwnedSlice();
    }

    if (o.style == .flat) {
        // Languages too small for a readable tile move to a row of dots.
        const floor: f64 = if (tall) 0.014 else 0.026;
        const top: f64 = if (tall) 58 else 48;
        var tiles: [max_languages]Tile = undefined;
        var big: usize = langs.len;
        while (big > 0) : (big -= 1) {
            // The tall card has room for a second row of small languages.
            const bottom: f64 = if (big == langs.len) 16 else if (!tall) 54 else if (langs.len - big > 5) 106 else 68;
            treemap(langs[0..big], .{ .x = 16, .y = top, .w = cv.width - 32, .h = cv.height - top - bottom }, tiles[0..big]);
            if (big == 1) break;
            const t = tiles[big - 1];
            var fits = langs[big - 1].share >= floor and t.h >= 46;
            for (langs[0..big], tiles[0..big]) |l, tile| {
                if (nameWidth(l) * 10 > tile.w - 2 * tile_pad + 1 and l.share < 0.2) fits = false;
            }
            if (fits) break;
        }
        const small = langs[big..];
        try cv.text(24, top - 18, "Most used languages", 17, p.text, .{ .w = 700 });
        try cv.text(cv.width - 24, top - 18, "by code size", 12.5, p.muted, .{ .a = .end });
        for (langs[0..big], tiles[0..big]) |l, t| try languageTile(&cv, l, t);
        const room: usize = if (tall) 10 else 5;
        const shown = @min(small.len, room);
        for (small[0..shown], 0..) |l, i| {
            const x = 20 + num(i % 5) * 89;
            const above: f64 = if (shown > 5 and i < 5) 39 else 0;
            const y = cv.height - above - (if (tall) @as(f64, 40) else 31);
            try cv.circle(x + 5, y - 4, 5, l.color);
            var buf: [48]u8 = undefined;
            try cv.text(x + 15, y, shorten(&buf, l.name, 10), 12.5, p.text, .{ .w = 600, .max = 66 });
            if (i == room - 1 and small.len > room) {
                try cv.print(x + 15, y + 17, "and {d} more", .{small.len - room}, 12, p.muted, .{});
            } else try cv.print(x + 15, y + 17, "{d:.2}%", .{l.share * 100}, 12, p.muted, .{});
        }
        try cv.close();
        return stream.toOwnedSlice();
    }

    try cv.w.writeAll("<defs>");
    for (langs, 0..) |l, i| try cv.gradient(i, l.color, !tall);
    try cv.w.writeAll("</defs>");
    var sizes: [max_languages]f64 = undefined;
    if (tall) {
        // A standing core sample with a labelled leader for every layer.
        const cx: f64 = 130;
        const rx: f64 = 92;
        const ry: f64 = 25;
        const gap: f64 = 6;
        const top: f64 = 50;
        const room: f64 = 508 - gap * num(langs.len - 1);
        layerSizes(langs, room, 6, &sizes);
        var ys: [max_languages]f64 = undefined;
        var y = top;
        for (langs, 0..) |_, i| {
            ys[i] = y;
            y += sizes[i] + gap;
        }
        try cv.text(262, 44, "Most used languages", 16, p.text, .{ .w = 700 });
        const step = @min(34, 494 / num(@max(1, langs.len - 1)));
        var labels: [max_languages]f64 = undefined;
        for (0..langs.len) |i| labels[i] = @max(ys[i] + sizes[i] / 2 + 10, if (i > 0) labels[i - 1] + step else 84);
        var lim: f64 = 580;
        var k = langs.len;
        while (k > 0) {
            k -= 1;
            labels[k] = @min(labels[k], lim);
            lim = labels[k] - step;
        }
        try cv.shadow(cx + 6, y - gap + 8, rx + 14, ry + 5);
        for (langs, 0..) |l, i| {
            const m = ys[i] + sizes[i] / 2 + 3;
            try cv.stroke(&.{ .{ cx + rx + 2, m }, .{ cx + rx + 9, m }, .{ cx + rx + 27, labels[i] - 5 }, .{ cx + rx + 33, labels[i] - 5 } }, l.color, 1.5, "");
            const major = i < 5;
            var buf: [48]u8 = undefined;
            try cv.text(262, labels[i], shorten(&buf, l.name, 18), if (major) 16 else 14, p.text, .{ .w = if (major) 700 else 550, .max = 122 });
            if (l.share < 0.01) {
                try cv.print(454, labels[i], "{d:.2}%", .{l.share * 100}, 14, p.muted, .{ .a = .end });
            } else try cv.print(454, labels[i], "{d:.1}%", .{l.share * 100}, if (major) 16 else 14, if (major) p.text else p.muted, .{ .w = if (major) 700 else 500, .a = .end });
        }
        k = langs.len;
        while (k > 0) {
            k -= 1;
            const c = langs[k].color;
            const y0 = ys[k];
            const y1 = y0 + sizes[k];
            try cv.w.print("<path d=\"M{d} {d:.1}V{d:.1}A{d} {d} 0 0 0 {d} {d:.1}V{d:.1}Z\" fill=\"url(#{s}-g{d})\"/>", .{ cx - rx, y0, y1, rx, ry, cx + rx, y1, y0, cv.id, k });
            try cv.ellipse(cx, y0, rx, ry, up(c, 0.3), 1);
            try cv.w.print("<ellipse cx=\"{d}\" cy=\"{d:.1}\" rx=\"{d}\" ry=\"{d}\" fill=\"none\" stroke=\"{f}\" stroke-opacity=\".7\"/>", .{ cx, y0, rx - 5, ry - 2, up(c, 0.6) });
        }
    } else {
        // The same core sample lying down, with labels in a grid below.
        // Fewer labels leave room for a thicker core.
        const cols: usize = if (langs.len <= 4) 2 else 3;
        const rows = (langs.len + cols - 1) / cols;
        const ry: f64 = switch (rows) {
            1 => 74,
            2 => 62,
            3 => 53,
            else => 45,
        };
        const cy: f64 = 59 + ry;
        const rx: f64 = ry / 3;
        const gap: f64 = 5;
        const x_left: f64 = 27 + rx;
        layerSizes(langs, 428 - 2 * rx - gap * num(langs.len - 1), 5, &sizes);
        var xs: [max_languages]f64 = undefined;
        var x = x_left;
        for (langs, 0..) |_, i| {
            xs[i] = x;
            x += sizes[i] + gap;
        }
        try cv.text(24, 36, "Most used languages", 16, p.text, .{ .w = 700 });
        try cv.shadow(cv.width / 2, cy + ry + 6, 216, 9);
        var k = langs.len;
        while (k > 0) {
            k -= 1;
            const c = langs[k].color;
            const xa = xs[k];
            const xb = xa + sizes[k];
            try cv.w.print("<path d=\"M{d:.1} {d}H{d:.1}A{d} {d} 0 0 1 {d:.1} {d}H{d:.1}Z\" fill=\"url(#{s}-g{d})\"/>", .{ xa, cy - ry, xb, rx, ry, xb, cy + ry, xa, cv.id, k });
            try cv.ellipse(xa, cy, rx, ry, up(c, 0.34), 1);
            try cv.w.print("<ellipse cx=\"{d:.1}\" cy=\"{d}\" rx=\"{d}\" ry=\"{d}\" fill=\"none\" stroke=\"{f}\" stroke-opacity=\".7\"/>", .{ xa, cy, rx - 2, ry - 5, up(c, 0.6) });
        }
        const col_w: f64 = 444 / num(cols);
        for (langs, 0..) |l, i| {
            const lx = 26 + num(i / rows) * col_w;
            const ly = cy + ry + 43 + num(i % rows) * 26;
            const end = lx + col_w - 18;
            try cv.circle(lx + 5, ly - 4.5, 5, l.color);
            var buf: [48]u8 = undefined;
            try cv.text(lx + 17, ly, shorten(&buf, l.name, if (cols == 2) 20 else 13), 13, p.text, .{ .w = 600, .max = col_w - 72 });
            if (l.share < 0.01) try cv.print(end, ly, "{d:.2}%", .{l.share * 100}, 12.5, p.muted, .{ .a = .end }) else try cv.print(end, ly, "{d:.1}%", .{l.share * 100}, 12.5, p.muted, .{ .a = .end });
        }
    }
    try cv.close();
    return stream.toOwnedSlice();
}

// ---- 4. Commit rhythm -----------------------------------------------------------
/// Night runs from 20:00 to 05:00, the same split the day and night counts use.
fn hourColor(p: Pal, h: usize) Rgb {
    if (h < 5 or h >= 20) return p.night;
    const k = @sin((num(h) + 0.5 - 5) / 15 * std.math.pi);
    return mix(p.night, p.day, @min(1, 0.35 + k * 1.3));
}

pub fn renderRhythm(a: std.mem.Allocator, s: *const models.CommitRhythm, o: Options, tz_offset: ?f64) ![]const u8 {
    var stream = Writer.Allocating.init(a);
    defer stream.deinit();
    var tz_buf: [32]u8 = undefined;
    const tz = if (tz_offset) |h| try formatOffset(&tz_buf, h) else "";
    const empty = s.total_commits == 0;
    var desc: [256]u8 = undefined;
    var cv = try Canvas.open(&stream.writer, o, "rh", "Commit rhythm", if (empty) "No commits in the sampled repositories." else try std.fmt.bufPrint(&desc, "Commits by weekday and hour{s}{s}. Peak window {s}. {d} recent commits sampled.", .{ if (tz.len > 0) " in " else "", tz, s.peak_window_str, s.total_commits }), "");
    const p = cv.p;
    var peak: u32 = 0;
    var hours: [24]f64 = @splat(0);
    var days: [7]f64 = @splat(0);
    for (s.matrix, 0..) |row, d| for (row, 0..) |v, h| {
        peak = @max(peak, v);
        hours[h] += num(v);
        days[d] += num(v);
    };
    const day_share = if (empty) 0 else card.fraction(num(s.day_commits) / num(s.total_commits));
    const day_pct: u32 = @intFromFloat(@round(day_share * 100));
    const names = [7][]const u8{ "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" };
    const headline = if (empty) "No recent commits" else s.peak_window_str;
    const wide = cv.wide();

    if (o.style == .solid) {
        // A block of 24 x 7 towers, one for each hour of the week.
        var cam = if (wide) Cam.init(-12, 33, 17, 240, 186) else Cam.init(-18, 33, 15.6, 56, 184);
        if (wide) {
            cam.sx = 1.69;
            cam.sy = 1.15;
            cam.sz = 0.8;
        }
        try cv.slab(cam, -0.5, -0.5, -0.6, 25, 8, 0.6);
        for (s.matrix, 0..) |row, d| {
            var h: usize = 24;
            while (h > 0) {
                h -= 1;
                const v = row[h];
                const r = if (peak == 0) 0 else num(v) / num(peak);
                const f = Faces.of(if (v == 0) mix(p.well, p.text, 0.12) else hourColor(p, h));
                try cv.box(cam, num(h) + 0.1, num(d) + 0.1, 0, 0.8, 0.8, if (v == 0) 0.12 else 0.4 + r * 6.4, f, "");
            }
        }
        for ([_]usize{ 0, 6, 12, 18 }) |h| {
            const q = cam.at(num(h) + 0.5, 8.1, -0.6);
            try cv.print(q[0], q[1] + 11, "{d:0>2}", .{h}, 12, p.muted, .{ .a = .middle });
        }
        for ([_]usize{ 0, 2, 4, 6 }) |d| {
            const q = cam.at(if (wide) -0.6 else -0.8, num(d) + 0.6, -0.3);
            try cv.text(q[0], q[1] + 3, names[d], 12, p.muted, .{ .a = .end });
        }
        try cv.text(24, 42, headline, 22, p.text, .{ .w = 700, .max = 200 });
        try cv.text(24, 62, if (empty) "in the sampled repositories" else "is peak commit time", 14, p.muted, .{});
        if (!empty) {
            const x: f64 = if (wide) 24 else 304;
            const y: f64 = if (wide) 92 else 253;
            try cv.circle(x + 5, y - 4.5, 5, p.day);
            try cv.print(x + 16, y, "{d}% day", .{day_pct}, 12.5, p.text, .{ .w = 600 });
            try cv.circle(x + 77, y - 4.5, 5, p.night);
            try cv.print(x + 88, y, "{d}% night", .{100 - day_pct}, 12.5, p.text, .{ .w = 600 });
            if (wide) try cv.print(24, 114, "{d} recent commits", .{s.total_commits}, 12.5, p.muted, .{});
        }
        try cv.text(if (wide) 24 else 456, if (wide) 134 else 273, tz, 12, p.muted, .{ .a = if (wide) .start else .end });
        try cv.close();
        return stream.toOwnedSlice();
    }

    // A 24-hour clock: longer spokes are busier hours, midnight at the top.
    const cx: f64 = 152;
    const cy: f64 = 150;
    var top: f64 = 1;
    for (hours) |v| top = @max(top, v);
    const spoke = struct {
        fn at(h: f64, r: f64) P {
            const t = h / 24 * 2 * std.math.pi - std.math.pi / 2.0;
            return .{ cx + @cos(t) * r, cy + @sin(t) * r };
        }
        fn draw(c: *Canvas, h0: f64, h1: f64, r1: f64, fill: Rgb) !void {
            const r0: f64 = 46;
            const q = [4]P{ at(h0, r0), at(h0, r1), at(h1, r1), at(h1, r0) };
            try c.w.print("<path d=\"M{d:.1} {d:.1}L{d:.1} {d:.1}A{d:.1} {d:.1} 0 0 1 {d:.1} {d:.1}L{d:.1} {d:.1}A{d} {d} 0 0 0 {d:.1} {d:.1}Z\" fill=\"{f}\"/>", .{ q[0][0], q[0][1], q[1][0], q[1][1], r1, r1, q[2][0], q[2][1], q[3][0], q[3][1], r0, r0, q[0][0], q[0][1], fill });
        }
    };
    for (hours, 0..) |v, h| {
        const h0 = num(h) + 0.09;
        try spoke.draw(&cv, h0, h0 + 0.82, 120, mix(p.bg, p.well, 0.7));
        if (v > 0) try spoke.draw(&cv, h0, h0 + 0.82, 46 + 74 * v / top, hourColor(p, h));
    }
    for ([_]usize{ 0, 6, 12, 18 }) |h| {
        const q = spoke.at(num(h), 134);
        try cv.print(q[0], q[1] + 4.5, "{d}", .{h}, 13, p.muted, .{ .w = 600, .a = .middle });
    }
    // "10:00 – 14:00" becomes "10–14" in the middle of the dial.
    const str = s.peak_window_str;
    if (!empty and str.len >= 12) {
        try cv.print(cx, cy + 1, "{s}\u{2013}{s}", .{ str[0..2], str[str.len - 5 .. str.len - 3] }, 22, p.text, .{ .w = 700, .a = .middle });
        try cv.text(cx, cy + 18, "peak hours", 12, p.muted, .{ .a = .middle });
    } else try cv.text(cx, cy + 5, if (empty) "no commits" else "commits", 13, p.muted, .{ .a = .middle });

    var busiest: usize = 0;
    for (days, 0..) |v, d| if (v > days[busiest]) {
        busiest = d;
    };
    if (wide) {
        // The room beside the dial shows the full week, hour by hour.
        const x0: f64 = 372;
        const step: f64 = 24;
        for (s.matrix, 0..) |row, d| {
            const y = 34 + num(d) * step;
            try cv.text(x0 - 12, y + 15, names[d], 12.5, p.muted, .{ .a = .end });
            for (row, 0..) |v, h| try cv.rect(x0 + num(h) * step + 1.5, y + 1.5, step - 3, step - 3, 5, if (v == 0) p.well else mix(p.well, hourColor(p, h), 0.35 + 0.65 * num(v) / num(peak)));
        }
        for ([_]usize{ 0, 6, 12, 18 }) |h| try cv.print(x0 + (num(h) + 0.5) * step, 218, "{d:0>2}", .{h}, 12.5, p.muted, .{ .a = .middle });
    } else {
        for (days, 0..) |v, d| {
            const y = 46 + num(d) * 25;
            try cv.text(312, y + 4, names[d], 13, p.muted, .{});
            try cv.rect(348, y - 7, if (days[busiest] > 0) 106 * v / days[busiest] else 0, 14, 4, if (d == busiest) p.hues[0] else mix(p.bg, p.hues[0], 0.45));
        }
    }
    if (!empty) {
        const x: f64 = if (wide) 372 else 312;
        const w: f64 = if (wide) 576 else 142;
        const y: f64 = if (wide) 236 else 226;
        const split = std.math.clamp(w * day_share, 0, w);
        if (split > 2) try cv.rect(x, y, split - 1, 12, 4, p.day);
        if (w - split > 2) try cv.rect(x + split + 1, y, w - split - 1, 12, 4, p.night);
        try cv.print(x, y + 31, "{d}% day", .{day_pct}, 13, p.text, .{ .w = 600 });
        try cv.print(x + w, y + 31, "{d}% night", .{100 - day_pct}, 13, p.text, .{ .w = 600, .a = .end });
        if (wide) try cv.print(x + w / 2, y + 31, "{d} recent commits{s}{s}", .{ s.total_commits, if (tz.len > 0) ", " else "", tz }, 13, p.muted, .{ .a = .middle }) else try cv.text(456, 278, tz, 12, p.muted, .{ .a = .end });
    }
    try cv.close();
    return stream.toOwnedSlice();
}

// ---- 5. Developer DNA --------------------------------------------------------------
const domains = [5][]const u8{ "Systems", "Backend", "Frontend", "DevOps", "Data & AI" };

/// Whole percentages that always add up to 100 (largest remainder).
fn wholeShares(v: [5]f64) [5]u32 {
    var out: [5]u32 = @splat(0);
    var total: f64 = 0;
    for (v) |x| total += if (std.math.isFinite(x)) @max(0, x) else 0;
    if (total <= 0) return out;
    var rest: [5]f64 = undefined;
    var sum: u32 = 0;
    for (v, 0..) |x, i| {
        const share = @max(0, x) / total * 100;
        out[i] = @intFromFloat(@floor(share));
        rest[i] = share - @floor(share);
        sum += out[i];
    }
    while (sum < 100) : (sum += 1) {
        var best: usize = 0;
        for (rest, 0..) |r, i| if (r > rest[best]) {
            best = i;
        };
        out[best] += 1;
        rest[best] = -1;
    }
    return out;
}

pub fn renderDna(a: std.mem.Allocator, s: *const models.DeveloperDNA, o: Options) ![]const u8 {
    var stream = Writer.Allocating.init(a);
    defer stream.deinit();
    const shares = wholeShares(.{ s.systems_pct, s.backend_pct, s.frontend_pct, s.devops_pct, s.data_pct });
    var known: u32 = 0;
    for (shares) |v| known += v;
    var desc: [256]u8 = undefined;
    var cv = try Canvas.open(&stream.writer, o, "dn", "Developer DNA", try std.fmt.bufPrint(&desc, "Share of code by domain: Systems {d}%, Backend {d}%, Frontend {d}%, DevOps {d}%, Data and AI {d}%.", .{ shares[0], shares[1], shares[2], shares[3], shares[4] }), "");
    const p = cv.p;
    const wide = cv.wide();
    // Rungs are split between domains in proportion to their share.
    const n: usize = if (wide) 80 else 40;
    var rung: [80]Rgb = undefined;
    {
        var i: usize = 0;
        var acc: u32 = 0;
        for (shares, 0..) |v, d| {
            acc += v;
            const until: usize = @intFromFloat(@round(num(acc) / 100 * num(n)));
            while (i < @min(until, n)) : (i += 1) rung[i] = p.hues[d];
        }
        while (i < n) : (i += 1) rung[i] = if (known == 0) p.line else rung[i - 1];
    }
    if (known == 0) {
        try cv.text(24, 42, "No language data yet", 20, p.text, .{ .w = 700 });
    } else {
        try cv.text(24, 42, s.archetype, 22, p.text, .{ .w = 700, .max = 330 });
        try cv.print(24, 62, "written in {d} {s}", .{ s.total_languages, plural(s.total_languages, "language", "languages") }, 14, p.muted, .{});
    }

    if (o.style == .solid) {
        try cv.w.writeAll("<defs>");
        for (0..6) |i| {
            const c = if (i < 5) p.hues[i] else p.muted;
            try cv.w.print("<radialGradient id=\"dn-s{d}\" cx=\".35\" cy=\".3\" r=\".75\"><stop stop-color=\"{f}\"/><stop offset=\".45\" stop-color=\"{f}\"/><stop offset=\"1\" stop-color=\"{f}\"/></radialGradient>", .{ i, up(c, 0.65), c, dn(c, 0.55) });
        }
        try cv.w.writeAll("</defs>");
        const Item = struct { z: f64, a: P, b: P, w: f64, c: Rgb, ball: ?usize, fade: f64 };
        var items: std.ArrayList(Item) = .empty;
        defer items.deinit(a);
        const Helix = struct {
            width: f64,
            is_wide: bool,
            steps: f64,
            fn at(self: @This(), i: usize, side: usize) struct { q: P, z: f64, f: f64 } {
                const k = num(i) / (self.steps - 1);
                const t = k * std.math.pi * (if (self.is_wide) @as(f64, 9.4) else 5.2) + 0.5 + (if (side == 1) @as(f64, std.math.pi) else 0);
                const z = @sin(t);
                const f = 1 + z * 0.2;
                const y0: f64 = if (self.is_wide) 172 else 184;
                const rise: f64 = if (self.is_wide) 70 else 94;
                const R: f64 = if (self.is_wide) 42 else 37;
                return .{ .q = .{ 36 + k * (self.width - 72) + @cos(t) * R * 0.28, y0 - k * rise + @cos(t) * R * f }, .z = z, .f = f };
            }
        };
        const hx = Helix{ .width = cv.width, .is_wide = wide, .steps = num(n) };
        for (0..n) |i| {
            const e0 = hx.at(i, 0);
            const e1 = hx.at(i, 1);
            const mid = P{ (e0.q[0] + e1.q[0]) / 2, (e0.q[1] + e1.q[1]) / 2 };
            var hue: usize = 5;
            for (p.hues, 0..) |c, d| if (std.meta.eql(c, rung[i])) {
                hue = d;
            };
            for ([2]@TypeOf(e0){ e0, e1 }, 0..) |e, side| {
                const back = (1 - e.z) / 2;
                const c = if (side == 1) mix(rung[i], p.muted, 0.55) else rung[i];
                try items.append(a, .{ .z = e.z * 0.5, .a = mid, .b = e.q, .w = 4.4 * e.f, .c = mix(c, p.bg, back * 0.5), .ball = null, .fade = 0 });
                if (i + 1 < n) {
                    const g = hx.at(i + 1, side);
                    try items.append(a, .{ .z = (e.z + g.z) / 2 - 0.02, .a = e.q, .b = g.q, .w = 6 * e.f, .c = mix(if (side == 1) p.muted else rung[i], p.bg, back * 0.55), .ball = null, .fade = 0 });
                }
                try items.append(a, .{ .z = e.z, .a = e.q, .b = e.q, .w = 6.4 * e.f, .c = p.bg, .ball = if (side == 1) 5 else hue, .fade = @max(0, back - 0.5) * 0.9 });
            }
        }
        std.mem.sort(Item, items.items, {}, struct {
            fn less(_: void, l: Item, r: Item) bool {
                return l.z < r.z;
            }
        }.less);
        for (items.items) |it| {
            if (it.ball) |b| {
                try cv.w.print("<circle cx=\"{d:.1}\" cy=\"{d:.1}\" r=\"{d:.1}\" fill=\"url(#dn-s{d})\"/>", .{ it.a[0], it.a[1], it.w, b });
                if (it.fade > 0.02) try cv.w.print("<circle cx=\"{d:.1}\" cy=\"{d:.1}\" r=\"{d:.1}\" fill=\"{f}\" fill-opacity=\"{d:.2}\"/>", .{ it.a[0], it.a[1], it.w, it.c, it.fade });
            } else try cv.stroke(&.{ it.a, it.b }, it.c, it.w, " stroke-linecap=\"round\"");
        }
    } else {
        const cy: f64 = 150;
        const R: f64 = 50;
        const step = (cv.width - 24) / num(n - 1);
        const turns: f64 = if (wide) 10 else 5;
        const wave = struct {
            fn at(i: f64, len: f64, t: f64, side: f64) f64 {
                return cy + @cos(i / len * std.math.pi * t) * R * side;
            }
        }.at;
        for (0..n) |i| {
            const x = 12 + num(i) * step;
            const y = wave(num(i), num(n - 1), turns, 1);
            try cv.stroke(&.{ .{ x, y }, .{ x, cy } }, rung[i], 7, "");
            try cv.stroke(&.{ .{ x, cy }, .{ x, 2 * cy - y } }, mix(rung[i], p.bg, 0.5), 7, "");
        }
        for ([2]f64{ -1, 1 }) |side| {
            try cv.w.writeAll("<path d=\"");
            var i: f64 = -1.25;
            var first = true;
            while (i <= num(n) + 0.25) : (i += 0.5) {
                try cv.w.print("{s}{d:.1} {d:.1}", .{ if (first) "M" else "L", 12 + i * step, wave(i, num(n - 1), turns, side) });
                first = false;
            }
            try cv.w.print("\" fill=\"none\" stroke=\"{f}\" stroke-width=\"7\" stroke-linejoin=\"round\"/>", .{if (side < 0) mix(p.muted, p.bg, 0.15) else p.text});
        }
    }
    for (domains, shares, 0..) |name, v, i| {
        const x = 26 + num(i) * (cv.width - 48) / 5;
        try cv.key(x, 256, p.hues[i]);
        try cv.print(x + 18, 257, "{d}%", .{v}, 16, p.text, .{ .w = 700 });
        try cv.text(x, 275, name, 12.5, p.muted, .{});
    }
    try cv.close();
    return stream.toOwnedSlice();
}

// ---- 6. Pull requests ----------------------------------------------------------------
/// Pull requests per drawn crate or line, rounded to a friendly number.
fn unitSize(total: u64, max: u64) u64 {
    var u: u64 = 1;
    while (true) {
        for ([_]u64{ 1, 2, 5 }) |m| if ((total + u * m - 1) / (u * m) <= max) return u * m;
        u *|= 10;
        if (u > 1_000_000_000_000_000) return u;
    }
}

pub fn renderPullRequests(a: std.mem.Allocator, s: *const models.VelocityStats, o0: Options) ![]const u8 {
    var o = o0;
    if (o.size == .wide) o.size = .standard;
    var stream = Writer.Allocating.init(a);
    defer stream.deinit();
    const total = s.total_prs;
    const rate: u64 = if (total == 0) 0 else @min(100, @as(u64, @intFromFloat(@round(num(s.merged_prs) * 100 / num(total)))));
    var desc: [256]u8 = undefined;
    var cv = try Canvas.open(&stream.writer, o, "pr", "Pull requests", try std.fmt.bufPrint(&desc, "{d} of {d} pull requests merged, {d} open, {d} closed. Average merge time {s}.", .{ s.merged_prs, total, s.open_prs, s.closed_prs, if (s.merged_prs == 0) "unavailable" else s.turnaround_str }), ".pr-a{animation:pr-f 3.6s ease-in-out infinite}@keyframes pr-f{50%{transform:translateY(-4px)}}");
    const p = cv.p;
    if (total == 0) {
        try cv.text(24, 42, "Pull requests", 20, p.text, .{ .w = 700 });
        try cv.text(cv.width / 2, 152, "No pull requests yet", 16, p.text, .{ .w = 650, .a = .middle });
        try cv.text(cv.width / 2, 174, "The first one will appear here.", 13, p.muted, .{ .a = .middle });
        try cv.close();
        return stream.toOwnedSlice();
    }
    var b0: [16]u8 = undefined;
    var b1: [32]u8 = undefined;
    var b2: [32]u8 = undefined;
    var b3: [32]u8 = undefined;
    var b4: [32]u8 = undefined;
    var b5: [32]u8 = undefined;
    const pct = try std.fmt.bufPrint(&b0, "{d}%", .{rate});
    const merged = try count(&b1, s.merged_prs);
    const opened = try count(&b2, s.open_prs);
    const time = if (s.merged_prs == 0) "No merges yet" else s.turnaround_str;
    const adds = try count(&b3, s.total_additions);
    const dels = try count(&b4, s.total_deletions);
    const w = blockWidth(pct);

    if (o.style == .solid) {
        // One crate per merged pull request; open ones still hang in the air.
        const unit = unitSize(s.merged_prs, 120);
        const n: usize = @intCast((s.merged_prs + unit - 1) / unit);
        const nx: usize = if (n <= 8) 2 else if (n <= 36) 3 else if (n <= 64) 4 else 6;
        const ny: usize = if (n <= 8) 2 else if (n <= 36) 3 else 4;
        const layers = @max(1, (n + nx * ny - 1) / (nx * ny));
        const hang: usize = @intCast(@min(3, (s.open_prs + unit - 1) / unit));
        // Scale so the pile and the hanging crates always fit the space.
        const fx = num(nx);
        const fy = num(ny);
        const lift_h: f64 = if (hang > 0) 1.75 else 0.2;
        const span_w = (fx + 0.5) * 0.891 + (fy + 0.5) * 0.454;
        const span_h = (num(layers) + 0.3 + lift_h) * 0.875 + ((fx + 0.5) * 0.454 + (fy + 0.5) * 0.891) * 0.485;
        const k = @min(38, @min(204 / span_w, 236 / span_h));
        const box_x = 252 + (212 - span_w * k) / 2;
        const box_y = 26 + (242 - span_h * k) / 2;
        const cam = Cam.init(-27, 29, k, box_x + 0.25 * k, box_y + ((num(layers) + 0.3 + lift_h) * 0.875 + (fx + 0.5) * 0.454 * 0.485) * k);
        const mid = cam.at(fx / 2, fy / 2, 0);
        try cv.shadow(mid[0], mid[1] + 0.35 * k, span_w * k * 0.5, (fx * 0.454 + fy * 0.891) * 0.485 * k * 0.56);
        try cv.slab(cam, -0.25, -0.25, 0, fx + 0.5, fy + 0.5, 0.3);
        const crate = struct {
            fn draw(c: *Canvas, cm: Cam, x: f64, y: f64, z: f64, col: Rgb) !void {
                var buf: [96]u8 = undefined;
                try c.box(cm, x + 0.03, y + 0.03, z + 0.32, 0.94, 0.94, 0.94, Faces.of(col), try std.fmt.bufPrint(&buf, " stroke=\"{f}\" stroke-width=\".7\" stroke-linejoin=\"round\"", .{dn(col, 0.5)}));
                try c.stroke(&.{ cm.at(x + 0.5, y + 0.97, z + 0.32), cm.at(x + 0.5, y + 0.97, z + 1.26), cm.at(x + 0.5, y + 0.03, z + 1.26) }, up(col, 0.62), @min(2.4, cm.k * 0.085), " stroke-opacity=\".75\"");
            }
            fn has(x: i64, y: i64, z: i64, mx: i64, my: i64, all: i64) bool {
                return x >= 0 and x < mx and y >= 0 and y < my and z >= 0 and z * mx * my + y * mx + (mx - 1 - x) < all;
            }
        };
        const mx: i64 = @intCast(nx);
        const my: i64 = @intCast(ny);
        const all: i64 = @intCast(n);
        for (0..layers) |zi| for (0..ny) |yi| {
            var xi = nx;
            while (xi > 0) {
                xi -= 1;
                const x: i64 = @intCast(xi);
                const y: i64 = @intCast(yi);
                const z: i64 = @intCast(zi);
                if (!crate.has(x, y, z, mx, my, all)) continue;
                // Skip crates whose three visible faces are all covered.
                if (crate.has(x - 1, y, z, mx, my, all) and crate.has(x, y + 1, z, mx, my, all) and crate.has(x, y, z + 1, mx, my, all)) continue;
                try crate.draw(&cv, cam, num(xi), num(yi), num(zi), up(p.hues[2], num((xi * 7 + yi * 3 + zi * 5) % 4) * 0.045));
            }
        };
        if (hang > 0) {
            try cv.w.print("<g{s}>", .{if (o.animate) " class=\"pr-a\"" else ""});
            // Alternate between the back and front edge so they stay separate.
            for ([2]usize{ 1, 0 }) |edge| {
                var i = hang;
                while (i > 0) {
                    i -= 1;
                    if (i % 2 != edge) continue;
                    const x = if (hang == 1) (fx - 1) / 2 else num(i) * (fx - 1) / num(hang - 1);
                    const y = if (hang == 1) (fy - 1) / 2 else if (edge == 1) 0 else fy - 1;
                    try crate.draw(&cv, cam, x, y, num(layers) + 0.5, p.hues[1]);
                }
            }
            try cv.w.writeAll("</g>");
        }
        const u = @min(11, 160 / w);
        try cv.blockSolid(pct, Cam.init(-14, 30, 1, 32, 100), u, 15, p.hues[2]);
        try cv.text(26, 132, "of pull requests merged", 14, p.text, .{ .w = 650 });
        try cv.key(26, 158, p.hues[2]);
        try cv.print(44, 158, "{s} merged", .{merged}, 13, p.text, .{ .max = 90 });
        try cv.key(136, 158, p.hues[1]);
        try cv.print(154, 158, "{s} open", .{opened}, 13, p.text, .{ .max = 80 });
        try cv.text(26, 196, time, 20, p.text, .{ .w = 700, .max = 200 });
        try cv.text(26, 214, if (total > 30) "to merge, average of last 30" else "average time to merge", 12.5, p.muted, .{});
        try cv.print(26, 242, "+{s} \u{2212}{s} lines{s}", .{ adds, dels, if (total > 30) " in last 30" else "" }, 13, p.text, .{ .w = 600, .max = 210 });
        if (unit > 1) try cv.print(26, 262, "1 crate is {d} pull requests", .{unit}, 12.5, p.muted, .{ .max = 210 }) else try cv.print(26, 262, "{s} files touched", .{try count(&b5, s.changed_files)}, 12.5, p.muted, .{ .max = 210 });
    } else {
        // One line per pull request, all flowing into main.
        const unit = unitSize(total, 130);
        const lines: usize = @intCast((total + unit - 1) / unit);
        const stray: usize = @intCast(@min(@as(u64, 9), @min(lines, (total - @min(total, s.merged_prs) + unit - 1) / unit)));
        const flow = lines - stray;
        const trunk: f64 = @min(44, @max(3, num(flow) * 2));
        const width: f64 = if (flow <= 1) 3 else @max(1.25, trunk / num(flow));
        var j: usize = 0;
        var used: usize = 0;
        for (0..lines) |i| {
            const y0 = if (lines == 1) 150 else 10 + num(i) * 280 / num(lines - 1);
            // Strays are spread evenly through the fan.
            const is_stray = used < stray and i * stray >= used * lines + lines / 2;
            if (is_stray) {
                used += 1;
                continue;
            }
            if (j >= flow) continue;
            const y1 = 150 - trunk / 2 + (if (flow <= 1) trunk / 2 else num(j) * trunk / num(flow - 1));
            j += 1;
            try cv.w.print("<path d=\"M0 {d:.1}C150 {d:.1} 150 {d:.1} 288 {d:.1}H480\" fill=\"none\" stroke=\"{f}\" stroke-width=\"{d:.2}\"/>", .{ y0, y0, y1, y1, mix(p.hues[0], p.hues[2], num(i) / num(lines)), width });
        }
        for (0..stray) |i| {
            const y0 = 10 + (num(i) + 0.5) * 280 / num(stray);
            const y = 150 + (y0 - 150) * 0.72;
            const col = if (num(i) * num(unit) < num(s.open_prs)) p.hues[1] else p.muted;
            try cv.w.print("<path d=\"M0 {d:.1}C70 {d:.1} 90 {d:.1} 158 {d:.1}\" fill=\"none\" stroke=\"{f}\" stroke-width=\"3\"/><circle cx=\"163\" cy=\"{d:.1}\" r=\"6\" fill=\"{f}\" stroke=\"{f}\" stroke-width=\"3\"/>", .{ y0, y0, y, y, col, y, p.bg, col });
        }
        try cv.blockFlat(pct, 272, 28, @min(9.5, 180 / w), p.text);
        try cv.print(272, 109, "{s} merged", .{merged}, 14, p.text, .{ .w = 600, .max = 96 });
        try cv.w.print("<circle cx=\"384\" cy=\"104.500\" r=\"4.500\" fill=\"none\" stroke=\"{f}\" stroke-width=\"2.500\"/>", .{p.hues[1]});
        try cv.print(394, 109, "{s} open", .{opened}, 14, p.text, .{ .w = 600, .max = 72 });
        try cv.text(272, 203, time, 20, p.text, .{ .w = 700, .max = 190 });
        try cv.text(272, 221, if (total > 30) "to merge, average of last 30" else "average time to merge", 13, p.muted, .{});
        try cv.print(272, 249, "+{s} \u{2212}{s} lines{s}", .{ adds, dels, if (total > 30) " in last 30" else "" }, 13, p.text, .{ .w = 600, .max = 190 });
        if (unit > 1) try cv.print(272, 268, "1 line is {d} pull requests", .{unit}, 13, p.muted, .{ .max = 190 }) else try cv.print(272, 268, "{s} files touched", .{try count(&b5, s.changed_files)}, 13, p.muted, .{ .max = 190 });
    }
    try cv.close();
    return stream.toOwnedSlice();
}

// ---- 7. Milestones ---------------------------------------------------------------------
fn gem(cv: *Canvas, x: f64, y: f64, s: f64, c: Rgb) !void {
    const at = struct {
        fn f(ox: f64, oy: f64, k: f64, a: f64, b: f64) P {
            return .{ ox + a * k, oy + b * k };
        }
    }.f;
    const l = at(x, y, s, -1, -0.28);
    const tl = at(x, y, s, -0.62, -0.72);
    const t = at(x, y, s, 0, -0.72);
    const tr = at(x, y, s, 0.62, -0.72);
    const r = at(x, y, s, 1, -0.28);
    const ml = at(x, y, s, -0.42, -0.28);
    const mr = at(x, y, s, 0.42, -0.28);
    const b = at(x, y, s, 0, 1);
    try cv.poly(&.{ l, tl, ml }, up(c, 0.35), "");
    try cv.poly(&.{ tl, t, ml }, up(c, 0.7), "");
    try cv.poly(&.{ t, ml, mr }, up(c, 0.5), "");
    try cv.poly(&.{ t, tr, mr }, up(c, 0.25), "");
    try cv.poly(&.{ tr, r, mr }, dn(c, 0.12), "");
    try cv.poly(&.{ l, ml, b }, up(c, 0.18), "");
    try cv.poly(&.{ ml, mr, b }, c, "");
    try cv.poly(&.{ mr, r, b }, dn(c, 0.38), "");
}

pub fn renderMilestones(a: std.mem.Allocator, s: *const models.MilestonesOverview, o: Options) ![]const u8 {
    var stream = Writer.Allocating.init(a);
    defer stream.deinit();
    const names = [6][]const u8{ "Day streak", "Languages", "Contributions", "Merged PRs", "Repositories", "Stars" };
    const tiers = [5][]const u8{ "Bronze", "Silver", "Gold", "Platinum", "Diamond" };
    var desc = Writer.Allocating.init(a);
    defer desc.deinit();
    for (s.items, names) |it, name| try desc.writer.print("{s} {d} ({s}). ", .{ name, it.value, tiers[@intFromEnum(it.tier)] });
    var cv = try Canvas.open(&stream.writer, o, "ms", "Milestones", desc.written(), ".ms-a{animation:ms-f 4s ease-in-out infinite}@keyframes ms-f{50%{transform:translateY(-3px)}}");
    const p = cv.p;
    const colors = if (p.light) [5]Rgb{ rgb(0xb5672a), rgb(0x8492a6), rgb(0xd19a10), rgb(0x7083d6), rgb(0x17a9bd) } else [5]Rgb{ rgb(0xcf7f3a), rgb(0xaab4c4), rgb(0xe8ac2c), rgb(0x8d9fe0), rgb(0x35c6d8) };
    try cv.text(24, 36, "Milestones", 17, p.text, .{ .w = 700 });
    try cv.text(cv.width - 24, 36, s.master_title, 13, p.muted, .{ .a = .end, .max = 240 });
    const wide = cv.wide();
    var b1: [32]u8 = undefined;
    var b2: [32]u8 = undefined;
    for (s.items, names, 0..) |it, name, i| {
        const k: usize = @as(usize, @intFromEnum(it.tier)) + 1;
        const c = colors[k - 1];
        const value = try count(&b1, it.value);
        const next = try count(&b2, it.next);
        const pitch = (cv.width - 44) / 6;
        const x = 22 + (num(i) + 0.5) * pitch;
        if (o.style == .solid) {
            // Each block of the pedestal is one tier; the gem marks the current one.
            const r: f64 = if (wide) 44 else 29;
            const base: f64 = 216;
            const unit: f64 = 21;
            const ring = struct {
                fn at(cx: f64, y: f64, z: f64, rr: f64) [6]P {
                    var out: [6]P = undefined;
                    for ([6]P{ .{ -1, 0 }, .{ -0.5, 0.87 }, .{ 0.5, 0.87 }, .{ 1, 0 }, .{ 0.5, -0.87 }, .{ -0.5, -0.87 } }, 0..) |q, j| out[j] = .{ cx + q[0] * rr, y - z + q[1] * rr * 0.34 };
                    return out;
                }
            }.at;
            const h = num(k) * unit;
            const lo = ring(x, base, 0, r);
            const hi = ring(x, base, h, r);
            const stone = mix(p.well, c, 0.32);
            try cv.shadow(x + 3, base + 5, r + 6, r * 0.36 + 3);
            try cv.poly(&.{ lo[0], lo[1], hi[1], hi[0] }, up(stone, 0.2), "");
            try cv.poly(&.{ lo[1], lo[2], hi[2], hi[1] }, stone, "");
            try cv.poly(&.{ lo[2], lo[3], hi[3], hi[2] }, dn(stone, 0.4), "");
            try cv.poly(&hi, up(stone, 0.35), "");
            const inner = ring(x, base, h, r * 0.76);
            try cv.poly(&inner, mix(up(stone, 0.35), c, 0.6), "");
            for (1..k) |j| {
                const q = ring(x, base, num(j) * unit, r);
                try cv.stroke(q[0..4], mix(stone, p.bg, 0.75), 1.6, "");
            }
            if (o.animate) try cv.w.print("<g class=\"ms-a\" style=\"animation-delay:-{d:.2}s\">", .{num(i) * 0.55});
            try gem(&cv, x, base - h - 25, if (wide) 24 else 20, c);
            if (o.animate) try cv.w.writeAll("</g>");
            try cv.text(x, 246, value, 16, p.text, .{ .w = 700, .a = .middle, .max = pitch - 6 });
            try cv.text(x, 261, name, 11.5, p.muted, .{ .a = .middle, .max = pitch - 1 });
            if (it.next > 0) try cv.print(x, 276, "next: {s}", .{next}, 11.5, p.muted, .{ .a = .middle, .max = pitch - 4 }) else try cv.text(x, 276, tiers[k - 1], 11.5, p.text, .{ .w = 600, .a = .middle });
        } else {
            // Five nested rings; lit rings show the tier.
            const cx = if (wide) x else 57 + num(i % 3) * 150;
            const cy: f64 = if (wide) 126 else 104 + num(i / 3) * 102;
            var j: usize = 5;
            while (j > 0) : (j -= 1) {
                const r = num(j) * (if (wide) @as(f64, 10.4) else 6.5) + 1;
                try cv.w.writeAll("<path d=\"");
                for (0..6) |q| {
                    const t = (num(q) + 0.5) * std.math.pi / 3.0;
                    try cv.w.print("{s}{d:.1} {d:.1}", .{ if (q == 0) "M" else "L", cx + @cos(t) * r, cy + @sin(t) * r });
                }
                try cv.w.print("Z\" fill=\"none\" stroke=\"{f}\" stroke-width=\"{s}\" stroke-linejoin=\"round\"/>", .{ if (j <= k) c else p.well, if (wide) "6.5" else "4" });
            }
            if (wide) {
                try cv.text(cx, 212, value, 20, p.text, .{ .w = 700, .a = .middle, .max = pitch - 10 });
                try cv.text(cx, 231, name, 13, p.muted, .{ .a = .middle });
                if (it.next > 0) try cv.print(cx, 250, "{s}, next: {s}", .{ tiers[k - 1], next }, 12.5, p.text, .{ .w = 600, .a = .middle, .max = pitch - 6 }) else try cv.text(cx, 250, tiers[k - 1], 12.5, p.text, .{ .w = 600, .a = .middle });
            } else {
                try cv.text(cx + 40, cy - 9, value, 20, p.text, .{ .w = 700, .max = 68 });
                try cv.text(cx + 40, cy + 8, name, 12.5, p.muted, .{ .max = 70 });
                try cv.text(cx + 40, cy + 25, tiers[k - 1], 12.5, p.text, .{ .w = 650 });
            }
        }
    }
    if (o.style == .flat) try cv.text(24, 280, "More rings, higher tier. Five rings is Diamond.", 12.5, p.muted, .{});
    try cv.close();
    return stream.toOwnedSlice();
}

test "colours, shares and units stay well defined" {
    const t = std.testing;
    try t.expectEqual(rgb(0xffaa00), hex("#fa0", white));
    try t.expectEqual(white, hex("rebeccapurple", white));
    try t.expectEqual(@as(u64, 1), unitSize(111, 120));
    try t.expectEqual(@as(u64, 20), unitSize(2000, 120));
    var sum: u32 = 0;
    for (wholeShares(.{ 33.4, 33.3, 33.3, 0, 0 })) |v| sum += v;
    try t.expectEqual(@as(u32, 100), sum);
    try t.expectEqual(@as([5]u32, @splat(0)), wholeShares(.{ 0, 0, 0, 0, 0 }));
}

test "theme text stays readable on every built-in background" {
    inline for (.{ "tokyonight", "github_dark", "dracula", "catppuccin", "nord", "synthwave", "onedark", "radical", "midnight", "github_light" }) |name| {
        const p = Pal.from(themes.getTheme(name));
        try std.testing.expect(contrast(p.text, p.bg) >= 7);
        try std.testing.expect(contrast(p.muted, p.bg) >= 4.5);
    }
}
