const std = @import("std");
const aozig = @import("aozig");

pub var alloc: std.mem.Allocator = std.heap.page_allocator;

pub const Point = [2]i64;

const Rule = struct {
    target: u32,
    how: union(enum) {
        at: Point,
        offset: struct { from: u32, by: Point },
        between: [2]u32,
    },
};

pub const Map = struct {
    names: [][]const u8,
    rules: []Rule,
};

const T = Map;

const Names = struct {
    index: std.StringHashMapUnmanaged(u32) = .empty,
    list: std.ArrayList([]const u8) = .empty,

    fn id(self: *Names, name: ?[]const u8) !u32 {
        const gop = try self.index.getOrPut(alloc, name orelse return error.BadLine);
        if (!gop.found_existing) {
            gop.value_ptr.* = @intCast(self.list.items.len);
            try self.list.append(alloc, gop.key_ptr.*);
        }
        return gop.value_ptr.*;
    }
};

fn expect(word: ?[]const u8, want: []const u8) !void {
    if (!std.mem.eql(u8, word orelse "", want)) return error.BadLine;
}

pub fn parse(input: []const u8) !T {
    var names: Names = .{};
    defer names.index.deinit(alloc);
    errdefer names.list.deinit(alloc);
    var rules: std.ArrayList(Rule) = .empty;
    errdefer rules.deinit(alloc);

    var lines = std.mem.tokenizeAny(u8, input, "\r\n");
    while (lines.next()) |line| {
        var words = std.mem.tokenizeScalar(u8, line, ' ');
        var rule: Rule = .{ .target = try names.id(words.next()), .how = undefined };
        try expect(words.next(), "is");
        const kind = words.next() orelse return error.BadLine;
        if (std.mem.eql(u8, kind, "at")) {
            rule.how = .{ .at = try parsePoint(words.next()) };
        } else if (std.mem.eql(u8, kind, "between")) {
            const a = try names.id(words.next());
            try expect(words.next(), "and");
            rule.how = .{ .between = .{ a, try names.id(words.next()) } };
        } else {
            const by = try parsePoint(kind);
            try expect(words.next(), "from");
            rule.how = .{ .offset = .{ .from = try names.id(words.next()), .by = by } };
        }
        try rules.append(alloc, rule);
    }
    return .{
        .names = try names.list.toOwnedSlice(alloc),
        .rules = try rules.toOwnedSlice(alloc),
    };
}

fn parsePoint(word: ?[]const u8) !Point {
    const s = word orelse return error.BadLine;
    const comma = std.mem.indexOfScalar(u8, s, ',') orelse return error.BadPoint;
    return .{ try std.fmt.parseInt(i64, s[0..comma], 10), try std.fmt.parseInt(i64, s[comma + 1 ..], 10) };
}

fn halfway(a: i64, b: i64) !i64 {
    return std.math.divExact(i64, a + b, 2) catch error.NotHalfway;
}

pub fn locateAll(m: Map, pos: []?Point) !void {
    @memset(pos, null);
    var changed = true;
    while (changed) {
        changed = false;
        for (m.rules) |r| {
            const p: Point = switch (r.how) {
                .at => |p| p,
                .offset => |o| if (pos[o.from]) |f| .{ f[0] + o.by[0], f[1] + o.by[1] } else continue,
                .between => |ab| if (pos[ab[0]] != null and pos[ab[1]] != null) .{
                    try halfway(pos[ab[0]].?[0], pos[ab[1]].?[0]),
                    try halfway(pos[ab[0]].?[1], pos[ab[1]].?[1]),
                } else continue,
            };
            if (pos[r.target]) |known| {
                if (!std.meta.eql(known, p)) return error.Conflict;
            } else {
                pos[r.target] = p;
                changed = true;
            }
        }
    }
}

fn locate(m: Map, name: []const u8) !Point {
    const pos = try alloc.alloc(?Point, m.names.len);
    defer alloc.free(pos);
    try locateAll(m, pos);
    for (m.names, pos) |n, p| if (std.mem.eql(u8, n, name)) return p orelse error.Unreachable;
    return error.UnknownLocation;
}

pub fn solve1(input: T) !Point {
    return locate(input, "SHOVEL");
}

const Q = struct {
    n: i64,
    d: i64 = 1,

    fn make(n: i64, d: i64) !Q {
        if (d == 0) return error.DivisionByZero;
        const g: i64 = @intCast(std.math.gcd(@abs(n), @abs(d)));
        const sign: i64 = if (d < 0) -1 else 1;
        return .{ .n = @divExact(n, g) * sign, .d = @divExact(d, g) * sign };
    }

    fn sub(a: Q, b: Q) !Q {
        return make(try std.math.sub(i64, try std.math.mul(i64, a.n, b.d), try std.math.mul(i64, b.n, a.d)), try std.math.mul(i64, a.d, b.d));
    }

    fn times(a: Q, b: Q) !Q {
        return make(try std.math.mul(i64, a.n, b.n), try std.math.mul(i64, a.d, b.d));
    }

    fn div(a: Q, b: Q) !Q {
        return make(try std.math.mul(i64, a.n, b.d), try std.math.mul(i64, a.d, b.n));
    }
};

const Term = struct { v: u32, c: Q };

const Row = struct {
    terms: []Term,
    rhs: [2]Q,
};

fn equation(a: std.mem.Allocator, r: Rule) !Row {
    var raw: [3]Term = undefined;
    var rhs: [2]Q = .{ .{ .n = 0 }, .{ .n = 0 } };
    const terms: []Term = switch (r.how) {
        .at => |p| blk: {
            raw[0] = .{ .v = r.target, .c = .{ .n = 1 } };
            rhs = .{ .{ .n = p[0] }, .{ .n = p[1] } };
            break :blk raw[0..1];
        },
        .offset => |o| blk: {
            raw[0] = .{ .v = r.target, .c = .{ .n = 1 } };
            raw[1] = .{ .v = o.from, .c = .{ .n = -1 } };
            rhs = .{ .{ .n = o.by[0] }, .{ .n = o.by[1] } };
            break :blk raw[0..2];
        },
        .between => |ab| blk: {
            raw[0] = .{ .v = r.target, .c = .{ .n = 2 } };
            raw[1] = .{ .v = ab[0], .c = .{ .n = -1 } };
            raw[2] = .{ .v = ab[1], .c = .{ .n = -1 } };
            break :blk raw[0..3];
        },
    };
    std.mem.sort(Term, terms, {}, struct {
        fn lt(_: void, x: Term, y: Term) bool {
            return x.v < y.v;
        }
    }.lt);
    var out: std.ArrayList(Term) = .empty;
    for (terms) |t| {
        if (out.items.len > 0 and out.items[out.items.len - 1].v == t.v) {
            const last = &out.items[out.items.len - 1];
            last.c = try last.c.sub(try (Q{ .n = 0 }).sub(t.c));
        } else try out.append(a, t);
    }
    return .{ .terms = try dropZeros(a, out.items), .rhs = rhs };
}

fn dropZeros(a: std.mem.Allocator, terms: []const Term) ![]Term {
    var out: std.ArrayList(Term) = .empty;
    for (terms) |t| if (t.c.n != 0) try out.append(a, t);
    return out.items;
}

fn minus(a: std.mem.Allocator, x: Row, c: Q, y: Row) !Row {
    var out: std.ArrayList(Term) = .empty;
    var i: usize = 0;
    var j: usize = 0;
    while (i < x.terms.len or j < y.terms.len) {
        if (j == y.terms.len or (i < x.terms.len and x.terms[i].v < y.terms[j].v)) {
            try out.append(a, x.terms[i]);
            i += 1;
        } else {
            const cy = try c.times(y.terms[j].c);
            if (i < x.terms.len and x.terms[i].v == y.terms[j].v) {
                try out.append(a, .{ .v = y.terms[j].v, .c = try x.terms[i].c.sub(cy) });
                i += 1;
            } else try out.append(a, .{ .v = y.terms[j].v, .c = try (Q{ .n = 0 }).sub(cy) });
            j += 1;
        }
    }
    return .{
        .terms = try dropZeros(a, out.items),
        .rhs = .{ try x.rhs[0].sub(try c.times(y.rhs[0])), try x.rhs[1].sub(try c.times(y.rhs[1])) },
    };
}

fn firstPivoted(row: Row, pivots: []const ?Row, except: u32) ?Term {
    for (row.terms) |t| if (t.v != except and pivots[t.v] != null) return t;
    return null;
}

fn backSubstitute(a: std.mem.Allocator, pivots: []const ?Row, done: []?Row, v: u32) !Row {
    if (done[v]) |row| return row;
    var row = pivots[v].?;
    while (firstPivoted(row, pivots, v)) |t| row = try minus(a, row, t.c, try backSubstitute(a, pivots, done, t.v));
    done[v] = row;
    return row;
}

pub fn solveAll(m: Map, name: []const u8) !Point {
    var arena = std.heap.ArenaAllocator.init(alloc);
    defer arena.deinit();
    const a = arena.allocator();
    const pivots = try a.alloc(?Row, m.names.len);
    @memset(pivots, null);

    for (m.rules) |rule| {
        var row = try equation(a, rule);
        while (firstPivoted(row, pivots, std.math.maxInt(u32))) |t| row = try minus(a, row, t.c, pivots[t.v].?);
        if (row.terms.len == 0) {
            if (row.rhs[0].n != 0 or row.rhs[1].n != 0) return error.Conflict;
            continue;
        }
        const p = row.terms[0];
        for (row.terms) |*t| t.c = try t.c.div(p.c);
        for (&row.rhs) |*q| q.* = try q.div(p.c);
        pivots[p.v] = row;
    }

    for (m.names, 0..) |n, v| if (std.mem.eql(u8, n, name)) {
        if (pivots[v] == null) return error.Unreachable;
        const done = try a.alloc(?Row, m.names.len);
        @memset(done, null);
        const r = try backSubstitute(a, pivots, done, @intCast(v));
        if (r.terms.len != 1 or r.rhs[0].d != 1 or r.rhs[1].d != 1) return error.Unreachable;
        return .{ r.rhs[0].n, r.rhs[1].n };
    };
    return error.UnknownLocation;
}

pub fn solve2(input: T) !Point {
    return solveAll(input, "X");
}

test "example" {
    const input =
        \\A is at 10606,13707
        \\B is +17,-161 from A
        \\C is -91,+60 from D
        \\E is at 10379,13888
        \\G is +0,-0 from H
        \\SHOVEL is between F and C
        \\F is at 9960,13817
        \\D is between E and B
    ;
    const parsed = try parse(input);
    try std.testing.expectEqual(Point{ 10185, 13797 }, try solve1(parsed));
    try std.testing.expectEqual(Point{ 10185, 13797 }, try solveAll(parsed, "SHOVEL"));
}

test "cycles need the whole system" {
    const input =
        \\X is +1,-1 from B
        \\C is +4,+2 from B
        \\B is between A and C
        \\A is at 10,20
        \\Y is +1,+1 from Z
    ;
    const parsed = try parse(input);
    try std.testing.expectError(error.Unreachable, solve1(try parse(input ++ "\nSHOVEL is between X and A")));
    try std.testing.expectEqual(Point{ 15, 21 }, try solve2(parsed));
    try std.testing.expectError(error.Unreachable, solveAll(parsed, "Y"));
}

test "repeated and unresolvable descriptions" {
    const input =
        \\SHOVEL is between A and B
        \\SHOVEL is +1,+1 from NOWHERE
        \\A is at 0,0
        \\B is +4,+2 from A
        \\B is between A and C
        \\C is at 8,4
    ;
    try std.testing.expectEqual(Point{ 2, 1 }, try solve1(try parse(input)));
    try std.testing.expectError(error.Conflict, solve1(try parse("A is at 0,0\nA is at 1,0")));
}
